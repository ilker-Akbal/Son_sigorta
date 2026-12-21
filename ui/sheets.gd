extends ColorRect

signal chosen(action: String, value: Variant)

const Paint = preload("res://ui/palette.gd")
const Words = preload("res://ui/words.gd")
const GridGame = preload("res://sim/grid_game.gd")
const Program = preload("res://sim/job_program.gd")
const ProgramView = preload("res://ui/program_view.gd")
const DistrictMark = preload("res://ui/district_mark.gd")
const IAPShop = preload("res://sim/iap_shop.gd")

var words: Words
var game: GridGame
var shop: IAPShop
var product_id := ""
var kind := ""
var purchase: Dictionary = {}
var routing_draft: Dictionary = {}
var routing_focus := ""
var dock: VBoxContainer
var body: VBoxContainer
var rail: ScrollContainer
var page: VBoxContainer
var footer: VBoxContainer


func _ready() -> void:
	color = Color(0.05, 0.10, 0.08, 0.75)
	mouse_filter = Control.MOUSE_FILTER_STOP
	dock = VBoxContainer.new()
	Paint.spacing(dock, 0)
	add_child(dock)
	var space := Paint.gap()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_child(space)
	rail = ScrollContainer.new()
	rail.follow_focus = true
	rail.scroll_deadzone = 10
	rail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rail.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body = VBoxContainer.new()
	Paint.spacing(body, 8)
	body.add_child(rail)
	page = VBoxContainer.new()
	Paint.spacing(page, 8)
	Paint.spread(page)
	rail.add_child(page)
	footer = VBoxContainer.new()
	Paint.spacing(footer, 7)
	body.add_child(footer)
	var sheet := Paint.panel(body, Paint.NIGHT, 16, 13, Paint.PANEL_LINE)
	dock.add_child(sheet)
	for section in [page, footer]:
		section.minimum_size_changed.connect(func() -> void: _size_sheet.call_deferred())
	hide()


func fit(left: float, top: float, right: float, bottom: float) -> void:
	dock.position = Vector2(left, top)
	dock.size = Vector2(maxf(0, size.x - left - right), maxf(0, size.y - top - bottom))
	if visible:
		_size_sheet.call_deferred()


func show_sheet(id: String) -> void:
	var same := kind == id
	kind = id
	show()
	rebuild(same)


func show_routing(focus: String) -> void:
	routing_draft = game.state.ward.routes.duplicate()
	routing_focus = focus
	show_sheet("routing")


func dismiss() -> void:
	kind = ""
	purchase = {}
	routing_draft = {}
	routing_focus = ""
	hide()


func rebuild(keep_position: bool = true) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var old_focus := focused.name if keep_position and is_instance_valid(focused) and is_ancestor_of(focused) else &""
	var old_scroll := rail.scroll_vertical if keep_position else 0
	for section in [page, footer]:
		for child in section.get_children():
			section.remove_child(child)
			child.queue_free()
	match kind:
		"shop": _shop_sheet()
		"pause": _pause_sheet()
		"settings": _settings_sheet()
		"privacy": _privacy_sheet()
		"purchase": _purchase_sheet()
		"workshop": _workshop_sheet()
		"transfer": _transfer_sheet()
		"routing": _routing_sheet()
		"program": _program_sheet()
		"campaign": _campaign_sheet()
		"market_result", "pier_payment", "pier_result", "ferry_result", "industry_payment", "campaign_result", "paid_order": _job_result()
		"new_confirm":
			_heading(words.text("new_confirm"))
			_paragraph(words.text("new_prompt"))
			_controls("new", "new", "cancel")
		"save_error":
			_heading(words.text("save_error"))
			_paragraph(words.text("save_error_hint"))
			page.add_child(_button("retry_save", "retry_save", "", "accent"))
	footer.visible = footer.get_child_count() > 0
	_size_sheet.call_deferred()
	_restore_position.call_deferred(old_scroll, old_focus)


