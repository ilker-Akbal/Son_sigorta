extends "res://tests/iap.gd"
## Geometry only. StoreKitTest checks actual local Product.displayPrice values separately.

const PRICES := "res://release/ios/apple_prices.json"


func _wait_layout() -> void:
	# Fit, minimum-size changes and focus restoration are deferred by the sheet.
	for _frame in range(9):
		await process_frame


func _run() -> void:
	var isolated := DirAccess.create_temp("son-shop-ui-layout")
	OS.set_environment("SON_SIGORTA_TEST_SAVE_DIR", isolated.get_current_dir())
	var screen: Control = load("res://main.tscn").instantiate()
	root.add_child(screen)
	await _wait_layout()
	session = screen.session
	shop = TestShop.new()
	shop.session = session
	screen.add_child(shop)
	screen.shop = shop
	screen.sheets.shop = shop
	shop.changed.connect(func() -> void: screen.sheets.rebuild())
	_week_after_transfer()
	shop.native_ready = true
	screen._refresh()
	await _wait_layout()
	var accepted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PRICES))
	for language in ["tr", "en"]:
		screen._choose("show_settings")
		screen._choose("language", language)
		if language == "en":
			screen._choose("large_text")
		screen._choose("close_settings")
		await _wait_layout()
		screen.shop_button.pressed.emit()
		await _wait_layout()
		for sku in Ledger.products:
			shop.prices[sku] = "₺" + str(accepted[sku]).replace(".", ",")
		screen.sheets.rebuild()
		await _wait_layout()
		# 1206 × 2622 and 1320 × 2868 at the game's 480-unit width.
		for height in [1044, 1043]:
			await _inspect_size(screen.sheets, height, language)
		screen._go_back()
		await _wait_layout()
	screen.free()
	for failure in failures:
		push_error(failure)
	print("Shop layout: %d assertions, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _inspect_size(ui: Control, height: int, language: String) -> void:
	ui.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	ui.size = Vector2(480, height)
	ui.fit(16, 88, 16, 51)
	await _wait_layout()
	for sku: String in Ledger.products:
		var context := "%s %d %s" % [language, height, sku]
		var item: Button = ui.find_child("Product_" + sku.get_slice(".", 3), true, false)
		_expect(item.get_global_rect().end.y <= ui.rail.get_global_rect().end.y + 1, "list visibility " + context)
		item.pressed.emit()
		await _wait_layout()
		var buy: Button = ui.find_child("Action_shop_buy", true, false)
		var back: Button = ui.find_child("Action_shop_back", true, false)
		var heading: Label = ui.page.get_child(0)
		_expect(heading.global_position.y >= 88 and heading.get_global_rect().end.x <= 464, "heading " + context)
		_expect(buy != null and not buy.disabled and buy.text.ends_with(shop.prices[sku]), "price " + context)
		_expect(back.get_global_rect().end.y <= height - 50 and back.global_position.y >= buy.get_global_rect().end.y, "footer " + context)
		_expect(ui.page.size.y <= ui.rail.size.y + 1, "details visibility " + context)
		back.pressed.emit()
		await _wait_layout()
