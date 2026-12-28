extends Control
## Local neighbourhood artwork. All clocks here are purely decorative.

const FRAME := Vector2(188, 122)
const INK := Color("#142541")
const NAVY := Color("#293959")
const PLUM := Color("#633657")
const WOOD := Color("#9d4c40")
const TILE := Color("#db553b")
const CORAL := Color("#ff8950")
const GOLD := Color("#ffbe46")
const SUN := Color("#ffe691")
const CREAM := Color("#fff4cf")
const TEAL := Color("#278483")
const JADE := Color("#5cc49c")
const LEAF := Color("#a6d980")
const BLUE := Color("#6994c5")
const GLASS := Color("#46628c")
const BONE := Color("#b4d2e1")
const SHADOW := Color("#14254170")
const PAYMENT_SECONDS := 0.65
const CORE_SCALES := [0.76, 0.76, 0.84, 0.88, 0.91]

var _building := ""
var _stage := 0
var _lit := false
var _english := false
var _time := 0.0
var _update_in := 0.0
var _scale := Vector2.ONE
var _origin := Vector2.ZERO
var _paper: CanvasItem = self
var _yard := Node2D.new()
var _payment := 0.0
var _body := Node2D.new()
var _cache: SubViewport
var detailed := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_yard.draw.connect(_draw_yard)
	_body.draw.connect(_draw_body)
	for layer in [_yard, _body]:
		layer.show_behind_parent = true
		add_child(layer)
		resized.connect(layer.queue_redraw)
	set_process(false)


# Rasterize the vector lot at double resolution. At city scale keep the
# buildings still between stage changes, animating only real payouts on top.
func cache_art(index: int) -> void:
	_cache = SubViewport.new()
	_cache.size = Vector2i(416, 284)
	_cache.transparent_bg = true
	_cache.disable_3d = true
	_cache.gui_disable_input = true
	_cache.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_cache)
	for layer in [_yard, _body]:
		layer.reparent(_cache, false)
		layer.scale = Vector2(2, 2)
		layer.position = Vector2(20, 20)
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = _cache.get_texture()
	sprite.position = Vector2(-10, -10)
	sprite.scale = Vector2(0.5, 0.5)
	sprite.show_behind_parent = true
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	sprite.material = blend
	add_child(sprite)
	_update_in = float(index % 6) / 60.0


func _update_body() -> void:
	_body.queue_redraw()
	if _cache:
		_cache.render_target_update_mode = SubViewport.UPDATE_ONCE


func present(id: String, stage: int, lit: bool, still: bool, language: String) -> void:
	var moving := lit and not still
	var english := language.to_lower().begins_with("en")
	var level := clampi(stage, 1, 4) if lit else 0
	if _building == id and _stage == level and _english == english and is_processing() == moving:
		return
	_building = id
	_stage = level
	_lit = lit
	_english = english
	set_process(moving)
	if not moving:
		_time = 0.0
		_payment = 0.0
	_yard.queue_redraw()
	_update_body()
	queue_redraw()


func payout() -> void:
	if _lit and is_processing() and is_visible_in_tree():
		_payment = PAYMENT_SECONDS
		queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_payment = 0.0
		return
	_time += delta
	if _payment > 0.0:
		_payment = maxf(_payment - delta, 0.0)
		queue_redraw()
	if detailed:
		_update_in -= delta
		if _update_in <= 0.0:
			_update_in = maxf(_update_in + 0.1, 0.0)
			_update_body()


func _layer(factor := 1.0) -> void:
	var pixel := size / FRAME
	_scale = pixel * factor
	# Grow around the foot of the building without shifting the tap target.
	_origin = Vector2(94, 114) * pixel * (1.0 - factor)
	_paper.draw_set_transform(_origin, 0.0, _scale)


func _draw_yard() -> void:
	_paper = _yard
	_layer()
	var span := 63 + maxi(0, _stage - 1) * 9
	_oval(95, 112, span, 8, Color("#0d1b385c"))
	_oval(94, 113, span - 10, 5, SHADOW)
	if _lit:
		_oval(94, 111, span - 3, 9, Color("#ffd0652c"))
	if _stage >= 2:
		_extensions()
	_paper = self


func _draw_body() -> void:
	_paper = _body
	_layer(CORE_SCALES[_stage])
	match _building:
		"bakery": _bakery()
		"apartment": _apartment()
		"grocery": _grocery()
		"tea": _tea_garden()
		"workshop": _workshop()
		"tram": _station()
		"greengrocer": _greengrocer()
		"florist": _florist()
		"restaurant": _restaurant()
		"market_depot": _market_depot()
		"bazaar": _bazaar()
		"square": _square()
		"fishmonger": _fishmonger()
		"cold_storage": _cold_storage()
		"dock_office": _dock_office()
		"warehouse": _warehouse()
		"crane": _crane()
		"ferry": _ferry()
		"garage": _garage()
		"textile": _textile()
		"press": _press()
		"heat_oven": _heat_oven()
		"assembly": _assembly()
		"factory": _factory()
	_paper = self


func _draw() -> void:
	if _payment > 0.0:
		_paper = self
		_layer(CORE_SCALES[_stage])
		_payout_detail()


# A delivered item, lifted load or working tool is tied to a settled cycle.
# No balance changes, additional timers or queue of missed cycles live here.
func _payout_detail() -> void:
	var progress := 1.0 - _payment / PAYMENT_SECONDS
	var pulse := sin(PI * progress)
	var x := 129.0 + 8.0 * progress
	var y := 60.0 - 30.0 * progress
	var radius := pulse * 8.0
	if radius < 0.6:
		return
	_glow(x, y, 23.0 * pulse)
	match _building:
		"bakery":
			_bread(x, y, radius)
		"apartment", "dock_office", "square":
			for i in 3:
				var offset := (i - 1) * 11.0
				_line(x+offset, y-radius, x+offset, y+radius, GOLD, 3)
				_line(x+offset-radius*0.6, y, x+offset+radius*0.6, y, CREAM, 2)
		"tea", "restaurant":
			_oval(x, y+radius*0.7, radius*1.7, radius*0.35, CREAM)
			_poly([x-radius,y-radius, x+radius,y-radius, x+radius*0.6,y+radius*0.5,
					x-radius*0.6,y+radius*0.5], TILE, 1.6)
			_line(x-radius, y-radius, x+radius, y-radius, SUN, 2.4)
		"tram", "ferry":
			for i in 3:
				_disc(x+i*6, y-i*5, radius*(1.0 - 0.23*i), Color("#fff7dba6"))
		"grocery", "greengrocer", "bazaar":
			_disc(x, y, radius, CORAL if _building == "grocery" else GOLD, 1.5)
			_oval(x+radius*0.6, y-radius, radius*0.8, radius*0.33, LEAF)
		"florist":
			_flower(x, y, radius*1.5, Color("#fb96b8"))
		"fishmonger":
			_fish(x, y, radius)
		"warehouse", "market_depot", "crane", "assembly":
			_box(x-radius, y-radius, radius*2, radius*2, CORAL, 1.7)
			_line(x-radius, y-radius, x+radius, y+radius, SUN, 2)
			_line(x-radius, y+radius, x+radius, y-radius, SUN, 2)
		"heat_oven", "press":
			for i in 5:
				var ray := Vector2.from_angle(PI + i * TAU/8 + progress*0.35)
				_line(x+ray.x*radius, y+ray.y*radius, x+ray.x*radius*2, y+ray.y*radius*2, GOLD, 2.7)
		"textile":
			for i in 3:
				_box(x-radius+i*5, y-radius, radius*0.72, radius*2, [JADE, CORAL, GOLD][i], 1.4)
		_:
			_gear(x, y, radius*1.55, _time * 5, BONE if _building == "cold_storage" else GOLD)


