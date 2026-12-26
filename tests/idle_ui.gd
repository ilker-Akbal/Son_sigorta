extends SceneTree
## Exercises the shipping scene and actual controls in a temporary profile.
## Optionally pass -- --screens=<absolute directory> on a graphical backend.

const Screen = preload("res://ui/idle_screen.gd")
const Scene = preload("res://ui/idle.tscn")
const Campaign = preload("res://sim/session.gd")

var directory: DirAccess
var screen: Screen
var shots := ""
var failures: Array[String] = []


func _initialize() -> void:
	directory = DirAccess.create_temp("idle-ui-")
	if directory == null or not OS.has_feature("pc"):
		quit(1)
		return
	OS.set_environment("SON_SIGORTA_TEST_SAVE_DIR", directory.get_current_dir())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screens="):
			shots = arg.trim_prefix("--screens=")
			DirAccess.make_dir_recursive_absolute(shots)
	_run.call_deferred()


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func _tap(button: Button) -> void:
	_expect(button.is_visible_in_tree(), "Visible control " + button.name)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
	await process_frame
	await process_frame


func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _capture(label: String) -> void:
	await process_frame
	await process_frame
	if shots != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var pixels := root.get_texture().get_image()
		_expect(pixels.save_png(shots.path_join(label + ".png")) == OK, label)


func _option(key: String) -> void:
	var btn := screen.options.content.find_child(key, true, false) as Button
	if btn == null:
		_expect(false, "Missing option " + key)
		return
	await _tap(btn)


func _advance(seconds: int) -> void:
	screen._started_ms -= seconds * 1000
	screen._process(0)


func _run() -> void:
	_expect(ProjectSettings.get_setting("application/run/main_scene") == "res://ui/idle.tscn", "Launch scene")
	var profile := directory.get_current_dir()
	var campaign := Campaign.new(profile, "tr")
	_expect(campaign.apply("new"), "Isolated campaign")
	var old_file := campaign.store.slot_path(campaign.store.slot)
	var old_hash := FileAccess.get_sha256(old_file)
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	var game := screen.session
	var dock := screen.dock
	var map := screen.neighborhood
	if game.state.settings.language != "tr":
		screen._change_option("language", "tr")
	await _capture("01-start-tr")
	_expect(dock.action.text == "Fırına elektriği ver" and dock.funds.text.contains("Ücretsiz"), "Turkish first goal")
	await _tap(map.plots.apartment.area)
	_expect(dock.funds.text.contains("28") and not dock.action.visible and dock.summary.visible, "Locked apartment price and prerequisite")
	await _tap(map.plots.bakery.area)
	_expect(screen.selection == "bakery" and dock.increase.text.contains("2/sn"), "Touch opens Turkish card")
	await _capture("02-bakery-tr")
	await _key(KEY_ESCAPE)
	_expect(screen.selection.is_empty(), "Escape closes details")
	await _tap(screen.gear)
	_expect(screen.options.visible, "Settings open")
	await _option("language")
	await _option("large_text")
	_expect(game.state.settings.language == "en" and game.state.settings.large_text, "English + large text")
	await _capture("03-large-settings-en")
	await _key(KEY_ESCAPE)
	await _capture("04-start-en")
	_expect(dock.action.text == "Power the bakery" and dock.funds.text.contains("Free"), "English first goal")
	await _tap(dock.action)
	_expect(game.level("bakery") == 1 and game.rate() == 2 and not game.can_buy("bakery"), "One tap powers bakery")
	await _tap(map.plots.bakery.area)
	_expect(dock.increase.text.contains("2/s") and dock.increase.text.contains("4/s") and dock.funds.text.contains("10"), "English upgrade card")
	_expect(dock.eta.visible and dock.eta.position.x >= dock.funds.get_rect().end.x, "Wait and wallet never overlap")
	_expect(not dock.action.visible and dock.summary.visible, "No unaffordable upgrade")
	_expect(screen.neighborhood.get_rect().end.y <= dock.position.y, "Card clears the tram line")
	await _capture("05-card-en")
	var before: int = game.state.balance
	_advance(2)
	_expect(game.state.balance >= before + 4 and screen.selection == "bakery", "Card income")
	await _tap(screen.gear)
	before = game.state.balance
	_advance(4)
	_expect(game.state.balance >= before + 8 and game.can_buy("bakery") and screen.options.visible, "Menu income")
	await _option("language")
	await _option("reduced_motion")
	await _key(KEY_ESCAPE)
	_expect(dock.increase.text.contains("4/sn") and dock.action.text == "Geliştir", "Affordable Turkish upgrade")
	await _capture("06-card-tr")
	dock.action.grab_focus()
	await _key(KEY_ENTER)
	_expect(game.level("bakery") == 2 and game.rate() == 4 and game.target() == "apartment", "Keyboard upgrade")
	await _tap(dock.close)
	_expect(screen.selection == "" and dock.active == "apartment", "Return to recommendation")
	await _tap(screen.gear)
	await _option("Import")
	_expect(screen.options.confirming and game.has_legacy(), "V4 import requires confirmation")
	await _capture("07-confirm")
	await _option("Cancel")
	_expect(game.has_legacy(), "Cancelled import")
	before = game.state.balance
	await _option("Import")
	await _option("Confirm")
	_expect(not game.has_legacy() and not game.state.settings.large_text, "Confirmed import")
	_expect(game.state.balance >= before and FileAccess.get_sha256(old_file) == old_hash, "Import preserves both saves")
	await _key(KEY_ESCAPE)
	if shots != "":
		await create_timer(1.3).timeout
	await _capture("08-growing")
	for i in 36:
		if game.completed():
			break
		var id := game.target()
		_advance(maxi(0, ceili(float(game.price(id) - game.state.balance) / game.rate())))
		screen._buy(id)
		if dock.eta.visible:
			_expect(dock.eta.position.x >= dock.funds.get_rect().end.x, "Goal cost and wait respect columns")
		if id == "tram" and game.level(id) == 1:
			if shots != "":
				await create_timer(1.3).timeout
			await _capture("09-all")
	_expect(game.completed() and dock.summary.visible and not dock.action.visible, "Completion")
	if shots != "":
		await create_timer(1.3).timeout
	await _capture("10-complete")
	await _tap(map.plots.tram.area)
	_expect(screen.selection == "tram" and dock.increase.text.contains("194/sn"), "Max tram card")
	await _capture("11-tram")
	before = game.state.balance
	screen.notification(NOTIFICATION_APPLICATION_PAUSED)
	_advance(60)
	_expect(screen.suspended and game.state.balance == before, "No ticks in background")
	screen.notification(NOTIFICATION_APPLICATION_RESUMED)
	_expect(not screen.suspended and game.state.balance == before, "Resume without duplicate income")
	screen.queue_free()
	await process_frame
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	_expect(screen.session.completed() and screen.session.state.balance >= before, "Reopen restores district")
	screen.queue_free()
	await process_frame
	if failures.is_empty():
		print("Idle UI passed: TR/EN, large text, touch targets, keyboard, menu and card earnings, import, completion, resume and reopen.")
	quit(0 if failures.is_empty() else 1)
