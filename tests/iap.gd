extends SceneTree

const Shop = preload("res://sim/iap_shop.gd")
const Session = preload("res://sim/session.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Provider = preload("res://sim/store_provider.gd")
const Play = preload("res://sim/store_android.gd")
const Billing = preload("res://addons/GodotGooglePlayBilling/BillingClient.gd")
const CASH := "com.sonsigorta.game.cash250"
const COPPER := "com.sonsigorta.game.theme_copper"
const NIGHT := "com.sonsigorta.game.theme_night"

class SimulatedStore extends Provider:
	var last_intent := ""
	var finishes: Array = []
	var delay_catalog := false
	func start(_kinds: Dictionary) -> void:
		market = "test"
		supported = true
		checkout = true
	func refresh() -> void:
		if delay_catalog:
			return
		var labels := {}
		for sku in Ledger.products:
			labels[sku] = "STORE_DISPLAY_LABEL"
		store_event.emit({"event": "catalog", "prices": labels})
	func buy(_sku: String, intent: String) -> void:
		last_intent = intent
	func finish(id: String, sku: String, cash: bool) -> void:
		finishes.append([id, sku, cash])
	func receipt(id: String, sku: String, intent: String, refund := false, restored := false) -> void:
		_verified_receipt = {"id": id, "sku": sku, "intent": intent, "revoked": refund, "restored": restored}
		store_event.emit({"event": "verified"})
	func outcome(result: String) -> void:
		store_event.emit({"event": "status", "state": result, "intent": last_intent})

class TestShop extends Shop:
	func _make_provider() -> Provider:
		return SimulatedStore.new()

class TestBillingClient extends Billing:
	var acknowledgements := []
	var consumptions := []
	func is_ready() -> bool:
		return true
	func acknowledge_purchase(token: String):
		acknowledgements.append(token)
	func consume_purchase(token: String):
		consumptions.append(token)
	func end_connection() -> void:
		pass

var failures: Array[String] = []
var storage: DirAccess
var session: Session
var shop: TestShop
var mock: SimulatedStore
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_catalogue()
	_migrate_slots()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--v3-dir="):
			_historical_slots(arg.trim_prefix("--v3-dir="))
	_new_storage()
	_expect(session.apply("new"), "new campaign")
	shop.open()
	_expect(not shop.can_buy(CASH) and shop.can_buy(COPPER), "first transfer gates only cash")
	_week_after_transfer()
	_store_states()
	_transactions()
	_active_shift_delivery()
	_ownership()
	_held_for_district()
	_android_adapter()
	await _normal_ui()
	for failure in failures:
		push_error(failure)
	print("IAP: %d assertions, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _expect(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures.append(detail)


func _catalogue() -> void:
	var suffixes := ["cash250", "cash750", "cash2000", "theme_copper", "theme_night"]
	_expect(Ledger.products.size() == 5, "five canonical products")
	for suffix: String in suffixes:
		var product: Dictionary = Ledger.products["com.sonsigorta.game." + suffix]
		_expect(not product.has("price"), "runtime catalog cannot supply prices")
		for lang: String in ["tr", "en"]:
			var copy: Array = product[lang]
			_expect(copy.size() == 2 and copy[0].length() in range(1, 31) and copy[1].length() in range(1, 46), "Apple localization limits")
		if suffix.begins_with("cash"):
			_expect(product.type == "consumable" and product.credits == int(suffix.trim_prefix("cash")), "cash contract")
		else:
			_expect(product.type == "non_consumable" and product.theme == suffix.trim_prefix("theme_"), "cosmetic contract")


func _new_storage() -> void:
	storage = DirAccess.create_temp("son-iap-tests")
	_reopen()


func _reopen() -> void:
	if is_instance_valid(shop):
		shop.free()
	session = Session.new(storage.get_current_dir(), "tr")
	shop = TestShop.new()
	shop.session = session
	root.add_child(shop)
	mock = shop.provider
	shop.open()


func _week_after_transfer() -> void:
	var game := session.game
	game.new_campaign()
	game.state.ward.active = {}
	game.state.ward.milestone = game.district().milestones.size()
	game.state.profile.finals = ["cinar"]
	_expect(session.apply("transfer"), "normal first transfer")
	shop.open()


func _v3(slot: int, sequence: int, state: Dictionary) -> void:
	var payload := Marshalls.raw_to_base64(var_to_bytes(state))
	var digest := ("3/%d/%s" % [sequence, payload]).sha256_text()
	var file := FileAccess.open(session.store.slot_path(slot), FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 3, "sequence": sequence, "payload": payload, "digest": digest}))
	file.close()


