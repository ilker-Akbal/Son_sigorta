extends Control

const Paint = preload("res://ui/palette.gd")
const Words = preload("res://ui/words.gd")
const Session = preload("res://sim/session.gd")
const SaveStore = preload("res://sim/save_store.gd")
const GridGame = preload("res://sim/grid_game.gd")
const Program = preload("res://sim/job_program.gd")
const Map = preload("res://ui/neighborhood_map.gd")
const Sheets = preload("res://ui/sheets.gd")
const GridAudio = preload("res://ui/grid_audio.gd")
const IAPShop = preload("res://sim/iap_shop.gd")

var words := Words.new()
var session: Session
var game: GridGame
var feedback: GridAudio
var playing := false
var backgrounded := false
var unfocused := false
var frames := 0

var menu_scroll: ScrollContainer
var play_layout: VBoxContainer
var play_scroll: ScrollContainer
var play_page: VBoxContainer
var sheets: Sheets
var hero: Map
var map: Map
var menu_space: Control
var menu_labels: Dictionary = {}
var play_labels: Dictionary = {}
var line_cards: Dictionary = {}
var line_row: GridContainer
var network_bar: HBoxContainer
var network_alert: PanelContainer
var feeder_buttons: Dictionary = {}
var mode_buttons: Dictionary = {}
var battery_panel: PanelContainer
var battery_level: ProgressBar
var continue_button: Button
var new_button: Button
var settings_button: Button
var shop_button: Button
var shop: IAPShop
var shop_parent := ""
var menu_button: Button
var workshop_button: Button
var job_button: Button
var job_action := ""
var settings_parent := ""
var previous_focus: Control
var last_android_back := -1000


func _ready() -> void:
	get_tree().quit_on_go_back = false
	if OS.has_feature("pc"):
		get_window().min_size = Vector2i(320, 520)
	session = Session.new(SaveStore.player_directory(), Words.device_language())
	game = session.game
	feedback = GridAudio.new()
	add_child(feedback)
	Paint.text_scale = 1.23 if game.state.profile.settings.get("large_text", false) else 1.0
	Paint.touch_size = 0
	if OS.has_feature("mobile"):
		var screen_scale := float(get_window().size.x) / maxf(size.x, 1)
		var pixels_per_dp := float(DisplayServer.screen_get_dpi()) / 160.0
		Paint.touch_size = maxi(58, ceili(48 * pixels_per_dp / maxf(screen_scale, 0.1)))
	var backdrop := ColorRect.new()
	backdrop.color = Paint.NIGHT
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_scroll = _scroll(self)
	menu_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	play_layout = _column(5)
	add_child(play_layout)
	play_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	play_scroll = _scroll(play_layout)
	play_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_menu()
	_build_play()
	shop = IAPShop.new()
	shop.session = session
	add_child(shop)
	sheets = Sheets.new()
	sheets.words = words
	sheets.game = game
	sheets.shop = shop
	sheets.chosen.connect(_choose)
	add_child(sheets)
	shop.changed.connect(func() -> void:
		if sheets.kind == "shop":
			sheets.rebuild()
		_refresh()
	)
	sheets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
	_refresh()
	_fit()
	_focus_screen.call_deferred()


func _scroll(parent: Control) -> ScrollContainer:
	var area := ScrollContainer.new()
	area.follow_focus = true
	area.scroll_deadzone = 10
	area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	area.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(area)
	return area


func _fit() -> void:
	var sides := maxf(16, (size.x - 490) / 2)
	var compact := size.y < 900
	var top := 17.0
	var bottom := 16.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var window := DisplayServer.window_get_size()
		if safe.has_area() and window.y > 0:
			var scale_y := size.y / window.y
			top = maxf(top, safe.position.y * scale_y + (4 if compact else 8))
			bottom = maxf(bottom, (window.y - safe.end.y) * scale_y + 8)
	for area in [menu_scroll, play_layout]:
		area.offset_left = sides
		area.offset_top = top
		area.offset_right = -sides
		area.offset_bottom = -bottom
	sheets.fit(sides, top, sides, bottom)
	menu_space.custom_minimum_size.y = clampf((size.y - 760) * 0.34, 8, 100)
	hero.custom_minimum_size.y = clampf(size.y * 0.30, 235, 311)
	Paint.spacing(play_page, 4 if compact else 9)
	var installed: bool = game.has_campaign() and game.state.ward.battery.installed
	var short_screen := maxf(0, (900 - size.y) * 0.82)
	var network_space := 38 if network_bar.visible else 0
	var available := size.y * 0.30 - (47 if installed else 0) - short_screen - network_space
	var large := Paint.text_scale > 1.0
	map.custom_minimum_size.y = clampf(available, 160 if large else 175, 269 if large else 300)