# Back lots expand across the block first, then upward. Keep this geometry in
# the original (unscaled) frame so that party walls always meet the main shop.
func _extensions() -> void:
	match _building:
		"bakery":
			if _stage == 4:
				_gallery(39, 18, 98, WOOD, TILE)
			_stand(11, 61, TILE)
			_bread(25, 86, 5)
			if _stage >= 3:
				_chimney(164, 24, 52)
				_disc(151, 77, 29, TILE, 2)
				_box(132, 74, 48, 36, WOOD, 2)
				_disc(163, 83, 12, INK)
				_disc(163, 85, 8, CORAL)
				_disc(163, 87, 5, SUN)
				_box(146, 91, 37, 6, BONE, 1.4)
		"apartment":
			if _stage == 4:
				_residence(7, 34, WOOD, TILE)
				_residence(138, 20, TILE, TEAL)
			elif _stage == 3:
				_residence(138, 44, TILE, TEAL)
			_gallery(12, 76, 48, WOOD, TILE)
			_pot(22, 111, true)
		"grocery":
			if _stage == 4:
				_gallery(28, 22, 127, TEAL, JADE)
			_stand(134, 60, TEAL)
			_produce(163, 99, LEAF)
			if _stage >= 3:
				_box(9, 48, 41, 63, TILE, 2)
				_box(12, 52, 33, 10, CREAM, 1.5)
				_box(13, 65, 32, 40, NAVY, 2)
				for i in 3:
					for j in 4:
						_box(15+j*7, 68+i*12, 5, 8, [JADE, CORAL, GOLD][i])
					_line(13, 77+i*12, 44, 77+i*12, BONE)
		"tea":
			if _stage == 4:
				_tree(27, 31)
				_tree(159, 28)
				_garland(27, 21, 132, 12, 14)
			if _stage >= 3:
				_pavilion(134, 44, JADE, false)
			_pavilion(6, 57, CORAL, _stage == 2)
		"workshop":
			if _stage == 4:
				_gantry(13, 15, 162)
			_tank(166, 46, TEAL)
			if _stage >= 3:
				_box(10, 45, 51, 64, WOOD, 2)
				_box(6, 42, 57, 7, BONE, 2)
				_window(15, 53, 25, 21)
				_gear(25, 91, 14, 0.3, GOLD)
		"tram":
			if _stage == 4:
				_vault(31, 10, 120)
			_gallery(5, 56, 45, TEAL, TILE)
			if _stage >= 3:
				_residence(139, 41, WOOD, TILE)
				_disc(162, 51, 13, INK)
				_disc(162, 51, 11, CREAM)
				_line(162, 51, 162, 42, INK, 2)
				_line(162, 51, 170, 53, INK, 2)
		"greengrocer":
			if _stage == 4:
				_vault(21, 9, 143)
			_stand(9, 53, JADE)
			_produce(25, 91, GOLD)
			if _stage >= 3:
				_stand(133, 44, TEAL)
				_produce(163, 86, CORAL)
				_produce(163, 104, LEAF)
		"florist":
			if _stage == 4:
				_vault(34, 9, 117)
			for i in (2 if _stage >= 3 else 1):
				var x := 157 if i else 28
				var y := 25 if i else 43
				_vault(x-22, y, 44)
				for j in 3:
					_line(x, 101, x-10+j*10, y+37-j*6, LEAF, 3)
					_flower(x-10+j*10, y+37-j*6, 7, [CORAL, SUN, Color("#ff83ac")][j])
		"restaurant":
			if _stage == 4:
				_gallery(26, 20, 130, WOOD, TILE)
			if _stage >= 3:
				_chimney(165, 25, 50)
				_stand(133, 46, TILE)
				_customer(168, 95, false, TEAL)
			_pavilion(5, 52, GOLD)
		"market_depot":
			if _stage == 4:
				_gantry(11, 11, 166)
			_gallery(135, 52, 45, TEAL, CORAL)
			if _stage >= 3:
				_container(28, 111, TILE)
				_container(28, 91, GOLD)
				_container(28, 71, TEAL)
		"bazaar":
			if _stage >= 3:
				for x in [20, 167]:
					var y := 33 if _stage == 4 else 50
					_box(x-12, y, 24, 107-y, GOLD, 2)
					_window(x-7, y+6, 14, 72-y)
					_box(x-15, y-2, 30, 6, WOOD, 2)
					_dome(x, y-3, 14, TEAL)
					_box(x-14, 83, 28, 6, CORAL, 1.8)
					_bulb(x, 96)
		"square":
			for i in (2 if _stage >= 3 else 1):
				var x := 115 if i else 6
				if _stage == 4:
					_dome(x+33, 42, 24, TEAL)
					_gallery(x, 40, 67, WOOD, GOLD)
				_gallery(x, 68, 67, WOOD, TILE)
				_awning(x, 62, 67, JADE, 7)
		_:
			_dock_and_industry()


func _gallery(x: int, y: int, w: int, wall: Color, roof: Color) -> void:
	_box(x, y, w, 109-y, wall, 2)
	_poly([x-3,y, x+7,y-12, x+w-7,y-12, x+w+3,y], roof, 2)
	_box(x-3, y-1, w+6, 5, roof.lightened(0.28), 1.5)
	_box(x+1, y+4, w-2, 4, SHADOW)
	for j in range(x+5, x+w-13, 16):
		_window(j, y+8, 12, 18)
	_box(x-1, y+26, w+2, 4, CORAL, 1.4)
	_box(x, 104, w, 5, NAVY)


func _residence(x: int, y: int, wall: Color, roof: Color) -> void:
	_gallery(x, y, 42, wall, roof)
	for j in range(y+33, 93, 24):
		_window(x+4, j, 14, 16)
		_window(x+23, j, 14, 16)
		_box(x-1, j+14, 44, 5, BONE, 1.5)
		for i in 7:
			_line(x+i*6+2, j+10, x+i*6+2, j+14, INK)
		_line(x, j+10, x+42, j+10, TEAL, 2)


func _stand(x: int, y: int, fabric: Color) -> void:
	_box(x+4, y+4, 39, 105-y, WOOD, 2)
	_box(x+7, y+8, 33, 86-y, PLUM, 2)
	_lanterns(x+12, y+17)
	_box(x+1, 89, 45, 7, GOLD, 1.6)
	_box(x+6, 97, 36, 9, fabric, 1)
	_awning(x, y, 47, fabric, 5)


func _lanterns(x: int, y: int) -> void:
	for i in 3:
		_bulb(x+i*11, y, 2.4)


func _pavilion(x: int, y: int, fabric: Color, diner := true) -> void:
	for dx in [5, 42]:
		_box(x+dx, y, 4, 107-y, WOOD, 1.5)
	_poly([x,y+7, x+23,y-11, x+48,y+7], fabric, 2)
	_lanterns(x+12, y+17)
	_awning(x, y, 48, fabric, 5)
	if diner:
		_tea_table(x+21, 104, 1)


func _tree(x: int, y: int) -> void:
	_box(x-3, y, 6, 104-y, WOOD, 2)
	for i in 3:
		var h := y + (7 if i != 1 else -6)
		_disc(x-12+i*12, h, 14, TEAL, 1.8)
		_disc(x-13+i*12, h-3, 10, JADE)
		_disc(x-16+i*12, h-7, 5, LEAF)


func _vault(x: int, y: int, w: int) -> void:
	_box(x, y+13, w, 92-y, TEAL, 2)
	_poly([x-1,y+14, x+10,y, x+w-10,y, x+w+1,y+14], JADE, 2)
	_box(x-1, y+13, w+2, 5, BONE, 1.5)
	for j in range(x+4, x+w-11, 12):
		_line(j, y+13, j+4, y, TEAL, 2)
		_box(j, y+19, 10, 80-y, GLASS, 1)
		_line(j+1, y+27, j+9, y+20, BONE, 1.7)
		_line(j+1, y+36, j+9, y+29, BLUE, 2.5)
	_box(x-1, y+40, w+2, 4, BONE, 1.5)