func _size_sheet() -> void:
	if visible:
		var room := dock.size.y - 26
		if footer.visible:
			room -= footer.get_combined_minimum_size().y + 8
		rail.custom_minimum_size.y = clampf(room, 0, page.get_combined_minimum_size().y + 2)


func _restore_position(scroll: int, old_focus: StringName) -> void:
	if not visible:
		return
	var buttons := Paint.focusable(self)
	Paint.focus_order(buttons)
	if buttons.is_empty():
		return
	var target := buttons[0]
	for button in buttons:
		if old_focus != &"" and button.name == old_focus:
			target = button
			break
		if old_focus == &"" and kind in ["purchase", "transfer", "new_confirm"] and button.name == &"Action_cancel":
			target = button
		if old_focus == &"" and kind == "shop" and button.name == &"Action_shop_back":
			target = button
	target.grab_focus()
	rail.set_deferred("scroll_vertical", scroll)


func _heading(title: String, settings_link: bool = false) -> void:
	var view := Paint.label(27, Paint.LIGHT, true, true)
	view.text = title
	if not settings_link:
		page.add_child(view)
		return
	var row := HBoxContainer.new()
	Paint.spacing(row, 8)
	Paint.spread(view)
	view.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(view)
	var settings := _button("settings", "show_settings")
	settings.custom_minimum_size.x = maxf(94, settings.custom_minimum_size.x)
	settings.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(settings)
	page.add_child(row)


func _paragraph(text: String, tone: Color = Paint.MUTED) -> void:
	var view := Paint.label(16, tone, false, true)
	view.text = text
	page.add_child(view)


func _button(key: String, action: String, value: String = "", appearance: String = "quiet", height: int = 56) -> Button:
	var button := Paint.button(words.text(key), func() -> void: chosen.emit(action, value), appearance, height)
	button.name = "Action_" + key
	return button


func _controls(confirm_key: String, confirm_action: String, back_key: String, back_action: String = "dismiss") -> void:
	var row := HBoxContainer.new()
	Paint.spacing(row, 8)
	var back := _button(back_key, back_action)
	var confirm := _button(confirm_key, confirm_action, "", "accent")
	Paint.spread(back)
	Paint.spread(confirm)
	confirm.size_flags_stretch_ratio = 1.45
	row.add_child(back)
	row.add_child(confirm)
	footer.add_child(row)


func _pause_sheet() -> void:
	_heading(words.text("paused"))
	_paragraph(words.text("paused_hint"))
	page.add_child(_button("resume", "dismiss", "", "accent"))
	page.add_child(_button("campaign", "campaign"))
	page.add_child(_button("settings", "show_settings"))
	page.add_child(_button("save_menu", "menu"))
	if shop.visible_to_player():
		page.add_child(_button("shop" if shop.provider.supported else "shop_themes", "shop"))


func _settings_sheet() -> void:
	_heading(words.text("settings"))
	_paragraph(words.text("language"))
	var row := HBoxContainer.new()
	Paint.spacing(row, 8)
	for language in ["tr", "en"]:
		var option := Paint.button("Türkçe" if language == "tr" else "English",
			func() -> void: chosen.emit("language", language), "accent" if words.language == language else "quiet")
		option.name = "Language_" + language
		Paint.spread(option)
		row.add_child(option)
	page.add_child(row)
	for key in ["large_text", "motion", "effects", "ambience"]:
		var setting: String = "reduced_motion" if key == "motion" else key
		var enabled: bool = game.state.profile.settings.get(setting, GridGame.PRESENTATION_DEFAULTS[setting])
		var toggle := _button(key, key, "", "light" if enabled else "quiet")
		toggle.text = words.text(key) + " · " + words.text("setting_on" if enabled else "setting_off")
		page.add_child(toggle)
	var actions := HBoxContainer.new()
	Paint.spacing(actions, 8)
	for button in [_button("privacy", "show_privacy"), _button("close", "close_settings")]:
		Paint.spread(button)
		actions.add_child(button)
	footer.add_child(actions)


