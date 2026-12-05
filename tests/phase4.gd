extends SceneTree
## The normal scene must keep decisions, save data and audio events in sync.

var screen: Control
var game: RefCounted
var cues: Array[String] = []
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var storage := DirAccess.create_temp("son-sigorta-phase4")
	if storage == null:
		quit(1)
		return
	OS.set_environment("SON_SIGORTA_TEST_SAVE_DIR", storage.get_current_dir())
	screen = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(screen)
	game = screen.game
	screen.feedback.cue_played.connect(func(id: String) -> void: cues.append(id))
	_seed_market(false)
	screen._choose("continue")
	await _button("Sözleşmeye gir")
	await _button("Route_tram_B", true)
	await _button("Action_dispatch_routes", true)
	await _until(func() -> bool: return game.state.ward.active.get("window", -1) == 1, "second routing window")
	if not failed:
		await _settings_while_planning()
	if not failed:
		await _capacity_event()
	if not failed:
		await _receipt_event()
	quit(1 if failed else 0)


func _seed_market(completed: bool) -> void:
	game.new_campaign()
	var state: Dictionary = game.state
	state.ward = game._fresh_ward("market")
	state.ward.lines = {"apartment": true, "bakery": true, "tram": not completed}
	state.ward.battery = {"installed": true, "mode": "assist", "energy": 24}
	state.ward.milestone = 3 if completed else 2
	state.ward.transformer = "municipal" if completed else "none"
	state.profile.settings = {"language": "tr", "reduced_motion": false}
	state.profile.prestige = 9 if completed else 2
	state.profile.plans = ["battery", "transformer", "board"] if completed else ["battery"]
	state.profile.completed = ["cinar", "market", "pier"] if completed else ["cinar"]
	state.profile.finals = ["cinar", "market", "pier", "industry"] if completed else ["cinar"]
	state.profile.campaign_badge = completed
	_expect(screen.session.store.commit(state) == OK, "The unchanged V3 schema accepts older settings.")
	screen._refresh()


func _settings_while_planning() -> void:
	var before: Dictionary = game.state.ward.duplicate(true)
	_expect(game.grid().feeders.A.request == 6 and game.grid().lines.bakery.reason == "capacity", "Window 2 starts at A 6/5.")
	await _button("Route_bakery_B", true)
	var draft: Dictionary = screen.sheets.routing_draft.duplicate()
	await _button("Action_settings", true)
	await _button("Action_large_text", true)
	await _button("Action_motion", true)
	await _button("Action_ambience", true)
	await _button("Language_en", true)
	for i in range(95):
		await process_frame
	_expect(game.state.ward == before, "Settings and waiting preserve the complete pending window.")
	await _button("Action_close", true)
	await process_frame
	await process_frame
	var confirm := _find(screen.sheets, "Action_dispatch_routes", true)
	_expect(confirm != null and confirm.text == "Apply and start", "The pending panel uses the new language.")
	if confirm != null:
		_expect(screen.sheets.dock.get_global_rect().encloses(confirm.get_global_rect()), "Large-text confirmation remains inside the viewport.")
	_expect(screen.sheets.routing_draft == draft, "The unsaved routing proposal survives the settings sheet.")
	await _button("Route_bakery_A", true)
	print("V3 options and short layout: language, large type, ambience and reduced motion retain the draft and paused shift.")


func _capacity_event() -> void:
	var count := cues.count("capacity")
	await _button("Action_dispatch_routes", true)
	await _until(func() -> bool: return game.state.ward.active.get("window_elapsed", 0) >= 2, "live overload")
	_expect(cues.count("capacity") == count + 1, "Continuous feeder overload emits one warning across several ticks.")
	_expect(screen.play_labels.service_alert.text.contains("Bakery") and screen.play_labels.service_alert.text.contains("Feeder A"), "The visible warning identifies the unserved building and feeder limit.")
	await _until(func() -> bool: return game.state.ward.active.is_empty(), "overloaded result")
	print("Feedback: A capacity alert occurs once during the active overload, with its actual building and feeder.")


func _receipt_event() -> void:
	_seed_market(true)
	screen._enter_game()
	var count := cues.count("payment")
	await _button("Atölye")
	await _button("Ek sipariş al")
	await _until(func() -> bool: return screen.sheets.kind == "paid_order", "transaction receipt")
	if failed:
		return
	var paid: Dictionary = game.state.duplicate(true)
	var sequence: int = screen.session.store.sequence
	_expect(paid.ward.cash == 550 and cues.count("payment") == count + 1, "The first receipt follows exactly one payment and sound.")
	await _button("Mahalleye dön")
	await _button("Sonucu gör")
	await _button("Mahalleye dön")
	_expect(game.state == paid and sequence == screen.session.store.sequence and cues.count("payment") == count + 1,
		"Reopening a receipt changes neither the save nor the funds nor the sound count.")
	print("Feedback: the new receipt pays 550 once and plays once, with unchanged save sequence on reopens.")


func _button(text: String, by_name: bool = false) -> void:
	var scope: Control = screen.sheets if screen.sheets.visible else screen
	if not await _until(func() -> bool: return _find(scope, text, by_name) != null, text):
		return
	_find(scope, text, by_name).pressed.emit()
	await process_frame


func _find(node: Node, text: String, by_name: bool) -> Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled:
		if (str(node.name) if by_name else node.text) == text:
			return node
	for child in node.get_children():
		var match_button := _find(child, text, by_name)
		if match_button != null:
			return match_button
	return null


func _until(check: Callable, label: String) -> bool:
	if failed:
		return false
	for i in range(1800):
		if check.call():
			return true
		await process_frame
	_expect(false, "Timed out at " + label)
	return false


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