func _dock_and_industry() -> void:
	match _building:
		"fishmonger":
			if _stage == 4:
				_gallery(30, 20, 118, GLASS, TEAL)
			_stand(133, 57, BLUE)
			_fish(163, 84, 5)
			if _stage >= 3:
				_box(11, 35, 5, 74, WOOD, 1.5)
				_poly([16,39, 51,70, 16,73], CREAM, 2)
				_poly([16,40, 33,55, 16,56], TILE)
				_bulb(14, 34)
				_crate(21, 109)
				_fish(24, 93, 6)
		"cold_storage":
			_tank(164, 42, BLUE)
			if _stage >= 3:
				_tank(23, 26, BONE)
			if _stage == 4:
				for x in [38, 133]:
					_box(x-18, 6, 36, 36, BLUE, 2)
					_disc(x, 24, 15, TEAL, 2)
					_gear(x, 24, 12, 0.0, BONE)
					_bulb(x-15, 8, 2)
		"dock_office":
			if _stage == 4:
				_gallery(15, 23, 79, GLASS, TILE)
				_line(159, 44, 159, 11, INK, 3)
				_poly([159,11, 181,16, 159,23], CORAL, 1.5)
				_garland(126, 22, 33, 13, 6)
			if _stage >= 3:
				_residence(138, 46, TEAL, BLUE)
				_container(28, 109, GOLD)
				_container(28, 89, TEAL)
			else:
				_gallery(128, 69, 51, TEAL, BLUE)
		"warehouse":
			if _stage == 4:
				_gantry(10, 7, 169)
			_container(28, 108, TEAL)
			_container(28, 88, GOLD)
			if _stage >= 3:
				for i in 4:
					_container(160, 108 - i*20, [BLUE, CORAL, TEAL, TILE][i])
				_container(28, 68, BLUE)
		"crane":
			if _stage >= 3:
				_gallery(122, 74, 57, BLUE, TEAL)
			if _stage == 4:
				_gantry(9, 8, 171)
				_line(97, 20, 97, 53, BONE, 2.5)
				_line(97, 53, 74, 67, BONE, 2)
				_line(97, 53, 117, 67, BONE, 2)
				_container(96, 85, JADE)
		"garage":
			if _stage == 4:
				_gallery(14, 17, 157, TILE, BLUE)
				_line(22, 9, 164, 9, SUN, 2)
				_bulb(17, 18)
				_bulb(168, 18)
			_box(143, 41, 36, 68, WOOD, 2)
			_box(139, 37, 44, 8, TILE, 2)
			for i in 3:
				_disc(165, 56+i*19, 9, INK)
				_disc(165, 56+i*19, 5, BONE)
				_disc(165, 56+i*19, 2.5, GLASS)
			if _stage >= 3:
				_box(20, 53, 6, 47, BONE, 1.4)
				_box(5, 47, 51, 9, TILE, 2)
				_box(10, 70, 23, 39, TILE, 2)
				_window(13, 73, 17, 13)
				_line(14, 91, 28, 91, CREAM, 2)
				_disc(22, 100, 5, GOLD, 1.5)
		"textile":
			if _stage == 4:
				for i in 4:
					var x := 23+i*35
					_poly([x,36, x+33,8, x+33,55, x,55], TEAL, 2)
					_poly([x+12,33, x+29,18, x+29,33], SUN, 1.5)
					_line(x-2, 36, x+34, 7, BONE, 3)
			for i in (2 if _stage >= 3 else 1):
				var x := 7 if i else 136
				var y := 39 if i else 56
				_box(x, y, 43, 108-y, PLUM, 2)
				_box(x-2, y-4, 47, 7, BONE, 2)
				for j in 4:
					var xx := x + 3 + j*9
					_box(xx, y+6, 8, 90-y, [CORAL, CREAM, TEAL, JADE][j], 1)
					_box(xx, 88, 8, 4, GOLD)
					_disc(xx+4, 99, 4, BONE, 1.3)
		"press":
			if _stage == 4:
				_box(40, 8, 109, 44, GLASS, 2)
				_box(38, 6, 113, 8, GOLD, 2)
				for i in 8:
					_box(45+i*13, 14, 9, 31, BONE, 1.5)
				_box(38, 29, 113, 10, CORAL, 2)
			_tank(23, 46, GOLD)
			if _stage >= 3:
				_tank(163, 30, CORAL)
		"heat_oven":
			if _stage == 4:
				_tank(89, 15, TILE)
				_box(159, 20, 10, 38, WOOD, 2)
				_line(162, 24, 162, 57, CORAL, 2)
				_box(17, 19, 152, 9, WOOD, 2)
				_line(18, 21, 167, 21, CORAL, 2)
				_box(156, 30, 16, 6, BONE, 1.5)
			_tank(164, 54, TILE)
			if _stage >= 3:
				_tank(23, 32, WOOD)
				_box(17, 15, 12, 14, TILE, 1.6)
				_box(13, 12, 20, 5, CORAL, 1.5)
		"assembly":
			if _stage == 4:
				_gantry(11, 9, 166)
				_box(68, 17, 60, 23, BLUE, 2)
				_window(73, 22, 49, 14)
			for i in (2 if _stage >= 3 else 1):
				var x := 6 if i else 139
				for j in (3 if i else 2):
					var y := 95 - j*24
					_box(x, y, 43, 12, TEAL, 2)
					for k in 4:
						_disc(x+6+k*10, y+6, 4, BONE, 1.5)
					_box(x+4+j*5, y-12, 17, 12, CORAL if j % 2 else GOLD, 1.5)
		"factory":
			if _stage == 4:
				_box(11, 23, 75, 8, GOLD, 1.6)
				_box(105, 23, 73, 8, GOLD, 1.6)
				_residence(71, 19, PLUM, TILE)
				_disc(92, 26, 13, NAVY, 1.6)
				_poly([94,15, 84,27, 91,27, 88,36, 100,23, 93,23], GOLD)
				_box(158, 23, 12, 13, GLASS, 1.6)
			_tank(164, 39, BLUE)
			if _stage >= 3:
				_tank(22, 25, JADE)


func _tank(x: int, y: int, color: Color) -> void:
	_box(x-10, 82, 20, 27, GLASS, 1.6)
	_box(x-16, y, 32, 99-y, color, 2)
	_box(x-12, y, 6, 96-y, color.lightened(0.38))
	_box(x+8, y, 7, 96-y, SHADOW)
	_oval(x, y, 17, 7, INK)
	_oval(x, y, 15, 5, color.lightened(0.28))
	_oval(x, y, 9, 3, GLASS)
	_bulb(x, y, 2.4)
	for h in [y+11, y+25, 91]:
		_box(x-17, h, 34, 5, BONE, 1.4)
	_box(x-15, 105, 30, 4, NAVY, 1)


func _gantry(x: int, y: int, w: int) -> void:
	for j in [x, x+w-9]:
		_box(j, y+11, 9, 96-y, GOLD, 2)
		_box(j-2, 102, 13, 7, NAVY, 2)
		_bulb(j+4, y-2)
		for h in range(y+15, 102, 10):
			_line(j, h+5, j+9, h, WOOD, 3)
	_box(x-2, y, w+4, 12, GOLD, 2)
	for j in range(x, x+w-5, 9):
		_line(j, y+11, j+7, y+1, WOOD, 2.5)
	_line(x-2, y+2, x+w+2, y+2, SUN, 2)


# Keep the unpowered silhouette legible in blue moonlight.
func _paint(color: Color) -> Color:
	if _lit or color.a < 1.0 or color == INK:
		return color
	return Color("#1a2942").lerp(Color("#7697cc"), color.get_luminance())


func _box(x: float, y: float, w: float, h: float, color: Color, edge := 0.0) -> void:
	var rect := Rect2(x, y, w, h)
	_paper.draw_rect(rect, _paint(color))
	if edge > 0:
		_paper.draw_rect(rect, INK, false, edge, true)


func _line(x: float, y: float, xx: float, yy: float, color: Color, width := 1.5) -> void:
	_paper.draw_line(Vector2(x, y), Vector2(xx, yy), _paint(color), width, true)


func _poly(coords: Array, color: Color, edge := 0.0) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i + 1]))
	_paper.draw_colored_polygon(points, _paint(color))
	if edge > 0:
		points.append(points[0])
		_paper.draw_polyline(points, INK, edge, true)


func _disc(x: float, y: float, r: float, color: Color, edge := 0.0) -> void:
	_paper.draw_circle(Vector2(x, y), r, _paint(color), true, -1, true)
	if edge > 0:
		_paper.draw_circle(Vector2(x, y), r, INK, false, edge, true)


func _oval(x: float, y: float, rx: float, ry: float, color: Color) -> void:
	# Antialiasing happens before the transform. Keep one axis at native scale.
	var r := maxf(rx, ry)
	_paper.draw_set_transform(_origin + Vector2(x, y) * _scale, 0, Vector2(rx, ry) * _scale / r)
	_paper.draw_circle(Vector2.ZERO, r, _paint(color), true, -1, true)
	_paper.draw_set_transform(_origin, 0, _scale)


func _glow(x: float, y: float, r: float) -> void:
	if _lit:
		_disc(x, y, r, Color("#ffc34d12"))
		_disc(x, y, r * 0.7, Color("#ffdd6321"))
		_disc(x, y, r * 0.45, Color("#fff39e35"))


func _sign(x: float, y: float, w: float, tr: String, en: String, backing := NAVY) -> void:
	var copy := en if _english else tr
	_box(x + 2, y + 3, w, 19, SHADOW)
	_box(x, y, w, 18, backing, 2.0)
	_box(x + 2, y + 1, w - 4, 1, GOLD)
	_box(x + 2, y + 16, w - 4, 1, GOLD)
	var font := ThemeDB.fallback_font
	var height := 13
	while height > 9 and font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x > w - 6:
		height -= 1
	var origin := Vector2(x, y + 9 + height * 0.36)
	_paper.draw_string_outline(font, origin, copy, HORIZONTAL_ALIGNMENT_CENTER, w, height, 1, _paint(GOLD))
	_paper.draw_string(font, origin, copy, HORIZONTAL_ALIGNMENT_CENTER, w, height, _paint(CREAM))


func _bulb(x: float, y: float, radius := 3.0) -> void:
	_glow(x, y, radius * 4.1)
	_disc(x, y, radius, GOLD if _lit else GLASS, 1.0)
	_disc(x, y - radius * 0.15, radius * 0.68, CREAM if _lit else BLUE)


func _garland(x: float, y: float, w: float, sag: float, count: int) -> void:
	var last := Vector2(x, y)
	for i in count + 1:
		var u := float(i) / count
		var p := Vector2(x + w * u, y + sag * 4 * u * (1.0 - u))
		if i:
			_line(last.x, last.y, p.x, p.y, INK)
		if i and i < count:
			_bulb(p.x, p.y + 2, 1.9 + 0.3 * sin(_time * 2 + i))
		last = p


func _pot(x: float, y: float, flowers := false) -> void:
	_oval(x + 1, y, 10, 2, SHADOW)
	_poly([x-6,y-9, x+6,y-9, x+4,y, x-4,y], TILE, 1.4)
	_box(x - 6, y - 9, 12, 2, CORAL)
	_disc(x - 4, y - 12, 5, TEAL, 1.2)
	_disc(x + 3, y - 13, 5, JADE, 1.2)
	_disc(x - 1, y - 16, 5, JADE, 1.2)
	_disc(x - 2, y - 18, 2.5, LEAF)
	if flowers:
		_disc(x + 3, y - 14, 2, GOLD)
		_disc(x - 5, y - 12, 2, CORAL)


