extends SceneTree
## End-to-end campaign using the main scene and its regular buttons.

const Session = preload("res://sim/session.gd")

var scene: Control
var storage: DirAccess
var failed := false
var ios_fixtures := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ios-fixtures="):
			ios_fixtures = arg.trim_prefix("--ios-fixtures=")
			_expect(ios_fixtures.is_absolute_path(), "--ios-fixtures requires an absolute path.")
	if failed:
		quit(1)
		return
	storage = DirAccess.create_temp("son-sigorta-ui")
	if storage == null:
		push_error("Could not open an isolated UI test directory.")
		quit(1)
		return
	OS.set_environment("SON_SIGORTA_TEST_SAVE_DIR", storage.get_current_dir())
	scene = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	if scene.words.language != "tr":
		await _press("Settings")
		await _press("Türkçe")
		await _press("Kapat")
	await _press("Yeni Oyun")
	await _cinar()
	if not ios_fixtures.is_empty() and OS.get_cmdline_user_args().has("--shop-only"):
		# The shop only needs the first transfer and two selectable districts.
		_capture_fixture("market")
		quit(1 if failed else 0)
		return
	if not failed:
		await _market()
	if not failed:
		await _pier()
	if not failed:
		await _industry()
	if not failed:
		await _return_trip()
	quit(1 if failed else 0)


func _cinar() -> void:
	await _line("bakery")
	await _milestone(1)
	await _press("Atölye")
	await _buy("100 para", "Satın al")
	await _press("Kapat")
	await _line("tram")
	await _press("Vardiyayı başlat")
	await _milestone(2)
	await _press("Atölye")
	await _buy("100 para", "Satın al")
	await _press("Kapat")
	await _press("Vardiyayı başlat")
	await _milestone(3)
	await _transfer()
	if not failed:
		print("Normal UI: Çınar finali, ilk devir.")


func _market() -> void:
	await _line("bakery")
	await _milestone(1)
	await _press("Atölye")
	await _buy("2 prestij", "Satın al")
	await _buy("200 para", "Kur")
	await _press("Kapat")
	await _line("tram")
	await _full_battery()
	await _press("Vardiyayı başlat")
	await _milestone(2)
	await _press("Mahalleye dön")
	await _full_battery()
	await _press("Sözleşmeye gir")
	await _press("Route_tram_B", true)
	await _press("Uygula ve başlat")
	await _await(func() -> bool: return scene.game.state.ward.active.get("window", -1) == 1, "second municipal window")
	_capture_fixture("market")
	await _press("Route_bakery_B", true)
	await _press("Route_tram_A", true)
	await _press("Uygula ve başlat")
	await _milestone(3)
	await _transfer()
	if not failed:
		print("Normal UI: Pazar finali, ikinci devir.")


func _pier() -> void:
	await _line("dock_office")
	await _milestone(1)
	await _press("Mahalleye dön")
	await _press("Atölye")
	await _buy("3 prestij", "Satın al")
	await _buy("300 para", "Kur")
	await _press("Kapat")
	await _line("crane")
	await _press("Feeder_A", true)
	await _press("Route_crane_B", true)
	await _press("Düzeni uygula")
	await _press("Vardiyayı başlat")
	await _milestone(2)
	await _press("Mahalleye dön")
	await _press("Atölye")
	await _buy("200 para", "Kur")
	await _press("Kapat")
	await _full_battery()
	await _press("İş tekliflerini gör")
	await _press("Offer_ferry_ice", true)
	_capture_fixture("pier")
	await _press("Uygula ve başlat")
	await _milestone(3)
	await _press("Mahalleye dön")
	await _transfer()
	if not failed:
		print("Normal UI: Son Feribot, üçüncü devir.")