func _migrate_slots() -> void:
	for latest in [0, 1]:
		_new_storage()
		_week_after_transfer()
		_expect(session.apply("tick"), "active shift before migration")
		var old := session.game.state.duplicate(true)
		old.erase("shop")
		var earlier := old.duplicate(true)
		earlier.ward.cash = 10
		_v3(1 - latest, 39, earlier)
		_v3(latest, 40, old)
		_reopen()
		var migrated := session.game.state.duplicate(true)
		_expect(migrated.shop == Ledger.empty(), "v3 starts with an empty ledger")
		migrated.erase("shop")
		_expect(migrated == old and session.store.sequence == 41, "newest v3 in either slot retains all fields")
		_reopen()
		_expect(session.store.sequence == 41, "migration commits only once")
		var file := FileAccess.open(session.store.slot_path(session.store.slot), FileAccess.WRITE)
		file.store_string("{")
		file.close()
		_reopen()
		_expect(session.game.state.ward == old.ward and session.game.state.saved_wards == old.saved_wards, "corrupt v4 recovers the intact v3 slot")


func _store_states() -> void:
	mock.delay_catalog = true
	shop.refresh()
	_expect(shop.status == "loading" and not shop.can_buy(CASH), "refresh cannot offer a cached price")
	shop._timeout()
	_expect(shop.status == "offline" and shop.prices.is_empty(), "connection timeout has a retryable state")
	mock.store_event.emit({"event": "catalog", "prices": {CASH: " ", COPPER: "STORE_DISPLAY_LABEL", "unknown": "?"}})
	_expect(shop.prices.size() == 1 and not shop.can_buy(CASH) and shop.can_buy(COPPER), "partial catalog needs a valid price per product")
	mock.store_event.emit({"event": "catalog", "prices": {}})
	_expect(shop.status == "unavailable" and not shop.can_buy(COPPER), "empty store has a terminal state")
	mock.delay_catalog = false
	shop.refresh()
	shop.buy(COPPER)
	mock.outcome("restricted")
	_expect(shop.status == "restricted" and not shop.can_buy(COPPER) and not session.game.state.shop.intents.has(mock.last_intent), "restrictions stop checkout and clear this request")
	shop.refresh()
	_expect(shop.can_buy(CASH), "online store recovers after a manual refresh")


