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
const Prestige = preload("res://ui/idle_prestige.gd")
const Goal = preload("res://ui/idle_goal.gd")
const Amount = preload("res://ui/idle_amount.gd")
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
var districts := {}
var region := "cinar"
var prev: Button
var next: Button
var centre: Button
var plans: Button
var power: Label
var prestige := Prestige.new()
var _return_building := ""
var shade := ColorRect.new()
var notice: Panel
var message: Label
var selection := ""
var suspended := false
var _epoch: int
var _started_ms: int
var _last_update := -1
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
	for row in session.data.buildings:
		if not districts.has(row.district):
			districts[row.district] = []
		districts[row.district].append(row.id)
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
	add_child(prestige)
	prestige.session = session
	prestige.words = words
	prestige.districts = districts
	prestige.dismissed.connect(_close_options)
	prestige.transact.connect(_transact)
	prestige.hide()
	notice = Style.plate(self, Style.BASE, 16, Style.GOLD, 2)
	message = Style.label(notice, "", 17, Style.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.hide()
	dock.goal = Goal.recommend(session)
	resized.connect(_layout)
	_present()
	_offline_notice()


func _make_header() -> void:
	header = Style.plate(board, Style.INK)
	district = Style.label(header, "", 19, Style.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	Style.place(district, 57, 4, 176, 47)
	prev = Style.button(header, "Prev", "‹", _switch.bind(-1), false, 26)
	next = Style.button(header, "Next", "›", _switch.bind(1), false, 26)
	Style.place(prev, 10, 5, 44, 45)
	Style.place(next, 236, 5, 44, 45)
	plans = Style.button(header, "Prestige", "", _open_prestige, false, 16)
	Style.place(plans, 288, 5, 128, 45)
	gear = Style.button(header, "Settings", "", _open_options)
	Style.place(gear, 424, 5, 46, 45)
	Style.place(Style.mark(gear, "settings", Style.DIM), 10, 9, 26, 26)
	for i in 3:
		var slot: Control
		if i == 2:
			centre = Style.button(header, "Centre", "", _select.bind("centre"))
			slot = centre
		else:
			slot = Style.plate(header, Style.BASE, 14)
			slot.name = "Wallet" if i == 0 else "Income"
		var tone: Color = [Style.GOLD, Style.MINT, Style.PAPER][i]
		Style.place(Style.mark(slot, ["coin", "rate", "bolt"][i], tone), 10, 6, 21, 21)
		var caption := Style.label(slot, "", 14, Style.DIM, true)
		caption.name = "Caption"
		Style.place(caption, 35, 1, 107, 27)
		var value := Style.label(slot, "", 18, tone, true)
		Style.place(value, 12, 24, 128, 28)
		match i:
			0: cash = value
			1: rate = value
			2: power = value


func _switch(direction: int) -> void:
	var regions := districts.keys()
	region = regions[posmod(regions.find(region) + direction, regions.size())]
	selection = ""
	_return_building = ""
	_present()
	sound.cue("route")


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
	var header_height := 119 + padding
	var dock_height := 177 + (24 if tall else 0)
	if selection != "":
		var modes := selection in session.ids and session.level(selection) > 0 and session.level(selection) < session.max_level(selection)
		dock_height = (255 if modes else 205) + (30 if tall else 0)
	Style.place(board, (size.x - 480 * factor) / 2, top + (usable - height * factor) / 2, 480, height)
	board.scale = Vector2.ONE * factor
	Style.place(header, 0, 0, 480, header_height)
	for i in 3:
		var slot := header.get_node(["Wallet", "Income", "Centre"][i])
		Style.place(slot, 10 + i * 155, 56 + padding / 2, 150, 56)
	Style.place(neighborhood, 0, header_height, 480, height - header_height - dock_height)
	Style.place(dock, 0, height - dock_height, 480, dock_height)
	dock.district_ids = districts[region]
	dock.present(selection)
	var extra := int(session.has_legacy()) + int(not session.state.shop.receipts.is_empty())
	var dialog_height := minf(usable - 36, 470 + 66 * extra + (38 if tall else 0))
	Style.place(options, (size.x - 444) / 2, top + (usable - dialog_height) / 2, 444, dialog_height)
	var height_plans := minf(usable - 32, 742)
	Style.place(prestige, (size.x - 452) / 2, top + (usable - height_plans) / 2, 452, height_plans)
	Style.place(notice, (size.x - 420) / 2, board.position.y + header_height * factor + 4, 420, 78)
	Style.place(message, 10, 1, 400, 76)


func _present() -> void:
	var settings: Dictionary = session.state.settings
	words.language = settings.language
	Paint.text_scale = 1.22 if settings.large_text else 1.0
	Paint.resize_text(self)
	Style.fit(district, words.text(region))
	prev.accessibility_name = words.text("idle_previous")
	next.accessibility_name = words.text("idle_forward")
	gear.accessibility_name = words.text("settings")
	var names := {"centre": words.text("idle_centre"), "income": words.text("idle_income_plan"), "power": words.text("idle_power_plan")}
	for id in session.ids:
		names[id] = words.text(id if id in ["bakery", "apartment"] else "idle_" + id)
	for i in 3:
		var slot := header.get_node(["Wallet", "Income", "Centre"][i])
		Style.fit(slot.get_node("Caption"), words.text(["idle_cash", "idle_rate", "idle_centre"][i]))
	dock.names = names
	prestige.names = names
	var sku: String = session.state.shop.selected
	var theme_id: String = Ledger.products[sku].theme if sku != "" else ""
	neighborhood.present(session, words, names, theme_id, region, districts[region], dock.goal.id)
	_layout()
	_refresh()
	_audio()
	_focus_order()


func _refresh() -> void:
	Style.fit(cash, Amount.short(session.state.balance, words))
	Style.fit(rate, "+" + Amount.rate(session.rate(), words))
	Style.fit(power, words.text("idle_power") + "  %d/%d" % [session.used(), session.capacity()])
	centre.accessibility_name = words.text("idle_centre") + " · " + power.text
	var gain := session.pending()
	var ready: bool = gain > 0 and session.state.prestige_unlocked
	plans.text = words.text("idle_prestige") + (" +" + str(gain) if ready else "")
	plans.add_theme_color_override("font_color", Style.GOLD if ready or session.state.unspent else Style.PAPER)
	prestige.refresh()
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
	sound.present(region, {"lines": {}}, false, shade.visible)


func _select(id: String) -> void:
	var previous := selection
	selection = id
	_return_building = previous if id == "centre" and previous in session.ids and session.level(previous) == 0 else ""
	dock.mode = dock.goal.mode if id == dock.goal.id else "one"
	if id in session.ids and id not in districts[region]:
		region = session.data.buildings[session.ids.find(id)].district
		_present()
	else:
		_layout()
		_focus_order()
	if selection == "" and previous != "":
		if previous == "centre":
			centre.grab_focus()
		elif previous in neighborhood.plots:
			neighborhood.plots[previous].area.grab_focus()


func _buy(id: String, mode: String) -> void:
	var income := session.income(id)
	var connected := session.level(id) == 0
	if id == "centre":
		if not session.upgrade_centre(_now()):
			_refresh()
			return
		if _return_building:
			selection = _return_building
			_return_building = ""
		elif session.used() < session.capacity():
			selection = ""
	elif not session.buy(id, _now(), mode):
		_refresh()
		return
	dock.goal = Goal.recommend(session)
	_present()
	sound.cue("capacity" if id == "centre" else ("switch_on" if connected else "payment"))
	if id != "centre" and not session.state.settings.reduced_motion:
		neighborhood.celebrate(id, "+" + Amount.rate(session.income(id) - income, words))


func _focus_order() -> void:
	if shade.visible:
		return
	var buttons: Array[BaseButton] = [prev, next, plans, gear, centre, neighborhood.centre]
	for plot in neighborhood.plots.values():
		if plot.area.visible:
			buttons.append(plot.area)
	for btn in dock.choices.values():
		if btn.visible:
			buttons.append(btn)
	if dock.close.visible:
		buttons.append(dock.close)
	if dock.action.visible:
		buttons.append(dock.action)
	Paint.focus_order(buttons)


func _open_prestige() -> void:
	shade.show()
	prestige.show()
	prestige.show_page()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_audio()


func _transact(kind: String, key: String) -> void:
	var success := false
	var previous: int = session.state.claimed
	match kind:
		"reset": success = session.reset(_now())
		"buy": success = session.buy_plan(key, _now())
		"choose": success = session.pick_plan(key, _now())
	if not success:
		_refresh()
		return
	if kind == "reset":
		region = "cinar"
		selection = ""
		_return_building = ""
		dock.mode = "one"
	dock.goal = Goal.recommend(session)
	_present()
	match kind:
		"reset": prestige.show_page("overview", "", words.text("idle_reset_done", {"n": session.state.claimed - previous}))
		"buy": prestige.show_page("overview", "", words.text("idle_bought", {"name": dock.names[key]}))
		"choose": prestige.show_page()
	sound.cue("transfer" if kind == "reset" else "payment")


func _open_options() -> void:
	shade.show()
	options.show()
	options.show_options()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_audio()


func _shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_back()


func _close_options() -> void:
	var sender := plans if prestige.visible else gear
	prestige.hide()
	options.hide()
	shade.hide()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_focus_order()
	sender.grab_focus()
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
	if session.offline_gain != "0":
		message.text = words.text("idle_offline", {"n": Amount.short(session.offline_gain, words)})
		_notice_until = Time.get_ticks_msec() + 3200
		notice.show()


# Use wall time only when entering the app. Frame rate and changes to the
# system clock cannot change active production.
func _reset_clock() -> void:
	_epoch = int(Time.get_unix_time_from_system() * 1000.0)
	_started_ms = Time.get_ticks_msec()
	_last_update = _epoch


func _now() -> int:
	return _epoch + Time.get_ticks_msec() - _started_ms


func _process(_delta: float) -> void:
	if suspended:
		return
	var now := _now()
	if now - _last_update >= 250:
		_last_update = now
		session.tick(now)
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


func _back() -> void:
	if prestige.visible:
		prestige.back()
	elif options.visible:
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
