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
var overview: Button
var bookmarks := {}
var navigation: Panel
var transfer: Button
var centre: Button
var plans: Button
var power: Label
var prestige := Prestige.new()
var _return_focus: Button
var shade := ColorRect.new()
var notice: Panel
var message: Label
var selection := ""
var suspended := false
var _epoch: int
var _started_ms: int
var _last_update := -1
var _notice_ms := 0.0
var _last_refresh := 0
var _consumed_area := Rect2()
var _consumed_until := 0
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
	neighborhood.region_changed.connect(_region)
	session.cycle_paid.connect(neighborhood.payout)
	board.add_child(dock)
	dock.session = session
	dock.words = words
	dock.inspect.connect(_select.bind(true))
	dock.amounts_requested.connect(_open_popup.bind("amounts"))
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
	overview = Style.button(header, "Overview", "", neighborhood.overview)
	Style.place(overview, 10, 5, 142, 45)
	Style.place(Style.mark(overview, "pin", Style.MINT), 8, 9, 25, 25)
	district = Style.label(overview, "", 17, Style.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	Style.place(district, 32, 0, 102, 45)
	transfer = Style.button(header, "Prestige", "", _open_popup.bind("reset"), false, 16)
	Style.place(transfer, 159, 5, 140, 45)
	plans = Style.button(header, "Plans", "", _open_popup.bind("plans"), false, 16)
	Style.place(plans, 306, 5, 111, 45)
	gear = Style.button(header, "Settings", "", _open_options)
	Style.place(gear, 424, 5, 46, 45)
	Style.place(Style.mark(gear, "settings", Style.DIM), 10, 9, 26, 26)
	for i in 3:
		var slot: Control
		if i == 2:
			centre = Style.button(header, "Centre", "", _select.bind("centre", true))
			slot = centre
		else:
			slot = Style.plate(header, Style.BASE, 14)
			slot.name = "Wallet" if i == 0 else "Income"
		var tone: Color = [Style.GOLD, Style.MINT, Style.PAPER][i]
		Style.place(Style.mark(slot, ["coin", "rate", "bolt"][i], tone), 10, 6, 21, 21)
		var caption := Style.label(slot, "", 14, Style.DIM, true)
		caption.name = "Caption"
		Style.place(caption, 34, 1, 113, 27)
		var value := Style.label(slot, "", 18, tone, true)
		Style.place(value, 12, 24, 128, 28)
		match i:
			0: cash = value
			1: rate = value
			2: power = value
	navigation = Style.plate(board, Style.INK)
	for i in 5:
		var key: String = ["cinar", "market", "centre", "pier", "industry"][i]
		var button := Style.button(navigation, "Go_" + key, "", _bookmark.bind(key), false, 15)
		Style.place(button, 8 + 94 * i, 4, 88, 44)
		bookmarks[key] = button


func _bookmark(id: String) -> void:
	neighborhood.bookmark(id)
	sound.cue("route")


func _region(id: String) -> void:
	region = id
	Style.fit(district, words.text("idle_header" if id == "city" else "idle_district_" + id))
	for key in bookmarks:
		bookmarks[key].add_theme_color_override("font_color", Style.MINT if key == region else (Style.GOLD if key == "centre" else Style.PAPER))
	_audio()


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
	var dock_height := 84 + (12 if tall else 0) if selection.is_empty() else 275 + (30 if tall else 0)
	Style.place(board, (size.x - 480 * factor) / 2, top + (usable - height * factor) / 2, 480, height)
	board.scale = Vector2.ONE * factor
	Style.place(header, 0, 0, 480, header_height)
	for i in 3:
		var slot := header.get_node(["Wallet", "Income", "Centre"][i])
		Style.place(slot, 10 + i * 155, 56 + padding / 2, 150, 56)
	Style.place(neighborhood, 0, header_height, 480, height - header_height - dock_height - 52)
	Style.place(navigation, 0, height - dock_height - 52, 480, 52)
	Style.place(dock, 0, height - dock_height, 480, dock_height)
	dock.present(selection)
	var extra := int(session.has_legacy()) + int(not session.state.shop.receipts.is_empty())
	var dialog_height := minf(usable - 36, 470 + 66 * extra + (38 if tall else 0))
	Style.place(options, (size.x - 444) / 2, top + (usable - dialog_height) / 2, 444, dialog_height)
	var desired := 742 if prestige.page == "plans" else (480 if prestige.page == "amounts" else (420 if tall else 364))
	var height_plans := minf(usable - 32, desired)
	Style.place(prestige, (size.x - 452) / 2, top + (usable - height_plans) / 2, 452, height_plans)
	Style.place(notice, (size.x - 420) / 2, board.position.y + header_height * factor + 4, 420, 78)
	Style.place(message, 10, 1, 400, 76)


func _present() -> void:
	var settings: Dictionary = session.state.settings
	words.language = settings.language
	Paint.text_scale = 1.22 if settings.large_text else 1.0
	Paint.resize_text(self)
	overview.accessibility_name = words.text("idle_city")
	overview.tooltip_text = words.text("idle_city")
	plans.text = words.text("idle_plans")
	for key in bookmarks:
		bookmarks[key].text = words.text("idle_centre" if key == "centre" else "idle_district_" + key)
	bookmarks.centre.accessibility_name = words.text("idle_focus_plant")
	gear.accessibility_name = words.text("settings")
	var names := {"centre": words.text("idle_centre"), "income": words.text("idle_income_plan"), "power": words.text("idle_power_plan")}
	for id in session.ids:
		names[id] = words.text(id if id in ["bakery", "apartment"] else "idle_" + id)
	for i in 3:
		var slot := header.get_node(["Wallet", "Income", "Centre"][i])
		Style.fit(slot.get_node("Caption"), words.text(["idle_cash", "idle_rate", "idle_centre"][i]))
	dock.names = names
	prestige.names = names
	_layout()
	_region(neighborhood.district)
	_render_map()


func _render_map(new_link := "") -> void:
	var sku: String = session.state.shop.selected
	var theme_id: String = Ledger.products[sku].theme if sku != "" else ""
	neighborhood.present(session, words, dock.names, theme_id, selection, dock.goal.id, new_link)
	dock.present(selection)
	_refresh()
	_focus_order()


func _refresh() -> void:
	Style.fit(cash, Amount.short(session.state.balance, words))
	Style.fit(rate, "+" + Amount.rate(session.rate(), words))
	Style.fit(power, words.text("idle_power") + "  %d/%d" % [session.used(), session.capacity()])
	centre.accessibility_name = words.text("idle_centre") + " · " + power.text
	var gain := session.pending()
	var ready: bool = gain != "0" and session.state.prestige_unlocked
	Style.fit_button(transfer, words.text("idle_prestige") + (" +" + Amount.short(gain, words) if ready else ""))
	transfer.add_theme_color_override("font_color", Style.GOLD if ready else Style.PAPER)
	plans.add_theme_color_override("font_color", Style.GOLD if session.state.unspent != "0" else Style.PAPER)
	prestige.refresh()
	var disabled := dock.action.disabled
	dock.refresh()
	if disabled != dock.action.disabled:
		_focus_order()
	_show_notice()


func _show_notice() -> void:
	notice.visible = not shade.visible and (session.save_error != OK or _notice_ms > 0)
	if session.save_error != OK:
		message.text = words.text("idle_corrupt" if session.damaged else "idle_save_error")


func _audio() -> void:
	sound.configure(session.state.settings, suspended or _lost_focus)
	sound.present(region if region in districts else "cinar", {"lines": {}}, false, shade.visible)


func _select(id: String, explicit := false) -> void:
	var previous := selection
	selection = id
	if previous.is_empty() != id.is_empty():
		_layout()
	if id:
		neighborhood.frame_selection(id, explicit)
	_render_map()


func _buy(id: String, mode: String) -> void:
	var connected := id != "centre" and session.level(id) == 0
	var success := session.upgrade_centre(_now()) if id == "centre" else session.buy(id, _now(), mode)
	if not success:
		_refresh()
		return
	dock.goal = Goal.recommend(session)
	_render_map(id if connected else "")
	sound.cue("capacity" if id == "centre" else ("switch_on" if connected else "payment"))


func _focus_order() -> void:
	if not shade.visible:
		Paint.focus_order(Paint.focusable(board))


func _open_popup(page: String) -> void:
	_return_focus = {"reset": transfer, "plans": plans, "amounts": dock.info}[page]
	var title := words.text("idle_permanent")
	if page == "reset":
		title = words.text("idle_reset_title" if session.state.prestige_unlocked and session.pending() != "0" else "idle_prestige")
	elif page == "amounts":
		title = dock.names[selection]
	neighborhood.cancel_gesture()
	shade.show()
	notice.hide()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	prestige.show()
	prestige.show_page(page, title, dock.exact_lines() if page == "amounts" else [])
	_layout()
	_audio()


func _transact(kind: String, key: String) -> void:
	if not prestige.visible:
		return
	var success := session.reset(_now()) if kind == "reset" else session.buy_plan(key, _now())
	if not success:
		_refresh()
		return
	dock.goal = Goal.recommend(session)
	if kind == "reset":
		_consumed_area = prestige.confirm.get_global_rect()
		_consumed_until = Time.get_ticks_msec() + 350
		_close_options()
	_render_map()
	sound.cue("transfer" if kind == "reset" else "payment")


func _open_options() -> void:
	_return_focus = gear
	neighborhood.cancel_gesture()
	notice.hide()
	shade.show()
	options.show()
	options.show_options()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_audio()


func _shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_back()


func _close_options() -> void:
	prestige.hide()
	options.hide()
	shade.hide()
	board.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_focus_order()
	_return_focus.grab_focus()
	_show_notice()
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
		_notice_ms = 3200.0
		_show_notice()


# Use wall time only when entering the app. Frame rate and changes to the
# system clock cannot change active production.
func _reset_clock() -> void:
	_epoch = int(Time.get_unix_time_from_system() * 1000.0)
	_started_ms = Time.get_ticks_msec()
	_last_update = _epoch


func _now() -> int:
	return _epoch + Time.get_ticks_msec() - _started_ms


func _process(delta: float) -> void:
	if suspended:
		return
	var now := _now()
	if notice.visible and _notice_ms > 0:
		_notice_ms -= delta * 1000
		if _notice_ms <= 0:
			_show_notice()
	if now - _last_update >= 65:
		_last_update = now
		if session.tick(now) or now - _last_refresh >= 500:
			_last_refresh = now
			_refresh()
		else:
			dock.refresh_phase()


func _input(event: InputEvent) -> void:
	# A second tap at the old confirmation must not select the plot underneath.
	if Time.get_ticks_msec() < _consumed_until and (event is InputEventScreenTouch or event is InputEventMouseButton):
		if _consumed_area.has_point(event.position) and event.pressed:
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


func _back() -> void:
	if prestige.visible:
		_close_options()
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
		neighborhood.cancel_gesture()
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
