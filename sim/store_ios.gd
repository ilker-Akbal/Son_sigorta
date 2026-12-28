extends "res://sim/store_provider.gd"

var _bridge: Object
var _elapsed := 0.0
var _kinds: Dictionary


func start(kinds: Dictionary) -> void:
	market = "ios"
	_kinds = kinds
	if ClassDB.class_exists("SonStoreKit"):
		_bridge = ClassDB.instantiate("SonStoreKit")
		supported = _bridge != null
		_command("start", {"kinds": kinds})
	set_process(_bridge != null)


func _command(command: String, args: Dictionary = {}) -> void:
	if _bridge:
		_bridge.command(command, JSON.stringify(args))
	else:
		store_event.emit({"event": "status", "state": "failed"})


func refresh() -> void:
	_command("catalog")


func buy(sku: String, intent: String) -> void:
	_command("buy", {"sku": sku, "intent": intent})


func restore() -> void:
	_command("restore")


func finish(id: String, sku: String, _consumable: bool) -> void:
	_command("finish", {"id": id, "sku": sku})


func resume() -> void:
	_command("start", {"kinds": _kinds})


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.20:
		return
	_elapsed = 0
	var events: Array = JSON.parse_string(_bridge.drain())
	for event: Dictionary in events:
		if event.event == "verified":
			_verified_receipt = event
			store_event.emit({"event": "verified"})
			continue
		if event.has("checkout"):
			checkout = event.checkout
		if event.get("state") == "restricted":
			checkout = false
		store_event.emit(event)
