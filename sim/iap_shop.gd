extends Node

signal changed

const Ledger = preload("res://sim/iap_ledger.gd")
const Session = preload("res://sim/session.gd")
const Provider = preload("res://sim/store_provider.gd")
const Apple = preload("res://sim/store_ios.gd")
const Play = preload("res://sim/store_android.gd")

var session: Session
const Idle = preload("res://sim/idle_session.gd")
var idle: Idle
const Money = preload("res://sim/idle_money.gd")
var provider: Provider
var prices := {}
var status := "unavailable"
var native_ready := false
var district := ""
var _launching := ""
var _request_timeout := Timer.new()


func _snapshot() -> Dictionary:
	return idle.state if idle else session.game.state


func busy() -> bool:
	return not _launching.is_empty() or status == "restoring"


func _ready() -> void:
	_request_timeout.one_shot = true
	_request_timeout.timeout.connect(_timeout)
	add_child(_request_timeout)
	provider = _make_provider()
	provider.installation = _snapshot().shop.installation
	add_child(provider)
	provider.store_event.connect(_on_store_event)
	var kinds := {}
	for sku in Ledger.products:
		kinds[sku] = Ledger.products[sku].type
	provider.start(kinds)


func _make_provider() -> Provider:
	match OS.get_name():
		"iOS": return Apple.new()
		"Android": return Play.new()
	return Provider.new()


func open() -> void:
	district = "" if idle else _snapshot().ward.get("id", "")
	refresh()


func visible_to_player() -> bool:
	if provider.supported:
		return true
	for sku in Ledger.products:
		if Ledger.products[sku].has("theme") and Ledger.owns(_snapshot().shop, sku):
			return true
	return false


func refresh() -> void:
	if not provider.supported:
		status = "unavailable"
		changed.emit()
		return
	if not _launching.is_empty() or status == "restoring":
		return
	prices.clear()
	status = "loading"
	_request_timeout.start(20.0)
	provider.refresh()
	changed.emit()


func _timeout() -> void:
	if status in ["loading", "restoring"]:
		prices.clear()
		status = "offline"
		changed.emit()


func can_buy(sku: String) -> bool:
	if not provider.supported or not provider.checkout or not _launching.is_empty():
		return false
	if status in ["loading", "restoring", "restricted", "save_failed"] or not prices.has(sku) or not Ledger.products.has(sku):
		return false
	var state := _snapshot()
	if idle and (idle.native_active or idle.damaged):
		return false
	for intent in state.shop.intents.values():
		if intent.sku == sku and intent.pending:
			return false
	if Ledger.products[sku].type == "non_consumable":
		return not Ledger.owns(state.shop, sku)
	if idle:
		return true
	return not state.profile.completed.is_empty() and (district == state.ward.get("id") or state.saved_wards.has(district))


func buy(sku: String) -> void:
	if not can_buy(sku):
		return
	var state := _snapshot().duplicate(true)
	var id := _uuid()
	if state.shop.installation.is_empty():
		state.shop.installation = _uuid()
	state.shop.intents[id] = {"sku": sku, "ward": district if Ledger.products[sku].has("credits") else "", "pending": false}
	if not _write(state):
		return
	provider.installation = state.shop.installation
	_launching = id
	status = "waiting"
	changed.emit()
	provider.buy(sku, id)


func restore() -> void:
	if (idle and idle.native_active) or not provider.supported or status in ["loading", "restoring"] or not _launching.is_empty():
		return
	status = "restoring"
	_request_timeout.start(45.0)
	changed.emit()
	provider.restore()


