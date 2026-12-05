extends RefCounted

const NIGHT := Color("#142721")
const PANEL := Color("#223a31")
const PANEL_LINE := Color("#3e594b")
const DARK := Color("#21352a")
const LIGHT := Color("#fff4d8")
const MUTED := Color("#bbcfbc")
const SUBTLE := Color("#4f6354")
const CREAM := Color("#f6ebce")
const CREAM_LINE := Color("#d6c8a4")
const GOLD := Color("#f7bd65")
const LEAF := Color("#a9d5a3")
const RUST := Color("#ffc3a1")

static var text_scale := 1.0
static var touch_size := 0
static var bold_font: FontVariation
static var button_styles := {}


static func box(fill: Color, radius: int = 14, edge: Color = Color.TRANSPARENT, stroke: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.border_color = edge
	style.set_border_width_all(stroke)
	return style


static func spacing(container: Container, amount: int) -> void:
	container.add_theme_constant_override("separation", amount)


static func margins(control: Control, x: int, y: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", x)
	margin.add_theme_constant_override("margin_right", x)
	margin.add_theme_constant_override("margin_top", y)
	margin.add_theme_constant_override("margin_bottom", y)
	margin.add_child(control)
	return margin


static func panel(control: Control, fill: Color, x: int = 14, y: int = 12, edge: Color = Color.TRANSPARENT) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", box(fill, 15, edge, 1 if edge.a > 0 else 0))
	card.add_child(margins(control, x, y))
	return card


static func label(pt: int, tone: Color = LIGHT, bold: bool = false, wrap: bool = false) -> Label:
	var item := Label.new()
	font_size(item, pt)
	item.add_theme_color_override("font_color", tone)
	if bold:
		if bold_font == null:
			bold_font = FontVariation.new()
			bold_font.base_font = ThemeDB.fallback_font
			bold_font.variation_embolden = 0.55
		item.add_theme_font_override("font", bold_font)
	if wrap:
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return item


static func button(title: String, pressed: Callable, kind: String = "quiet", height: int = 54) -> Button:
	var item := Button.new()
	item.mouse_filter = Control.MOUSE_FILTER_PASS
	item.text = title
	item.custom_minimum_size = Vector2(touch_size, maxi(height, touch_size))
	font_size(item, 17)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if pressed.is_valid():
		item.pressed.connect(pressed)
	button_style(item, kind)
	return item


static func button_style(button_control: Button, kind: String) -> void:
	if button_control.get_meta("button_appearance", "") == kind:
		return
	if not button_styles.has(kind):
		button_styles[kind] = _make_button_styles(kind)
	var style: Dictionary = button_styles[kind]
	for state in style.boxes:
		button_control.add_theme_stylebox_override(state, style.boxes[state])
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button_control.add_theme_color_override(key, style.ink)
	button_control.add_theme_color_override("font_disabled_color", Color("#b1bdb0"))
	button_control.set_meta("button_appearance", kind)


static func _make_button_styles(kind: String) -> Dictionary:
	var fill := PANEL
	var edge := PANEL_LINE
	var ink := LIGHT
	match kind:
		"accent":
			fill = GOLD
			edge = Color("#ffe09c")
			ink = Color("#302419")
		"light", "idle":
			fill = Color("#e6eed6")
			edge = Color("#afbca2")
			ink = DARK
		"online":
			fill = Color("#cce4b8")
			edge = Color("#90af83")
			ink = DARK
		"shed":
			fill = Color("#f5c8aa")
			edge = Color("#d39876")
			ink = DARK
		"off":
			fill = Color("#ece5d3")
			edge = Color("#c4bca9")
			ink = DARK
	var focus := Color("#e18d38") if ink == LIGHT else Color("#362437")
	return {"ink": ink, "boxes": {
		"normal": _button_box(fill, edge),
		"hover": _button_box(fill.lightened(0.10), edge.lightened(0.15)),
		"pressed": _button_box(fill.darkened(0.12), edge),
		"disabled": _button_box(Color("#33443c"), PANEL_LINE),
		"focus": box(Color.TRANSPARENT, 12, focus, 0 if OS.has_feature("mobile") else 3)
	}}


static func font_size(item: Control, points: int) -> void:
	item.set_meta("base_font_size", points)
	item.add_theme_font_size_override("font_size", roundi(points * text_scale))


static func resize_text(node: Node) -> void:
	if node is Control and node.has_meta("base_font_size"):
		font_size(node, node.get_meta("base_font_size"))
	for child in node.get_children():
		resize_text(child)


static func focus_order(controls: Array[BaseButton]) -> void:
	for index in range(controls.size()):
		var button := controls[index]
		button.focus_next = button.get_path_to(controls[(index + 1) % controls.size()])
		button.focus_previous = button.get_path_to(controls[posmod(index - 1, controls.size())])


static func focusable(root: Control) -> Array[BaseButton]:
	var buttons: Array[BaseButton] = []
	for child in root.get_children():
		if child is BaseButton and child.visible and not child.disabled:
			buttons.append(child)
		elif child is Control and child.visible:
			buttons.append_array(focusable(child))
	return buttons


static func _button_box(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := box(fill, 12, edge, 1)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


static func spread(control: Control) -> void:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL


static func gap(height: float = 0.0) -> Control:
	var space := Control.new()
	space.custom_minimum_size.y = height
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return space
