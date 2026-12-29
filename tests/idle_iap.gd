extends SceneTree
## Idle wallet + storefront contract. No native store or network transaction.
## Godot --headless --path . --script res://tests/idle_iap.gd

const Fixtures = preload("res://tests/iap.gd")
const Session = preload("res://sim/idle_session.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Ads = preload("res://sim/idle_ads.gd")
const AdFixtures = preload("res://tests/idle_ads.gd")
const Play = preload("res://sim/store_android.gd")
const REMOVE = Ledger.REMOVE_ADS
const COPPER = Fixtures.COPPER
const CASH = Fixtures.CASH
const NOW := 1800000000000

var game: Session
var shop: Fixtures.TestShop
var mock: Fixtures.SimulatedStore
var path: String
var failures := PackedStringArray()
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var temp := DirAccess.create_temp("idle-iap-")
	if not temp:
		quit(1)
		return
	path = temp.get_current_dir().path_join("original")
	_reopen()
	_purchases()
	_credits()
	_restore(temp.get_current_dir().path_join("clean"))
	_play_finalization()
	shop.free()
	for failure in failures:
		push_error(failure)
	print("Idle IAP with isolated store and Play client doubles. ", checks, " assertions, ", failures.size(), " failures.")
	quit(0 if failures.is_empty() else 1)


func _expect(condition: bool, detail: String) -> void:
	checks += 1
	if not condition:
		failures.append(detail)


func _reopen() -> void:
	if is_instance_valid(shop):
		shop.free()
	game = Session.new(path, "tr", NOW)
	_expect(not game.damaged and game.save_error == OK, "Readable isolated save")
	shop = Fixtures.TestShop.new()
	shop.idle = game
	root.add_child(shop)
	mock = shop.provider
	shop.open()


func _owns(sku: String) -> bool:
	return Ledger.owns(game.state.shop, sku)


func _purchases() -> void:
	_expect(Ledger.products[REMOVE].type == "non_consumable" and not Ledger.products[REMOVE].has("price"), "Only store provides a price for Remove Ads")
	_expect(shop.can_buy(REMOVE) and shop.prices[REMOVE] == "STORE_DISPLAY_LABEL" and not game.state.prestige_unlocked, "No progression gate")
	mock.store_event.emit({"event": "catalog", "prices": {REMOVE: " "}})
	_expect(not shop.can_buy(REMOVE), "Empty product price blocks checkout")
	shop.refresh()
	_expect(game.native_open(NOW), "Begin ad")
	shop.buy(REMOVE)
	shop.restore()
	_expect(not shop.busy() and mock.last_intent == "", "No checkout or restore during native ad")
	game.native_close(NOW)
	for status in ["cancelled", "failed", "pending"]:
		shop.refresh()
		shop.buy(REMOVE)
		_expect(shop.busy(), "Checkout started for " + status)
		mock.outcome(status)
		_expect(not shop.busy() and shop.status == status and not _owns(REMOVE) and mock.finishes.is_empty(), status + " cannot grant entitlement")
	var pending := mock.last_intent
	_reopen()
	_expect(game.state.shop.intents[pending].pending and not shop.can_buy(REMOVE), "Pending transaction survives restart and prevents repurchase")
	mock.store_event.emit({"event": "verified", "id": "ignored", "sku": REMOVE, "intent": pending, "revoked": false})
	_expect(not _owns(REMOVE), "Notification alone has no authority")
	mock.receipt("ads-1", REMOVE, pending)
	_expect(_owns(REMOVE) and not shop.can_buy(REMOVE) and not game.state.shop.intents.has(pending), "Verified pending approval grants once")
	_expect(mock.finishes == [["ads-1", REMOVE, false]] and not game.set_option("theme", REMOVE, NOW), "Permanent non-theme benefit")
	shop.buy(COPPER)
	mock.receipt("theme-1", COPPER, mock.last_intent)
	_expect(_owns(COPPER) and game.set_option("theme", COPPER, NOW), "Verified cosmetic remains usable")
	_reopen()
	mock.outcome("offline")
	_expect(_owns(REMOVE) and _owns(COPPER) and game.state.shop.selected == COPPER, "Offline does not revoke ownership")
	shop.restore()
	mock.store_event.emit({"event": "ownership", "ids": []})
	_expect(shop.status == "restored" and _owns(REMOVE) and _owns(COPPER), "Empty restore is not proof of refund")
	mock.receipt("ads-1", REMOVE, "", true)
	_expect(not _owns(REMOVE) and _owns(COPPER) and game.state.shop.selected == COPPER, "Verified refund removes only the appropriate benefit")
	mock.receipt("ads-1", REMOVE, "", false, true)
	_expect(not _owns(REMOVE), "Delayed pre-revocation event cannot restore refunded receipt")
	_reopen()
	_expect(shop.can_buy(REMOVE) and not shop.can_buy(COPPER), "Only refunded SKU can be repurchased")
	shop.buy(REMOVE)
	mock.receipt("ads-2", REMOVE, mock.last_intent)
	_expect(_owns(REMOVE), "New independent purchase after refund")


func _credits() -> void:
	# Set up a reset-ready grid without adding any non-purchased wallet
	# balance. The verified cash transaction is the only source of funds.
	game.state.centre = 2
	for id in game.ids.slice(0, 6):
		game.state.districts.cinar.levels[id] = 1
	game.state.earned = Session.Curves.threshold("3")
	game.state.prestige_unlocked = true
	_expect(game.commit(game.state), "Reset-ready fixture")
	shop.buy(CASH)
	var intent := mock.last_intent
	var blocked := "%s.tmp-%d" % [game.store.slot_path(1 - game.store.slot), OS.get_process_id()]
	_expect(DirAccess.make_dir_absolute(blocked) == OK, "Interrupt first delivery write")
	mock.receipt("cash-1", CASH, intent)
	_expect(shop.status == "save_failed" and game.state.balance == "0" and game.state.paid == "0" and not mock.finishes.has(["cash-1", CASH, true]), "Do not finish before durable delivery")
	_expect(DirAccess.remove_absolute(blocked) == OK, "Allow retry")
	mock.receipt("cash-1", CASH, intent)
	mock.receipt("cash-1", CASH, intent)
	_expect(game.state.balance == "250" and game.state.paid == "250" and game.pending() == "3", "One credit on duplicate callback in the actual idle wallet")
	_expect(mock.finishes.has(["cash-1", CASH, true]) and game.state.shop.owed.is_empty(), "Consumable finalized without district routing")
	_expect(game.buy("bakery", NOW) and game.state.paid == "240", "Spend ten purchased credits")
	_expect(game.reset(NOW) and game.state.balance == "240" and game.state.paid == "240", "Carry unspent credit through prestige")
	_reopen()
	mock.receipt("cash-1", CASH, intent)
	mock.receipt("restored-cash", CASH, "", false, true)
	_expect(game.state.balance == "240" and game.state.claimed == "3" and game.state.paid == "240", "Neither replay nor restore returns spent credits")
	_expect(_owns(REMOVE) and _owns(COPPER) and game.state.shop.selected == COPPER, "Permanent benefits survive reset and restart")


func _restore(clean: String) -> void:
	path = clean
	_reopen()
	_expect(not _owns(REMOVE), "No entitlement on a new installation without evidence")
	# Replay the game-facing failure events from run 88. This tests the
	# consuming controllers only, without claiming any UMP or ATT decision.
	var ads := Ads.new(game)
	var bridge := AdFixtures.Mailbox.new()
	bridge.ready = false
	ads.bridge = bridge
	ads.start()
	shop.changed.connect(func(): ads.set_store(shop.busy(), NOW))
	bridge.events.append({"type": "opened", "placement": "privacy"})
	ads.poll(NOW)
	_expect(game.native_active and not shop.can_buy(REMOVE), "No checkout over a privacy dialog")
	bridge.events.append({"type": "failed", "placement": "privacy"})
	ads.poll(NOW)
	shop.open()
	_expect(not game.native_active and game.buy("bakery", NOW) and shop.can_buy(REMOVE), "Privacy failure leaves play and shop available")
	_expect(ads.quote("income").is_empty() and bridge.presentations.is_empty(), "No provider offer on failure")
	shop.restore()
	_expect(shop.busy() and ads.flow == "store", "Ad unavailability does not prevent restore")
	mock.receipt("ads-2", REMOVE, "", false, true)
	mock.receipt("theme-1", COPPER, "", false, true)
	mock.receipt("cash-1", CASH, "", false, true)
	mock.store_event.emit({"event": "ownership", "ids": ["ads-2", "theme-1"]})
	_expect(ads.removed() and not bridge.banner and not game.native_active, "Restored entitlement suppresses banner on returning from store")
	_reopen()
	_expect(_owns(REMOVE) and _owns(COPPER) and game.state.balance == "0" and game.state.paid == "0", "Only verified permanent benefits restore after reinstall")
	ads = Ads.new(game)
	ads.bridge = bridge
	ads.start()
	ads.bubble(true)
	var later := NOW + 300000
	game.tick(later)
	_expect(game.buy("bakery", later) and ads.bubble(true) == "", "Production and upgrade proceed without an ad")
	bridge.ready = true
	_expect(not bridge.banner and not ads.transition("reset", later) and not ads.transition("monument", later) and bridge.presentations.is_empty(), "Restored purchase blocks eligible automatic placements after restart")
	_expect(ads.bubble(true) == "income" and ads.accept(ads.quote("income"), later), "Restored purchase keeps voluntary rewards available")
	if bridge.presentations.size() == 1:
		bridge.send("closed")
		ads.poll(later)
		_expect(game.state.ads.income_ms == 0 and game.state.ads.claimed.is_empty(), "Early close with Remove Ads gives no reward")


func _play_finalization() -> void:
	var adapter := Play.new()
	var client := Fixtures.TestBillingClient.new()
	adapter.add_child(client)
	adapter._client = client
	adapter.finish("ads", REMOVE, false)
	adapter.finish("ads", REMOVE, false)
	adapter._finished({"token": "ads", "response_code": 0})
	adapter.finish("ads", REMOVE, false)
	_expect(client.acknowledgements == ["ads"] and client.consumptions.is_empty(), "Play acknowledges Remove Ads exactly once, never consumes it")
	adapter.free()
