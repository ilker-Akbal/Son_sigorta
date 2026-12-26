extends Control

const Session = preload("res://sim/idle_session.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const SaveStore = preload("res://sim/save_store.gd")
const Words = preload("res://ui/words.gd")
const Audio = preload("res://ui/grid_audio.gd")
const Paint = preload("res://ui/palette.gd")
const Style = preload("res://ui/idle_style.gd")
const StreetMap = preload("res://ui/idle_map.gd")
const Dock = preload("res://ui/idle_dock.gd")
const Options = preload("res://ui/idle_settings.gd")

var session: Session
var words := Words.new()
var sound := Audio.new()
var board := Control.new()
var neighborhood := StreetMap.new()
var dock := Dock.new()
var options := Options.new()
var header: Panel
var gear: Button
var district: Label
var cash: Label
var rate: Label
var lights: Array[Panel] = []
var shade := ColorRect.new()
var notice: Panel
var message: Label
var selection := ""
var suspended := false
var _epoch: int
var _started_ms: int
var _last_second := -1
var _notice_until := 0
var _lost_focus := false


func _ready() -> void:
	if OS.has_feature("pc") and DisplayServer.get_name() != "headless":
		var usable := DisplayServer.screen_get_usable_rect(get_window().current_screen)
		if usable.size.y > 0 and get_window().size.y > usable.size.y - 48:
			var height := maxi(480, usable.size.y - 48)
			get_window().size = Vector2i(roundi(height * 480.0 / 854.0), height)
			get_window().move_to_center()
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	_reset_clock()
	session = Session.new(SaveStore.player_directory(), Words.device_language(), _epoch)
	words.entries.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/idle_strings.json")))
	add_child(sound)
	var background := ColorRect.new()
	background.color = Color("#101d34")
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(board)
	board.add_child(neighborhood)
	neighborhood.selected.connect(_select)
	_make_header()
	board.add_child(dock)
	dock.session = session
	dock.words = words
	dock.inspect.connect(_select)
	dock.dismissed.connect(_select.bind(""))
	dock.purchase.connect(_buy)
	add_child(shade)
	shade.color = Color("#060e23b8")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.gui_input.connect(_shade_input)
	shade.hide()
	add_child(options)
	options.session = session
	options.words = words
	options.changed.connect(_change_option)
	options.import_confirmed.connect(_import_legacy)
	options.dismissed.connect(_close_options)
	options.hide()
	notice = Style.plate(self, Style.BASE, 16, Style.GOLD, 2)
	message = Style.label(notice, "", 17, Style.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.hide()
	resized.connect(_layout)
	_present()
	_offline_notice()


func _make_header() -> void:
	header = Style.plate(board, Style.INK)
	district = Style.label(header, "", 22, Style.PAPER, true)
	Style.place(Style.mark(header, "pin"), 15, 13, 29, 29)
	Style.place(district, 49, 5, 265, 43)
	for index in session.ids.size():
		var light := Style.plate(header, Style.SLATE, 5)
		Style.place(light, 321 + index * 14, 23, 10, 10)
		lights.append(light)
	gear = Style.button(header, "Settings", "", _open_options)
	Style.place(gear, 414, 4, 50, 49)
	Style.place(Style.mark(gear, "settings", Style.DIM), 11, 10, 28, 28)
	var wallet := Style.plate(header, Style.BASE, 15)
	wallet.name = "Wallet"
	Style.place(Style.mark(wallet, "coin"), 11, 7, 30, 30)
	cash = Style.label(wallet, "", 20, Style.GOLD, true)
	var income := Style.plate(header, Style.BASE, 15)
	income.name = "Income"
	Style.place(Style.mark(income, "rate", Style.MINT), 10, 9, 28, 28)
	rate = Style.label(income, "", 19, Style.MINT, true)
	Style.place(cash, 48, 0, 182, 46)
	Style.place(rate, 44, 0, 146, 46)


func _layout() -> void:
	if not session or size.x <= 0 or size.y <= 0:
		return
	var top := 0.0
	var bottom := 0.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var window := DisplayServer.window_get_size()
		if safe.has_area() and window.y > 0:
			top = safe.position.y * size.y / window.y
			bottom = (window.y - safe.end.y) * size.y / window.y
	var usable := size.y - top - bottom
	var factor := minf(size.x / 480, usable / 824)
	var height := minf(usable / factor, 1020)
	var tall: bool = session.state.settings.large_text
	var padding := clampf((height - 880) / 4, 0, 28)
	var header_height := 110 + padding
	var dock_height := 172 + (24 if tall else 0)
	Style.place(board, (size.x - 480 * factor) / 2, top + (usable - height * factor) / 2, 480, height)
	board.scale = Vector2.ONE * factor
	Style.place(header, 0, 0, 480, header_height)
	Style.place(header.get_node("Wallet"), 16, 57 + padding / 2, 240, 46)
	Style.place(header.get_node("Income"), 264, 57 + padding / 2, 200, 46)
	Style.place(neighborhood, 0, header_height, 480, height - header_height - dock_height)
	Style.place(dock, 0, height - dock_height, 480, dock_height)
	dock.present(selection)
	var extra := int(session.has_legacy()) + int(not session.state.shop.receipts.is_empty())
	var dialog_height := minf(usable - 36, 470 + 66 * extra + (38 if tall else 0))
	Style.place(options, (size.x - 444) / 2, top + (usable - dialog_height) / 2, 444, dialog_height)
	Style.place(notice, (size.x - 420) / 2, board.position.y + header_height * factor + 4, 420, 78)
	Style.place(message, 10, 1, 400, 76)


func _present() -> void:
	var settings: Dictionary = session.state.settings
	words.language = settings.language
	Paint.text_scale = 1.22 if settings.large_text else 1.0
	Paint.resize_text(self)
	Style.fit(district, words.text("cinar"))
	gear.accessibility_name = words.text("settings")
	var names := {}
	for i in session.ids.size():
		var id := session.ids[i]
		names[id] = words.text(id if id in ["apartment", "bakery"] else "idle_" + id)
		var on := session.level(id) > 0
		lights[i].add_theme_stylebox_override("panel", Paint.box(Style.GOLD if on else Style.SLATE, 5, Style.PAPER if on else Style.EDGE, 1))
	dock.names = names
	var sku: String = session.state.shop.selected
	var theme_id: String = Ledger.products[sku].theme if sku != "" else ""
	neighborhood.present(session, words, names, theme_id)
	_layout()
	_refresh()
	_audio()
	_focus_order()


func _refresh() -> void:
	Style.fit(cash, words.text("idle_cash") + "  " + Dock.amount(session.state.balance, words.language))
	Style.fit(rate, words.text("idle_rate") + "  +" + str(session.rate()) + words.text("idle_second"))
	var showed_action := dock.action.visible
	dock.refresh()
	if showed_action != dock.action.visible:
		_focus_order()
	if session.save_error != OK:
		message.text = words.text("idle_corrupt" if session.damaged else "idle_save_error")
		notice.show()
	elif Time.get_ticks_msec() >= _notice_until:
		notice.hide()


func _audio() -> void:
	sound.configure(session.state.settings, suspended or _lost_focus)
	sound.present("cinar", {"lines": {}}, false, options.visible)


func _select(id: String) -> void:
	var previous := selection
	selection = id
	_layout()
	_focus_order()
	if selection == "" and previous != "":
		neighborhood.plots[previous].area.grab_focus()


func _buy(id: String) -> void:
	var income := session.income(id)
	if not session.buy(id, _now()):
		_refresh()
		return
	_present()
	sound.cue("switch_on" if income == 0 else "payment")
	if not session.state.settings.reduced_motion:
		neighborhood.celebrate(id, "+" + str(session.income(id) - income) + words.text("idle_second"))


func _focus_order() -> void:
	if options.visible:
		return
	var buttons: Array[BaseButton] = [gear]
	for plot in neighborhood.plots.values():
		if plot.area.visible:
			buttons.append(plot.area)
	if dock.close.visible:
		buttons.append(dock.close)
	if dock.action.visible:
		buttons.append(dock.action)
	Paint.focus_order(buttons)


func _open_options() -> void:
	shade.show()
	options.show()
	options.show_options()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_audio()


func _shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		options.back()


func _close_options() -> void:
	options.hide()
	shade.hide()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_focus_order()
	gear.grab_focus()
	_audio()


func _change_option(key: String, value: Variant) -> void:
	if session.set_option(key, value, _now()):
		_present()
		options.show_options()
		sound.cue("route")
	else:
		_refresh()


func _import_legacy() -> void:
	if session.import_legacy(_now()):
		_present()
		options.show_options()
		sound.cue("transfer")
	else:
		_refresh()


func _offline_notice() -> void:
	if session.offline_gain > 0:
		message.text = words.text("idle_offline", {"n": Dock.amount(session.offline_gain, words.language)})
		_notice_until = Time.get_ticks_msec() + 3200
		notice.show()


# Use wall time only when entering the app. Frame rate and changes to the
# system clock cannot change active production.
func _reset_clock() -> void:
	_epoch = int(Time.get_unix_time_from_system())
	_started_ms = Time.get_ticks_msec()
	_last_second = _epoch


func _now() -> int:
	return _epoch + floori((Time.get_ticks_msec() - _started_ms) / 1000.0)


func _process(_delta: float) -> void:
	if suspended:
		return
	var now := _now()
	if now != _last_second:
		_last_second = now
		session.tick(now)
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


func _back() -> void:
	if options.visible:
		options.back()
	elif selection != "":
		_select("")
	elif OS.has_feature("android"):
		get_tree().quit()
	else:
		_open_options()


func _background(inactive: bool) -> void:
	if suspended == inactive:
		return
	suspended = inactive
	OS.low_processor_usage_mode = suspended
	if suspended:
		session.flush(_now())
		board.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		_reset_clock()
		session.resume(_epoch)
		board.process_mode = Node.PROCESS_MODE_INHERIT
		_refresh()
		_offline_notice()
	_audio()


func _notification(what: int) -> void:
	if not is_node_ready() or not session:
		return
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			get_tree().quit()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED:
			_background(what == NOTIFICATION_APPLICATION_PAUSED)
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN:
			_lost_focus = what == NOTIFICATION_APPLICATION_FOCUS_OUT
			if OS.has_feature("pc"):
				_background(_lost_focus)
			else:
				_audio()


func _exit_tree() -> void:
	if session and not suspended:
		session.flush(_now())