func _privacy_sheet() -> void:
	_heading(words.text("privacy"))
	_paragraph(words.text("privacy_storage"))
	if shop.provider.supported:
		_paragraph(words.text("privacy_shop"))
	_paragraph(words.text("privacy_delete"))
	if not privacy_url().is_empty():
		page.add_child(_button("privacy_link", "open_privacy_link"))
	footer.add_child(_button("close", "close_privacy"))


func privacy_url() -> String:
	var url: String = ProjectSettings.get_setting("application/config/privacy_policy_url", "")
	return url if url.begins_with("https://") else ""


func _shop_sheet() -> void:
	var supported := shop.provider.supported
	if not product_id.is_empty():
		_product_sheet()
		return
	_heading(words.text("shop" if supported else "shop_themes"))
	if supported:
		_paragraph(words.text("shop_intro"))
		if shop.native_ready:
			_paragraph("App Store" if shop.provider.market == "ios" else "Google Play")
		_shop_status()
		if game.state.profile.completed.is_empty():
			_paragraph(words.text("shop_unlock"))
	for sku: String in IAPShop.Ledger.products:
		var product: Dictionary = IAPShop.Ledger.products[sku]
		var owned := product.has("theme") and IAPShop.Ledger.owns(game.state.shop, sku)
		if not supported and not owned:
			continue
		var button := _button("shop", "shop_details", sku)
		button.name = "Product_" + sku.get_slice(".", 3)
		button.text = product[words.language][0]
		if game.state.shop.selected == sku:
			button.text += " ? " + words.text("shop_selected")
		elif not owned and shop.prices.has(sku):
			button.text += " ? " + shop.prices[sku]
		page.add_child(button)
	if game.state.shop.selected != "":
		page.add_child(_button("shop_default", "shop_theme"))
	if supported:
		var restore := _button("shop_restore", "shop_restore")
		restore.disabled = shop.status in ["loading", "restoring", "waiting"]
		footer.add_child(restore)
	footer.add_child(_button("close", "close_shop"))


func _shop_status() -> void:
	var status := shop.status
	if not product_id.is_empty() and status == "available":
		if shop.prices.has(product_id):
			return
		status = "unavailable"
	_paragraph(words.text("shop_" + status), Paint.GOLD)
	if status in ["offline", "failed", "unavailable", "save_failed"]:
		page.add_child(_button("shop_retry", "shop_retry"))


func _product_sheet() -> void:
	var product: Dictionary = IAPShop.Ledger.products[product_id]
	var copy: Array = product[words.language]
	var state := game.state
	var owned := product.has("theme") and IAPShop.Ledger.owns(state.shop, product_id)
	_heading(copy[0])
	_paragraph(copy[1], Paint.LIGHT)
	if product.has("theme"):
		var preview := preload("res://ui/neighborhood_map.gd").new()
		preview.illustration = true
		preview.grid_theme = product.theme
		preview.animate = false
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.custom_minimum_size.y = 224
		page.add_child(preview)
		_paragraph(words.text("shop_cosmetic"))
	else:
		_credit_destination(int(product.credits))
		_paragraph(words.text("shop_credit_detail"))
	for intent: Dictionary in state.shop.intents.values():
		if intent.sku == product_id and intent.get("pending", false):
			var destination := "" if intent.ward == "" else " ? " + words.text(game.catalog.district(intent.ward).name)
			_paragraph(words.text("shop_pending_item") + destination, Paint.GOLD)
			break
	if shop.provider.supported and (not owned or shop.status in ["delivered", "restored"]):
		_shop_status()
	if owned:
		var selected: bool = state.shop.selected == product_id
		var use := _button("shop_selected" if selected else "shop_use", "shop_theme", product_id, "accent")
		use.disabled = selected
		footer.add_child(use)
	elif shop.provider.supported and shop.prices.has(product_id):
		var buy := _button("shop_buy", "shop_buy", product_id, "accent")
		buy.text += " ? " + shop.prices[product_id]
		buy.disabled = not shop.can_buy(product_id)
		footer.add_child(buy)
	footer.add_child(_button("shop_back", "shop_details"))


