extends Control
## The illustration and its hit targets share one coordinate system.
## Visual time never feeds back into production.
signal selected(id: String)

const Street = preload("res://ui/idle_street.gd")
const Building = preload("res://ui/idle_building.gd")
const Style = preload("res://ui/idle_style.gd")
const Paint = preload("res://ui/palette.gd")
const Session = preload("res://sim/idle_session.gd")
const Words = preload("res://ui/words.gd")
const FRAME := Vector2(480, 600)

var world := Control.new()
var street := Street.new()
var plots := {}
var pointer: Panel
var centre := Button.new()
var _float: Tween


func _init() -> void:
	clip_contents = true
	add_child(world)
	world.size = FRAME
	world.add_child(street)
	street.size = FRAME
	world.add_child(centre)
	centre.name = "Centre"
	centre.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	centre.pressed.connect(selected.emit.bind("centre"))
	Style.place(centre, 219, 255, 42, 76)
	for state in ["normal", "pressed", "hover"]:
		centre.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	centre.add_theme_stylebox_override("focus", Paint.box(Color.TRANSPARENT, 12, Style.PAPER, 2))
	resized.connect(func(): world.scale = size / FRAME)


func _add_plot(id: String, index: int) -> void:
	var area := Button.new()
	area.name = id
	area.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	area.pressed.connect(selected.emit.bind(id))
	for state in ["normal", "pressed", "hover"]:
		area.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	area.add_theme_stylebox_override("focus", Paint.box(Color.TRANSPARENT, 16, Style.PAPER, 0 if OS.has_feature("mobile") else 2))
	world.add_child(area)
	Style.place(area, 31 + 230 * (index % 2), 48 + 172 * floori(index / 2.0), 188, 150)
	var art := Building.new()
	area.add_child(art)
	Style.place(art, 0, 0, 188, 122)
	art.pivot_offset = Vector2(94, 116)
	var tag := Style.plate(area, Style.INK, 16)
	var title := Style.label(tag, "", 16, Style.PAPER, true, HORIZONTAL_ALIGNMENT_CENTER)
	var chip := Style.plate(tag, Style.GOLD, 12)
	var number := Style.label(chip, "", 15, Style.INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	var lock := Style.mark(tag, "lock", Style.DIM)
	var bolt := Style.mark(tag, "bolt")
	plots[id] = {"area": area, "art": art, "tag": tag, "title": title, "chip": chip, "number": number, "lock": lock, "bolt": bolt}


func present(session: Session, words: Words, names: Dictionary, theme: String, district: String, ids: Array, goal: String) -> void:
	var still: bool = session.state.settings.reduced_motion
	street.present(ids.map(session.stage), still, theme, district, session.state.centre)
	centre.accessibility_name = words.text("idle_centre")
	for key in plots:
		if key not in ids and plots[key].area.visible:
			plots[key].area.hide()
			plots[key].art.present(key, session.stage(key), session.level(key) > 0, true, words.language)
	for i in ids.size():
		var id: String = ids[i]
		if not plots.has(id):
			_add_plot(id, i)
		var plot: Dictionary = plots[id]
		var level := session.level(id)
		var lit := level > 0
		var locked := not session.unlocked(id)
		plot.area.show()
		plot.art.present(id, session.stage(id), lit, still, words.language)
		var edge := Style.GOLD if id == goal else (Style.EDGE if not lit else Style.MINT)
		var border := Paint.box(Style.INK, 16, edge, 2 if id == goal else 1)
		border.shadow_size = 2
		border.shadow_offset = Vector2(0, 2)
		border.shadow_color = Color("#0c123a80")
		plot.tag.add_theme_stylebox_override("panel", border)
		var text_width := Paint.bold_font.get_string_size(names[id], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(16 * Paint.text_scale)).x
		var chip_width := 24 if level < 10 else (34 if level < 100 else 43)
		var width := clampf(text_width + 30.0 + chip_width, 112.0, 204.0)
		Style.place(plot.tag, 94 - width / 2, 117, width, 32)
		Style.place(plot.title, 10 if lit else 32, 0, width - 20 - chip_width, 32)
		Style.fit(plot.title, names[id])
		plot.area.accessibility_name = names[id] + (" · " + words.text("idle_level", {"n": level}) if lit else "")
		plot.chip.visible = lit
		plot.lock.visible = locked
		plot.bolt.visible = not lit and not locked
		Style.place(plot.lock, 9, 5, 22, 22)
		Style.place(plot.bolt, 9, 5, 22, 22)
		Style.place(plot.chip, width - chip_width - 5, 4, chip_width, 24)
		plot.chip.add_theme_stylebox_override("panel", Paint.box(Style.GOLD if id == goal else Style.MINT, 12))
		Style.place(plot.number, 0, -1, chip_width, 26)
		Style.fit(plot.number, str(level))
	_pointer(goal if goal in ids or goal == "centre" else "", still)


func _pointer(goal: String, still: bool) -> void:
	if not pointer:
		pointer = Style.plate(world, Style.GOLD, 18, Style.INK, 2)
		Style.place(Style.mark(pointer, "bolt", Style.INK), 6, 5, 24, 24)
	if _float:
		_float.kill()
	pointer.visible = goal != ""
	if not pointer.visible:
		return
	var origin: Vector2 = Vector2(222, 219) if goal == "centre" else plots[goal].area.position + Vector2(76, -24)
	Style.place(pointer, origin.x, origin.y, 36, 36)
	if not still:
		_float = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		_float.tween_property(pointer, "position:y", origin.y - 6, 0.85)
		_float.tween_property(pointer, "position:y", origin.y, 0.85)


func celebrate(id: String, increase: String) -> void:
	var plot: Dictionary = plots[id]
	var art: Control = plot.art
	var pulse := create_tween().set_trans(Tween.TRANS_QUAD)
	pulse.tween_property(art, "scale", Vector2(1.065, 1.065), 0.14)
	pulse.tween_property(art, "scale", Vector2.ONE, 0.24)
	var pop := Style.plate(world, Style.INK, 18, Style.MINT, 2)
	var origin: Vector2 = plot.area.position + Vector2(21, 9)
	Style.place(pop, origin.x, origin.y, 146, 36)
	var amount := Style.label(pop, "", 17, Style.MINT, true, HORIZONTAL_ALIGNMENT_CENTER)
	Style.place(amount, 0, 0, 146, 36)
	Style.fit(amount, increase)
	var tween := pop.create_tween()
	tween.tween_property(pop, "position:y", origin.y - 30, 0.8)
	tween.tween_property(pop, "modulate:a", 0.0, 0.35)
	tween.tween_callback(pop.queue_free)
