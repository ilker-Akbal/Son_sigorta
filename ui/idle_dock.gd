extends Panel
## Recommendation and building card share the same exact quote.
signal inspect(id: String)
signal purchase(id: String, mode: String)
signal dismissed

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
var details := false
var mode := "one"
var goal: Dictionary
var district_ids: Array
var action: Button
var close: Button
var heading: Label
var title: Label
var increase: Label
var hint: Label
var funds: Label
var eta: Label
var track: Panel
var progress: Panel
var summary: Label
var choices := {}
var _route := ""
var _pressed_route := ""
var _charge := false
var _pressed_charge := false


func _ready() -> void:
	add_theme_stylebox_override("panel", Paint.box(Style.INK, 0))
	heading = Style.label(self, "", 15, Style.GOLD, true)
	title = Style.label(self, "", 21, Style.PAPER, true)
	increase = Style.label(self, "", 18, Style.MINT, true, HORIZONTAL_ALIGNMENT_RIGHT)
	hint = Style.label(self, "", 16, Style.DIM)
	funds = Style.label(self, "", 16, Style.DIM)
	eta = Style.label(self, "", 16, Style.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	track = Style.plate(self, Style.SLATE, 3)
	progress = Style.plate(track, Style.GOLD, 3)
	summary = Style.label(self, "", 17, Style.DIM, true, HORIZONTAL_ALIGNMENT_CENTER)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for key in ["one", "ten", "milestone", "max"]:
		choices[key] = Style.button(self, key, "", choose.bind(key), false, 15)
	action = Style.button(self, "Action", "", _act, true, 19)
	action.button_down.connect(_begin_action)
	close = Style.button(self, "CloseCard", "", dismissed.emit)
	Style.place(Style.mark(close, "close", Style.PAPER), 11, 11, 26, 26)


func choose(key: String) -> void:
	mode = key
	present(active)


func present(selection: String) -> void:
	details = not selection.is_empty()
	active = selection if details else goal.id
	if not details:
		mode = goal.mode
	var gap := 6 if session.state.settings.large_text else 0
	var width := size.x - 40
	close.visible = details
	close.accessibility_name = words.text("close")
	Style.place(close, size.x - 66, 10, 48, 48)
	Style.place(heading, 20, 6, width, 24 + gap)
	Style.place(title, 20, (6 if details else 29) + gap, width - (54 if details else 0), 32 + gap)
	Style.place(increase, 20, (37 if details else 30) + gap * 2, width - (52 if details else 0), 28 + gap)
	increase.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if details else HORIZONTAL_ALIGNMENT_RIGHT
	Style.place(hint, 20, 67 + gap * 2, width, 25 + gap)
	var bottom := size.y - 67 - gap
	Style.place(funds, 20, bottom - 42 - gap, width * 0.68, 26 + gap)
	Style.place(eta, 20 + width * 0.69, bottom - 42 - gap, width * 0.31, 26 + gap)
	Style.place(track, 20, bottom - 12, width, 5)
	Style.place(action, 20, bottom, width, 51 + gap)
	Style.place(summary, 20, bottom - 2, width, 59 + gap)
	var can_level := active in session.ids and session.level(active) > 0 and session.level(active) < session.max_level(active)
	var x := 20
	for key in choices:
		var btn: Button = choices[key]
		btn.visible = can_level and details
		if not btn.visible:
			continue
		var w := 67 if key in ["one", "ten"] else (162 if key == "milestone" else 126)
		Style.place(btn, x, 95 + 3 * gap, w, 45 + gap)
		x += w + 6
		btn.text = {"one": "×1", "ten": "×10", "milestone": words.text("idle_milestone"), "max": words.text("idle_batch")}[key]
		for state in ["normal", "hover", "pressed"]:
			var fill := Style.SLATE if key == mode else Style.BASE
			btn.add_theme_stylebox_override(state, Paint.box(fill.lightened(0.1) if state == "hover" else fill, 12, Style.MINT if key == mode else Style.EDGE, 2 if key == mode else 1))
	refresh()


func _next_open() -> String:
	for id in session.ids:
		if not session.level(id):
			return id
	return ""


func _threshold(level: int) -> String:
	for step in session.data.income_milestones:
		if level < int(step.level):
			var factor: String = step.cumulative_multiplier
			return words.text("idle_threshold", {"n": int(step.level), "m": factor.replace(".", ",") if words.language == "tr" else factor})
	return words.text("idle_max")


func refresh() -> void:
	_route = ""
	_charge = false
	heading.visible = not details
	heading.text = words.text("idle_goal")
	hint.visible = details
	funds.hide()
	eta.hide()
	track.hide()
	summary.hide()
	increase.visible = active != ""
	if active == "":
		Style.fit(title, words.text("idle_completed"))
		_note(words.text("idle_ongoing"))
		return
	var central := active == "centre"
	var full := session.centre_full() if central else session.level(active) == session.max_level(active)
	var level: int = session.state.centre if central else session.level(active)
	var target := level + 1 if central else session.target_level(active, mode)
	var price := session.centre_price() if central else session.price(active, mode)
	var name_text: String = names[active]
	var step := words.text("idle_level_short", {"n": level})
	var next_title := step + " → " + str(target) if level > 0 or central else words.text("idle_new")
	if full:
		next_title = step
	var need := 0
	var subtitle := ""
	var change := ""
	if central:
		var capacity := session.capacity()
		var growth := int(session.data.centre.capacity_per_level) * (int(session.data.centre.power_perk_multiplier) if session.state.power_rank else 1)
		change = words.text("idle_capacity") + "  " + str(capacity)
		if not full:
			change += " → " + str(capacity + growth)
		subtitle = words.text("idle_sufficient" if full else "idle_fixed")
		var following := _next_open()
		if following != "" and session.used() + session.power(following) > capacity:
			subtitle = names[following] + "  ·  " + words.text("idle_need", {"n": session.power(following), "left": session.used() + session.power(following) - capacity})
	else:
		var current := session.income(active)
		var after := session.next_income(active, mode)
		need = session.used() + session.power(active) - session.capacity() if level == 0 else 0
		subtitle = words.text("power", {"n": session.power(active)}) + "    ·    " + _threshold(level)
		if need > 0:
			subtitle = words.text("idle_need", {"n": session.power(active), "left": need})
		if details:
			change = words.text("idle_rate") + "  " + Amount.rate(current, words)
			if not full:
				change += "  →  " + Amount.rate(after, words)
		else:
			change = "+" + Amount.rate(after - current, words)
	if details:
		Style.fit(hint, subtitle)
	else:
		var label_width := increase.get_theme_font("font").get_string_size(change, HORIZONTAL_ALIGNMENT_LEFT, -1, increase.get_theme_font_size("font_size")).x
		title.size.x = size.x - 50 - minf(label_width, 160.0)
		increase.size.x = size.x - 40
		increase.position.x = 20
		if label_width > 160:
			increase.size.x = 160
			increase.position.x = size.x - 180
	Style.fit(title, name_text + "  ·  " + next_title)
	Style.fit(increase, change)
	if full:
		_button(words.text("idle_new_run"), "back")
		return
	var cash: String = session.state.balance
	var enough := Money.cmp(cash, price) >= 0
	var deficit := "0" if enough else Money.sub(price, cash)
	var cost := words.text("idle_free") if price == "0" else Amount.short(price, words)
	var wait := Amount.wait_time(deficit, session.rate(), words)
	funds.show()
	funds.size.x = (size.x - 40) * (0.68 if wait else 1.0)
	Style.fit(funds, "%s  %s   ·   %s  %s" % [words.text("idle_cost"), cost, words.text("idle_cash"), Amount.short(cash, words)])
	eta.visible = not wait.is_empty()
	Style.fit(eta, wait)
	track.visible = price != "0"
	progress.visible = cash != "0" and track.visible
	if progress.visible:
		Style.place(progress, 0, 0, track.size.x * (1.0 if enough else cash.to_float() / price.to_float()), 5)
	if not details and active not in district_ids and not central:
		_button(words.text("idle_focus"), active)
	elif not central and not session.unlocked(active):
		var next := _next_open()
		_button(words.text("idle_requires") + " · " + names[next], next)
	elif need > 0:
		var extra := int(session.data.centre.capacity_per_level) * (int(session.data.centre.power_perk_multiplier) if session.state.power_rank else 1)
		_button(words.text("idle_grow") + "  ·  %d → %d" % [session.capacity(), session.capacity() + extra], "centre")
	elif enough:
		var key := "idle_grow" if central else ("idle_upgrade" if level else ("idle_first" if active == "bakery" else "idle_connect"))
		_charge = true
		_button(words.text(key), active)
	elif not details:
		_button(words.text("idle_look"), active)
	else:
		_note(words.text("idle_saving", {"n": Amount.short(deficit, words)}))


func _note(text: String) -> void:
	action.hide()
	summary.text = text
	summary.show()


func _button(text: String, destination: String) -> void:
	action.text = text
	action.accessibility_name = text + " · " + names[active]
	_route = destination
	action.show()


func _begin_action() -> void:
	_pressed_charge = _charge
	_pressed_route = _route


func _act() -> void:
	# Do not turn an inspection tap into a purchase as the balance crosses its price.
	if _pressed_route != _route or _pressed_charge != _charge:
		return
	if _charge:
		purchase.emit(active, mode)
	elif _route == "back":
		dismissed.emit()
	else:
		inspect.emit(_route)