func _window(x: float, y: float, w: float, h: float, on := true) -> void:
	var warm := on and _lit
	_box(x - 2, y - 2, w + 4, h + 5, SHADOW)
	_box(x, y, w, h, GOLD if warm else GLASS, 2.0)
	_box(x + 1, y + 1, w - 2, h * 0.56, SUN if warm else NAVY)
	_poly([x+1,y+1, x+w*0.52,y+1, x+1,y+h*0.58], CREAM if warm else BLUE)
	_box(x + w * 0.5 - 1, y, 2, h, WOOD if warm else INK)
	_box(x, y + h * 0.32, w, 1.5, WOOD if warm else INK)
	_box(x - 2, y + h, w + 4, 2.5, CREAM, 1.2)
	if warm:
		_glow(x + w / 2, y + h / 2, minf(w * 0.72, h * 0.8))


func _door(x: float, y: float, w: float, h: float, color: Color) -> void:
	if _lit:
		_poly([x,y+h, x+w,y+h, x+w+4,y+h+5, x-13,y+h+5], Color("#ffda7b5c"))
	_box(x, y, w, h, color, 2.1)
	_box(x + 3, y + 3, w - 6, h * 0.56, SUN if _lit else GLASS, 1.5)
	_poly([x+4,y+4, x+w-4,y+4, x+4,y+h*0.5], CREAM if _lit else BLUE)
	_box(x + 3, y + h * 0.72, w - 6, h * 0.19, SHADOW)
	_disc(x + w - 3.5, y + h * 0.65, 1.4, GOLD)
	_box(x - 3, y + h - 2, w + 6, 4, BONE, 1.5)


func _facade(x: float, y: float, w: float, front: Color, side: Color) -> void:
	var r := x + w
	_poly([r,y, r+17,y-6, r+17,106, r,114], side, 2.5)
	_box(x, y, w, 114 - y, front, 2.5)
	_box(x + 2, y, 4, 112 - y, Color("#fff3c546"))
	_box(x + 1, y + 1, w - 2, 8, SHADOW)
	_box(x, 107, w, 7, NAVY, 1.6)
	_poly([r,107, r+17,99, r+17,106, r,114], INK)
	_box(x + 1, 107, w - 1, 2, BONE)


func _roof(x: float, y: float, w: float, h: float, base := TILE, edge := CORAL) -> void:
	var r := x + w
	_poly([r-19,y-h, r+2,y-h-2, r+21,y-8, r+21,y-3, r,y+5, r-5,y], PLUM, 2)
	_poly([x+17,y-h, r-17,y-h, r,y, x,y], base, 2.4)
	for i in range(1, 10):
		var t := float(i) / 10
		_line(x + 17 + (w - 34) * t, y - h + 1, x + w * t, y, SHADOW, 2)
	_line(x + 9, y - h * 0.48, r - 9, y - h * 0.48, edge, 1.7)
	_box(x, y, w, 5, WOOD, 2)
	_box(x + 1, y, w - 2, 2, edge)
	_line(x + 17, y - h, r + 2, y - h - 2, edge, 2.8)


func _awning(x: float, y: float, w: float, fabric: Color, count := 9) -> void:
	var stripe := w / count
	_box(x + 3, y + 9, w - 6, 9, SHADOW)
	_poly([x+5,y, x+w-5,y, x+w,y+10, x,y+10], CREAM, 2)
	_box(x, y + 9, w, 2, INK)
	for i in count:
		var a := x + stripe * i
		var b := x + 5 + (w - 10) / count * i
		var tone := fabric if i % 2 == 0 else CREAM
		if i % 2 == 0:
			_poly([b,y+0.5, b+(w-10)/count,y+0.5, a+stripe,y+10, a,y+10], tone)
		_oval(a + stripe / 2, y + 11, stripe / 2, 4.6, INK)
		_oval(a + stripe / 2, y + 10, stripe / 2 - 0.5, 4, tone.darkened(0.16))
	_line(x, y + 10, x + w, y + 10, SHADOW)


func _chimney(x: float, y: float, h: float) -> void:
	_box(x - 6, y, 12, h, WOOD, 2)
	_box(x - 5, y, 6, h, TILE)
	_box(x - 8, y - 3, 16, 6, CORAL, 2)
	if _lit:
		for i in 3:
			var t := fposmod(_time * 0.4 + i / 3.0, 1.0)
			var puff := Color("#f8e5d9")
			puff.a = (1.0 - t) * 0.66
			_disc(x + t * 12 + 2 * sin(t * TAU), y - 7 - t * (y - 16), 3 + t * 5, puff)


func _bread(x: float, y: float, s: float) -> void:
	_oval(x, y + s * 0.22, s * 2.1, s, PLUM)
	_oval(x, y, s * 2.1, s, INK)
	_oval(x, y, s * 1.92, s * 0.88, CORAL)
	_oval(x, y - s * 0.2, s * 1.8, s * 0.67, GOLD)
	for i in range(-1, 2):
		_line(x + s * (i - 0.23), y - s * 0.56, x + s * i, y + s * 0.18, CREAM, s * 0.34)


func _bakery() -> void:
	_chimney(128, 24, 28)
	_facade(30, 47, 108, Color("#f1ab6b"), WOOD)
	_roof(23, 44, 122, 20)
	_window(143, 64, 9, 22, _stage >= 2)
	_box(41, 76, 54, 29, WOOD, 2)
	_box(44, 77, 48, 23, GOLD if _lit else GLASS, 2)
	# The brick oven sits inside the front window.
	_disc(68, 90, 14, PLUM, 2)
	_box(54, 89, 28, 10, PLUM)
	_disc(68, 91, 10, INK)
	if _lit:
		for i in range(-1, 2):
			var x := 68 + i * 4
			var y := 84 + absf(i * 3) + 1.8 * sin(_time * 7.3 + i)
			_poly([x-4,97, x+sin(_time*5+i)*2,y, x+5,97], CORAL)
			_oval(x, 95, 3, 4, SUN)
		_glow(68, 90, 22)
		_bread(52, 98, 3.6)
		_bread(85, 98, 3.6)
	_box(38, 101, 60, 4, CREAM, 1.8)
	_door(104, 75, 22, 39, TEAL)
	_awning(25, 60, 116, TILE)
	_sign(49, 42, 68, "FIRIN", "BAKERY", PLUM)
	_bread(83, 28, 10)
	_bulb(36, 54, 3.7)
	_bulb(130, 54, 3.7)
	if _stage >= 2:
		_pot(136, 115, true)
		_box(17, 98, 23, 16, WOOD, 2)
		_box(17, 100, 23, 4, CORAL)
		_bread(28, 95, 5.5)
	if _stage >= 3:
		_garland(23, 33, 41, 5, 4)
		_garland(102, 33, 43, 5, 4)
		_pot(156, 111, true)


func _apartment() -> void:
	var top := 19 if _stage >= 2 else 39
	var floors := 4 if _stage >= 2 else 3
	_facade(39, top, 92, Color("#92b1df"), GLASS)
	_box(65, top, 38, 107 - top, Color("#e7c399"), 1.7)
	_box(67, top, 4, 107 - top, CREAM)
	# The added storey is built above the occupied floors.
	if _stage < 2:
		_line(56, top - 1, 56, top - 32, INK, 2)
		_line(48, top - 29, 64, top - 29, INK, 2)
		_line(51, top - 25, 61, top - 25, INK)
		_box(110, top - 23, 11, 18, TILE, 1.5)
	_roof(32, top - 3, 105, 11, Color("#be4352"))
	for i in floors:
		var y := 22 + (4 - floors + i) * 22
		_window(46, y, 13, 14, i != 1 or _stage >= 3)
		_window(111, y, 13, 14, _stage >= 2 or i == 1)
		_window(136, y - 3, 8, 13, i % 2 == 0 or _stage >= 3)
		if i == floors - 1:
			_door(74, y, 21, 26, WOOD)
			continue
		_window(74, y, 21, 17)
		# Iron rails in front of the projecting centre balconies.
		_box(63, y + 16, 43, 4, CREAM, 1.6)
		_box(65, y + 10, 39, 6, SHADOW)
		for j in 7:
			_box(65 + j * 6.3, y + 9, 1.7, 7, INK)
		_box(64, y + 8, 41, 2, NAVY)
		if _stage >= 2:
			_box(105, y + 12, 23, 4, WOOD, 1)
			for j in 4:
				_disc(108 + 5 * j, y + 11, 3, JADE if j % 2 == 0 else TEAL)
				_disc(109 + 5 * j, y + 10, 1.8, CORAL if j % 2 == 1 else GOLD)
	_bulb(68, 93)
	_bulb(101, 93)
	if _lit:
		# A cat's swinging tail in the window.
		_disc(53, 98, 3.4, NAVY)
		_poly([49,97, 50,92, 53,96, 56,92, 57,98], NAVY)
		_line(55, 100, 59 + 1.5 * sin(_time * 2), 97 + cos(_time * 2), NAVY, 2)
	if _stage >= 3:
		_garland(37, 13, 95, 6, 10)
		_pot(36, 113, true)
		_pot(134, 114, true)


