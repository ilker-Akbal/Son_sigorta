extends Node
## Desktop exports can inspect the catalogue. The simulated provider lives under tests/.

signal store_event(message: Dictionary)

var market := "desktop"
var checkout := false
var installation := ""
var _verified_receipt := {}


func take_verified() -> Dictionary:
	var receipt := _verified_receipt
	_verified_receipt = {}
	return receipt


func start(_kinds: Dictionary) -> void:
	pass


func refresh() -> void:
	store_event.emit({"event": "status", "state": "blocked"})


func buy(_sku: String, intent: String) -> void:
	store_event.emit({"event": "status", "state": "blocked", "intent": intent})


func restore() -> void:
	refresh()


func finish(_id: String, _sku: String, _consumable: bool) -> void:
	pass


func resume() -> void:
	pass