func _transactions() -> void:
	var game := session.game
	var cash: int = game.state.ward.cash
	for outcome: String in ["cancelled", "failed", "pending", "offline"]:
		shop.open()
		shop.buy(CASH)
		mock.outcome(outcome)
		_expect(shop.status == outcome and game.state.ward.cash == cash and mock.finishes.is_empty(), outcome + " grants nothing")
		if outcome == "offline":
			_expect(not shop.can_buy(CASH), "no storefront price offline")
		if outcome == "pending":
			var pending := mock.last_intent
			_reopen()
			game = session.game
			_expect(game.state.shop.intents[pending].pending, "pending approval survives process restart")
	shop.open()
	shop.buy(CASH)
	var intent := mock.last_intent
	_expect(not intent.is_empty(), "purchase captures a unique intent before calling the store")
	_reopen()
	# The player can be in another district while an approved transaction is delivered.
	var active: Dictionary = session.game.state.ward.duplicate(true)
	session.game.state.saved_wards.market = active
	session.game.state.saved_wards.market.active = {}
	session.game.state.ward = session.game.state.saved_wards.cinar
	session.game.state.saved_wards.erase("cinar")
	_expect(session.apply("language", "en"), "persist changed district")
	var current: Dictionary = session.game.state.ward.duplicate(true)
	mock.store_event.emit({"event": "verified", "id": "invented", "sku": CASH, "intent": intent, "revoked": false})
	_expect(session.game.state.shop.receipts.is_empty() and session.game.state.saved_wards.market.cash == cash, "a public notification cannot manufacture a store receipt")
	mock.receipt("receipt-1", CASH, "wrong")
	_expect(shop.status == "unmatched" and mock.finishes.is_empty(), "unknown intent cannot finish or credit")
	mock.receipt("receipt-1", NIGHT, intent)
	_expect(shop.status == "failed" and not Ledger.owns(session.game.state.shop, NIGHT), "signed product must match the intent")
	var blocker := "%s.tmp-%d" % [session.store.slot_path(1 - session.store.slot), OS.get_process_id()]
	DirAccess.make_dir_absolute(blocker)
	mock.receipt("receipt-1", CASH, intent)
	_expect(shop.status == "save_failed" and mock.finishes.is_empty() and session.game.state.saved_wards.market.cash == cash, "first write failure withholds delivery and finish")
	DirAccess.remove_absolute(blocker)
	blocker = "%s.tmp-%d" % [session.store.slot_path(session.store.slot), OS.get_process_id()]
	DirAccess.make_dir_absolute(blocker)
	mock.receipt("receipt-1", CASH, intent)
	_expect(shop.status == "save_failed" and mock.finishes.is_empty() and session.game.state.saved_wards.market.cash == cash + 250, "backup write failure withholds finish")
	DirAccess.remove_absolute(blocker)
	_reopen()
	mock.receipt("receipt-1", CASH, intent)
	_expect(mock.finishes == [["receipt-1", CASH, true]], "retry after restart finishes already committed consumable")
	mock.receipt("receipt-1", CASH, intent)
	_expect(session.game.state.saved_wards.market.cash == cash + 250 and session.game.state.ward == current, "duplicates leave active district and shift untouched")
	var file := FileAccess.open(session.store.slot_path(session.store.slot), FileAccess.WRITE)
	file.store_string("{")
	file.close()
	_reopen()
	mock.receipt("receipt-1", CASH, intent)
	_expect(session.game.state.saved_wards.market.cash == cash + 250 and session.game.state.ward == current, "corrupt latest slot cannot erase the delivered credits")
	mock.receipt("receipt-2", CASH, intent)
	_expect(shop.status == "unmatched", "another transaction cannot reuse one intent")
	mock.receipt("receipt-1", NIGHT, "")
	_expect(shop.status == "failed", "a transaction ID cannot change products")
	mock.receipt("restore-cash", CASH, "", false, true)
	_expect(session.game.state.saved_wards.market.cash == cash + 250, "restoring cash grants nothing")
	_expect(not session.apply("purchase", CASH) and not session.apply("shop_theme", COPPER), "ordinary actions cannot grant a SKU")


func _historical_slots(directory: String) -> void:
	_new_storage()
	var latest := 0
	var expected := {}
	for index in range(2):
		var name := session.store.slot_path(index).get_file()
		var path := directory.path_join(name)
		if not FileAccess.file_exists(path):
			_expect(false, "missing historical slot")
			return
		var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		_expect(envelope.version == 3, "historical envelope really is v3")
		_expect(DirAccess.copy_absolute(path, session.store.slot_path(index)) == OK, "copy historical slot into isolation")
		if int(envelope.sequence) > latest:
			latest = int(envelope.sequence)
			expected = bytes_to_var(Marshalls.base64_to_raw(envelope.payload))
	_reopen()
	var actual := session.game.state.duplicate(true)
	actual.erase("shop")
	_expect(actual == expected and session.store.sequence == latest + 1, "all historical game data survives migration")
	print("Historical V3 slot pair verified: ", directory.get_file())


func _ownership() -> void:
	var before: Dictionary = session.game.state.ward.duplicate(true)
	mock.receipt("theme-1", COPPER, "", false, true)
	_expect(Ledger.owns(session.game.state.shop, COPPER) and session.apply("shop_theme", COPPER), "cross-device verified theme restore")
	_reopen()
	_expect(session.game.state.shop.selected == COPPER and before == session.game.state.ward, "theme persists without changing simulation")
	mock.outcome("offline")
	_expect(Ledger.owns(session.game.state.shop, COPPER), "offline keeps cached ownership")
	mock.store_event.emit({"event": "ownership", "ids": []})
	_expect(not Ledger.owns(session.game.state.shop, COPPER) and session.game.state.shop.selected == "", "authoritative empty restore resets the theme")
	mock.receipt("theme-1", COPPER, "", false, true)
	mock.receipt("theme-1", COPPER, "", true)
	mock.receipt("theme-1", COPPER, "", false, true)
	_expect(not Ledger.owns(session.game.state.shop, COPPER), "delayed pre-refund callback cannot undo revocation")
	mock.receipt("theme-2", COPPER, "")
	_expect(session.apply("shop_theme", COPPER) and mock.finishes.back() == ["theme-2", COPPER, false], "distinct repurchase restores entitlement and uses non-consumable finalization")
	_expect(session.apply("new") and session.game.state.shop.selected == COPPER, "new game retains purchased theme")


