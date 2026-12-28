extends Node
## Platforms without an active store can still use saved themes.

signal store_event(message: Dictionary)

var market := "desktop"
var checkout := false
var supported := false
var installation := ""
var _verified_receipt := {}


func take_verified() -> Dictionary:
	var receipt := _verified_receipt
	_verified_receipt = {}
	return receipt


func start(_kinds: Dictionary) -> void:
	pass


func refresh() -> void:
	store_event.emit({"event": "status", "state": "unavailable"})


func buy(_sku: String, intent: String) -> void:
	store_event.emit({"event": "status", "state": "unavailable", "intent": intent})


func restore() -> void:
	refresh()


func finish(_id: String, _sku: String, _consumable: bool) -> void:
	pass


func resume() -> void:
	pass