func _credit_destination(amount: int) -> void:
	var state := game.state
	if state.profile.completed.is_empty():
		_paragraph(words.text("shop_unlock"), Paint.GOLD)
		return
	_paragraph(words.text("shop_district"))
	for id in game.catalog.data.campaign:
		if id != state.ward.get("id") and not state.saved_wards.has(id):
			continue
		var name_key: String = game.catalog.district(id).name
		var choice := _button(name_key, "shop_district", id, "light" if shop.district == id else "quiet")
		choice.text = ("? " if shop.district == id else "") + words.text(name_key)
		choice.disabled = shop.status == "waiting"
		page.add_child(choice)
	var ward: Dictionary = state.ward if shop.district == state.ward.get("id") else state.saved_wards.get(shop.district, {})
	if not ward.is_empty():
		_paragraph(words.text("shop_balance", {"district": words.text(game.catalog.district(shop.district).name),
			"cash": ward.cash, "after": ward.cash + amount}), Paint.LEAF)


func _workshop_sheet() -> void:
	var header := HBoxContainer.new()
	Paint.spacing(header, 8)
	var title := Paint.label(27, Paint.LIGHT, true, true)
	title.text = words.text("workshop")
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Paint.spread(title)
	header.add_child(title)
	var close := _button("close", "dismiss")
	close.custom_minimum_size.x = 86
	header.add_child(close)
	page.add_child(header)
	var ward: Dictionary = game.state.ward
	var profile: Dictionary = game.state.profile
	_paragraph(words.text("workshop_detail", {"cash": ward.cash, "points": profile.unspent}))
	if game.district().get("board", false):
		_equipment_offers("board", ward, profile)
	if game.offers_transformer():
		_equipment_offers("transformer", ward, profile)
	if game.district().get("battery", false):
		_equipment_offers("battery", ward, profile)
	for id in game.district().upgrades:
		var item := game.catalog.upgrade(id)
		var status := "owned" if ward.upgrades.has(id) else ("locked" if not game.upgrade_unlocked(id) else "")
		if status.is_empty() and ward.cash < int(item.cost):
			status = "poor"
		_offer("upgrade", id, words.text(item.name), words.text(item.description),
			words.text("price_cash", {"n": int(item.cost)}), status)
	if ward.active.is_empty() and ward.milestone > 0:
		page.add_child(_button("side_job", "side_job"))
		if profile.campaign_badge:
			page.add_child(_button("campaign_replay", "replay"))


func _equipment_offers(id: String, ward: Dictionary, profile: Dictionary) -> void:
	var spec: Dictionary = game.catalog.data[id]
	var has_plan: bool = profile.plans.has(id)
	var compact_offer: bool = has_plan and game.district().get("board", false)
	var plan_flag := "learned" if has_plan else ("prestige_short" if profile.unspent < int(spec.plan_cost) else "")
	if not compact_offer:
		_offer("plan", id, words.text(id + "_plan"),
			words.text(id + "_plan_hint", {"factor": words.factor(GridGame.multiplier(profile.prestige))}),
			words.text("price_prestige", {"n": int(spec.plan_cost)}), plan_flag)
	var installed: bool
	var lock: String
	var action: String
	var units := {}
	match id:
		"transformer":
			installed = ward.transformer == "personal"
			lock = "locked_transformer"
			action = "install_transformer"
			units = {"cap": int(game.district().network.B)}
		"board":
			installed = ward.board
			lock = "locked_board"
			action = "install_board"
		_:
			installed = ward.battery.installed
			lock = "locked_plan"
			action = "install"
			units = {"capacity": int(spec.capacity), "power": int(spec.max_discharge)}
	var status := "owned" if installed else (lock if not has_plan else "")
	if status.is_empty() and ward.cash < int(spec.install_cost):
		status = "poor"
	var details := words.text(id + "_install_hint", units)
	if compact_offer:
		details = words.text("plan_known") + " · " + details
	_offer(action, "", words.text(id), details, words.text("price_cash", {"n": int(spec.install_cost)}), status)


