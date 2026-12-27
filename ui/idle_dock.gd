extends Panel
## The suggestion is a navigation shortcut. The purchase control reads only
## the player selection; an unavailable quote never replaces the control.
signal inspect(id: String)
signal purchase(id: String, mode: String)
signal dismissed
signal amounts_requested

const Style = preload("res://ui/idle_style.gd")
const Paint = preload("res://ui/palette.gd")
const Money = preload("res://sim/idle_money.gd")
const Amount = preload("res://ui/idle_amount.gd")
const Session = preload("res://sim/idle_session.gd")
const Words = preload("res://ui/words.gd")

var session: Session
var words: Words
var names: Dictionary
var active := ""
var mode := "one"
var goal: Dictionary
var action: Button
var close: Button
var info: Button
var lead: Button
var route: Button
var reserve: Label
var title: Label
var increase: Label
var cycle: Label
var hint: Label
var funds: Label
var eta: Label
var track: Panel
var progress: Panel
var choices := {}
var _route := ""
var _intent := ""
var _quoted_level := -1


func _ready() -> void:
	add_theme_stylebox_override("panel", Paint.box(Style.INK, 0))
	title = Style.label(self, "", 20, Style.PAPER, true)
	increase = Style.label(self, "", 18, Style.MINT, true)
	cycle = Style.label(self, "", 16, Style.DIM)
	hint = Style.label(self, "", 15, Style.GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT)
	funds = Style.label(self, "", 16, Style.PAPER, true)
	eta = Style.label(self, "", 15, Style.DIM, false, HORIZONTAL_ALIGNMENT_RIGHT)
	track = Style.plate(self, Style.SLATE, 4)
	progress = Style.plate(track, Style.MINT, 4)
	for key in ["one", "ten", "milestone", "max"]:
		choices[key] = Style.button(self, key, "", choose.bind(key), false, 15)
	action = Style.button(self, "Action", "", _act, true, 18)
	action.add_theme_color_override("font_disabled_color", Style.DIM)
	action.button_down.connect(func(): _intent = active + "/" + mode)
	close = Style.button(self, "CloseCard", "", dismissed.emit)
	Style.place(Style.mark(close, "close", Style.PAPER), 11, 11, 26, 26)
	info = Style.button(self, "Amounts", "i", amounts_requested.emit, false, 20)
	lead = Style.button(self, "Find", "", _follow, true, 15)
	route = Style.button(self, "Route", "", func(): inspect.emit(_route))
	reserve = Style.label(self, "", 17, Style.DIM, true)


func _act() -> void:
	if _intent == active + "/" + mode and active != "" and not action.disabled:
		_intent = ""
		purchase.emit(active, mode)


func _follow() -> void:
	if goal.id == session.ids[0] and session.level(goal.id) == 0:
		purchase.emit(goal.id, "one")
	else:
		inspect.emit(goal.id)


func choose(key: String) -> void:
	mode = key
	_quoted_level = -1
	refresh()


func present(selection: String) -> void:
	active = selection
	_quoted_level = -1
	var expanded := active != ""
	for item in [info, close, action, funds, eta]:
		item.visible = expanded
	lead.visible = not expanded
	close.accessibility_name = words.text("close")
	info.accessibility_name = words.text("idle_more")
	var gap := 6 if session.state.settings.large_text else 0
	Style.place(close, 416, 9, 48, 48)
	Style.place(info, 360, 9, 48, 48)
	Style.place(title, 17, 7, 335, 30 + gap)
	Style.place(increase, 17, 37 + gap, 337, 27 + gap)
	Style.place(cycle, 17, 65 + gap * 2, 239, 25 + gap)
	Style.place(hint, 260, 65 + gap * 2, 201, 25 + gap)
	Style.place(track, 18, 95 + gap * 3, 444, 7)
	Style.place(route, 18, 112 + gap * 3, 444, 46 + gap)
	Style.place(reserve, 18, 112 + gap * 3, 444, 46 + gap)
	var x := 18
	for key in choices:
		var w := 67 if key in ["one", "ten"] else (164 if key == "milestone" else 128)
		Style.place(choices[key], x, 112 + gap * 3, w, 46 + gap)
		x += w + 6
	Style.place(funds, 18, size.y - 106 - gap, 310, 32 + gap)
	Style.place(eta, 332, size.y - 106 - gap, 130, 32 + gap)
	Style.place(action, 18, size.y - 69, 444, 54)
	Style.place(lead, 286, (size.y - 54) / 2, 178, 54)
	if not expanded:
		Style.place(title, 16, 7, 262, 32 + gap)
		Style.place(increase, 16, 40 + gap, 262, 28 + gap)
	refresh()


func _modes(level: int) -> void:
	for key in choices:
		var btn: Button = choices[key]
		var milestone := words.text("idle_milestone") if level < int(session.data.parameters.physical_final_level) else words.text("idle_plus", {"n": int(session.data.parameters.after_final_batch)})
		btn.text = {"one": "×1", "ten": "×10", "milestone": milestone, "max": words.text("idle_batch")}[key]
		for state in ["normal", "hover", "pressed"]:
			var fill := Style.SLATE if key == mode else Style.BASE
			btn.add_theme_stylebox_override(state, Paint.box(fill.lightened(0.1) if state == "hover" else fill, 12, Style.MINT if key == mode else Style.EDGE, 2 if key == mode else 1))