func _produce(x: float, y: float, fruit: Color) -> void:
	_box(x - 11, y - 9, 22, 10, WOOD, 1.5)
	for i in 4:
		_disc(x - 7.5 + i * 5, y - 11, 3.5, fruit.darkened(0.15), 0.8)
	for i in 3:
		_disc(x - 5 + i * 5, y - 8, 3.7, fruit, 0.8)
		_disc(x - 6 + i * 5, y - 9, 1, SUN)
	_box(x - 11, y - 6, 22, 5, Color("#c67a48"), 1.4)
	_box(x - 10, y - 5, 20, 1, GOLD)


func _grocery() -> void:
	_facade(28, 48, 115, Color("#73bf9c"), TEAL)
	_roof(21, 45, 129, 17, TEAL, JADE)
	# Garden-fresh apple crest.
	_disc(76, 28, 10.5, TILE, 2)
	_disc(87, 28, 10.5, TILE, 2)
	_oval(81, 29, 11, 9, TILE)
	_oval(73, 24, 3.5, 2.5, CORAL)
	_line(81, 23, 84, 12, PLUM, 2.8)
	_poly([83,17, 85,11, 95,10, 92,16], LEAF, 1.5)
	_sign(45, 38, 77, "BAKKAL", "GROCERY", TEAL.darkened(0.35))
	_window(38, 72, 58, 27)
	for i in 7:
		_box(41 + i * 8, 84 + i % 2 * 3, 5, 9, [TILE, TEAL, WOOD][i % 3], 0.8)
		_box(41 + i * 8, 88 + i % 2 * 3, 5, 2, CREAM)
	_door(108, 71, 23, 43, TILE)
	_awning(22, 56, 126, TEAL, 11)
	_bulb(36, 51)
	_bulb(133, 51)
	_produce(47, 113, CORAL)
	_produce(71, 113, LEAF)
	_produce(95, 113, GOLD)
	# A loose price tag hanging from the awning.
	var sway := sin(_time * 1.9) * 2.1
	_line(137, 69, 137 + sway, 78, INK)
	_box(131 + sway, 77, 12, 9, CREAM, 1.4)
	_line(134 + sway, 81, 140 + sway, 81, TILE, 2)
	if _stage >= 2:
		_produce(23, 114, TILE)
		_produce(152, 111, LEAF)
		_produce(152, 98, CORAL)
	if _stage >= 3:
		_garland(22, 43, 45, -7, 5)
		_garland(99, 36, 54, 3, 6)
		_pot(172, 114, true)


func _customer(x: float, y: float, right: bool, shirt: Color) -> void:
	var facing := 1 if right else -1
	var nod := sin(_time * 2.4 + x) * 1.1
	_line(x - facing * 3, y - 7, x + facing * 4, y - 7, INK, 3.1)
	_line(x + facing * 4, y - 8, x + facing * 4, y, INK, 3.1)
	_box(x - 4, y - 17, 9, 10, shirt, 1.6)
	_disc(x + nod, y - 21, 5, Color("#f9bc83"), 1.5)
	_oval(x + nod - facing, y - 24, 5.3, 3.2, NAVY)
	_disc(x + nod + 2 * facing, y - 21, 0.8, INK)
	_line(x, y - 15, x + facing * 8, y - 13 + nod, shirt, 3.3)


func _tea_table(x: float, y: float, diners: int) -> void:
	_oval(x, y, 26, 3, SHADOW)
	for side in [-1, 1]:
		var chair: float = x + side * 17
		_box(chair - 5, y - 7, 10, 3, TILE, 1.3)
		_box(chair + side * 5 - 1, y - 17, 2.5, 17, WOOD, 1)
		_line(chair - side * 4, y - 6, chair - side * 5, y, INK, 2)
		if diners == 2 or (diners == 1 and side == -1):
			_customer(chair, y, side == -1, BLUE if side == -1 else CORAL)
	_box(x - 2, y - 11, 4, 10, WOOD, 1)
	_oval(x, y, 7, 1.8, INK)
	_oval(x, y - 11, 13, 4, INK)
	_oval(x, y - 12, 12, 3, CREAM)
	_box(x - 4, y - 17, 4, 5, TILE, 1)
	if diners > 0:
		var drift := sin(_time * 3.1 + x)
		_line(x - 2, y - 18, x - 2 + drift * 2, y - 23, Color("#ffffddaa"), 1)


func _tea_garden() -> void:
	# Small timber pavilion opens onto the garden.
	_box(47, 53, 76, 51, WOOD, 2)
	_window(53, 60, 63, 31)
	_box(43, 85, 85, 15, TEAL, 2)
	_box(41, 83, 89, 4, CREAM, 1.7)
	for x in [36, 129]:
		_box(x, 51, 7, 51, WOOD, 1.8)
		_box(x + 1, 54, 2, 46, CORAL)
	_roof(28, 51, 115, 25)
	_sign(62, 48, 47, "ÇAY", "TEA", TEAL.darkened(0.3))
	# The slender glass and saucer above the roof.
	_poly([73,12, 97,12, 93,23, 96,32, 92,36, 78,36, 74,32, 77,23], CREAM, 2)
	_poly([76,16, 94,16, 91,23, 93,32, 90,34, 79,34, 77,32, 79,23], TILE)
	_line(79, 23, 76, 16, TILE)
	_line(91, 23, 94, 16, TILE)
	_line(80, 17, 81, 22, GOLD, 2)
	_oval(85, 37, 18, 3.6, INK)
	_oval(85, 36, 17, 2.3, CREAM)
	_bulb(39, 61, 4)
	_bulb(132, 61, 4)
	if _stage >= 2:
		if _stage == 2:
			_box(160, 63, 3, 40, WOOD, 1)
			_poly([134,66, 143,55, 161,49, 178,55, 186,66], TILE, 2)
			_poly([144,65, 161,50, 152,65], CREAM)
			_poly([169,65, 161,50, 178,65], CREAM)
		_tea_table(155, 110, 2 if _stage >= 3 else 1)
	else:
		_pot(151, 109)
	_tea_table(92, 114, 2 if _lit else 0)
	if _stage >= 3:
		_box(20, 60, 3, 42, WOOD, 1)
		_garland(21, 57, 38, 7, 5)
		_garland(110, 54, 42, 5, 5)
		_tea_table(31, 110, 2)
	else:
		_pot(32, 109, _lit)


func _gear(x: float, y: float, r: float, angle: float, color: Color) -> void:
	var teeth := PackedVector2Array()
	for i in 32:
		var tip := i % 4 == 1 or i % 4 == 2
		var ray := Vector2.from_angle(angle + TAU * i / 32.0)
		teeth.append(Vector2(x, y) + ray * r * (1.0 if tip else 0.76))
	_paper.draw_colored_polygon(teeth, _paint(color))
	teeth.append(teeth[0])
	_paper.draw_polyline(teeth, INK, 1.7, true)
	_disc(x, y, r * 0.36, NAVY, 1.4)
	_disc(x, y, r * 0.18, BONE)


func _workshop() -> void:
	_chimney(136, 23, 45)
	if _stage >= 2:
		_chimney(117, 31, 34)
	_facade(28, 53, 110, Color("#c37154"), WOOD)
	# North-light sawtooth roof.
	for i in 3:
		var x := 28 + 37 * i
		_poly([x,52, x+37,29, x+52,25, x+52,49, x+37,54], NAVY, 2)
		_poly([x,53, x+37,29, x+37,53], GLASS, 2)
		_poly([x+13,49, x+32,37, x+32,49], SUN if _lit else BLUE)
		_line(x-2, 53, x+39, 27, INK, 5)
		_line(x-2, 52, x+39, 26, JADE, 2.5)
	_box(25, 52, 117, 5, TEAL, 1.8)
	_box(28, 54, 111, 1, JADE)
	_box(37, 68, 57, 45, NAVY, 2)
	_box(40, 73, 51, 37, GLASS if _lit else NAVY)
	for i in 4:
		_box(40, 75 + 8 * i, 51, 2, SHADOW)
	_gear(62, 90, 17, _time * 0.86, GOLD)
	_gear(81, 102, 10, -_time * 0.86 - 0.14, BONE)
	_window(104, 72, 25, 21)
	_box(103, 100, 26, 5, WOOD, 1.5)
	_sign(39, 51, 88, "ATÖLYE", "WORKSHOP")
	_bulb(30, 65)
	_bulb(135, 65)
	if _stage >= 2:
		_box(105, 99, 28, 15, TILE, 1.8)
		for i in 3:
			_box(108, 102 + i * 4, 22, 1.5, WOOD)
			_box(116, 102 + i * 4, 6, 1.5, CREAM)
		_disc(144, 105, 9, NAVY, 2)
		_disc(144, 105, 5, BLUE, 2)
	if _stage >= 3:
		_gear(83, 35, 15, -_time * 0.53, GOLD)
		_box(13, 97, 22, 16, WOOD, 2)
		_line(14, 98, 34, 112, CORAL, 2)
		_line(14, 112, 34, 98, CORAL, 2)
		_box(13, 96, 22, 3, GOLD, 1)
		_bulb(151, 54, 4)