func _offer(action: String, id: String, title: String, details: String, price: String, status: String) -> void:
	var row := VBoxContainer.new()
	Paint.spacing(row, 4)
	var label := Paint.label(18, Paint.LIGHT, true, true)
	label.text = title
	row.add_child(label)
	var copy := Paint.label(14, Paint.MUTED, false, true)
	copy.text = details
	row.add_child(copy)
	var offer := { "action": action, "id": id, "title": title, "details": details, "price": price }
	var button_key := "install" if action.begins_with("install") else "buy"
	var button := Paint.button(price + "  ·  " + words.text(button_key), func() -> void:
		purchase = offer
		show_sheet("purchase")
	, "accent", 56)
	if not status.is_empty():
		button.text = price + "  ·  " + words.text(status)
		button.disabled = true
	row.add_child(button)
	page.add_child(Paint.panel(row, Paint.PANEL, 12, 9, Paint.PANEL_LINE))


func _purchase_sheet() -> void:
	_heading(words.text("purchase_prompt", {"item": purchase.title}))
	_paragraph(words.text("cost_prompt", {"price": purchase.price}), Paint.GOLD)
	_paragraph(purchase.details)
	var verb := "install" if str(purchase.action).begins_with("install") else "buy"
	_controls(verb, "confirm_purchase", "cancel", "workshop")


func _transfer_sheet() -> void:
	var offer := game.transfer_offer()
	var total: int = game.state.profile.prestige
	var next := words.text(game.catalog.district(offer.district).name)
	_heading(words.text("transfer"))
	_paragraph(words.text("transfer_next", {"district": next}), Paint.LIGHT)
	_paragraph(words.text("transfer_gain", {
		"n": int(offer.award), "old": words.factor(GridGame.multiplier(total)),
		"next": words.factor(GridGame.multiplier(total + int(offer.award)))
	}), Paint.GOLD)
	_paragraph(words.text("transfer_reset"))
	if offer.has("local_equipment"):
		_paragraph(words.text(offer.local_equipment), Paint.LIGHT)
	_paragraph(words.text("transfer_keep"))
	_controls("transfer_accept", "confirm_transfer", "cancel")


func _routing_sheet() -> void:
	_heading(words.text("routing"), true)
	var active: Dictionary = game.state.ward.active
	if game.is_planning():
		var job := game.catalog.job(active.id)
		var window := game.departure_window(active)
		var items := PackedStringArray()
		for id in game.buildings():
			items.append("%s %d" % [words.text(game.catalog.data.lines[id].name), int(window.loads[id])])
		_paragraph(words.text("window_label", {"n": active.window + 1, "total": job.windows.size()}), Paint.GOLD)
		_paragraph(words.text("window_loads", {"items": "  ·  ".join(items)}), Paint.LIGHT)
	_paragraph(words.text("routing_paused"))
	var flow := game.grid("", routing_draft)
	var current := game.grid()
	var assignments := VBoxContainer.new()
	Paint.spacing(assignments, 4)
	_route_summary(assignments, current, "routing_applied")
	_route_summary(assignments, flow, "routing_proposed")
	page.add_child(Paint.panel(assignments, Paint.PANEL, 11, 8, Paint.PANEL_LINE))
	_paragraph(words.text("routing_supply", {"n": flow.delivered, "total": flow.demand}), Paint.GOLD)
	for id in game.buildings():
		_route_building(id, flow, current)
	var confirm := "dispatch_routes" if game.is_planning() else "apply_routes"
	_controls(confirm, "confirm_routes", "cancel")