func _recommendation() -> void:
	var id: String = goal.id
	var central := id == "centre"
	var amount := session.centre_price() if central else session.price(id, goal.mode)
	var price := words.text("idle_free") if amount == "0" else Amount.short(amount, words)
	var step: int = session.state.centre + 1 if central else session.target_level(id, goal.mode)
	var name_text: String = names[id]
	if central or session.level(id):
		name_text += "   ·   " + words.text("idle_level_short", {"n": step})
	Style.fit(title, name_text)
	Style.fit(increase, words.text("idle_cost") + "   " + price)
	lead.text = words.text("idle_first" if amount == "0" else "idle_focus")
	Paint.font_size(lead, 14 if amount == "0" else 16)


func refresh() -> void:
	var central := active == "centre"
	var level: int = session.state.centre if central else session.level(active)
	var producing := not central and level > 0
	hint.visible = active != ""
	cycle.visible = active != ""
	track.visible = producing
	reserve.hide()
	for btn in choices.values():
		btn.visible = producing
	if not active:
		route.hide()
		_recommendation()
		return
	var full := central and session.centre_full()
	var target := level + 1 if central else session.target_level(active, mode)
	var amount := session.centre_price() if central else session.price(active, mode)
	var step := words.text("idle_level_next", {"n": level, "m": target}) if not full else words.text("idle_level", {"n": level})
	Style.fit(title, names[active] + "   ·   " + step)
	_route = ""
	var caption := ""
	if central:
		var capacity := session.capacity()
		var growth := int(session.data.centre.capacity_per_level) * (int(session.data.centre.power_perk_multiplier) if session.state.power_rank else 1)
		Style.fit(increase, words.text("idle_capacity") + "   " + str(capacity) + (" → " + str(capacity + growth) if not full else ""))
		Style.fit(cycle, words.text("idle_kwh") + "   " + str(session.used()))
		Style.fit(hint, "")
		var spare := capacity - session.used()
		reserve.show()
		Style.fit(reserve, words.text("idle_sufficient") if full else words.text("idle_spare") + "   %d → %d" % [spare, spare + growth])
		caption = words.text("idle_station_available" if full else "idle_grow")
	else:
		var before := session.income(active)
		var after := session.revenue(active, target)
		Style.fit(increase, Amount.rate(before, words) + "  →  " + Amount.rate(after, words))
		var duration := Amount.duration(session.cycle_ms(active), words)
		var payout := Amount.short(session.cycle_payment(active, maxi(1, level)), words)
		Style.fit(cycle, words.text("idle_per_cycle", {"time": duration, "amount": payout}))
		var note := words.text("power", {"n": session.power(active)})
		if producing:
			if _quoted_level != level:
				_modes(level)
				_quoted_level = level
			for milestone in session.data.income_milestones:
				if level < int(milestone.level):
					var factor: String = milestone.cumulative_multiplier
					note += "   ·   " + words.text("idle_threshold", {"n": int(milestone.level), "m": factor.replace(".", ",") if words.language == "tr" else factor})
					break
			caption = words.text("idle_upgrade_once" if target == level + 1 else "idle_upgrade_by", {"n": target - level})
		else:
			caption = words.text("idle_first" if amount == "0" else "idle_connect")
			if not session.unlocked(active):
				for id in session.ids:
					if session.level(id) == 0:
						_route = id
						route.text = words.text("idle_unavailable", {"name": names[id]}) + "  ›"
						break
			elif session.used() + session.power(active) > session.capacity():
				_route = "centre"
				var lack := session.used() + session.power(active) - session.capacity()
				note = words.text("idle_need", {"n": session.power(active), "left": lack})
				route.text = words.text("idle_go_plant") + "  ›"
			else:
				reserve.show()
				Style.fit(reserve, words.text("idle_spare") + "   %d → %d" % [session.capacity() - session.used(), session.capacity() - session.used() - session.power(active)])
		Style.fit(hint, note)
	route.visible = _route != ""
	var cash: String = session.state.balance
	var enough := Money.cmp(cash, amount) >= 0
	var price := Amount.short(amount, words) if amount != "0" else words.text("idle_free")
	var cost := words.text("idle_cost") + "   " + price
	var left := Money.sub(amount, cash) if not enough else "0"
	Style.fit(funds, words.text("idle_fixed") if full else cost)
	var estimate := Amount.wait_time(left, session.rate(), words)
	if producing and session.rate() == session.income(active) and not enough:
		var ms := session.cycle_ms(active)
		var quotient := left.to_float() / maxf(1, session.cycle_payment(active).to_float())
		if quotient < 100000:
			var cycles := maxf(1, ceilf(quotient))
			estimate = Amount.wait_time(str(ceili((cycles - session.cycle_progress(active)) * ms / 1000.0)), "1", words)
	Style.fit(eta, estimate)
	action.disabled = not enough or full or _route != "" or session.damaged
	action.text = caption
	action.accessibility_name = caption + " · " + names[active]
	refresh_phase()


func refresh_phase() -> void:
	if track.visible:
		var phase := session.cycle_progress(active)
		progress.visible = phase > 0
		Style.place(progress, 0, 0, track.size.x * phase, 7)


func exact_lines() -> Array:
	var central := active == "centre"
	var cost := session.centre_price() if central else session.price(active, mode)
	var lines := [[words.text("idle_cash"), Amount.full(session.state.balance, words)], [words.text("idle_bill"), Amount.full(cost, words)]]
	if not central:
		lines.append([words.text("idle_rate"), Amount.full(session.income(active), words) + words.text("idle_second")])
		lines.append([words.text("idle_after"), Amount.full(session.next_income(active, mode), words) + words.text("idle_second")])
		lines.append([words.text("idle_payout"), Amount.full(session.cycle_payment(active, maxi(1, session.level(active))), words)])
	return lines
