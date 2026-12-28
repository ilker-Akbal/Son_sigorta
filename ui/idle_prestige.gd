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
var _anchor := ""
var _offset := 0.0
var close: Button
var confirm: Button
var cancel: Button
var cards := {}
var body: VBoxContainer
var scroll: ScrollContainer
var _layout := VBoxContainer.new()
var _stats: Label
var _power: Label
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
			_power = _line(body, "", 18, Style.MINT, true, true)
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
			_plans()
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


func remember() -> void:
	if page != "plans":
		return
	for key in cards:
		var panel: Control = cards[key].panel
		if panel.position.y + panel.size.y > scroll.scroll_vertical:
			_anchor = key
			_offset = scroll.scroll_vertical - panel.position.y
			return


func _plans() -> void:
	# Sort once. Never price-sort live controls under a finger.
	var keys: Array = []
	keys.append_array(session.ids)
	keys.append_array(["income", "power"])
	keys.append_array(districts.keys())
	var position := {}
	var prices := {}
	for key in keys:
		position[key] = position.size()
		prices[key] = session.plan_cost(key)
		if prices[key] == "0":
			prices[key] = session._first_cost(key)
	keys.sort_custom(func(a: String, b: String) -> bool:
		var diff := Money.cmp(prices[a], prices[b])
		return diff < 0 or (diff == 0 and position[a] < position[b]))
	for key in keys:
		var title: String = words.text("idle_income_of", {"name": words.text("idle_district_" + key)}) if key in districts else names[key]
		_card(key, title)
	refresh()
	if cards.has(_anchor):
		var current := scroll
		await get_tree().process_frame
		await get_tree().process_frame
		if current == scroll and visible:
			scroll.scroll_vertical = roundi(cards[_anchor].panel.position.y + _offset)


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
	var effect := _line(box, "", 16, Style.MINT, true)
	var button := Style.button(row, "Buy_" + key, "", transact.emit.bind("buy", key), true, 15)
	button.custom_minimum_size = Vector2(153, 66 if session.state.settings.large_text else 56)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_stylebox_override("disabled", Paint.box(Style.SLATE, 15, Style.EDGE, 1))
	button.add_theme_color_override("font_disabled_color", Style.DIM)
	cards[key] = {"panel": panel, "effect": effect, "button": button, "title": title}


func refresh() -> void:
	if not visible:
		return
	_error.visible = session.save_error != OK
	if _error.visible:
		_error.text = words.text("idle_corrupt" if session.damaged else "idle_save_error")
	if page == "reset":
		var unlocked: bool = session.state.prestige_unlocked
		var gain := session.pending()
		var ready := unlocked and gain != "0"
		_stats.visible = ready
		_power.visible = ready
		if ready:
			var next := Money.add(session.state.claimed, gain)
			_stats.text = words.text("idle_gain_one" if gain == "1" else "idle_gain", {"n": Amount.short(gain, words)})
			_power.text = words.text("idle_reset_power", {
				"from": Amount.short(session.prestige_multiplier(), words),
				"to": Amount.short(session.prestige_multiplier(next), words)})
		_details.text = words.text("idle_reset_effect") if ready else (words.text("idle_next_point", {"n": Amount.short(session.next_point_target(), words)}) if unlocked else words.text("idle_access"))
		confirm.visible = ready
		confirm.disabled = not ready or session.damaged
		cancel.text = words.text("cancel" if ready else "idle_new_run")
	elif page == "plans":
		var wallet: String = session.state.unspent
		_stats.text = words.text("idle_banked_one" if wallet == "1" else "idle_banked", {"n": Amount.short(wallet, words)})
		for key in cards:
			var card: Dictionary = cards[key]
			var price := session.plan_cost(key)
			var owned := price == "0"
			var shortfall := Money.cmp(price, wallet) > 0
			var current := session.plan_multiplier(key)
			var effect := "×" + Amount.short(current, words)
			if key == "income" or key in districts:
				effect = words.text("idle_rank", {"n": session.plan_rank(key)}) + "   " + effect
			if not owned:
				effect += " → ×" + Amount.short(Money.twice(current, 1), words)
			if card.effect.size.x > 0:
				Style.fit(card.effect, effect)
			else:
				card.effect.text = effect
			var label := words.text("idle_owned")
			if shortfall:
				var missing := Money.sub(price, wallet)
				label = words.text("idle_price_points", {"n": Amount.short(price, words)})
				label += "\n" + words.text("idle_afford_one" if missing == "1" else "idle_afford", {"n": Amount.short(missing, words)})
			elif not owned:
				label = words.text("idle_cost_point", {"n": Amount.short(price, words)})
			Style.fit_button(card.button, label)
			var focused: bool = card.button.has_focus()
			card.button.disabled = owned or shortfall or session.damaged
			if focused and not card.button.has_focus():
				card.button.grab_focus()
			card.button.tooltip_text = words.text("idle_price_points", {"n": Amount.full(price, words)}) if price.length() > 6 else ""
			card.button.accessibility_name = card.title + " · " + effect + " · " + label
