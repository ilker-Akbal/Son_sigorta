extends SceneTree
## Real controls and isolated save slots, accelerated application clock.
## Pass -- --screens=<absolute directory> on a graphical backend. The default
## covers the changed controls. --all-districts adds wider map regression.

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


const Curves = preload("res://sim/idle_curves.gd")

func _run() -> void:
	await _start(1800000000000)
	var game := screen.session
	var map := screen.neighborhood
	var popup := screen.prestige
	await _tap(screen.gear)
	print("Shop ", screen.options.content.find_child("Shop",true,false).get_global_rect())
	await _capture("settings-tr")
	await _option("Shop")
	_expect(screen.offers.visible and screen.offers.cards.size() == 6, "Settings opens six products")
	print("Buy ", screen.offers.cards[Screen.Ledger.REMOVE_ADS].get_global_rect(), " Restore ",screen.offers.primary.get_global_rect())
	await _capture("store-tr-desktop")
	_expect(screen.offers.cards[Screen.Ledger.REMOVE_ADS].disabled, "No checkout on desktop")
	_expect(screen.offers.get_global_rect().end.y <= screen.size.y, "Store fits")
	await _tap(screen.offers.close)
	game.state.earned = Curves.threshold("24")
	game.state.claimed = "23"
	game.state.unspent = "23"
	game.state.prestige_unlocked = true
	game.state.districts.cinar.levels.bakery = 1
	screen._select("bakery")
	await _tap(screen.plans)
	_expect(popup.cards.size() == 30 and popup.body.get_child_count() == 30 and popup.cards.keys()[6] == "income", "One list")
	_expect(game.plan_cost("income") == "12" and not popup.cards.income.button.disabled, "23 points")
	popup.scroll.scroll_vertical = 230
	await _capture("plans-23")
	var button: Button = popup.cards.income.button
	button.grab_focus()
	await process_frame
	var y := popup.scroll.scroll_vertical
	var bounds := button.get_global_rect()
	await _tap(button)
	_advance(1000)
	await _capture("plans-11")
	_expect(game.state.unspent == "11" and game.plan_cost("income") == "90", "12 to 90")
	print("Focus=",button.has_focus(), " scroll ", y," vs ",popup.scroll.scroll_vertical, " bounds ", bounds," vs ",button.get_global_rect())
	_expect(button.has_focus() and y == popup.scroll.scroll_vertical and bounds == button.get_global_rect() and screen.selection == "bakery", "Focus scroll and selected")
	await _tap(popup.close)
	await _tap(screen.plans)
	await process_frame
	print("Reopen ",popup.scroll.scroll_vertical," vs ",y," anchor ",popup._anchor)
	_expect(popup.cards.keys().find("income") > 12 and popup.scroll.scroll_vertical == y, "Reopen anchor and new sort")
	await _tap(popup.close)
	while not game.centre_full():
		game.state.centre += 1
	for row in game.data.buildings:
		game.state.districts[row.district].levels[row.id] = 200
	game.state.balance = "100000000000000000000"
	game._latch_progress(game.state)
	screen._select("")
	await _tap(screen.bookmarks.cinar)
	await _capture("site")
	for key in screen.districts:
		await _tap(screen.bookmarks[key])
		await _tap(map.sites[key])
		_expect(screen.offers.visible and screen.offers.kind == key,"Open site " + key)
		await _tap(screen.offers.primary)
		_expect(game.state.monuments[key] == 2, "Build " + key)
		await _tap(screen.offers.back)
		screen._process(4)
		await create_timer(0.85).timeout
		await _capture("site-" + key)
	await _tap(screen.gear)
	await _option("language")
	await _option("large_text")
	await _option("Shop")
	await _capture("store-en-large-desktop")
	await _tap(screen.offers.close)
	await _tap(screen.plans)
	await _capture("plans-en-large")
	await _tap(popup.close)
	screen._background(true)
	screen.now += 450000
	screen._background(false)
	await _capture("offline-en-large")
	_expect(screen.offers.page == "offline" and screen.offers.back.visible and not screen.offers.primary.visible, "Continue with unavailable adapter")
	await _tap(screen.offers.back)
	_expect(not screen.shade.visible, "Continue")
	screen.queue_free()
	await process_frame
	print("V3.2 UI failures ", failures)
	quit(int(not failures.is_empty()))
