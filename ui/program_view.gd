extends VBoxContainer

signal selection(id: String, value: Variant)

const Paint = preload("res://ui/palette.gd")
const Words = preload("res://ui/words.gd")
const GridGame = preload("res://sim/grid_game.gd")
const Program = preload("res://sim/job_program.gd")
const DistrictMark = preload("res://ui/district_mark.gd")

var game: GridGame
var words: Words
var spec: Dictionary
var plan: Dictionary
var shared_start := 0
var shared_end := 0


func fill(model: GridGame, language: Words) -> void:
	game = model
	words = language
	spec = game.active_program()
	plan = game.state.ward.active.plan
	Paint.spacing(self, 8)
	var base := {"a": 0, "b": 0}
	for id in spec.base:
		base[spec.routes[id].to_lower()] += int(spec.base[id])
	_text(self, words.text("plan_base_load", base), Paint.LIGHT, 15)
	_text(self, words.text("plan_clock_paused"), Paint.MUTED, 14)
	var forecast := Program.forecast(spec, plan, game.generation())
	_summary(forecast)
	if spec.kind == "ferry":
		for task in spec.tasks:
			_offer(task)
	else:
		var columns := maxi(forecast.finish, int(spec.deadline))
		shared_end = columns
		for task in spec.tasks:
			var start: int = plan[task.id]
			shared_start = maxi(shared_start, start)
			shared_end = mini(shared_end, start + int(task.seconds))
		if shared_end > shared_start:
			_text(self, words.text("plan_overlap", {"start": shared_start, "end": shared_end}), Paint.LIGHT, 14)
		_ticks(columns)
		for task in spec.tasks:
			_machine(task, columns)


func _summary(forecast: Dictionary) -> void:
	var metrics := VBoxContainer.new()
	Paint.spacing(metrics, 2)
	var battery: Dictionary = game.state.ward.battery
	var left := maxi(0, int(battery.energy) - int(forecast.energy))
	var budget := words.text("plan_result_record", {"n": forecast.finish, "used": forecast.energy, "left": left})
	var summary := _text(metrics, words.text("plan_forecast") + " · " + budget, Paint.GOLD, 15)
	summary.name = "ForecastBudget"
	_text(metrics, words.text("plan_peak_storage", {"peak": forecast.peak, "stored": battery.energy}), Paint.LIGHT, 14)
	if spec.kind == "production":
		_text(metrics, words.text("plan_deadline", {"n": int(spec.deadline)}), Paint.MUTED, 13)
	if forecast.finish > int(spec.deadline):
		_text(metrics, words.text("plan_deadline_explicit", {"finish": forecast.finish, "limit": int(spec.deadline)}), Paint.RUST, 14)
	if forecast.energy > battery.energy:
		if spec.kind == "ferry":
			var mandatory := _ferry_required_energy()
			var after_offers := maxi(0, int(battery.energy) - (int(forecast.energy) - mandatory))
			var warning := _text(metrics, words.text("ferry_energy_short", {
				"have": after_offers, "need": mandatory, "missing": mandatory - after_offers
			}), Paint.RUST, 14)
			warning.name = "FerryShortfall"
		else:
			_text(metrics, words.text("plan_energy_short", {"n": forecast.energy - battery.energy}), Paint.RUST, 14)
	elif forecast.energy > 0 and battery.mode != "assist":
		_text(metrics, words.text("plan_support_needed"), Paint.RUST, 14)
	if not Program.ready(spec, game.state.ward.active):
		_text(metrics, words.text("ferry_side_needed"), Paint.GOLD, 14)
	add_child(Paint.panel(metrics, Paint.PANEL, 10, 7, Paint.PANEL_LINE))


func _offer(task: Dictionary) -> void:
	var row := HBoxContainer.new()
	Paint.spacing(row, 6)
	var mark := DistrictMark.new()
	mark.icon = task.id
	mark.custom_minimum_size = Vector2(39, 39)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	var copy := VBoxContainer.new()
	Paint.spacing(copy, 2)
	Paint.spread(copy)
	_text(copy, words.text(task.id), Paint.LIGHT, 17)
	var cost := int(task.power) * int(task.seconds)
	_text(copy, words.text("ferry_interval", {
		"start": int(task.start), "end": int(task.start + task.seconds), "power": int(task.power), "energy": cost
	}), Paint.MUTED, 13)
	if task.has("bonus"):
		var pay := GridGame.order_pay(int(task.bonus), game.state.profile.prestige)
		var remaining := int(game.catalog.data.battery.capacity) - cost - _ferry_required_energy()
		_text(copy, words.text("ferry_offer_value", {"pay": pay, "left": remaining}), Paint.LEAF, 13)
	else:
		_text(copy, words.text("ferry_required"), Paint.GOLD, 14)
	row.add_child(copy)
	if task.has("bonus"):
		var selected: bool = plan[task.id]
		var option := Paint.button(words.text("ferry_selected" if selected else "ferry_choose"),
			func() -> void: selection.emit(task.id, not selected), "accent" if selected else "quiet", 54)
		option.custom_minimum_size.x = 104
		option.name = "Offer_" + task.id
		option.accessibility_name = words.text(task.id) + " · " + option.text
		row.add_child(option)
	add_child(Paint.panel(row, Paint.PANEL, 10, 7, Paint.PANEL_LINE if task.has("bonus") else Paint.GOLD))


func _ferry_required_energy() -> int:
	var energy := 0
	for task in spec.tasks:
		if not task.has("bonus"):
			energy += int(task.power) * int(task.seconds)
	return energy


func _ticks(columns: int) -> void:
	var scale := HBoxContainer.new()
	Paint.spacing(scale, 3)
	for second in range(columns):
		var shared := second >= shared_start and second < shared_end
		var number := _text(scale, str(second), Paint.LIGHT if shared else Paint.MUTED, 12)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Paint.spread(number)
	add_child(scale)


func _machine(task: Dictionary, columns: int) -> void:
	var row := VBoxContainer.new()
	Paint.spacing(row, 4)
	_text(row, words.text("plan_machine", {"name": words.text(task.id), "power": int(task.power), "n": int(task.seconds)}), Paint.LIGHT, 15)
	var strip := HBoxContainer.new()
	Paint.spacing(strip, 3)
	var start: int = plan[task.id]
	for second in range(columns):
		var cell := PanelContainer.new()
		cell.custom_minimum_size.y = 11
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var working := second >= start and second < start + int(task.seconds)
		var shared := second >= shared_start and second < shared_end
		var fill := Paint.GOLD if working else Paint.PANEL_LINE
		if second >= int(spec.deadline):
			fill = Paint.RUST if working else Paint.NIGHT
		cell.add_theme_stylebox_override("panel", Paint.box(fill, 2, Paint.LIGHT if shared else fill, 2 if shared else 0))
		Paint.spread(cell)
		strip.add_child(cell)
	row.add_child(strip)
	var buttons := HBoxContainer.new()
	Paint.spacing(buttons, 5)
	for raw_slot in spec.starts:
		var slot := int(raw_slot)
		var button := Paint.button(words.text("plan_start_at", {"n": slot}),
			func() -> void: selection.emit(task.id, slot), "accent" if slot == start else "quiet", 50)
		button.name = "Start_%s_%d" % [task.id, slot]
		Paint.spread(button)
		buttons.add_child(button)
	row.add_child(buttons)
	add_child(row)


func _text(parent: Control, value: String, tone: Color, font_size: int) -> Label:
	var label := Paint.label(font_size, tone, font_size >= 15, true)
	label.text = value
	parent.add_child(label)
	return label