func _route_summary(parent: Control, flow: Dictionary, key: String) -> void:
	var warning := false
	var ranges := PackedStringArray()
	for id in flow.feeders:
		var branch: Dictionary = flow.feeders[id]
		warning = warning or branch.request > branch.capacity
		ranges.append("%s %d/%d" % [Words.feeder_mark(id), branch.request, branch.capacity])
	var label := Paint.label(15, Paint.RUST if warning else Paint.LIGHT, true, true)
	label.name = key
	label.text = ("▲ " if warning else "") + words.text(key) + " · " + "  /  ".join(ranges)
	parent.add_child(label)


func _route_building(id: String, flow: Dictionary, current: Dictionary) -> void:
	var row := HBoxContainer.new()
	Paint.spacing(row, 5)
	var text := VBoxContainer.new()
	Paint.spacing(text, 1)
	Paint.spread(text)
	var title := Paint.label(17, Paint.LIGHT, true, true)
	var spec: Dictionary = game.catalog.data.lines[id]
	var request: int = flow.lines[id].request
	title.text = "%s · %d" % [words.text(spec.name), request if request > 0 else int(spec.power)]
	text.add_child(title)
	var state := Paint.label(13, Paint.MUTED, false, true)
	state.text = words.text("routing_assignments", {"old": current.lines[id].feeder, "next": routing_draft[id]})
	text.add_child(state)
	var line: Dictionary = flow.lines[id]
	var reason := words.loss_reason(line, game.state.ward.battery)
	var next := Paint.label(13, Paint.RUST if not reason.is_empty() else Paint.MUTED, false, true)
	next.text = words.service(line) if reason.is_empty() else Words.service_mark(line.status) + " " + reason
	text.add_child(next)
	row.add_child(text)
	for feeder in ["A", "B"]:
		var button := Paint.button(Words.feeder_mark(feeder), func() -> void:
			routing_draft[id] = feeder
			routing_focus = id
			rebuild()
		, "accent" if routing_draft[id] == feeder else "quiet", 52)
		button.name = "Route_%s_%s" % [id, feeder]
		button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, 54)
		button.accessibility_name = words.text(spec.name) + " · " + feeder
		row.add_child(button)
	page.add_child(Paint.panel(row, Paint.PANEL, 9, 6, Paint.GOLD if routing_focus == id else Paint.PANEL_LINE))


func _job_result() -> void:
	var result: Dictionary = game.state.ward.last_result if kind == "paid_order" else game.state.ward.milestone_result
	_heading(words.text(kind))
	match kind:
		"market_result":
			_paragraph(words.text("market_result_power", {"n": result.peak, "s": result.battery_ticks}), Paint.GOLD)
			_paragraph(words.text("market_result_keep"))
		"pier_payment", "industry_payment":
			_paragraph(words.text("order_pay", {
				"base": result.base, "factor": words.factor(GridGame.multiplier(game.state.profile.prestige)), "pay": result.pay
			}), Paint.GOLD)
			_paragraph(words.text(kind + "_hint"))
		"paid_order":
			_paragraph(words.text(game.catalog.job(result.id).name))
			_paragraph(words.text("order_pay", {
				"base": result.base, "factor": words.factor(GridGame.multiplier(game.state.profile.prestige)), "pay": result.pay
			}), Paint.GOLD)
		"pier_result":
			_paragraph(words.text("pier_result_detail", {"n": result.peak, "s": result.progress.lift}), Paint.GOLD)
			_paragraph(words.text("market_result_keep"))
		"ferry_result", "campaign_result":
			_paragraph(words.text("plan_result_record", {
				"n": result.elapsed, "used": result.battery_energy, "left": result.finish_energy
			}), Paint.GOLD)
			if kind == "ferry_result":
				var completed := PackedStringArray()
				for task in game.catalog.job(result.id).program.tasks:
					if task.has("bonus") and result.progress[task.id] == int(task.seconds):
						completed.append(words.text(task.id))
				_paragraph(" · ".join(completed), Paint.LEAF)
			else:
				_paragraph(words.text("campaign_badge"), Paint.GOLD)
				var badge_key := "campaign_badge_earned" if result.get("earned_badge", false) else "campaign_badge_active"
				_paragraph(words.text(badge_key))
	if kind not in ["pier_payment", "industry_payment", "paid_order"]:
		_paragraph(words.text("paid", {"job": words.text(game.catalog.job(result.id).name), "pay": result.pay}), Paint.LIGHT)
	if kind == "campaign_result":
		footer.add_child(_button("campaign_stay", "dismiss", "", "accent"))
		footer.add_child(_button("campaign_choose", "campaign"))
	else:
		footer.add_child(_button("return_district", "dismiss", "", "accent"))


