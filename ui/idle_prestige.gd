extends PanelContainer
## One confirmation for a reset. Plans update in place, even while scrolled.
signal dismissed
signal transact(kind: String, key: String)

const Style = preload("res://ui/idle_style.gd")
const Paint = preload("res://ui/palette.gd")
const Session = preload("res://sim/idle_session.gd")
const Words = preload("res://ui/words.gd")
const Amount = preload("res://ui/idle_amount.gd")
const Money = preload("res://sim/idle_money.gd")

var session: Session
var words: Words
var names: Dictionary
var districts: Dictionary
var page := ""
var tab := "general"
var close: Button
var confirm: Button
var cancel: Button
var tabs := {}
var cards := {}
var body: VBoxContainer
var scroll: ScrollContainer
var _layout := VBoxContainer.new()
var _stats: Label
var _details: Label
var _error: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Paint.box(Style.INK, 24, Style.EDGE, 2))
	add_child(Paint.margins(_layout, 16, 16))
	Paint.spacing(_layout, 10)


func _line(parent: Control, title: String, pt: int, tone: Color, bold := false, wrap := false) -> Label:
	var line := Style.label(parent, title, pt, tone, bold)
	Paint.spread(line)
	if wrap:
		line.clip_text = false
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line


func show_page(next: String, title: String, amounts: Array = []) -> void:
	page = next
	tabs.clear()
	cards.clear()
	for child in _layout.get_children():
		_layout.remove_child(child)
		child.queue_free()
	var row := HBoxContainer.new()
	_layout.add_child(row)
	_line(row, title, 23, Style.PAPER, true)
	close = Style.button(row, "ClosePrestige", "", dismissed.emit)
	close.accessibility_name = words.text("close")
	close.custom_minimum_size = Vector2(48, 48)
	Style.place(Style.mark(close, "close", Style.PAPER), 11, 11, 26, 26)
	if page == "plans":
		_stats = _line(_layout, "", 18, Style.GOLD, true)
		var navigation := HBoxContainer.new()
		Paint.spacing(navigation, 4)
		_layout.add_child(navigation)
		for id in ["general"] + districts.keys():
			var label: String = "idle_general" if id == "general" else "idle_district_" + id
			var button := Style.button(navigation, id, words.text(label), _select.bind(id), false, 15)
			button.custom_minimum_size.y = 48
			Paint.spread(button)
			tabs[id] = button
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_layout.add_child(scroll)
	body = VBoxContainer.new()
	Paint.spread(body)
	Paint.spacing(body, 10)
	scroll.add_child(body)
	_error = _line(_layout, "", 15, Style.GOLD, false, true)
	_error.hide()
	match page:
		"reset":
			_stats = _line(body, "", 22, Style.GOLD, true, true)
			_details = _line(body, "", 17, Style.DIM, false, true)
			var buttons := HBoxContainer.new()
			Paint.spacing(buttons, 10)
			_layout.add_child(buttons)
			cancel = Style.button(buttons, "Cancel", words.text("cancel"), dismissed.emit)
			cancel.custom_minimum_size = Vector2(144, 54)
			confirm = Style.button(buttons, "Reset", words.text("idle_reset_ok"), _reset, true)
			Paint.spread(confirm)
			refresh()
		"plans":
			_select(tab)
		"amounts":
			for entry in amounts:
				_line(body, entry[0], 16, Style.DIM, true)
				_line(body, entry[1], 19, Style.MINT, true, true)
	Paint.focus_order(Paint.focusable(self))
	close.grab_focus()


func _reset() -> void:
	if not visible or page != "reset" or confirm.disabled:
		return
	confirm.disabled = true
	transact.emit("reset", "")


func _select(id: String) -> void:
	tab = id
	for key in tabs:
		for state in ["normal", "pressed", "hover"]:
			tabs[key].add_theme_stylebox_override(state, Paint.box(Style.SLATE if key == tab else Style.BASE, 12, Style.MINT if key == tab else Style.EDGE, 2 if key == tab else 1))
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	cards.clear()
	if tab == "general":
		_card("income", names.income)
		_card("power", names.power)
		_line(body, words.text("idle_plan_hint"), 16, Style.DIM, false, true)
		_line(body, words.text("idle_power_text"), 16, Style.DIM, false, true)
	else:
		_card(tab, words.text("idle_district_bonus"))
		for key in districts[tab]:
			_card(key, names[key])
	scroll.scroll_vertical = 0
	refresh()
	Paint.focus_order(Paint.focusable(self))


func _card(key: String, title: String) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Paint.box(Style.BASE, 16, Style.EDGE, 1))
	body.add_child(panel)
	var row := HBoxContainer.new()
	Paint.spacing(row, 6)
	panel.add_child(Paint.margins(row, 10, 8))
	var box := VBoxContainer.new()
	Paint.spread(box)
	row.add_child(box)
	_line(box, title, 17, Style.PAPER, true, true)
	var effect := _line(box, "", 16, Style.MINT, true, true)
	var button := Style.button(row, "Buy_" + key, "", transact.emit.bind("buy", key), true, 16)
	button.custom_minimum_size = Vector2(141, 50)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_color_override("font_disabled_color", Style.DIM)
	cards[key] = {"effect": effect, "button": button, "title": title}


func refresh() -> void:
	if not visible:
		return
	_error.visible = session.save_error != OK
	if _error.visible:
		_error.text = words.text("idle_corrupt" if session.damaged else "idle_save_error")
	if page == "reset":
		var unlocked: bool = session.state.prestige_unlocked
		var gain := session.pending()
		var ready := unlocked and gain > 0
		_stats.visible = ready
		_stats.text = words.text("idle_gain", {"n": gain})
		_details.text = words.text("idle_reset_effect") if ready else (words.text("idle_next_point", {"n": Amount.short(session.next_point_target(), words)}) if unlocked else words.text("idle_access"))
		confirm.visible = ready
		confirm.disabled = not ready or session.damaged
		cancel.text = words.text("cancel" if ready else "idle_new_run")
	elif page == "plans":
		_stats.text = words.text("idle_banked", {"n": session.state.unspent})
		for key in cards:
			var card: Dictionary = cards[key]
			var price := session.plan_cost(key)
			var current := session.plan_multiplier(key)
			var effect := "×" + Amount.short(current, words)
			if key == "income" or key in districts:
				effect = words.text("idle_rank", {"n": session.plan_rank(key)}) + "   " + effect
			if price:
				effect += " → ×" + Amount.short(Money.twice(current, 1), words)
			card.effect.text = effect
			Style.fit_button(card.button, words.text("idle_cost_point", {"n": price}) if price else words.text("idle_owned"))
			card.button.disabled = not price or price > session.state.unspent or session.damaged
			card.button.accessibility_name = card.title + " · " + effect + " · " + card.button.text
