extends SceneTree
## Real controls and isolated save slots, accelerated application clock.
## Optionally pass -- --screens=<absolute directory> on a graphical backend.

const Screen = preload("res://ui/idle_screen.gd")
class ClockScreen extends Screen:
	var now := 1800000000000

	func _reset_clock() -> void:
		_epoch = now
		_last_update = now

	func _now() -> int:
		return now

var directory: DirAccess
var screen: ClockScreen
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


func _tap(button: Control) -> void:
	if not button or not button.is_visible_in_tree():
		_expect(false, "Missing visible control " + str(button))
		return
	var bounds := button.get_global_rect()
	_expect(root.get_visible_rect().encloses(bounds), "Button on screen " + button.name + " " + str(bounds))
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


func _advance(ms: int) -> void:
	screen.now += ms
	screen._process(0)


func _wait_for(price: String) -> void:
	var game := screen.session
	if Money.cmp(price, game.state.balance) > 0:
		var missing := Money.sub(price, game.state.balance)
		var seconds := ceili(missing.to_float() / game.rate().to_float())
		_advance((seconds + 10) * 1000)


func _start(stamp: int) -> void:
	screen = ClockScreen.new()
	screen.now = stamp
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(screen)
	await process_frame
	await process_frame
	if screen.words.language != "tr":
		await _tap(screen.gear)
		await _option("language")
		await _key(KEY_ESCAPE)