func _program_sheet() -> void:
	var active: Dictionary = game.state.ward.active
	var job := game.catalog.job(active.id)
	_heading(words.text(job.name if job.program.kind == "ferry" else "board"), true)
	var view := ProgramView.new()
	view.fill(game, words)
	view.selection.connect(func(id: String, value: Variant) -> void:
		chosen.emit("program_choice", {"id": id, "value": value})
	)
	page.add_child(view)
	_controls("dispatch_routes", "launch_program", "cancel")
	var row: HBoxContainer = footer.get_child(-1)
	row.get_child(1).disabled = not Program.ready(job.program, active)


func _campaign_sheet() -> void:
	_heading(words.text("campaign"))
	var ward: Dictionary = game.state.ward
	var profile: Dictionary = game.state.profile
	if profile.campaign_badge:
		_paragraph(words.text("campaign_badge"), Paint.GOLD)
		if not ward.active.is_empty():
			_paragraph(words.text("campaign_finish_shift"))
	else:
		_paragraph(words.text("campaign_finish_first"))
	for id in game.catalog.data.campaign:
		_campaign_district(id, ward, profile)
	footer.add_child(_button("close", "dismiss"))


func _campaign_district(id: String, ward: Dictionary, profile: Dictionary) -> void:
	var spec := game.catalog.district(id)
	var row := HBoxContainer.new()
	Paint.spacing(row, 8)
	var mark := DistrictMark.new()
	mark.icon = id
	mark.custom_minimum_size = Vector2(48, 48)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	var copy := VBoxContainer.new()
	Paint.spacing(copy, 2)
	Paint.spread(copy)
	var name_label := Paint.label(18, Paint.LIGHT, true, true)
	name_label.text = words.text(spec.name)
	copy.add_child(name_label)
	var contract := Paint.label(14, Paint.MUTED, false, true)
	contract.text = words.text("campaign_final_name", {"job": words.text(game.catalog.job(spec.final).name)})
	copy.add_child(contract)
	var completed: bool = profile.finals.has(id)
	var status := Paint.label(13, Paint.LEAF if completed else Paint.MUTED, true, true)
	var final_status := words.text("campaign_done" if completed else ("campaign_open" if id == ward.id else "campaign_locked"))
	status.text = (words.text("campaign_here") + " · " if id == ward.id else "") + final_status
	copy.add_child(status)
	row.add_child(copy)
	if profile.campaign_badge and id != ward.id:
		var button := _button("campaign_visit", "visit", id, "quiet", 52)
		button.name = "Visit_" + id
		button.custom_minimum_size.x = 76
		button.disabled = not ward.active.is_empty()
		row.add_child(button)
	page.add_child(Paint.panel(row, Paint.PANEL, 10, 7, Paint.GOLD if id == ward.id else Paint.PANEL_LINE))
