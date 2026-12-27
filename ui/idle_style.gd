extends RefCounted

const Paint = preload("res://ui/palette.gd")
const INK := Color("#12213c")
const BASE := Color("#182c4b")
const SLATE := Color("#263f62")
const EDGE := Color("#496387")
const PAPER := Color("#fff5da")
const DIM := Color("#c0d5e9")
const GOLD := Color("#ffcf60")
const MINT := Color("#79e9c4")


static func place(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.position = Vector2(x, y).round()
	node.size = Vector2(w, h).round()


static func plate(parent: Control, fill: Color, radius := 0, edge := Color.TRANSPARENT, stroke := 0) -> Panel:
	var plate_box := Panel.new()
	plate_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_box.add_theme_stylebox_override("panel", Paint.box(fill, radius, edge, stroke))
	parent.add_child(plate_box)
	return plate_box


static func label(parent: Control, title: String, pt: int, tone := PAPER, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var item := Paint.label(pt, tone, bold)
	item.text = title
	item.horizontal_alignment = align
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.clip_text = true
	parent.add_child(item)
	return item


# Keep single-line amounts and place names legible inside the available width.
static func fit(item: Label, title: String) -> void:
	item.text = title
	var pt := roundi(item.get_meta("base_font_size") * Paint.text_scale)
	var font := item.get_theme_font("font")
	while pt > 13 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x > item.size.x - 2:
		pt -= 1
	item.add_theme_font_size_override("font_size", pt)


static func fit_button(item: Button, title: String) -> void:
	item.text = title
	var pt := roundi(item.get_meta("base_font_size") * Paint.text_scale)
	var font := item.get_theme_font("font")
	var width := maxf(item.size.x, item.custom_minimum_size.x) - 10
	while pt > 12 and font.get_multiline_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x > width:
		pt -= 1
	item.add_theme_font_size_override("font_size", pt)


static func button(parent: Control, id: String, title: String, action: Callable, accent := false, pt := 18) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.text = title
	btn.clip_text = true
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(action)
	Paint.font_size(btn, pt)
	if Paint.bold_font:
		btn.add_theme_font_override("font", Paint.bold_font)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var color := GOLD if accent else SLATE
		if state == "pressed":
			color = color.darkened(0.12)
		if state == "hover":
			color = color.lightened(0.09)
		if state == "disabled":
			color = SLATE
		var style := Paint.box(color, 15, color.lightened(0.18), 1)
		if accent and state != "pressed":
			style.shadow_size = 1
			style.shadow_offset = Vector2(0, 3)
			style.shadow_color = Color("#ba7336")
		btn.add_theme_stylebox_override(state, style)
	for suffix in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		btn.add_theme_color_override("font" + suffix + "_color", INK if accent else PAPER)
	btn.add_theme_stylebox_override("focus", Paint.box(Color.TRANSPARENT, 15, Color.WHITE, 0 if OS.has_feature("mobile") else 2))
	parent.add_child(btn)
	return btn


static func mark(parent: Control, kind: String, tone := GOLD) -> Control:
	var icon := Emblem.new()
	icon.kind = kind
	icon.tone = tone
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


class Emblem extends Control:
	var kind: String
	var tone: Color

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0, size / 32.0)
		var mid := Vector2(16, 16)
		match kind:
			"coin":
				draw_circle(Vector2(16, 18), 14, Color("#a35f35"), true, -1, true)
				draw_circle(mid, 14, tone, true, -1, true)
				draw_circle(mid, 11, Color("#db832e"), false, 1.7, true)
				draw_arc(mid, 12, 3.5, 5.1, 12, Color("#fff4ae"), 2.0, true)
				draw_set_transform(size * (5.0 / 32.0), 0, size * (0.7 / 32.0))
				_bolt(Color("#965121"))
			"bolt":
				_bolt(tone)
			"rate":
				draw_polyline(PackedVector2Array([Vector2(3, 23), Vector2(11, 14), Vector2(17, 19), Vector2(29, 6)]), tone, 3.8, true)
				draw_polyline(PackedVector2Array([Vector2(18, 6), Vector2(29, 6), Vector2(29, 17)]), tone, 3.8, true)
			"pin":
				draw_circle(Vector2(16, 12), 10, tone, true, -1, true)
				draw_colored_polygon(PackedVector2Array([Vector2(7, 17), Vector2(16, 30), Vector2(25, 17)]), tone)
				draw_circle(Vector2(16, 12), 4, INK, true, -1, true)
			"lock":
				draw_arc(Vector2(16, 14), 7, PI, TAU, 16, tone, 3, true)
				draw_rect(Rect2(6, 13, 20, 14), tone)
				draw_circle(Vector2(16, 19), 2.4, INK)
			"settings":
				for i in 8:
					var ray := Vector2.from_angle(PI * i / 4.0)
					draw_line(mid + ray * 9, mid + ray * 14, tone, 4.6, true)
				draw_circle(mid, 9.5, tone, false, 4, true)
				draw_circle(mid, 3, tone, true, -1, true)
			"close":
				draw_line(Vector2(7, 7), Vector2(25, 25), tone, 3, true)
				draw_line(Vector2(7, 25), Vector2(25, 7), tone, 3, true)

	func _bolt(color: Color) -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(16, 2), Vector2(6, 19), Vector2(15, 19), Vector2(12, 31), Vector2(27, 12), Vector2(18, 12), Vector2(23, 2)]), color)
