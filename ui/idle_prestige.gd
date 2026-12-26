extends PanelContainer
## Lifetime production, issued points and available points are distinct.
## All writes are delegated to the session, even when this panel stays open.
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
var page := "overview"
var key := ""
var body: VBoxContainer
var scroll := ScrollContainer.new()
var _layout := VBoxContainer.new()
var _stats: Label
var _dynamic := {}
var _last_pending := -1
var _scroll_memory := 0


func _ready() -> void:
	add_theme_stylebox_override("panel", Paint.box(Style.INK, 24, Style.EDGE, 2))
	add_child(Paint.margins(_layout, 18, 16))
	Paint.spacing(_layout, 10)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_layout.add_child(scroll)


func back() -> void:
	match page:
		"confirm": show_page()
		"plan": show_page("list")
		"list": show_page()
		_: dismissed.emit()


func show_page(next := "overview", id := "", notice := "") -> void:
	if page == "list":
		_scroll_memory = scroll.scroll_vertical
	if next == "overview":
		_scroll_memory = 0
	page = next
	key = id
	_dynamic.clear()
	if body:
		scroll.remove_child(body)
		body.queue_free()
	_layout.remove_child(scroll)
	for child in _layout.get_children():
		_layout.remove_child(child)
		child.queue_free()
	var row := HBoxContainer.new()
	_layout.add_child(row)
	var title := Style.label(row, words.text("idle_prestige"), 24, Style.PAPER, true)
	Paint.spread(title)
	var close := Style.button(row, "ClosePrestige", "", dismissed.emit)
	close.accessibility_name = words.text("close")
	close.custom_minimum_size = Vector2(48, 48)
	Style.place(Style.mark(close, "close", Style.PAPER), 11, 11, 26, 26)
	_stats = _label(_layout, "", 16, Style.MINT, true)
	var tabs := HBoxContainer.new()
	Paint.spacing(tabs, 8)
	_layout.add_child(tabs)
	for tab in ["overview", "list"]:
		var selected: bool = (tab == "overview") == (page in ["overview", "confirm"])
		var btn := Style.button(tabs, tab, words.text("idle_reset" if tab == "overview" else "idle_plans"), show_page.bind(tab), selected, 17)
		Paint.spread(btn)
		btn.custom_minimum_size.y = 48
	_layout.add_child(scroll)
	body = VBoxContainer.new()
	Paint.spread(body)
	Paint.spacing(body, 12)
	scroll.add_child(body)
	body.add_child(Paint.gap(3))
	if notice:
		_label(body, notice, 18, Style.MINT, true)
	match page:
		"overview", "confirm": _overview()
		"list": _catalogue()
		"plan": _plan()
	_last_pending = session.pending()
	refresh()
	Paint.focus_order(Paint.focusable(_layout))
	close.grab_focus()
	scroll.set_deferred("scroll_vertical", _scroll_memory if page == "list" else 0)


func _label(parent: Node, text: String, pt: int, color: Color, bold := false) -> Label:
	var label := Paint.label(pt, color, bold, true)
	label.text = text
	parent.add_child(label)
	return label


func _command(id: String, text: String, callback: Callable, accent := false) -> Button:
	var button := Style.button(body, id, text, callback, accent, 17)
	button.custom_minimum_size.y = 54
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return button


func _overview() -> void:
	var s := session.state
	var config: Dictionary = session.data.prestige
	if not s.prestige_unlocked:
		var count := 0
		for id in districts.cinar:
			count += int(session.level(id) > 0)
		_label(body, words.text("idle_opening", {"n": count, "goal": int(config.unlock_connected_buildings)}), 19, Style.GOLD, true)
		_label(body, words.text("idle_access"), 16, Style.DIM)
	else:
		_dynamic.reward = _label(body, "", 21, Style.GOLD, true)
	_dynamic.earned = _label(body, "", 16, Style.PAPER, true)
	if page == "confirm":
		_dynamic.loss = _label(body, "", 17, Style.GOLD)
		_label(body, words.text("idle_reset_keep"), 17, Style.PAPER)
		_label(body, words.text("idle_restart", {"rate": Amount.rate(session.revenue(session.ids[0], 1), words)}), 17, Style.MINT)
		_command("ConfirmReset", words.text("idle_reset_ok"), transact.emit.bind("reset", ""), true)
		_command("CancelReset", words.text("cancel"), back)
		return
	if s.prestige_unlocked and session.pending() > 0:
		_command("Preview", words.text("idle_preview"), show_page.bind("confirm"), true)
	if s.claimed == int(config.max_lifetime_points):
		_label(body, words.text("idle_done"), 17, Style.MINT)
	elif session.points(s.earned) < int(config.max_lifetime_points):
		_dynamic.next = _label(body, "", 16, Style.DIM)
		var gauge := ProgressBar.new()
		gauge.show_percentage = false
		gauge.custom_minimum_size.y = 9
		gauge.max_value = 1.0
		gauge.step = 0.0001
		gauge.add_theme_stylebox_override("background", Paint.box(Style.SLATE, 5))
		gauge.add_theme_stylebox_override("fill", Paint.box(Style.MINT, 5))
		body.add_child(gauge)
		_dynamic.gauge = gauge
	if s.goal:
		_label(body, words.text("idle_goal"), 16, Style.GOLD, true)
		_plan_row(s.goal)
		_dynamic.missing = _label(body, "", 17, Style.DIM)
	_command("Return", words.text("idle_new_run"), dismissed.emit)