func _mouse(at: Vector2, pressed: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.pressed = pressed
	event.button_index = index
	root.push_input(event, true)


func _touch(at: Vector2, pressed: bool, index: int) -> void:
	var finger := InputEventScreenTouch.new()
	finger.index = index
	finger.position = at
	finger.pressed = pressed
	root.push_input(finger, true)


func _gestures() -> void:
	var map := screen.neighborhood
	var before := map.world.position
	var at: Vector2 = map.plots.apartment.area.get_global_rect().get_center()
	_mouse(at, true)
	var motion := InputEventMouseMotion.new()
	motion.position = at - Vector2(42, 63)
	motion.relative = motion.position - at
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_mouse(motion.position, false)
	await process_frame
	_expect(map.world.position != before, "Map pan started on a building")
	var zoom := map.zoom
	_mouse(motion.position, true, MOUSE_BUTTON_WHEEL_UP)
	_mouse(motion.position, false, MOUSE_BUTTON_WHEEL_UP)
	_expect(map.zoom > zoom, "Wheel zoom")
	at = map.get_global_rect().get_center()
	zoom = map.zoom
	_touch(at, true, 1)
	_touch(at + Vector2(60, 0), true, 2)
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = at + Vector2(90, 0)
	drag.relative = Vector2(30, 0)
	root.push_input(drag, true)
	_touch(drag.position, false, 2)
	_touch(at, false, 1)
	await process_frame
	_expect(map.zoom > zoom and screen.selection == "bakery" and not screen.session.level("apartment"), "Pinch and drag consume tap")
	await _tap(screen.bookmarks.cinar)
	await _tap(screen.overview)
	_expect(screen.selection == "bakery" and map.zoom < 0.5, "City bookmark preserves selection")
	await _capture("city-night")
	await _tap(screen.bookmarks.cinar)


func _open(id: String) -> void:
	var map := screen.neighborhood
	var area: Control = map.centre if id == "centre" else map.plots[id].area
	# Drag only when the plot is out of view. A real touch does the selection.
	if not map.get_global_rect().encloses(area.get_global_rect()):
		var goal: Vector2 = area.get_global_rect().get_center()
		var offset := map.get_global_rect().get_center() - goal
		for i in 12:
			if map.get_global_rect().encloses(area.get_global_rect()):
				break
			var delta := offset.limit_length(145)
			var from := map.get_global_rect().get_center() - delta * 0.5
			_mouse(from, true)
			var move := InputEventMouseMotion.new()
			move.position = from + delta
			move.relative = delta
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(move, true)
			_mouse(move.position, false)
			offset -= delta
			await process_frame
			if offset.length() < 1:
				break
	await _tap(area)
	_expect(screen.selection == id and screen.dock.active == id and screen.dock.action.visible, "Direct selection " + id)


func _buy_to(level: int) -> void:
	var game := screen.session
	var dock := screen.dock
	var rect := dock.action.get_global_rect()
	var pos := screen.neighborhood.world.position
	var scale := screen.neighborhood.zoom
	while game.level("bakery") < level:
		var mode := "ten" if level - game.level("bakery") >= 10 else "one"
		if game.level("bakery") < 11:
			mode = "one"
		if dock.mode != mode:
			await _tap(dock.choices[mode])
		var target := game.target_level("bakery", mode)
		_wait_for(game.price("bakery", mode))
		await _tap(dock.action)
		_expect(dock.active == "bakery" and screen.selection == "bakery" and dock.mode == mode and game.level("bakery") == target, "Stable selection at " + str(target))
		_expect(rect == dock.action.get_global_rect() and pos == screen.neighborhood.world.position and scale == screen.neighborhood.zoom, "Camera and button at " + str(target))
		if game.level("bakery") != target:
			return


func _centre_to(power: int) -> void:
	var game := screen.session
	var position := screen.neighborhood.world.position
	while game.capacity() < power:
		_wait_for(game.centre_price())
		var previous := game.capacity()
		await _tap(screen.dock.action)
		_expect(screen.selection == "centre" and game.capacity() > previous and screen.neighborhood.world.position == position, "Upgrade centre to " + str(power))
		if game.capacity() == previous:
			return
	await _capture("plant-" + str(power))


func _run() -> void:
	_expect(ProjectSettings.get_setting("application/run/main_scene") == "res://ui/idle.tscn", "Launch scene")
	await _start(1800000000000)
	var game := screen.session
	var dock := screen.dock
	var map := screen.neighborhood
	await _capture("01-start")
	await _open("bakery")
	var rect := dock.action.get_global_rect()
	_expect(game.level("bakery") == 0 and dock.action.text == "Fırına elektriği ver", "First tap opens only")
	await _capture("02-unconnected")
	await _tap(dock.action)
	_expect(game.level("bakery") == 1 and map.street.is_connecting(0), "Successful animated connection")
	_expect(rect == dock.action.get_global_rect(), "Connection does not move action button")
	if shots:
		await create_timer(0.44).timeout
		await _capture("03-wire")
	await create_timer(0.77).timeout
	_advance(1000)
	await _capture("04-connected")
	_expect(not map.street.is_connecting(0) and map.plots.bakery.art._lit, "Energized after route")
	_advance(4000)
	_expect(game.state.balance == "8" and dock.action.disabled, "First payment and disabled at 5s")
	await _tap(dock.action)
	_expect(game.level("bakery") == 1 and screen.selection == "bakery" and rect == dock.action.get_global_rect(), "No unwanted purchase")
	_advance(3000)
	_expect(game.state.balance == "16" and not dock.action.disabled, "First upgrade available at 8s")
	await _buy_to(11)
	await _gestures()
	await _open("bakery")
	await _buy_to(49)
	for milestone in [50, 100, 200]:
		await _buy_to(milestone - 1)
		_wait_for(game.price("bakery"))
		await _capture("bakery-" + str(milestone - 1))
		await _buy_to(milestone)
		await _capture("bakery-" + str(milestone))
		_expect(game.stage("bakery") == [50, 100, 200].find(milestone) + 2, "Visual milestone")
	_expect(dock.choices.milestone.text == "+50 seviye", "Post-200 batch label")
	await _buy_to(201)
	_expect(game.rate() == "3645" and game.stage("bakery") == 4, "201 continues after last physical stage")
	await _capture("bakery-201")
	await _tap(dock.choices.milestone)
	_expect(game.target_level("bakery", dock.mode) == 251, "Quote next 50")
	await _tap(dock.info)
	await _capture("amounts")
	for line in screen.prestige.body.get_children():
		_expect(line.size.y > 10, "Exact amount has visible line height")
	await _key(KEY_ESCAPE)
	await _tap(dock.choices.one)
	_wait_for(game.price("bakery"))
	dock.action.grab_focus()
	for index in 4:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = index != 3
		event.echo = index in [1, 2]
		root.push_input(event, true)
	await process_frame
	_expect(game.level("bakery") == 202, "Held key produces one order")
	_advance(1321)
	var bank: Dictionary = game.state.cycles.bakery.duplicate()
	var close_time := screen.now
	var cash: String = game.state.balance
	var rate := game.rate()
	screen.queue_free()
	await process_frame
	await _start(close_time + 5000)
	game = screen.session
	dock = screen.dock
	map = screen.neighborhood
	_expect(game.state.cycles.bakery == bank and game.state.balance == Money.add(cash, game.offline_gain) and game.offline_gain == Money.mul(rate, 5), "Offline partial cycle paid once")
	_expect(screen.notice.visible and not map.street.is_connecting(0) and map.plots.bakery.art._lit, "Restored powered plot")
	await _tap(screen.plans)
	_expect(not screen.notice.visible and screen.prestige.visible, "Deferred toast while in shop")
	await _tap(screen.prestige.tabs.cinar)
	await _capture("plans-paused-notice")
	await _tap(screen.prestige.close)
	_expect(screen.notice.visible, "Notice after shop")
	cash = game.state.balance
	screen.queue_free()
	await process_frame
	await _start(close_time + 5000)
	game = screen.session
	dock = screen.dock
	map = screen.neighborhood
	_expect(game.state.balance == cash and game.offline_gain == "0", "Second reopen no repeated award")
	await _tap(screen.bookmarks.centre)
	await _open("centre")
	for capacity in [2, 4, 12, 24]:
		await _centre_to(capacity)
	await _tap(dock.close)
	_expect(screen.selection.is_empty(), "Dismiss does not select an object behind dock")
	await _tap(screen.bookmarks.cinar)
	for index in range(1, game.ids.size()):
		var id := game.ids[index]
		var region: String = game.data.buildings[index].district
		if index % 6 == 0:
			await _tap(screen.bookmarks[region])
		await _open(id)
		if game.capacity() - game.used() < game.power(id):
			_expect(dock.route.visible and dock.action.disabled, "Capacity route")
			await _tap(dock.route)
			var need := game.used() + game.power(id)
			await _centre_to(44 if game.capacity() == 24 else 60)
			_expect(game.capacity() >= need, "Capacity upgrade")
			await _tap(screen.bookmarks[region])
			await _open(id)
		_expect(not dock.route.visible, "No detour if capacity available")
		_wait_for(game.price(id))
		await _tap(dock.action)
		_expect(game.level(id) == 1 and dock.active == id, "Connected " + id)
		if game.level(id) == 0:
			break
	await _tap(dock.close)
	await _tap(screen.overview)
	await create_timer(0.82).timeout
	_advance(10500)
	await _capture("city-active")
	_expect(game.used() == 60 and game.pending() > 44, "Full city above old prestige cap")
	for region in screen.districts:
		await _tap(screen.bookmarks[region])
		await _capture("district-" + region)
	var reward := game.pending()
	await _tap(screen.transfer)
	var popup := screen.prestige
	_expect(popup.visible and popup.confirm.visible and popup._stats.text.contains(str(reward)), "Single confirmation")
	await _capture("prestige")
	_expect(popup._stats.size.y > 10 and popup._details.size.y > 10 and popup.scroll.get_global_rect().encloses(popup._details.get_global_rect()), "Reward and warning fully visible")
	await _tap(popup.cancel)
	_expect(game.state.claimed == 0 and game.used() == 60, "Cancel reset")
	await _tap(screen.gear)
	await _option("large_text")
	await _option("language")
	await _key(KEY_ESCAPE)
	await _tap(screen.transfer)
	await _capture("large-en-reset")
	_expect(popup.scroll.get_global_rect().encloses(popup._details.get_global_rect()), "Large reset warning in view")
	await _tap(popup.cancel)
	await _tap(screen.gear)
	await _option("language")
	await _option("large_text")
	await _key(KEY_ESCAPE)
	await _tap(screen.transfer)
	var pos := popup.confirm.get_global_rect().get_center()
	await _tap(popup.confirm)
	_mouse(pos, true)
	_mouse(pos, false)
	await process_frame
	_expect(game.state.unspent == reward and game.state.claimed == reward and game.pending() == 0 and not popup.visible, "Double tap grants once")
	_expect(screen.selection == "", "Second tap does not pass through confirmation")
	_expect(game.used() == 1 and game.level("bakery") == 1 and game.state.balance == "0" and map.street._live(0) and not map.street._live(1), "Map after reset")
	await _tap(screen.plans)
	var general: Button = popup.cards.income.button
	var location := general.get_global_rect()
	for cost in [3, 8, 15]:
		_expect(game.plan_cost("income") == cost and general.get_global_rect() == location, "Stationary repeat buy")
		await _tap(general)
	await _tap(popup.cards.power.button)
	_expect(game.rate() == "16" and game.capacity() == 4 and map.street._capacity == 4, "Permanent plan effects")
	await _capture("plans-general")
	for key in screen.districts:
		await _tap(popup.tabs[key])
		_expect(popup.cards.size() == 7 and popup.cards.has(key), "Single district " + key)
	await _tap(popup.tabs.cinar)
	await _tap(popup.cards.cinar.button)
	await _tap(popup.cards.bakery.button)
	_expect(game.plan_cost("cinar") == 24 and game.rate() == "64" and popup.cards.bakery.button.disabled, "Stacked effects and ownership")
	await _capture("plans-cinar")
	for card in popup.cards.values():
		_expect(card.effect.size.y > 10 and card.effect.size.x > 100, "Visible plan effect")
	await _tap(popup.close)
	await _tap(screen.bookmarks.cinar)
	await _open("bakery")
	await _tap(screen.gear)
	await _option("large_text")
	await _key(KEY_ESCAPE)
	await _capture("large-tr")
	await _tap(screen.gear)
	await _option("language")
	await _key(KEY_ESCAPE)
	_advance(4000)
	_expect(game.state.balance == "256", "New cycle at stacked income")
	await _capture("large-en")
	await _tap(screen.plans)
	await _tap(popup.tabs.general)
	await _capture("large-en-general")
	await _tap(popup.tabs.industry)
	await _capture("large-en-plans")
	await _tap(popup.close)
	await _tap(dock.choices.max)
	var goal := game.target_level("bakery", "max")
	await _tap(dock.action)
	_expect(game.level("bakery") == goal and goal > 1 and dock.mode == "max" and screen.selection == "bakery", "Max order and stable mode")
	print("Idle V3 accelerated UI, 24 connections, stages, gestures, reopen, reset +", reward, ", plans, TR/EN. Failures: ", failures.size())
	screen.queue_free()
	await process_frame
	quit(1 if failures else 0)
