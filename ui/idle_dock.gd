extends Panel
## A direct action for the current recommendation, or details for a tapped plot.
signal inspect(id: String)
signal purchase(id: String)
signal dismissed

const Style = preload("res://ui/idle_style.gd")
const Paint = preload("res://ui/palette.gd")
const Session = preload("res://sim/idle_session.gd")
const Words = preload("res://ui/words.gd")

var session: Session
var words: Words
var names: Dictionary
var active := ""
var details := false
var action: Button
var close: Button
var heading: Label
var title: Label
var increase: Label
var funds: Label
var eta: Label
var track: Panel
var progress: Panel
var summary: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Paint.box(Style.INK, 0))
	heading = Style.label(self, "", 15, Style.GOLD, true)
	title = Style.label(self, "", 22, Style.PAPER, true)
	increase = Style.label(self, "", 19, Style.MINT, true, HORIZONTAL_ALIGNMENT_RIGHT)
	funds = Style.label(self, "", 16, Style.DIM)
	eta = Style.label(self, "", 16, Style.PAPER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	track = Style.plate(self, Style.SLATE, 3)
	progress = Style.plate(track, Style.GOLD, 3)
	summary = Style.label(self, "", 17, Style.DIM)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action = Style.button(self, "Action", "", _act, true, 20)
	close = Style.button(self, "CloseCard", "", dismissed.emit)
	Style.place(Style.mark(close, "close", Style.PAPER), 11, 11, 26, 26)


func present(selection: String) -> void:
	details = not selection.is_empty()
	active = selection if details else session.target()
	var complete := active.is_empty()
	var level := session.level(active) if not complete else 0
	var full := complete or level == session.max_level(active)
	var locked := not complete and not session.unlocked(active)
	var width := size.x - 40
	var tall := session.state.settings.large_text as bool
	var gap := 6 if tall else 0
	var row := 66 + gap * 2
	close.visible = details
	close.accessibility_name = words.text("close")
	Style.place(close, size.x - 66, 12, 48, 48)
	Style.place(heading, 20, 7, width - 58, 23 + gap)
	Style.place(title, 20, 29 + gap, width, 33 + gap)
	Style.place(increase, 20, 29 + gap, width, 32 + gap)
	increase.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if details else HORIZONTAL_ALIGNMENT_RIGHT
	Style.place(funds, 20, row, width, 24 + gap)
	Style.place(eta, 20 + width * 0.61, row, width * 0.39, 24 + gap)
	Style.place(track, 20, row + 30 + gap, width, 5)
	Style.place(action, 20, size.y - 66 - gap, width, 51 + gap)
	increase.visible = not complete
	title.visible = not details
	Paint.font_size(heading, 18 if details else 15)
	summary.visible = complete
	funds.visible = not full
	track.visible = not full and not locked and session.price(active) > 0
	eta.visible = false
	action.visible = not complete
	Style.place(summary, 20, size.y - 70 - gap, width, 62 + gap)
	if complete:
		heading.text = words.text("cinar")
		Style.fit(title, words.text("idle_finished"))
		Style.place(summary, 20, row, width, size.y - row - 8)
		summary.text = words.text("idle_all")
		return
	var stage := words.text("idle_level", {"n": level + 1}) if level > 0 else words.text("idle_new")
	if active == "bakery" and not level:
		stage = words.text("idle_start")
	if full:
		stage = words.text("idle_max")
	var unit := words.text("idle_second")
	if details:
		var steps := stage if full or not level else words.text("idle_level", {"n": level}) + "  →  " + str(level + 1)
		Style.fit(heading, names[active] + "  ·  " + steps)
		var change := str(session.income(active)) + unit
		if not full:
			change += "   →   " + str(session.next_income(active)) + unit
		Style.fit(increase, words.text("idle_rate") + "    " + change)
	else:
		heading.text = words.text("idle_goal")
		increase.text = "+" + str(session.next_income(active) - session.income(active)) + unit
		title.size.x = width - increase.get_theme_font("font").get_string_size(increase.text, HORIZONTAL_ALIGNMENT_LEFT, -1, increase.get_theme_font_size("font_size")).x - 12
		Style.fit(title, names[active] + "  ·  " + stage)
	if locked:
		Style.fit(funds, _cost_line(session.price(active), session.state.balance))
		summary.text = words.text("idle_prereq")
		summary.visible = true
		action.hide()
		return
	if full:
		action.text = words.text("idle_back")
		action.accessibility_name = action.text
		return
	refresh()


func refresh() -> void:
	if not track or active == "" or not session.unlocked(active) or session.level(active) == session.max_level(active):
		return
	var cost := session.price(active)
	var cash: int = session.state.balance
	var remaining := maxi(cost - cash, 0)
	eta.visible = remaining > 0
	var width := size.x - 40
	if remaining > 0:
		var seconds := ceili(float(remaining) / maxi(1, session.rate()))
		Style.fit(eta, words.text("idle_wait", {"n": seconds}))
		width *= 0.60
	funds.size.x = width
	Style.fit(funds, _cost_line(cost, cash))
	if cost > 0:
		Style.place(progress, 0, 0, track.size.x * minf(1.0, float(cash) / cost), 5)
		progress.visible = cash > 0
	var key := "idle_upgrade" if session.level(active) else ("idle_first" if active == "bakery" else "idle_connect")
	summary.visible = remaining > 0 and details
	action.visible = not summary.visible
	if summary.visible:
		summary.text = words.text("idle_left", {"n": amount(remaining, words.language)})
	elif remaining > 0:
		key = "idle_look"
	action.text = words.text(key)
	action.accessibility_name = action.text + " · " + names[active]


func _cost_line(cost: int, cash: int) -> String:
	var price := amount(cost, words.language) if cost else words.text("idle_free")
	return "%s  %s    ·    %s  %s" % [words.text("idle_cost"), price, words.text("idle_cash"), amount(cash, words.language)]


func _act() -> void:
	if session.can_buy(active):
		purchase.emit(active)
	elif details:
		dismissed.emit()
	else:
		inspect.emit(active)


static func amount(value: int, language: String) -> String:
	var whole := str(value)
	var separator := "." if language == "tr" else ","
	for index in range(whole.length() - 3, 0, -3):
		whole = whole.insert(index, separator)
	return whole