func _catalogue() -> void:
	for plan in ["income", "power"]:
		_plan_row(plan)
	for district in districts:
		_label(body, words.text(district), 17, Style.GOLD, true)
		for id in districts[district]:
			_plan_row(id)


func _plan_row(id: String) -> void:
	var cost := session.plan_cost(id)
	var price := words.text("idle_point", {"n": cost}) if cost else words.text("idle_owned")
	var title: String = names[id] + "  ·  " + price
	if page == "list" and session.state.goal == id:
		title = words.text("idle_goal") + "  ›  " + title
	var button := _command("plan_" + id, title, show_page.bind("plan", id), id == session.state.goal)
	if cost > 0 and session.state.unspent >= cost and id != session.state.goal:
		button.add_theme_color_override("font_color", Style.MINT)


func _plan() -> void:
	var cost := session.plan_cost(key)
	var config: Dictionary = session.data.prestige
	var current: int
	var after: int
	_label(body, names[key], 22, Style.GOLD, true)
	if key == "power":
		current = session.capacity()
		after = current * int(session.data.centre.power_perk_multiplier) if cost else current
		_label(body, words.text("idle_capacity") + "   " + str(current) + (" → " + str(after) if cost else ""), 19, Style.MINT, true)
		_label(body, words.text("idle_power_text"), 16, Style.DIM)
	else:
		var ranks: Array = config.global_income_multipliers
		var rank: int = session.state.global_rank
		if key == "income":
			current = int(ranks[rank])
			after = int(ranks[rank + 1]) if cost else current
		else:
			after = int(config.building_multiplier)
			current = 1 if cost else after
		var multiplier := "×" + str(current) + (" → ×" + str(after) if cost else "")
		_label(body, words.text("idle_plan_level") + "   " + multiplier, 18, Style.PAPER, true)
		var before := session.rate() if key == "income" else session.income(key)
		@warning_ignore("integer_division")
		var result := before * after / current
		var effect := Amount.rate(before, words) + (" → " + Amount.rate(result, words) if cost else "")
		_label(body, effect, 19, Style.MINT, true)
		if cost:
			_label(body, words.text("idle_add_rate", {"n": Amount.rate(result - before, words)}), 16, Style.DIM)
	if cost == 0:
		_label(body, words.text("idle_owned"), 18, Style.MINT, true)
	else:
		_label(body, words.text("idle_cost") + "   " + words.text("idle_point", {"n": cost}), 18, Style.GOLD, true)
		_dynamic.missing = _label(body, "", 17, Style.DIM)
		if session.state.unspent >= cost:
			_command("BuyPlan", words.text("idle_cost_point", {"n": cost}), transact.emit.bind("buy", key), true)
		elif session.state.unspent + session.pending() >= cost and session.state.prestige_unlocked:
			_command("Preview", words.text("idle_preview"), show_page.bind("confirm"), true)
		if session.state.goal != key:
			_command("PickPlan", words.text("idle_choose"), transact.emit.bind("choose", key))
		else:
			_label(body, words.text("idle_chosen"), 16, Style.MINT, true)
	_command("AllPlans", words.text("idle_plans"), back)


func refresh() -> void:
	if not visible or not body:
		return
	var s := session.state
	var gain := session.pending()
	if _last_pending != gain and page in ["overview", "plan"]:
		show_page(page, key)
		return
	var catalogue: Dictionary = session.data.prestige
	_stats.text = "   ·   ".join([words.text("idle_available", {"n": s.unspent}), words.text("idle_pending", {"n": gain}), words.text("idle_awarded", {"n": s.claimed, "cap": int(catalogue.max_lifetime_points)})])
	if _dynamic.has("earned"):
		_dynamic.earned.text = words.text("idle_earned") + "   " + Amount.full(s.earned, words)
	if _dynamic.has("reward"):
		_dynamic.reward.text = words.text("idle_gain", {"n": gain})
	if _dynamic.has("loss"):
		var connected := session.ids.filter(func(id: String): return session.level(id) > 0).size()
		_dynamic.loss.text = words.text("idle_reset_loss", {"cash": Amount.full(s.balance, words), "level": s.centre, "n": connected})
	if _dynamic.has("next"):
		var reached := session.points(s.earned)
		var threshold: String = catalogue.thresholds[str(reached + 1)]
		var base: String = catalogue.thresholds[str(reached)]
		_dynamic.gauge.value = Money.sub(s.earned, base).to_float() / Money.sub(threshold, base).to_float()
		_dynamic.next.text = words.text("idle_next_point", {"n": Amount.short(Money.sub(threshold, s.earned), words)})
	if _dynamic.has("missing"):
		var target: String = key if page == "plan" else s.goal
		var left := session.plan_cost(target) - int(s.unspent)
		if left <= 0:
			_dynamic.missing.text = words.text("idle_can_take")
		elif left <= gain:
			_dynamic.missing.text = words.text("idle_can_reset" if s.prestige_unlocked else "idle_access")
		else:
			_dynamic.missing.text = words.text("idle_shortfall", {"p": left - gain, "n": Amount.short(session.plan_target(target), words)})
