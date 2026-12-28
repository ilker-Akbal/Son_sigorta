extends RefCounted
## Publishes a gameplay change only after its entire snapshot is committed.

const Catalog = preload("res://sim/catalog.gd")
const GridGame = preload("res://sim/grid_game.gd")
const SaveStore = preload("res://sim/save_store.gd")

var game: GridGame
var store: SaveStore
var save_error: Error = OK


func _init(directory: String, default_language: String) -> void:
	game = GridGame.new(Catalog.new(), default_language)
	store = SaveStore.new(directory, game.valid_snapshot, game.migrate_legacy)
	var loaded := store.load_latest()
	if not loaded.is_empty():
		game.state = loaded
		if store.loaded_version < SaveStore.VERSION:
			var upgraded := store.commit(game.state)
			if upgraded != OK:
				push_warning("Son Sigorta save upgrade deferred: %s" % error_string(upgraded))


func apply(action: String, value: Variant = "") -> bool:
	var before := game.state
	game.state = before.duplicate(true)
	var changed := _apply(action, value)
	if not changed:
		game.state = before
		return false
	if action in ["transfer", "visit"]:
		GridGame.IAPLedger.settle_owed(game.state)
	save_error = store.commit(game.state)
	if save_error != OK:
		game.state = before
		push_warning("Son Sigorta save failed: %s" % error_string(save_error))
		return false
	return true


func _apply(action: String, value: Variant) -> bool:
	var settings: Dictionary = game.state.profile.settings
	match action:
		"shop_theme":
			if value != "" and (not GridGame.IAPLedger.products.get(value, {}).has("theme") or not GridGame.IAPLedger.owns(game.state.shop, value)):
				return false
			game.state.shop.selected = value
			return true
		"new":
			game.new_campaign()
			return true
		"language":
			if not ["tr", "en"].has(value) or settings.language == value:
				return false
			settings.language = value
			return true
		"motion":
			settings.reduced_motion = not settings.reduced_motion
			return true
		"large_text", "effects", "ambience":
			settings[action] = not settings.get(action, GridGame.PRESENTATION_DEFAULTS[action])
			return true
	if not game.has_campaign():
		return false
	match action:
		"line": return game.toggle_line(value)
		"milestone": return game.start_milestone()
		"side_job": return game.start_side_job()
		"replay": return game.start_final_replay()
		"upgrade": return game.buy_upgrade(value)
		"plan": return game.buy_plan("battery" if value == "" else value)
		"install": return game.install_battery()
		"install_transformer": return game.install_transformer()
		"install_board": return game.install_board()
		"battery_mode": return game.set_battery_mode(value)
		"routes", "dispatch": return value is Dictionary and game.set_routes(value, action == "dispatch")
		"program_choice": return value is Dictionary and game.set_program_choice(value.id, value.value)
		"launch_program": return game.launch_program()
		"transfer": return game.transfer()
		"visit": return game.visit(value)
		"tick": return game.step()
	return false
