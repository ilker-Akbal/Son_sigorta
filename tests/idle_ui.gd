extends SceneTree
## Exercises the shipping scene and actual controls in a temporary profile.
## Optionally pass -- --screens=<absolute directory> on a graphical backend.

const Screen = preload("res://ui/idle_screen.gd")
const Scene = preload("res://ui/idle.tscn")
const Campaign = preload("res://sim/session.gd")

var directory: DirAccess
var screen: Screen
var shots := ""
const Money = preload("res://sim/idle_money.gd")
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
	if not button or not button.is_visible_in_tree():
		_expect(false, "Missing visible control " + str(button))
		return
	var bounds := button.get_global_rect()
	_expect(root.get_visible_rect().encloses(bounds), "Button on screen " + button.name)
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


func _wait_for(price: String) -> void:
	var game := screen.session
	if Money.cmp(price, game.state.balance) > 0:
		var missing := Money.sub(price, game.state.balance)
		var split := Money.divmod_small(missing, game.rate())
		_advance(int(split[0]) + 1)


func _panel(id: String) -> void:
	var button := screen.prestige.find_child(id, true, false) as Button
	if not button:
		_expect(false, "Missing prestige button " + id)
		return
	if screen.prestige.body.is_ancestor_of(button):
		screen.prestige.scroll.ensure_control_visible(button)
		await process_frame
	await _tap(button)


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
		await _tap(screen.gear)
		await _option("language")
		await _key(KEY_ESCAPE)
	await _capture("01-start")
	_expect(dock.action.text == "Fırına elektriği ver" and dock.funds.text.contains("Ücretsiz"), "Turkish first connection")
	await _tap(screen.plans)
	_expect(screen.prestige.visible and not screen.prestige.find_child("Preview", true, false), "No early reset")
	await _panel("list")
	await _panel("plan_power")
	await _panel("PickPlan")
	_expect(game.state.goal == "power", "Select a plan before unlocking")
	await _panel("list")
	await _panel("plan_income")
	await _panel("PickPlan")
	await _panel("ClosePrestige")
	_expect(game.state.goal == "income", "Set global income goal")
	await _tap(dock.action)
	_expect(game.rate() == 2 and game.level("bakery") == 1, "First connection")
	await _tap(map.plots.bakery.area)
	_expect(dock.increase.text.contains("2/sn") and dock.increase.text.contains("4/sn") and dock.funds.text.contains("10"), "Upgrade preview")
	_expect(dock.eta.get_rect().position.x > dock.funds.get_rect().end.x, "Wait and cost do not overlap")
	await _tap(screen.gear)
	var before: String = game.state.balance
	_advance(6)
	_expect(Money.cmp(game.state.balance, before) > 0, "Income while options open")
	await _option("large_text")
	await _option("language")
	await _option("reduced_motion")
	await _key(KEY_ESCAPE)
	_expect(dock.action.text == "Upgrade" and dock.choices.milestone.text == "Milestone", "English purchase controls")
	await _capture("02-large-en")
	dock.action.grab_focus()
	await _key(KEY_ENTER)
	_expect(game.level("bakery") == 2 and game.rate() == 4, "Keyboard purchase")
	await _tap(map.plots.apartment.area)
	_wait_for(game.price("apartment"))
	await _tap(dock.action)
	_expect(game.used() == 2 and game.capacity() == 2, "Full centre")
	await _tap(map.plots.grocery.area)
	await _capture("03-power")
	_expect(dock.action.text.begins_with("Upgrade centre") and dock.action.text.ends_with("2 → 4"), "Direct missing capacity action")
	before = game.state.balance
	_advance(10)
	_expect(Money.cmp(game.state.balance, before) > 0 and game.rate() == 10, "Full capacity income")
	await _tap(dock.action)
	_expect(screen.selection == "centre", "Open centre from connection")
	_wait_for(game.centre_price())
	await _capture("04-centre")
	await _tap(dock.action)
	_expect(game.capacity() == 4 and game.level("grocery") == 0, "Centre and connection charged separately")
	await _tap(screen.gear)
	await _option("Import")
	_expect(screen.options.confirming, "Explicit V4 confirmation")
	await _option("Confirm")
	_expect(not game.has_legacy() and FileAccess.get_sha256(old_file) == old_hash and game.state.settings.language == "tr", "V4 preserved")
	await _option("reduced_motion")
	await _key(KEY_ESCAPE)
	await _tap(map.plots.bakery.area)
	await _tap(dock.choices.ten)
	_wait_for(game.price("bakery", "ten"))
	await _tap(dock.action)
	_expect(game.level("bakery") == 12, "Ten levels")
	await _tap(dock.choices.milestone)
	_wait_for(game.price("bakery", "milestone"))
	await _capture("05-level50")
	await _tap(dock.action)
	_expect(game.level("bakery") == 50 and game.income("bakery") == 150 and game.used() == 2, "Level 50, 150/s and fixed power")
	for id in ["grocery", "tea", "workshop", "tram"]:
		await _tap(map.plots[id].area)
		if game.used() + game.power(id) > game.capacity():
			await _tap(map.centre)
			_wait_for(game.centre_price())
			await _tap(dock.action)
			_expect(screen.selection == id, "Return to requested building")
		_wait_for(game.price(id))
		await _tap(dock.action)
		_expect(game.level(id) == 1, "Connect " + id)
	_expect(game.state.prestige_unlocked and game.pending() == 0, "Six unlock without an award")
	await _tap(map.plots.tram.area)
	await _tap(dock.choices.max)
	_advance(80)
	var quoted := game.target_level("tram", "max")
	await _tap(dock.action)
	_expect(game.level("tram") >= quoted and quoted > 1, "Maximum affordable bulk")
	await _tap(dock.close)
	await _capture("06-cinar")
	for i in range(3):
		await _tap(screen.next)
		await _capture("07-" + screen.region)
	_expect(screen.region == "industry" and map.plots.factory.area.visible, "All districts reachable")
	await _tap(map.plots.factory.area)
	await _tap(dock.action)
	_expect(screen.region == "market" and screen.selection == "greengrocer", "Locked business links to next connection")
	await _tap(dock.close)
	await _tap(screen.plans)
	_expect(screen.prestige.visible and not screen.prestige.find_child("Preview", true, false), "Reset still requires points")
	# No granted funds, prepared state or direct purchase calls. Advance only
	# the active game clock so the normal buttons become affordable.
	var missing := Money.sub(game.data.prestige.thresholds["3"], game.state.earned)
	_advance(int(Money.divmod_small(missing, game.rate())[0]) + 1)
	_expect(game.pending() == 3 and game.state.unspent == 0, "Earned exactly three pending points")
	await _capture("08-prestige")
	await _panel("Preview")
	await _capture("09-confirm")
	await _panel("CancelReset")
	_expect(game.level("tram") > 0 and game.state.claimed == 0, "Cancel keeps local progress")
	await _panel("Preview")
	var lifetime: String = game.state.earned
	await _panel("ConfirmReset")
	_expect(game.state.claimed == 3 and game.state.unspent == 3 and game.pending() == 0, "Claim only once")
	_expect(game.state.centre == 0 and game.used() == 1 and game.level("bakery") == 1 and game.rate() == 2, "Reset and auto-connected restart")
	_expect(Money.cmp(game.state.earned, lifetime) >= 0 and Money.cmp(game.state.balance, "100") < 0, "Lifetime preserved, cash cleared")
	await _panel("list")
	await _capture("10-catalogue")
	await _panel("plan_income")
	await _capture("11-plan")
	await _panel("BuyPlan")
	_expect(game.state.claimed == 3 and game.state.unspent == 0 and game.rate() == 4, "Permanent effect, spend U without reducing H")
	await _panel("ClosePrestige")
	_advance(4)
	await _capture("12-restart")
	_expect(Money.cmp(game.state.balance, "16") >= 0 and game.pending() == 0, "Boosted live production")
	before = game.state.balance
	screen.notification(NOTIFICATION_APPLICATION_PAUSED)
	var paused: String = game.state.balance
	_advance(60)
	_expect(screen.suspended and game.state.balance == paused, "No ticks in background")
	screen.notification(NOTIFICATION_APPLICATION_RESUMED)
	_expect(not screen.suspended and game.state.balance == paused, "No repeated interval")
	screen.queue_free()
	await process_frame
	screen = Scene.instantiate()
	root.add_child(screen)
	await process_frame
	_expect(screen.session.state.claimed == 3 and screen.session.rate() == 4 and Money.cmp(screen.session.state.balance, before) >= 0, "Plans and income survive reopen")
	if "--districts" in OS.get_cmdline_user_args() and failures.is_empty():
		await _districts()
	screen.queue_free()
	await process_frame
	if failures.is_empty():
		print("Idle UI passed: controls only, accelerated clock. Six connections, centre, all four modes, level 50, plan selection, preview, cancel, reset +3, permanent +4/s, reopen.")
	quit(0 if failures.is_empty() else 1)


func _districts() -> void:
	# Exercise the late-game labels and transitions using only the same controls.
	var game := screen.session
	var dock := screen.dock
	for region in screen.districts:
		if screen.region != region:
			await _tap(screen.next)
		for id in screen.districts[region]:
			await _tap(screen.neighborhood.plots[id].area)
			if not game.level(id):
				for step in 2:
					if game.used() + game.power(id) <= game.capacity():
						break
					await _tap(dock.action)
					_wait_for(game.centre_price())
					await _tap(dock.action)
				_wait_for(game.price(id))
				await _tap(dock.action)
			await _tap(dock.choices.max)
			_wait_for(game.upgrade_cost(id, game.level(id), game.max_level(id)))
			if id == "factory":
				await _capture("13-factory")
			await _tap(dock.action)
			_expect(game.level(id) == 200, "Maximum level from map: " + id)
			if not failures.is_empty():
				return
		await _tap(dock.close)
		await _capture("14-" + region)
	_expect(game.used() == 60 and game.capacity() == 60 and dock.active == "", "All 24 buildings, capped centre and end state")
	print("District UI passed: all 24 at level 200 from regular controls, accelerated time.")