func _station() -> void:
	# Raised platform and recessed glazed waiting room, clear of the track.
	_poly([12,108, 28,99, 177,99, 164,109], BONE, 1.8)
	_box(12, 109, 152, 6, GLASS, 1.6)
	_poly([164,109, 177,99, 177,105, 164,115], NAVY, 1.6)
	_box(13, 109, 150, 2, GOLD)
	_box(34, 50, 116, 51, TEAL, 2.2)
	for i in 4:
		_window(40 + i * 27, 59, 22, 33, _stage >= 2 or i != 3)
	_box(35, 94, 115, 7, NAVY, 1.2)
	# Cast iron canopy brackets.
	for x in [26, 151]:
		_line(x - 9, 52, x + 3, 73, INK, 5)
		_line(x + 16, 52, x + 3, 73, INK, 5)
		_box(x, 52, 6, 54, TEAL, 1.7)
		_box(x + 1, 55, 1.5, 47, JADE)
		_box(x - 2, 99, 10, 8, NAVY, 1.2)
		_box(x - 2, 63, 10, 3, GOLD, 1)
	_poly([15,48, 24,37, 45,31, 137,31, 160,36, 176,45, 166,52, 15,52], TEAL, 2.5)
	_line(26, 38, 154, 38, JADE, 2.5)
	_box(14, 47, 154, 7, NAVY, 2)
	_box(16, 48, 150, 2, GOLD)
	_sign(59, 46, 65, "DURAK", "STOP")
	# The clock advances independently of the real economy.
	_disc(92, 28, 19, TEAL, 2.4)
	_disc(92, 28, 15.5, CREAM, 1.8)
	for i in 12:
		var hand := Vector2.from_angle(i * TAU / 12) * 12.7
		_disc(92 + hand.x, 28 + hand.y, 1.2 if i % 3 == 0 else 0.65, NAVY)
	_line(92, 28, 85, 23, NAVY, 2.6)
	_line(92, 28, 100, 21, NAVY, 2.1)
	var second := Vector2.from_angle(_time * 0.49 + 1.1) * 11.5
	_line(92, 28, 92 + second.x, 28 + second.y, TILE, 1.2)
	_disc(92, 28, 1.8, TILE)
	_bulb(48, 58, 4)
	_bulb(136, 58, 4)
	for x in [51, 97]:
		_box(x, 92, 4, 14, NAVY, 1)
	for i in 3:
		_box(45, 82 + i * 5, 62, 5, CORAL if i == 2 else WOOD, 1.5)
	if _stage >= 2:
		_box(116, 74, 22, 31, TILE, 2)
		_box(119, 78, 16, 10, SUN, 1.8)
		_box(121, 93, 12, 3, NAVY, 1)
		_disc(127, 101, 1.5, CREAM)
		_pot(169, 105, true)
	if _stage >= 3:
		_garland(16, 41, 56, 4, 6)
		_garland(111, 41, 55, 4, 6)
		_customer(76, 105, true, TEAL)
		_pot(13, 111, true)


# Pazar: open stalls, vivid fabrics and copper domes.
func _crate(x: float, y: float, w := 24.0) -> void:
	_box(x - w/2, y - 18, w, 18, WOOD, 1.6)
	for s in [-1, 1]:
		_line(x + s*(w/2-2), y-2, x - s*(w/2-2), y-16, CORAL, 2)
	_box(x - w/2, y-19, w, 3, GOLD, 1.2)


func _greengrocer() -> void:
	_facade(32, 54, 107, LEAF, TEAL)
	_window(40, 65, 90, 27)
	_awning(19, 48, 135, JADE, 11)
	_sign(53, 30, 71, "MANAV", "PRODUCE", TEAL.darkened(0.42))
	# A half watermelon on the stall's sign.
	for radius in [20, 16]:
		var slice := []
		for j in 13:
			var point: Vector2 = Vector2(88, 10) + Vector2.from_angle(PI * j / 12)*radius
			slice.append_array([point.x, point.y])
		_poly(slice, TEAL if radius == 20 else CORAL, 1.6)
	_line(69, 10, 107, 10, CREAM, 2)
	for i in 4:
		_disc(80 + 5*i, 17 + i%2*4, 1.4, PLUM)
	var sway := sin(_time * 2.5) * 2
	for x in [32, 141]:
		_line(x, 61, x+sway, 69, INK)
		_bulb(x+sway, 72, 4)
	_box(28, 87, 117, 27, WOOD, 1.8)
	for i in 5:
		_produce(40 + i*23, 112, [TILE, GOLD, LEAF, CORAL, LEAF][i])
		if _stage >= 2:
			_produce(40 + i*23, 96, [LEAF, CORAL, GOLD, LEAF, TILE][i])
	if _stage >= 3:
		_produce(159, 114, LEAF)
		_produce(159, 100, GOLD)
		_pot(16, 115, true)
		_garland(21, 44, 32, 4, 4)
		_garland(126, 44, 31, 4, 4)


func _flower(x: float, y: float, r: float, petals: Color) -> void:
	for i in 6:
		var p := Vector2.from_angle(i * TAU/6) * r * 0.62
		_disc(x+p.x, y+p.y, r * 0.42, petals, 1.1)
	_disc(x, y, r*0.45, GOLD, 1.3)


func _florist() -> void:
	_facade(39, 43, 90, Color("#eda1ac"), Color("#9b506d"))
	_roof(32, 43, 103, 20, TEAL, JADE)
	_window(45, 61, 24, 33)
	_window(100, 61, 23, 33)
	_door(74, 66, 21, 48, TEAL)
	_sign(49, 41, 70, "ÇİÇEKÇİ", "FLORIST", PLUM)
	_flower(83 + sin(_time * 1.7)*2, 24, 17, Color("#fb96b8"))
	for x in [48, 117]:
		_pot(x, 114)
		_flower(x, 92, 10, CORAL if x == 48 else Color("#fb96b8"))
	if _stage >= 2:
		for x in [29, 140]:
			_pot(x, 113, true)
			_flower(x, 94, 8, CREAM)
			_flower(x + 5, 102, 6, TILE)
	if _stage >= 3:
		_awning(32, 58, 104, Color("#b3406c"))
		_garland(35, 38, 30, 4, 4)
		_garland(102, 38, 34, 4, 4)


func _restaurant() -> void:
	_chimney(130, 24, 30)
	_facade(26, 42, 114, Color("#ffd39e"), WOOD)
	_roof(20, 40, 128, 16)
	_awnings_and_tables()
	# Copper casserole with two handles.
	_box(56, 25, 58, 4, INK)
	_poly([62,22, 108,22, 104,34, 66,34], CORAL, 2)
	_oval(85, 21, 24, 4, INK)
	_oval(85, 20, 22, 3, GOLD)
	_disc(85, 16, 3, WOOD, 1.5)
	_sign(43, 36, 86, "LOKANTA", "DINER", PLUM)


func _awnings_and_tables() -> void:
	_window(32, 67, 36, 27)
	_window(103, 67, 31, 27)
	_door(75, 68, 21, 46, TILE)
	_awning(21, 55, 126, TILE, 11)
	_tea_table(43, 115, 2 if _lit else 0)
	if _stage >= 2:
		_tea_table(134, 115, 2)
	if _stage >= 3:
		_bulb(26, 50, 5)
		_bulb(139, 50, 5)
		_pot(166, 110, true)


func _market_depot() -> void:
	_facade(26, 34, 119, Color("#de8758"), WOOD)
	_poly([19,37, 85,10, 152,37], TEAL, 2)
	_line(18, 36, 85, 9, JADE, 3)
	_line(85, 9, 153, 36, JADE, 3)
	_sign(53, 25, 65, "HAL", "DEPOT")
	_box(38, 50, 95, 63, INK, 2)
	_box(40, 53, 91, 58, GLASS)
	var slats := 4 if _lit else 8
	for i in slats:
		_box(40, 52+i*7, 91, 7, BONE, 1)
	_bulb(30, 53)
	_bulb(140, 53)
	if _lit:
		var x := 72 + 19 * sin(_time * 1.5)
		_crate(x, 111, 36)
		_produce(x, 95, GOLD)
	if _stage >= 2:
		_crate(24, 115)
		_crate(24, 96)
		_produce(24, 79, LEAF)
	if _stage >= 3:
		_crate(145, 115, 42)
		_produce(135, 98, TILE)
		_produce(157, 98, LEAF)


func _dome(x: float, y: float, r: float, color: Color) -> void:
	_line(x, y-r-9, x, y-r+2, INK, 2)
	_bulb(x, y-r-9, 2.7)
	_disc(x, y, r, color, 2)
	_oval(x, y, r*0.57, r*0.98, color.lightened(0.17))
	_line(x, y-r, x, y, color, 1.8)