func _active_shift_delivery() -> void:
	_week_after_transfer()
	_expect(session.apply("tick"), "real active shift at purchase start")
	var sku := "com.sonsigorta.game.cash750"
	shop.buy(sku)
	var intent := mock.last_intent
	_expect(session.apply("tick"), "game advances independently while waiting")
	var active: Dictionary = session.game.state.ward.active.duplicate(true)
	var profile: Dictionary = session.game.state.profile.duplicate(true)
	var credits: int = session.game.state.ward.cash
	mock.receipt("active-shift", sku, intent)
	_expect(session.game.state.ward.cash == credits + 750 and session.game.state.ward.active == active and session.game.state.profile == profile, "cash alters only the wallet and ledger")
	shop.open()
	sku = "com.sonsigorta.game.cash2000"
	shop.buy(sku)
	mock.receipt("large-pack", sku, mock.last_intent)
	_expect(session.game.state.ward.cash == credits + 2750 and session.game.state.ward.active == active, "largest pack grants exactly 2000")


func _android_adapter() -> void:
	var adapter := Play.new()
	var client := TestBillingClient.new()
	adapter.add_child(client)
	adapter._client = client
	adapter._kinds = {CASH: "consumable", COPPER: "non_consumable"}
	var events := []
	adapter.store_event.connect(func(event: Dictionary) -> void: events.append(event))
	var item := {"package_name": "com.sonsigorta.game", "product_ids": PackedStringArray([CASH]),
		"quantity": 1, "purchase_token": "synthetic", "purchase_state": Billing.PurchaseState.PENDING,
		"is_acknowledged": false}
	var base := {"purchase_option_id": "regular", "formatted_price": "STORE_DISPLAY_LABEL", "price_amount_micros": 1000000}
	var offers := [{"offer_id": "discount", "price_amount_micros": 1, "formatted_price": "discount"},
		{"price_amount_micros": 0, "formatted_price": "zero"}, base]
	adapter._products({"response_code": 0, "product_details": [{"product_id": CASH, "product_type": "inapp", "one_time_purchase_offer_details_list": offers}]})
	_expect(events.back().prices.get(CASH) == base.formatted_price and adapter._offers.get(CASH) == "regular" and not adapter.checkout, "Play price follows the base option and the verification gate")
	adapter._purchases({"response_code": 0, "purchases": [item]}, false)
	_expect(events.back().state == "pending", "native Play PENDING does not verify or deliver")
	item.purchase_state = Billing.PurchaseState.PURCHASED
	adapter._purchases({"response_code": 0, "purchases": [item]}, false)
	_expect(events.back().state == "unavailable" and client.consumptions.is_empty(), "PURCHASED alone cannot grant or consume")
	adapter._purchases({"response_code": 1}, false)
	_expect(events.back().state == "cancelled", "native Play cancellation mapped")
	adapter._purchases({"response_code": 12}, true)
	_expect(events.back().state == "offline", "offline query cannot clear entitlements")
	adapter.finish("cash-token", CASH, true)
	adapter.finish("cash-token", CASH, true)
	adapter.finish("theme-token", COPPER, false)
	adapter._finished({"token": "theme-token", "response_code": 0})
	adapter.finish("theme-token", COPPER, false)
	_expect(client.consumptions == ["cash-token"] and client.acknowledgements == ["theme-token"], "consume and acknowledge routed by type and suppressed while in flight")
	adapter._finished({"token": "cash-token", "response_code": 12})
	adapter.finish("cash-token", CASH, true)
	_expect(client.consumptions.size() == 2, "failed Play finalization can be retried")
	adapter.free()