func _industry() -> void:
	await _line("heat_oven")
	await _milestone(1)
	await _press("Mahalleye dön")
	await _press("Atölye")
	await _buy("4 prestij", "Satın al")
	await _buy("50 para", "Kur")
	await _buy("300 para", "Kur")
	await _buy("200 para", "Kur")
	await _press("Kapat")
	await _press("Panoyu aç")
	await _press("Uygula ve başlat")
	await _milestone(2)
	await _full_battery()
	await _press("Panoyu aç")
	await _press("Start_press_0", true)
	_capture_fixture("industry")
	await _press("Uygula ve başlat")
	await _milestone(3)
	await _await(func() -> bool: return scene.game.state.profile.campaign_badge, "campaign badge")
	if not failed:
		print("Normal UI: Çift Vardiya 4 sn / 12 E, dört final ve kampanya rozeti.")


func _return_trip() -> void:
	var origin: Dictionary = scene.game.state.ward.duplicate(true)
	await _press("Mahalle seç")
	await _press("Visit_market", true)
	var funds: int = scene.game.state.ward.cash
	for index in range(2):
		await _press("Atölye")
		await _press("Ek sipariş al")
		await _await(func() -> bool: return scene.game.state.ward.active.is_empty(), "paid extra bread order")
		await _press("Mahalleye dön")
		await _press("Sonucu gör")
		await _press("Mahalleye dön")
	_expect(scene.game.state.ward.cash == funds + 1100, "Two Market orders paid exactly twice.")
	await _press("Menü")
	await _press("Kampanya")
	await _press("Visit_industry", true)
	_expect(scene.game.state.ward == origin and scene.game.state.saved_wards.market.cash == funds + 1100,
		"Returning to Industry restores its separate ward.")
	print("Normal UI: Pazar’da 550 + 550, Sanayi’ye ve yerel şebekeye geri dönüş.")


func _buy(price: String, verb: String) -> void:
	await _press(price + "  ·  " + verb)
	await _press(verb)


func _transfer() -> void:
	await _press("Şebeke devri")
	await _press("Devri onayla")


func _full_battery() -> void:
	await _press("Şarj")
	await _await(func() -> bool: return scene.game.state.ward.battery.energy == 24, "full battery")
	await _press("Destek")


func _milestone(index: int) -> void:
	await _await(func() -> bool: return scene.game.state.ward.milestone == index, "milestone %d" % index)


func _capture_fixture(district: String) -> void:
	if ios_fixtures.is_empty() or failed:
		return
	var destination := Session.new(ios_fixtures.path_join(district), "tr")
	_expect(destination.store.sequence == 0, "Use a clean fixture directory for " + district)
	if not failed:
		_expect(destination.store.commit(scene.game.state) == OK, "Could not write " + district + " fixture.")


func _line(id: String) -> void:
	if await _await(func() -> bool: return scene.line_cards.has(id), "switch " + id):
		var target: Button = scene.line_cards[id].button
		_use(target)
		await process_frame


func _press(match_text: String, by_name: bool = false) -> void:
	var find := func() -> Button:
		return _find_button(scene.sheets if scene.sheets.visible else scene, match_text, by_name)
	if await _await(func() -> bool: return find.call() != null, "button " + match_text):
		_use(find.call())
		await process_frame


func _use(button: Button) -> void:
	var ancestor := button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(button)
		ancestor = ancestor.get_parent()
	button.pressed.emit()


func _find_button(node: Node, match_text: String, by_name: bool) -> Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled:
		if (str(node.name) if by_name else node.text) == match_text:
			return node
	for child in node.get_children():
		var found := _find_button(child, match_text, by_name)
		if found != null:
			return found
	return null


func _await(condition: Callable, label: String) -> bool:
	if failed:
		return false
	var end := Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await process_frame
	_expect(false, "Timed out at %s (sheet: %s, ward: %s)" % [label, scene.sheets.kind, str(scene.game.state.ward)])
	return false


func _expect(ok: bool, detail: String) -> void:
	if not ok and not failed:
		failed = true
		push_error(detail)
		quit(1)