func _bazaar() -> void:
	if _stage >= 2:
		_dome(47, 51, 25, TILE)
		_dome(124, 51, 25, TILE)
	_dome(86, 46, 33, TEAL)
	if _stage == 4:
		_box(13, 36, 145, 16, WOOD, 2)
		for i in 12:
			_window(16+i*12, 39, 8, 11)
		_line(11, 36, 159, 36, GOLD, 3)
	_facade(17, 51, 139, Color("#ffd284"), WOOD)
	_box(13, 48, 147, 6, TILE, 2)
	for x in [43, 86, 129]:
		_disc(x, 82, 18, NAVY, 1.6)
		_box(x-18, 81, 36, 31, NAVY)
		_window(x-12, 77, 24, 26, x == 86 or _stage >= 2)
		_bulb(x, 70, 3 + sin(_time*2+x) * 0.4)
	_sign(52, 40, 67, "ÇARŞI", "BAZAAR", PLUM)
	if _stage >= 2:
		_awning(19, 79, 48, TEAL, 5)
		_awning(105, 79, 48, TILE, 5)
		_produce(44, 113, GOLD)
		_produce(129, 113, CORAL)
	if _stage >= 3:
		_garland(18, 46, 36, 8, 5)
		_garland(119, 46, 38, 8, 5)
		_pot(158, 114, true)


func _square() -> void:
	_oval(94, 101, 76, 13, GLASS)
	_oval(94, 98, 72, 12, BONE)
	_oval(94, 97, 67, 9, JADE if _lit else GLASS)
	_box(75, 34, 38, 62, Color("#ffca86"), 2)
	_dome(94, 32, 18, TILE)
	_box(69, 32, 50, 5, WOOD, 2)
	_disc(94, 53, 15, TEAL, 2)
	_disc(94, 53, 12, CREAM, 1)
	_line(94, 53, 89, 46, INK, 2)
	_line(94, 53, 101, 51, INK, 2)
	_window(86, 73, 16, 20)
	for d in [-1, 1]:
		var x: int = 94 + d*51
		_box(x - 3, 52, 6, 46, TEAL, 1.6)
		_bulb(x, 49, 6)
		if _stage >= 2:
			_garland(mini(x, 94 + d*20), 42, 31, 9, 5)
			_pot(x+d*19, 105, true)
		if _stage >= 3:
			_customer(x+d*11, 107, d < 0, CORAL)
		if _lit:
			for j in 5:
				var u := fposmod(j*0.2 + _time*0.8, 1)
				_disc(94 + d*(16 + 19*u), 94 - 66*u*(1-u), 2.2, CREAM)
	_oval(94, 97, 28, 5, TEAL)
	_oval(94, 94, 28, 5, JADE)


# İskele: cold blue glass, moorings and red navigation lights.
func _fish(x: float, y: float, s: float) -> void:
	_poly([x+s*1.5,y, x+s*2.5,y-s, x+s*2.5,y+s], TEAL, 1.4)
	_oval(x, y, s*1.9, s, INK)
	_oval(x, y, s*1.7, s*0.84, JADE)
	_oval(x, y+s*0.4, s*1.45, s*0.4, BONE)
	_disc(x-s, y-s*0.15, s*0.24, INK)


func _fishmonger() -> void:
	_facade(27, 49, 113, Color("#8fcad5"), GLASS)
	_roof(20, 48, 126, 22, TEAL, JADE)
	_fish(81, 24 + sin(_time*2)*2, 10)
	_sign(48, 40, 71, "BALIK", "FISH")
	_window(33, 69, 61, 30)
	_door(106, 72, 24, 42, TEAL)
	_awning(20, 57, 128, BLUE)
	_box(30, 101, 70, 12, TEAL, 2)
	_box(30, 98, 70, 5, CREAM, 1.6)
	for i in 3:
		_fish(41 + i*22, 96, 4.5)
	if _stage >= 2:
		_crate(151, 113, 33)
		_fish(149, 91, 6.8)
		_bulb(136, 48)
	if _stage >= 3:
		_garland(22, 40, 26, 7, 4)
		_garland(119, 40, 26, 7, 4)
		_crate(22, 115)


func _cold_storage() -> void:
	_facade(27, 36, 119, BONE, BLUE)
	_box(22, 31, 130, 9, TEAL, 2)
	for i in 7:
		_box(26 + i*18, 44, 9, 31, Color("#90b7d0"))
	_box(78, 64, 59, 50, NAVY, 2)
	for i in 2:
		_box(81 + i*27, 67, 26, 43, BLUE, 2)
		_window(86 + i*27, 73, 16, 13)
		_box(97+i*10, 93, 3, 10, CREAM)
	_sign(43, 40, 86, "SOĞUK", "COLD")
	_disc(86, 26, 18, GLASS, 2)
	for i in 6:
		var ray := Vector2.from_angle(i*PI/3+_time*0.25)
		var a := Vector2(86,26) + ray*8
		_line(86, 26, 86+ray.x*14, 26+ray.y*14, CREAM, 2.4)
		for s in [-1, 1]:
			var b := a + ray.rotated(s)*6
			_line(a.x, a.y, b.x, b.y, CREAM, 1.8)
	_gear(49, 86, 18, _time, TEAL)
	if _stage >= 2:
		_gear(56, 105, 9, -_time, TEAL)
		_bulb(135, 50)
	if _stage >= 3:
		_crate(152, 112)
		_crate(152, 93)
		_garland(18, 28, 46, 8, 6)


func _dock_office() -> void:
	_poly([97,108, 111,29, 132,29, 146,108], CREAM, 2.3)
	for i in 3:
		var x := 109 - 4*i
		var y := 38 + 24*i
		_poly([x,y, 243-x,y, 245-x,y+12, x-2,y+12], TILE, 1)
	_box(107, 17, 28, 17, SUN if _lit else GLASS, 2)
	_poly([100,17, 121,4, 142,17], TEAL, 2)
	_box(102, 31, 38, 5, TEAL, 1.8)
	_bulb(121, 24, 5 + sin(_time*2))
	_facade(28, 60, 72, CREAM, TEAL)
	_roof(21, 58, 86, 23, BLUE, BONE)
	_sign(30, 48, 68, "İSKELE", "PIER")
	_window(34, 75, 29, 24)
	_door(72, 72, 19, 41, TILE)
	if _stage >= 2:
		_window(118, 77, 13, 20)
		_crate(21, 114)
	if _stage >= 3:
		_garland(21, 33, 81, 7, 9)
		_pot(148, 112, true)


func _container(x: float, y: float, color: Color) -> void:
	_box(x-22, y-20, 44, 20, color, 1.6)
	for i in 7:
		_box(x - 18 + 5.5*i, y-17, 2, 14, SHADOW)
	_box(x-19, y-18, 8, 4, BONE)


func _warehouse() -> void:
	_facade(23, 40, 122, Color("#75b1b6"), GLASS)
	_roof(16, 37, 137, 18, NAVY, BLUE)
	_sign(44, 32, 78, "AMBAR", "CARGO")
	_box(33, 55, 103, 55, NAVY, 2)
	for i in 3:
		_window(37 + i*32, 58, 26, 16)
	_container(61, 112, TILE)
	_container(108, 112, BLUE)
	_bulb(141, 47, 3.2 + 0.8*sin(_time*2))
	if _stage >= 2:
		_container(61, 92, TEAL)
		_container(108, 92, CORAL)
	if _stage >= 3:
		_container(151, 114, GOLD)
		_crate(25, 114)
		_bulb(28, 47)


func _crane() -> void:
	for x in [40, 70]:
		_box(x, 18, 7, 96, GOLD, 2)
	for i in 4:
		var y := 30 + i*20
		_line(46, y, 71, y+20, WOOD, 3.5)
		_line(71, y, 46, y+20, WOOD, 3.5)
	_line(21, 29, 59, 8, INK, 3)
	_line(59, 8, 159, 25, INK, 3)
	_box(16, 23, 152, 12, GOLD, 2)
	for i in 14:
		_line(20 + i*10, 34, 27 + i*10, 24, WOOD, 2.3)
	_box(16, 35, 18, 21, TEAL, 2)
	_box(66, 36, 35, 30, GOLD, 2)
	_window(72, 40, 23, 15)
	_bulb(60, 8)
	_bulb(165, 26)
	_box(27, 104, 64, 10, NAVY, 1.7)
	var lift := 88.0 + sin(_time * 1.5) * 12.0 if _lit else 109.0
	_line(137, 35, 137, lift-30, INK, 2)
	_line(137, lift-30, 119, lift-18, INK, 2)
	_line(137, lift-30, 155, lift-18, INK, 2)
	_container(137, lift, TILE)
	if _stage >= 2:
		_container(37, 115, BLUE)
		_container(37, 95, TEAL)
	if _stage >= 3:
		_container(85, 115, CORAL)
		_garland(98, 33, 66, 6, 7)