func _held_for_district() -> void:
	_week_after_transfer()
	shop.buy(CASH)
	var intent := mock.last_intent
	_expect(session.apply("new"), "new campaign while approval pending")
	mock.receipt("late", CASH, intent)
	_expect(session.game.state.ward.cash == 0 and session.game.state.shop.owed.size() == 1, "unavailable destination holds its own credits")
	_week_after_transfer()
	_expect(session.game.state.ward.cash == 250 and session.game.state.shop.owed.is_empty(), "held credit settles when selected district returns")
	shop.buy(CASH)
	intent = mock.last_intent
	session.apply("new")
	mock.receipt("refunded", CASH, intent)
	mock.receipt("refunded", CASH, intent, true)
	_week_after_transfer()
	_expect(session.game.state.ward.cash == 0 and session.game.state.shop.owed.is_empty(), "an undelivered refunded credit is cancelled")


func _normal_ui() -> void:
	# Only tests instantiate SimulatedStore. The normal main scene always selects its platform adapter.
	var isolated := DirAccess.create_temp("son-iap-ui")
	OS.set_environment("SON_SIGORTA_TEST_SAVE_DIR", isolated.get_current_dir())
	var screen: Control = load("res://main.tscn").instantiate()
	root.add_child(screen)
	_expect(screen.shop.provider.market == "desktop" and not screen.shop.provider.checkout, "desktop release path has no checkout")
	_expect(not screen.shop_button.visible and not screen.shop.visible_to_player(), "no shop without platform support or saved themes")
	var book: Dictionary = screen.game.state.shop
	book.receipts["desktop-theme".sha256_text()] = {"sku": COPPER, "market": "ios", "revoked": false, "present": true}
	screen._refresh()
	screen.shop_button.pressed.emit()
	await process_frame
	_expect(screen.sheets.kind == "shop" and not screen.sheets.find_child("Product_cash250", true, false), "only owned themes appear on desktop")
	_expect(not screen.sheets.find_child("Action_shop_restore", true, false), "unsupported restore is hidden")
	screen.sheets.find_child("Product_theme_copper", true, false).pressed.emit()
	await process_frame
	screen.sheets.find_child("Action_shop_use", true, false).pressed.emit()
	_expect(screen.game.state.shop.selected == COPPER and not screen.sheets.find_child("Action_shop_buy", true, false), "owned theme can be selected without a store")
	screen._go_back()
	screen._go_back()
	# Finish deferred layout and disposal of the theme sheet before switching adapters.
	await process_frame
	var temporary_shop := TestShop.new()
	temporary_shop.session = screen.session
	screen.add_child(temporary_shop)
	screen.shop = temporary_shop
	screen.sheets.shop = temporary_shop
	temporary_shop.changed.connect(func() -> void: screen.sheets.rebuild())
	screen._choose("show_settings")
	screen._choose("language", "en")
	screen._choose("large_text")
	screen._choose("close_settings")
	await process_frame
	screen.shop_button.pressed.emit()
	await process_frame
	var restore: Button = screen.sheets.find_child("Action_shop_restore", true, false)
	_expect(restore.text == "Restore purchases" and restore.is_visible_in_tree() and screen.shop_button.text == "Shop", "large-text EN shop and accessible restore")
	screen.sheets.find_child("Product_theme_night", true, false).pressed.emit()
	await process_frame
	var buy: Button = screen.sheets.find_child("Action_shop_buy", true, false)
	_expect(buy.text == "Buy · STORE_DISPLAY_LABEL" and not buy.disabled, "only the storefront supplies the purchase label")
	buy.pressed.emit()
	var store: SimulatedStore = temporary_shop.provider
	store.receipt("night", NIGHT, store.last_intent)
	await process_frame
	screen.sheets.find_child("Action_shop_use", true, false).pressed.emit()
	_expect(screen.game.state.shop.selected == NIGHT, "select verified permanent night theme")
	screen._go_back()
	screen.sheets.find_child("Product_cash250", true, false).pressed.emit()
	await process_frame
	_expect(screen.sheets.find_child("Action_shop_buy", true, false).disabled, "locked credits remain visible before first transfer")
	store.outcome("offline")
	_expect(not screen.sheets.find_child("Action_shop_buy", true, false) and screen.sheets.find_child("Action_shop_retry", true, false) != null, "offline product offers retry without an unpriced purchase button")
	screen.sheets.find_child("Action_shop_retry", true, false).pressed.emit()
	_expect(screen.shop.status == "available", "retry loads product data")
	screen.free()