func _on_store_event(event: Dictionary) -> void:
	match event.get("event"):
		"ready":
			native_ready = true
		"catalog":
			if busy():
				return
			_request_timeout.stop()
			prices.clear()
			for sku in event.prices:
				if Ledger.products.has(sku) and event.prices[sku] is String and not event.prices[sku].strip_edges().is_empty():
					prices[sku] = event.prices[sku]
			status = "available" if provider.checkout and not prices.is_empty() else "unavailable"
		"status":
			status = event.state
			_request_timeout.stop()
			if status in ["offline", "unavailable", "restricted", "failed"]:
				prices.clear()
			var id: String = event.get("intent", "")
			if id == _launching or (id == "" and status in ["failed", "pending", "restricted", "offline", "unavailable"]):
				_launching = ""
			if not id.is_empty() and _snapshot().shop.intents.has(id):
				var state := _snapshot().duplicate(true)
				if status == "pending":
					state.shop.intents[id].pending = true
				elif status in ["cancelled", "unavailable", "restricted"]:
					state.shop.intents.erase(id)
				if state != _snapshot() and not _write(state):
					return
		"verified":
			_receive()
		"ownership":
			_request_timeout.stop()
			_reconcile(event.ids)
	changed.emit()


func _receive() -> void:
	# The notification has no authority. Only a result read from the store adapter can grant.
	var event := provider.take_verified()
	if event.is_empty():
		return
	var sku: String = event.get("sku", "")
	var id: String = event.get("id", "")
	var intent_id: String = event.get("intent", "")
	if not Ledger.products.has(sku) or id.is_empty() or not event.get("revoked") is bool:
		status = "failed"
		return
	var item: Dictionary = Ledger.products[sku]
	var cash := item.has("credits")
	if cash and event.get("restored", false):
		return
	var key := _receipt_key(id)
	var state := _snapshot().duplicate(true)
	var book: Dictionary = state.shop
	var previous: Dictionary = book.receipts.get(key, {})
	var intent: Dictionary = book.intents.get(intent_id, {})
	if not previous.is_empty() and previous.sku != sku:
		status = "failed"
		return
	if intent.get("sku", sku) != sku:
		status = "failed"
		return
	if previous.is_empty() and cash and not event.revoked:
		if intent.is_empty() or (not idle and intent.ward.is_empty()):
			status = "unmatched"
			return
		if idle:
			var amount := str(int(item.credits))
			state.paid = Money.add(state.paid, amount)
			state.balance = Money.add(state.balance, amount)
		else:
			book.owed[key] = intent.ward
	var revoked: bool = previous.get("revoked", false) or event.revoked
	book.receipts[key] = {"sku": sku, "market": provider.market, "revoked": revoked, "present": not revoked}
	if revoked:
		book.owed.erase(key)
	if not idle:
		Ledger.settle_owed(state)
	book.intents.erase(intent_id)
	if book.selected == sku and not Ledger.owns(book, sku):
		book.selected = ""
	if not _write(state):
		_launching = ""
		return
	if not event.get("restored", false) and (provider.market != "android" or not revoked):
		provider.finish(id, sku, cash)
	if intent_id == _launching:
		_launching = ""
	if revoked:
		status = "revoked"
	elif not event.get("restored", false) and (previous.is_empty() or status == "save_failed"):
		status = "delivered"


func _reconcile(_ids: Array) -> void:
	# An empty/partial catalogue or entitlement query isn't a refund.
	# Only a verified revoked transaction may withdraw a cached entitlement.
	if status != "save_failed" and _launching == "":
		status = "restored"


func _write(state: Dictionary) -> bool:
	if idle:
		if idle.commit(state):
			idle.save_error = idle.store.mirror_shop(state)
			if idle.save_error == OK:
				return true
		status = "save_failed"
		changed.emit()
		return false
	if session.store.damaged:
		status = "save_failed"
		changed.emit()
		return false
	if state != _snapshot():
		session.save_error = session.store.commit(state)
		if session.save_error == OK:
			session.game.state = state
		else:
			status = "save_failed"
			changed.emit()
			return false
	# A crash between the two writes is retried from the first committed receipt.
	session.save_error = session.store.mirror_shop(state)
	if session.save_error != OK:
		status = "save_failed"
		changed.emit()
		return false
	return true


func _receipt_key(id: String) -> String:
	return (provider.market + "/" + id).sha256_text()


static func _uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.left(8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.right(12)]