func _ferry() -> void:
	var bob := sin(_time*2.2) * 1.6
	_oval(92, 111, 88, 7, TEAL)
	_oval(88, 112, 82, 4, BONE)
	if _stage >= 3:
		_box(14, 58+bob, 159, 35, CREAM, 2)
		_box(10, 57+bob, 166, 6, TEAL, 2)
		_window(18, 67+bob, 12, 14)
		_window(156, 67+bob, 12, 14)
	if _stage == 4:
		_box(13, 28+bob, 157, 30, CREAM, 2)
		_box(9, 25+bob, 165, 6, TILE, 2)
		for i in 10:
			_window(18+i*15, 34+bob, 12, 9)
		_box(110, 8+bob, 45, 23, CREAM, 2)
		_window(113, 12+bob, 39, 11)
		_box(106, 6+bob, 53, 4, TEAL, 1.5)
	_chimney(70, 26+bob, 28)
	if _stage >= 2:
		_chimney(99, 26+bob, 28)
	_box(35, 45+bob, 117, 45, CREAM, 2)
	for i in 2:
		_box(28, 42+bob+i*21, 131, 5, TILE, 1.7)
		for j in 7:
			_window(40+j*15, 49+bob+i*21, 11, 10, i == 0 or _stage >= 2)
	_poly([9,86+bob, 178,86+bob, 157,109+bob, 36,109+bob], NAVY, 2.3)
	_box(12, 87+bob, 163, 4, TILE)
	for i in 7:
		_disc(43+i*17, 98+bob, 3.4, SUN if _lit else BLUE, 1.3)
	if _stage >= 2 and _stage < 4:
		_box(114, 25+bob, 29, 17, CREAM, 1.8)
		_window(119, 27+bob, 19, 10)
		_bulb(150, 39+bob)
	if _stage >= 3:
		_line(45, 42+bob, 45, 11+bob, INK, 2.2)
		_poly([45,11+bob, 22,15+bob, 45,22+bob], TILE, 1.5)
		_garland(45, 14+bob, 97, 7, 10)


# Sanayi: brick halls and moving machinery.
func _industrial_hall(tr: String, en: String, siding: Color) -> void:
	_facade(27, 42, 117, siding, WOOD)
	_box(22, 36, 128, 9, NAVY, 2)
	_box(23, 37, 126, 3, BONE)
	_box(36, 55, 98, 57, NAVY, 2)
	for i in 3:
		_window(40 + i*32, 60, 26, 14)
	_sign(44, 34, 83, tr, en)
	_bulb(31, 52)
	_bulb(139, 52)
	for i in 11:
		_line(36 + i*9, 112, 40 + i*9, 106, GOLD, 4)
	if _stage >= 2:
		_box(138, 72, 16, 32, BONE, 2)
		_gear(146, 81, 7, _time, BLUE)
		_gear(146, 95, 7, -_time, BLUE)
	if _stage >= 3:
		_crate(155, 113)
		_crate(25, 113)
		_bulb(149, 33, 4)
		_bulb(23, 33, 4)


func _garage() -> void:
	_roof(20, 36, 126, 21, TEAL, JADE)
	_industrial_hall("GARAJ", "GARAGE", BLUE)
	_disc(84, 21, 15, NAVY, 2)
	_gear(84, 21, 12, _time*0.7, BONE)
	var lift := 4 * (1 + sin(_time * 2.2)) if _lit else 0.0
	_box(52, 98-lift, 66, 4+lift, BONE, 1.4)
	_poly([51,91-lift, 65,87-lift, 75,77-lift, 99,77-lift, 107,87-lift,
			120,91-lift, 120,99-lift, 51,99-lift], TILE, 2)
	_poly([70,87-lift, 77,79-lift, 97,79-lift, 103,87-lift], BONE, 1.5)
	_line(87, 79-lift, 87, 87-lift, NAVY, 2)
	for x in [65, 105]:
		_disc(x, 99-lift, 7, INK)
		_disc(x, 99-lift, 3, BONE)
	_bulb(118, 93-lift, 2.5)


func _textile() -> void:
	_facade(29, 42, 112, Color("#dd8c9d"), PLUM)
	_roof(23, 42, 126, 24, PLUM, CORAL)
	_window(37, 56, 96, 27)
	_sign(48, 35, 75, "DOKUMA", "TEXTILE")
	# Coloured bolts of cloth on a rocking loom.
	_box(36, 86, 99, 23, NAVY, 2)
	for i in 4:
		var x := 48 + i * 24
		var y := 84 + 3 * sin(_time * 3 + i)
		_box(x - 8, y, 16, 105 - y, [JADE, TILE, GOLD, BLUE][i], 1.5)
		_box(x - 11, y - 3, 22, 4, CREAM, 1.6)
		_box(x - 11, 104, 22, 4, BONE, 1.3)
		for j in 3:
			_line(x - 7, y+5+j*4, x+6, y+3+j*4, SHADOW, 1)
	if _stage >= 2:
		_awning(24, 53, 123, Color("#be4363"))
		_crate(151, 111)
	if _stage >= 3:
		_garland(22, 36, 25, 5, 4)
		_garland(124, 36, 25, 5, 4)
		_pot(22, 115, true)


func _press() -> void:
	_chimney(131, 24, 34)
	_industrial_hall("PRES", "PRESS", CORAL)
	_gear(48, 27, 15, _time, GOLD)
	_box(65, 56, 42, 16, BONE, 2)
	for x in [59, 107]:
		_box(x, 60, 6, 44, BLUE, 1.7)
	var depth := 87 + sin(_time*3)*8
	_box(77, 61, 18, depth-61, GLASS, 2)
	_box(66, depth-6, 40, 7, GOLD, 2)
	_box(68, 97, 36, 7, CORAL, 1.4)
	_box(49, 101, 76, 5, BONE, 1.4)


func _heat_oven() -> void:
	for x in [46, 111, 133]:
		_chimney(x, 23 + x%8, 31)
	_facade(25, 46, 119, WOOD, PLUM)
	_box(20, 40, 132, 7, TILE, 2)
	_sign(42, 36, 87, "ISIL FIRIN", "FURNACE")
	_disc(83, 87, 31, TILE, 2)
	_disc(83, 87, 24, NAVY, 2)
	_box(59, 87, 48, 25, NAVY)
	if _lit:
		for i in 5:
			var x := 65 + i*9
			var y := 75 + 3*absi(i-2) + sin(_time*6 + i)*6
			_poly([x-7,104, x,y, x+8,104], CORAL)
			_poly([x-6,104, x,y+9, x+6,104], SUN)
		_glow(83, 88, 36)
	_box(53, 104, 61, 10, BONE, 2)
	for x in [42, 124]:
		_box(x-5, 59, 10, 36, PLUM, 1.6)
		for i in 5:
			_box(x-4, 62+i*6, 8, 3, GOLD if _lit else BLUE)
	if _stage >= 2:
		_container(144, 114, TEAL)
		_bulb(128, 53)
	if _stage >= 3:
		_gear(29, 103, 14, _time, BLUE)
		_garland(21, 31, 78, 5, 8)


func _assembly() -> void:
	_chimney(57, 26, 24)
	_industrial_hall("MONTAJ", "ASSEMBLY", TEAL)
	_box(43, 93, 85, 10, BONE, 2)
	for i in 7:
		_disc(50 + i*12, 98, 3.5, GLASS, 1)
	for i in 3:
		var x := 50 + fposmod(i*23 + _time*12, 69)
		_box(x, 83, 11, 10, CORAL if i != 1 else GOLD, 1.5)
	var reach := 91 + sin(_time*2)*18
	_line(110, 62, 84, 58, INK, 10)
	_line(110, 62, 84, 58, GOLD, 6)
	_line(84, 58, reach, 76, INK, 9)
	_line(84, 58, reach, 76, GOLD, 5)
	_disc(84, 58, 6, BONE, 2)
	_box(reach-6, 74, 12, 5, BLUE, 1.6)


func _factory() -> void:
	for x in [40, 65, 119, 142]:
		_chimney(x, 22 + x%11, 52)
	_facade(21, 52, 130, TILE, PLUM)
	for x in [16, 69, 119]:
		_poly([x,53, x+35,32, x+35,53], BLUE, 1.7)
		_line(x-3, 53, x+37, 31, BONE, 2.5)
	_box(15, 51, 141, 6, NAVY, 1.7)
	for x in [28, 121]:
		_window(x, 62, 23, 18)
		_window(x, 87, 23, 16, _stage >= 2)
	_box(55, 39, 62, 75, BONE, 2)
	_sign(48, 39, 76, "FABRİKA", "FACTORY")
	_box(62, 61, 48, 53, NAVY, 2)
	_gear(84, 78, 17, _time*0.9, GOLD)
	_gear(99, 97, 11, -_time*0.9, BLUE)
	if _stage >= 2:
		_container(34, 114, TEAL)
		_container(139, 114, CORAL)
	if _stage >= 3:
		_bulb(59, 35, 4)
		_bulb(113, 35, 4)
		_garland(16, 52, 31, 6, 5)
		_garland(124, 52, 35, 6, 5)