func _column(gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	Paint.spacing(column, gap)
	Paint.spread(column)
	return column


func _label(parent: Control, family: Dictionary, key: String, pt: int, tone: Color, bold: bool = false, wrap: bool = false) -> Label:
	var label := Paint.label(pt, tone, bold, wrap)
	parent.add_child(label)
	family[key] = label
	return label


func _build_menu() -> void:
	var page := _column(12)
	menu_scroll.add_child(page)
	menu_space = Paint.gap()
	page.add_child(menu_space)
	_label(page, menu_labels, "menu_tag", 14, Paint.GOLD, true)
	_label(page, menu_labels, "title", 56, Paint.LIGHT, true, true)
	_label(page, menu_labels, "menu_intro", 19, Paint.MUTED, false, true)
	page.add_child(Paint.gap(5))
	hero = Map.new()
	hero.illustration = true
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.clip_contents = true
	page.add_child(Paint.panel(hero, Paint.CREAM, 4, 4, Paint.CREAM_LINE))
	page.add_child(Paint.gap(4))
	continue_button = Paint.button("", func() -> void: _choose("continue"), "accent", 62)
	new_button = Paint.button("", func() -> void: _choose("start_new"), "accent", 62)
	settings_button = Paint.button("", func() -> void: _choose("show_settings"), "quiet", 54)
	page.add_child(continue_button)
	page.add_child(new_button)
	page.add_child(settings_button)
	shop_button = Paint.button("", func() -> void: _choose("shop"), "quiet", 54)
	page.add_child(shop_button)
	_label(page, menu_labels, "notice", 14, Paint.GOLD, false, true)


func _build_play() -> void:
	var page := _column(9)
	play_page = page
	play_scroll.add_child(page)
	_build_header(page)
	var metrics := HBoxContainer.new()
	Paint.spacing(metrics, 10)
	for key in ["metric_generation", "metric_demand", "metric_supply"]:
		var cell := _column(0)
		_label(cell, play_labels, key, 12, Paint.MUTED, true)
		_label(cell, play_labels, key + "_value", 20, Paint.GOLD if key == "metric_generation" else Paint.LIGHT, true)
		metrics.add_child(cell)
	page.add_child(Paint.panel(metrics, Paint.PANEL, 14, 7, Paint.PANEL_LINE))
	_build_network_bar(page)
	map = Map.new()
	map.clip_contents = true
	map.feeder_pressed.connect(func(id: String) -> void:
		var manual_routes := game.has_second_feeder() and game.active_program().is_empty()
		_choose("routing" if manual_routes else "line", id)
	)
	page.add_child(Paint.panel(map, Paint.CREAM, 4, 4, Paint.CREAM_LINE))
	_build_job_card(page)
	_build_lines(page)
	_build_battery(page)
	var actions := HBoxContainer.new()
	Paint.spacing(actions, 8)
	workshop_button = Paint.button("", func() -> void: _choose("workshop"), "quiet", 56)
	job_button = Paint.button("", func() -> void: _choose(job_action), "accent", 56)
	Paint.spread(workshop_button)
	Paint.spread(job_button)
	job_button.size_flags_stretch_ratio = 1.55
	actions.add_child(workshop_button)
	actions.add_child(job_button)
	play_layout.add_child(actions)


func _build_network_bar(page: VBoxContainer) -> void:
	network_bar = HBoxContainer.new()
	Paint.spacing(network_bar, 6)
	for id in ["A", "B"]:
		var button := Paint.button("", func() -> void: _choose("routing"), "quiet", 50)
		button.name = "Feeder_" + id
		Paint.font_size(button, 14)
		Paint.spread(button)
		feeder_buttons[id] = button
		network_bar.add_child(button)
	network_bar.hide()
	page.add_child(network_bar)
	var alert := _label(_column(0), play_labels, "service_alert", 14, Paint.RUST, true, true)
	network_alert = Paint.panel(alert.get_parent(), Paint.PANEL, 11, 6, Paint.PANEL_LINE)
	page.add_child(network_alert)
	network_alert.hide()


func _build_header(page: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	Paint.spacing(row, 7)
	var headings := _column(0)
	_label(headings, play_labels, "district_track", 13, Paint.GOLD, true)
	_label(headings, play_labels, "district_name", 27, Paint.LIGHT, true, true)
	row.add_child(headings)
	var wallet := _column(0)
	_label(wallet, play_labels, "cash", 11, Paint.LEAF, true)
	_label(wallet, play_labels, "cash_value", 21, Paint.LIGHT, true)
	row.add_child(Paint.panel(wallet, Paint.PANEL, 11, 5, Paint.PANEL_LINE))
	menu_button = Paint.button("", func() -> void: _choose("pause"), "quiet", 56)
	menu_button.custom_minimum_size.x = 76
	menu_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(menu_button)
	page.add_child(row)
	var stats := HBoxContainer.new()
	Paint.spacing(stats, 10)
	var income := _label(stats, play_labels, "income", 14, Paint.LEAF, true, true)
	Paint.spread(income)
	var profile_label := _label(stats, play_labels, "profile", 13, Paint.MUTED, false, true)
	profile_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Paint.spread(profile_label)
	page.add_child(stats)


func _build_job_card(page: VBoxContainer) -> void:
	var card := _column(3)
	var row := HBoxContainer.new()
	Paint.spacing(row, 6)
	var tag := _label(row, play_labels, "job_tag", 12, Paint.SUBTLE, true)
	Paint.spread(tag)
	_label(row, play_labels, "job_clock", 13, Paint.SUBTLE, true)
	card.add_child(row)
	_label(card, play_labels, "job_title", 22, Paint.DARK, true, true)
	_label(card, play_labels, "job_progress", 15, Paint.DARK, true, true)
	_label(card, play_labels, "job_hint", 15, Paint.SUBTLE, false, true)
	_label(card, play_labels, "job_result", 14, Paint.DARK, true, true)
	page.add_child(Paint.panel(card, Paint.CREAM, 12, 8, Paint.CREAM_LINE))


func _build_lines(page: VBoxContainer) -> void:
	var title_row := HBoxContainer.new()
	Paint.spacing(title_row, 8)
	var title := _label(title_row, play_labels, "lines_title", 12, Paint.LEAF, true)
	Paint.spread(title)
	var priority := _label(title_row, play_labels, "priority", 12, Paint.MUTED, false, true)
	priority.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	priority.size_flags_stretch_ratio = 1.5
	Paint.spread(priority)
	page.add_child(title_row)
	line_row = GridContainer.new()
	line_row.add_theme_constant_override("h_separation", 7)
	line_row.add_theme_constant_override("v_separation", 6)
	page.add_child(line_row)


func _prepare_line_cards(ids: Array) -> void:
	line_row.columns = mini(2, ids.size()) if Paint.text_scale > 1.0 else ids.size()
	if line_cards.keys() == ids:
		return
	for control in line_row.get_children():
		line_row.remove_child(control)
		control.queue_free()
	line_cards.clear()
	for id in ids:
		var button := Paint.button("", func() -> void: _choose("line", id), "off", 78)
		button.name = id.capitalize() + "Feeder"
		Paint.spread(button)
		var card := _column(1)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var labels := {"button": button}
		_label(card, labels, "title", 15, Paint.DARK, true, true)
		_label(card, labels, "status", 13, Paint.DARK, false, true)
		var preview := _label(card, labels, "preview", 12, Paint.SUBTLE, false, true)
		preview.custom_minimum_size.y = 18
		var inset := Paint.margins(card, 7, 4)
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(inset)
		inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inset.minimum_size_changed.connect(func() -> void:
			button.custom_minimum_size.y = maxf(78, inset.get_combined_minimum_size().y)
		)
		line_cards[id] = labels
		line_row.add_child(button)


func _build_battery(page: VBoxContainer) -> void:
	var cell := _column(4)
	var row := HBoxContainer.new()
	Paint.spacing(row, 6)
	var title := _label(row, play_labels, "battery", 15, Paint.LIGHT, true)
	Paint.spread(title)
	_label(row, play_labels, "battery_flow", 14, Paint.GOLD, true)
	_label(row, play_labels, "battery_meter", 15, Paint.LIGHT, true)
	cell.add_child(row)
	battery_level = ProgressBar.new()
	battery_level.show_percentage = false
	battery_level.custom_minimum_size.y = 7
	battery_level.add_theme_stylebox_override("background", Paint.box(Paint.NIGHT, 3))
	battery_level.add_theme_stylebox_override("fill", Paint.box(Paint.LEAF, 3))
	cell.add_child(battery_level)
	var modes := HBoxContainer.new()
	Paint.spacing(modes, 5)
	for mode in GridGame.BATTERY_MODES:
		var option := Paint.button("", func() -> void: _choose("battery_mode", mode), "quiet", 56)
		Paint.spread(option)
		mode_buttons[mode] = option
		modes.add_child(option)
	cell.add_child(modes)
	battery_panel = Paint.panel(cell, Paint.PANEL, 9, 6, Paint.PANEL_LINE)
	page.add_child(battery_panel)


func _refresh() -> void:
	words.language = game.state.profile.settings.language
	var look: String = IAPShop.Ledger.products.get(game.state.shop.selected, {}).get("theme", "")
	map.grid_theme = look
	hero.grid_theme = look
	feedback.configure(game.state.profile.settings, backgrounded or unfocused)
	var scale := 1.23 if game.state.profile.settings.get("large_text", false) else 1.0
	if Paint.text_scale != scale:
		Paint.text_scale = scale
		Paint.resize_text(self)
	menu_scroll.visible = not playing
	play_layout.visible = playing
	if playing:
		_refresh_game()
	else:
		_refresh_menu()
		feedback.present("", {}, false, false)
	_fit()
	if not sheets.visible:
		Paint.focus_order(Paint.focusable(play_layout if playing else menu_scroll))


func _refresh_menu() -> void:
	for key in ["menu_tag", "title", "menu_intro"]:
		menu_labels[key].text = words.text(key)
	continue_button.visible = game.has_campaign()
	continue_button.text = words.text("continue")
	new_button.text = words.text("new")
	settings_button.text = words.text("settings")
	shop_button.visible = shop.visible_to_player()
	shop_button.text = words.text("shop" if shop.provider.supported else "shop_themes")
	Paint.button_style(new_button, "quiet" if game.has_campaign() else "accent")
	var notice := ""
	if session.store.recovered:
		notice = words.text("recovered")
	elif session.store.damaged:
		notice = words.text("damaged")
	menu_labels.notice.text = notice
	menu_labels.notice.visible = not notice.is_empty()
	hero.present({}, "cinar", -1, false, false, _animated())


func _refresh_game() -> void:
	var ward: Dictionary = game.state.ward
	var profile: Dictionary = game.state.profile
	var grid := game.grid()
	feedback.present(ward.id, grid, not ward.active.is_empty() and not game.is_planning(), sheets.visible)
	play_labels.district_track.text = words.text(game.district().subtitle).to_upper()
	play_labels.district_name.text = words.text(game.district().name)
	play_labels.cash.text = words.text("cash")
	play_labels.cash_value.text = str(ward.cash)
	play_labels.income.text = words.text("permanent_income", {"factor": _multiplier()})
	play_labels.profile.text = words.text("profile", {"total": profile.prestige, "points": profile.unspent})
	play_labels.profile.visible = profile.prestige > 0
	_set_metrics(grid)
	_refresh_network(grid)
	_refresh_board(ward, grid)
	_refresh_lines(grid)
	_refresh_battery(ward.battery, grid)
	var schedule := _job_schedule(ward.active)
	map.present(grid, ward.id, schedule.eta, schedule.live, ward.battery.installed, _animated())
	menu_button.text = words.text("pause")
	workshop_button.text = words.text("workshop")


func _animated() -> bool:
	return not game.state.profile.settings.reduced_motion and not sheets.visible and not backgrounded and not unfocused


func _multiplier() -> String:
	return words.factor(GridGame.multiplier(game.state.profile.prestige))


func _set_metrics(grid: Dictionary) -> void:
	for key in ["metric_generation", "metric_demand", "metric_supply"]:
		play_labels[key].text = words.text(key)
	play_labels.metric_generation_value.text = words.text("power", {"n": grid.generation})
	if grid.discharge > 0:
		play_labels.metric_generation_value.text = words.text("generation_with_battery", {"n": grid.generation, "extra": grid.discharge})
	play_labels.metric_demand_value.text = words.text("power", {"n": grid.demand})
	play_labels.metric_supply_value.text = words.text("power", {"n": grid.delivered})


func _refresh_network(grid: Dictionary) -> void:
	network_bar.visible = not grid.feeders.is_empty()
	var losses := PackedStringArray()
	if network_bar.visible:
		for id in grid.buildings:
			var reason := words.loss_reason(grid.lines[id], game.state.ward.battery)
			if not reason.is_empty():
				losses.append(words.text("service_loss", {"building": words.text(game.catalog.data.lines[id].name), "why": reason}))
	network_alert.visible = not losses.is_empty()
	play_labels.service_alert.text = "\n".join(losses)
	if not network_bar.visible:
		return
	for id in feeder_buttons:
		var button: Button = feeder_buttons[id]
		var branch: Dictionary = grid.feeders.get(id, {})
		button.disabled = not game.has_second_feeder() or not game.active_program().is_empty()
		if branch.is_empty():
			button.text = words.text("feeder_locked")
			continue
		button.text = words.feeder(id, branch)
		if id == "B":
			button.text += "\n" + words.text("city_transformer" if grid.transformer == "municipal" else "owned_transformer")
		button.tooltip_text = words.text("routing_open")
		Paint.button_style(button, "shed" if branch.request > branch.capacity else "quiet")


func _refresh_board(ward: Dictionary, grid: Dictionary) -> void:
	var active: Dictionary = ward.active
	var next := game.next_milestone()
	if not active.is_empty():
		var job := game.catalog.job(active.id)
		if job.has("windows"):
			_window_board(active, job)
			return
		if job.has("program"):
			_program_board(active, job, grid)
			return
		var clocks := _job_schedule(active)
		var tag := "shift_tag" if job.has("deadline") else "order_tag"
		var clock := words.text("time_remaining", {"n": int(job.deadline) - active.elapsed}) if job.has("deadline") else ""
		var info := words.text(job.hint)
		var preview: String = clocks.text if not clocks.text.is_empty() else _quote(job)
		_board(tag, words.text(job.name), clock, _progress(active), info, preview)
		_set_job_action("", "")
		return
	var result: Dictionary = ward.last_result
	var settlement := _settlement(result)
	var offer := game.transfer_offer()
	if not offer.is_empty():
		var district_title := words.text(game.catalog.district(offer.district).name)
		var hint := words.text("transfer_next_hint", {"district": district_title})
		var reward: Dictionary = ward.milestone_result
		var energy := ""
		if reward.has("finish_energy"):
			energy = words.text("window_energy", {"g": reward.generator_energy, "b": reward.battery_energy, "left": reward.finish_energy})
		_board("done_tag", words.text("transfer_ready"), "", energy, hint, settlement)
		_set_job_action("transfer", "transfer")
	elif next.is_empty():
		var title := words.text("campaign_done")
		if ward.id == "industry":
			title = words.text("industry_done")
		var hint := words.text("industry_done_hint" if ward.id == "industry" else "campaign_local_history")
		_board("done_tag", title, "", "", hint, settlement)
		var record: Dictionary = ward.milestone_result
		var result_sheet: String = "" if record.is_empty() else game.catalog.job(record.id).get("result", "")
		if game.state.profile.campaign_badge and _paid_side_order(result):
			result_sheet = "paid_order"
		if result_sheet.is_empty():
			_set_job_action("campaign_choose", "campaign")
		else:
			_set_job_action("view_result", result_sheet)
	else:
		_next_board(next, result, settlement)


func _window_board(active: Dictionary, job: Dictionary) -> void:
	var window := game.departure_window(active)
	var clock := words.text("window_waiting") if active.planning else words.text("time_remaining", {"n": int(window.ticks) - active.window_elapsed})
	var message := words.text(job.hint)
	_board("shift_tag", words.text(job.name), clock, _progress(active), message, "")
	play_labels.job_tag.text = words.text("window_label", {"n": active.window + 1, "total": job.windows.size()})
	_set_job_action("routing_open" if active.planning else "", "routing" if active.planning else "")


func _program_board(active: Dictionary, job: Dictionary, grid: Dictionary) -> void:
	var spec: Dictionary = job.program
	var clock := words.text("window_waiting") if active.planning else words.text("time_remaining", {"n": int(spec.deadline) - active.elapsed})
	var note := ""
	if spec.kind == "ferry" and not active.planning:
		for task in spec.tasks:
			var end := int(task.start + task.seconds)
			if active.elapsed >= int(task.start) and active.elapsed < end:
				var key := "ferry_window" if active.plan[task.id] else "ferry_passed_window"
				note = words.text(key, {"task": words.text(task.id), "n": end - active.elapsed})
	var progress := _progress(active)
	if spec.kind == "production" and not active.planning:
		var machines := PackedStringArray()
		for task in spec.tasks:
			var phase := "machine_waiting"
			if active.progress[task.id] >= int(task.seconds):
				phase = "machine_finished"
			elif active.elapsed >= active.plan[task.id]:
				phase = "machine_running" if grid.lines[task.building].powered else "machine_unpowered"
			machines.append(words.text("machine_live", {
				"name": words.text(task.id), "state": words.text(phase), "n": active.progress[task.id], "total": int(task.seconds)
			}))
		progress = "\n".join(machines)
	_board("shift_tag", words.text(job.name), clock, progress, words.text(job.hint) if active.planning else "", note)
	var open_action := "ferry_offer" if spec.kind == "ferry" else "open_board"
	_set_job_action(open_action if active.planning else "", "program" if active.planning else "")


func _next_board(next: Dictionary, result: Dictionary, settlement: String) -> void:
	var job := game.catalog.job(next.job)
	var hint := words.text("advanced_next_hint" if job.has("windows") else job.hint)
	var schedule := ""
	var timed_id: String = job.get("timed_load", "tram")
	if job.loads.has(timed_id):
		var key := "job_preview" if timed_id == "tram" else "crane_preview"
		schedule = words.text(key, {"n": int(job.loads[timed_id].start), "p": int(game.catalog.data.lines[timed_id].power)})
	var failed: bool = result.get("id", "") == next.job and not result.get("success", true)
	if failed:
		schedule = _progress(result)
	var ready := game.milestone_ready()
	if not ready:
		if next.get("board", false):
			hint = words.text("industry_setup_needed")
		elif job.has("program") and job.program.kind == "ferry" and not game.state.ward.battery.installed:
			hint = words.text("ferry_battery_needed")
		elif next.get("transformer", false):
			hint = words.text("transformer_needed")
		else:
			hint = words.text("battery_needed") if next.get("battery", false) else _upgrade_hint(next)
		schedule = ""
		var shortfall := game.setup_cash_needed(next)
		if shortfall > 0 and game.state.ward.milestone > 0:
			var order := game.catalog.job(game.district().side_job)
			hint += "\n" + words.text("setup_order_income", {
				"shortfall": shortfall, "job": words.text(order.name),
				"pay": GridGame.order_pay(int(order.base_pay), game.state.profile.prestige)
			})
			_board("next_tag", words.text(job.name), "", "", hint, settlement)
			_set_job_action("side_job", "side_job")
			return
	_board("done_tag" if failed else "next_tag", words.text(job.name), "", schedule, hint, settlement)
	var start_key := "open_contract" if job.has("windows") else "start_shift"
	if job.has("program"):
		start_key = "ferry_offer" if job.program.kind == "ferry" else "open_board"
	_set_job_action("try_again" if failed else start_key, "milestone" if ready else "")


func _upgrade_hint(next: Dictionary) -> String:
	for item in next.get("upgrades", []):
		if not game.state.ward.upgrades.has(item):
			return words.text("upgrade_needed", {"item": words.text(game.catalog.upgrade(item).name)})
	return ""


func _board(tag: String, title: String, clock: String, progress: String, hint: String, result: String) -> void:
	play_labels.job_tag.text = words.text(tag)
	play_labels.job_title.text = title
	for pair in [["job_clock", clock], ["job_progress", progress], ["job_hint", hint], ["job_result", result]]:
		var label: Label = play_labels[pair[0]]
		label.text = pair[1]
		label.visible = not label.text.is_empty()


func _set_job_action(key: String, action: String) -> void:
	job_action = action
	job_button.visible = not key.is_empty()
	job_button.text = words.text(key) if not key.is_empty() else ""
	job_button.disabled = action.is_empty()


func _progress(job_state: Dictionary) -> String:
	var chunks := PackedStringArray()
	var job := game.catalog.job(job_state.id)
	if job.has("program"):
		for task in job.program.tasks:
			if job.program.kind == "ferry" and not job_state.plan[task.id]:
				continue
			chunks.append(words.text("plan_progress", {
				"task": words.text(task.id), "done": job_state.progress[task.id], "total": int(task.seconds)
			}))
		return " · ".join(chunks)
	for goal in job.goals:
		chunks.append(words.text("goal_progress", {
			"goal": words.text(goal.id), "n": job_state.progress[goal.id], "target": game.goal_ticks(goal)
		}))
	return "  ·  ".join(chunks)


func _quote(job: Dictionary) -> String:
	return words.text("order_pay", {
		"base": int(job.base_pay), "factor": _multiplier(),
		"pay": GridGame.order_pay(int(job.base_pay), game.state.profile.prestige)
	})


func _settlement(result: Dictionary) -> String:
	if result.is_empty():
		return ""
	if not result.success:
		var job := game.catalog.job(result.id)
		if job.has("program"):
			var outstanding := PackedStringArray()
			for task in job.program.tasks:
				if job.program.kind == "ferry" and not result.plan[task.id]:
					continue
				if result.progress[task.id] < int(task.seconds):
					outstanding.append(words.text(task.id))
			var reason := "plan_base_lost" if result.base_interrupted else ("plan_power_lost" if result.power_gap else "plan_time_lost")
			var explanation := words.text(reason)
			if not outstanding.is_empty():
				explanation += "\n" + words.text("plan_incomplete", {"items": ", ".join(outstanding)})
			return explanation
		var messages := PackedStringArray()
		for failure in result.get("failures", []):
			var reason: String = "empty" if failure.reason == "supply" and failure.empty else failure.reason
			messages.append(words.text("window_fail_" + reason, {
				"n": failure.window + 1, "feeder": failure.feeder, "load": failure.request, "cap": failure.capacity,
				"building": words.text(game.catalog.data.lines[failure.building].name)
			}))
		return "\n".join(messages) if not messages.is_empty() else words.text("failed")
	return words.text("paid", {"job": words.text(game.catalog.job(result.id).name), "pay": result.pay})


func _paid_side_order(result: Dictionary) -> bool:
	return result.get("success", false) and result.get("id", "") == game.district().side_job


func _job_schedule(active: Dictionary) -> Dictionary:
	var schedule := {"eta": -1, "live": false, "text": ""}
	if active.is_empty():
		return schedule
	var job := game.catalog.job(active.id)
	if job.has("windows"):
		schedule.live = not active.planning
		return schedule
	var loads: Dictionary = job.loads
	var id: String = job.get("timed_load", "tram")
	if not loads.has(id):
		return schedule
	schedule.eta = int(loads[id].start) - active.elapsed
	var remaining: int = int(loads[id].end) - active.elapsed
	if schedule.eta > 0:
		schedule.text = words.text(id + "_soon", {"n": schedule.eta})
	elif remaining > 0:
		schedule.live = true
		schedule.text = words.text(id + "_now", {"n": remaining})
	else:
		schedule.text = words.text(id + "_closed")
	return schedule


func _refresh_lines(grid: Dictionary) -> void:
	_prepare_line_cards(grid.buildings)
	var network: bool = not grid.feeders.is_empty()
	play_labels.lines_title.text = words.text("building_switches" if network else "lines_title")
	var names := PackedStringArray()
	for id in game.dispatch_order():
		var item: Dictionary = game.catalog.data.lines[id]
		names.append(words.text(item.get("short", item.name)))
	play_labels.priority.text = words.text("priority_order", {"items": " › ".join(names)})
	for id in grid.buildings:
		var line: Dictionary = grid.lines[id]
		var status: String = line.status
		var card: Dictionary = line_cards[id]
		var item: Dictionary = game.catalog.data.lines[id]
		var key: String = item.get("short", item.name)
		var active: Dictionary = game.state.ward.active
		var program := game.active_program()
		if not program.is_empty():
			var task := Program.task_at(program, active.elapsed, id)
			if not task.is_empty():
				key = task
		var title := words.text(key)
		var power := int(line.request) if line.request > 0 else int(game.catalog.data.lines[id].power)
		card.title.text = title + " · " + str(power)
		var status_key := "on" if status == "online" else status
		if status == "shed" and grid.buildings.size() > 3:
			status_key = "shed_short"
		card.status.text = Words.service_mark(status) + " " + words.text(status_key)
		if network:
			card.status.text = Words.feeder_mark(line.feeder) + " · " + card.status.text
		var reason := words.loss_reason(line, game.state.ward.battery)
		card.preview.text = _line_preview(id, grid) if reason.is_empty() else reason
		card.button.tooltip_text = card.title.text + "\n" + card.status.text + "\n" + card.preview.text
		card.button.accessibility_name = card.button.tooltip_text
		Paint.button_style(card.button, status)


func _line_preview(id: String, grid: Dictionary) -> String:
	var alternate := game.grid(id)
	var present: Dictionary = grid.lines[id]
	var turned: Dictionary = alternate.lines[id]
	var action := words.text("action_cut" if present.enabled else "action_open")
	for other in grid.buildings:
		if other == id or grid.lines[other].powered == alternate.lines[other].powered:
			continue
		return words.text("preview_cross_gain" if alternate.lines[other].powered else "preview_cross_lost", {
			"action": action, "line": words.text(game.catalog.data.lines[other].name)
		})
	if turned.status == "shed":
		return words.text("preview_block", {"action": action})
	if not present.powered and not turned.powered:
		return words.text("preview_idle_short" if grid.buildings.size() > 3 else "preview_idle", {"action": action})
	var delta: String = ("−" if present.powered else "+") + str(present.request)
	return words.text("preview_power_short" if grid.buildings.size() > 3 else "preview_power", {"action": action, "n": delta})


func _refresh_battery(battery: Dictionary, grid: Dictionary) -> void:
	battery_panel.visible = battery.installed
	if not battery.installed:
		return
	var capacity := int(game.catalog.data.battery.capacity)
	play_labels.battery.text = words.text("battery")
	play_labels.battery_meter.text = words.text("battery_meter", {"n": battery.energy, "capacity": capacity})
	battery_level.max_value = capacity
	battery_level.value = battery.energy
	var status := "battery_flow_off"
	var amount := 0
	match battery.mode:
		"charge":
			status = "battery_flow_full" if battery.energy == capacity else "battery_flow_charge"
			amount = grid.charge
		"assist":
			status = "battery_flow_empty" if battery.energy == 0 else "battery_flow_assist"
			amount = grid.discharge
	if game.is_planning():
		status = "battery_paused"
	play_labels.battery_flow.text = words.text(status, {"n": amount})
	for mode in GridGame.BATTERY_MODES:
		var option: Button = mode_buttons[mode]
		option.text = ("✓ " if battery.mode == mode else "") + words.text("battery_" + mode)
		Paint.button_style(option, "light" if battery.mode == mode else "quiet")


func _choose(action: String, value: Variant = "") -> void:
	match action:
		"shop":
			if not shop.visible_to_player():
				return
			shop_parent = sheets.kind
			sheets.product_id = ""
			_open("shop")
			shop.open()
		"shop_details":
			sheets.product_id = value
			sheets.rebuild(false)
		"close_shop":
			if shop_parent == "pause":
				_open("pause")
			else:
				_choose("dismiss")
		"shop_district":
			shop.district = value
			sheets.rebuild()
		"shop_buy":
			shop.buy(value)
		"shop_restore":
			shop.restore()
		"shop_retry":
			shop.provider.resume()
			shop.refresh()
		"shop_theme":
			if _apply(action, value):
				_refresh()
				sheets.rebuild()
		"continue":
			_enter_game()
		"start_new":
			if game.has_campaign():
				_open("new_confirm")
			else:
				_choose("new")
		"new", "confirm_transfer":
			if _apply("new" if action == "new" else "transfer"):
				_enter_game()
		"menu":
			playing = false
			sheets.dismiss()
			_refresh()
			_focus_screen.call_deferred()
		"pause", "workshop", "transfer", "campaign", "market_result", "pier_payment", "pier_result", "ferry_result", "industry_payment", "campaign_result", "paid_order":
			_open(action)
		"routing":
			if not game.active_program().is_empty():
				if game.is_planning():
					_open("program")
			elif game.has_second_feeder():
				_remember_focus()
				sheets.show_routing(value)
				_refresh()
		"program":
			if game.is_planning() and not game.active_program().is_empty():
				_open("program")
		"program_choice":
			if _apply(action, value):
				_refresh_game()
				sheets.rebuild()
		"launch_program":
			if _apply(action):
				frames = 0
				sheets.dismiss()
				_refresh()
				_focus_screen.call_deferred()
		"visit":
			if _apply(action, value):
				_enter_game()
		"confirm_routes":
			var planning := game.is_planning()
			var proposal := sheets.routing_draft
			if (not planning and proposal == game.state.ward.routes) or _apply("dispatch" if planning else "routes", proposal):
				if planning:
					frames = 0
				sheets.dismiss()
				_refresh()
				_focus_screen.call_deferred()
		"show_settings":
			settings_parent = sheets.kind
			_open("settings")
		"show_privacy":
			_open("privacy")
		"close_privacy":
			_open("settings")
		"open_privacy_link":
			var url := sheets.privacy_url()
			if not url.is_empty():
				OS.shell_open(url)
		"close_settings":
			if settings_parent.is_empty():
				_choose("dismiss")
			else:
				_open(settings_parent)
			settings_parent = ""
		"dismiss", "retry_save":
			sheets.dismiss()
			session.save_error = OK
			_refresh()
			_focus_screen.call_deferred()
		"language", "motion", "large_text", "effects", "ambience":
			if _apply(action, value):
				_refresh()
				sheets.rebuild()
		"confirm_purchase":
			if _apply(sheets.purchase.action, sheets.purchase.id):
				_open("workshop")
		"milestone", "side_job", "replay":
			if _apply(action):
				frames = 0
				sheets.dismiss()
				_refresh()
				if game.is_planning():
					_choose("routing")
				else:
					_focus_screen.call_deferred()
		"line", "battery_mode":
			if _apply(action, value):
				_refresh_game()


func _apply(action: String, value: Variant = "") -> bool:
	var before: Dictionary = game.state.ward
	var changed := session.apply(action, value)
	if not changed and session.save_error != OK:
		_open("save_error")
	if changed:
		var ward: Dictionary = game.state.ward
		match action:
			"line": feedback.cue("switch_on" if ward.lines[value] else "switch_off")
			"routes", "dispatch", "launch_program": feedback.cue("route")
			"transfer": feedback.cue("transfer")
			"tick":
				if not before.active.is_empty() and ward.active.is_empty() and ward.last_result.get("pay", 0) > 0:
					feedback.cue("payment")
	return changed


func _open(id: String) -> void:
	_remember_focus()
	sheets.show_sheet(id)
	_refresh()


func _remember_focus() -> void:
	if not sheets.visible:
		previous_focus = get_viewport().gui_get_focus_owner()


func _focus_screen() -> void:
	if sheets.visible or OS.has_feature("mobile"):
		return
	var scope: Control = play_layout if playing else menu_scroll
	var controls := Paint.focusable(scope)
	Paint.focus_order(controls)
	if controls.is_empty():
		return
	if is_instance_valid(previous_focus) and controls.has(previous_focus):
		previous_focus.grab_focus()
	else:
		controls[0].grab_focus()
	previous_focus = null


func _enter_game() -> void:
	playing = true
	frames = 0
	sheets.dismiss()
	play_scroll.scroll_vertical = 0
	_refresh()
	if game.is_planning():
		_choose("routing")
	else:
		_focus_screen.call_deferred()


func _physics_process(_delta: float) -> void:
	if not playing or sheets.visible or backgrounded or unfocused or game.is_planning():
		return
	var ward: Dictionary = game.state.ward
	if ward.active.is_empty() and ward.battery.mode != "charge":
		return
	frames += 1
	if frames < Engine.physics_ticks_per_second:
		return
	frames = 0
	var prior: int = ward.milestone
	var replay: bool = ward.active.get("replay", false)
	if _apply("tick"):
		_refresh_game()
		if game.is_planning():
			_choose("routing")
		elif game.state.ward.milestone > prior or (replay and game.state.ward.active.is_empty() and game.state.ward.last_result.success):
			var result: Dictionary = game.state.ward.milestone_result
			var sheet: String = game.catalog.job(result.id).get("result", "")
			if not sheet.is_empty():
				_open(sheet)
		elif not ward.active.is_empty() and game.state.ward.active.is_empty() and game.state.profile.campaign_badge:
			if _paid_side_order(game.state.ward.last_result):
				_open("paid_order")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED: backgrounded = true
		NOTIFICATION_APPLICATION_RESUMED:
			backgrounded = false
			if is_node_ready():
				shop.provider.resume()
				if sheets.kind == "shop" and shop.status != "waiting":
					shop.refresh()
		NOTIFICATION_APPLICATION_FOCUS_OUT: unfocused = true
		NOTIFICATION_APPLICATION_FOCUS_IN: unfocused = false
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if is_node_ready():
				_go_back()
			return
		_:
			return
	if is_node_ready():
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel", false):
		_go_back()
		get_viewport().set_input_as_handled()


func _go_back() -> void:
	# Android can deliver the key event and the window notification for the same press.
	if OS.has_feature("android"):
		var now := Time.get_ticks_msec()
		if now - last_android_back < 220:
			return
		last_android_back = now
	if sheets.kind == "save_error":
		return
	if sheets.kind == "shop":
		_choose("close_shop" if sheets.product_id.is_empty() else "shop_details")
	elif sheets.kind == "purchase":
		_open("workshop")
	elif sheets.kind == "settings":
		_choose("close_settings")
	elif sheets.kind == "privacy":
		_choose("close_privacy")
	elif sheets.visible:
		_choose("dismiss")
	elif playing:
		_open("pause")
