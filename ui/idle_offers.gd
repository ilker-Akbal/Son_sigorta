extends PanelContainer
## Store and optional offers share a modal surface, with permanent exit
## controls outside the scrolling content.
const Style = preload("res://ui/idle_style.gd")
const Paint = preload("res://ui/palette.gd")
const Amount = preload("res://ui/idle_amount.gd")
const Shop = preload("res://sim/iap_shop.gd")
const Ads = preload("res://sim/idle_ads.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Money = preload("res://sim/idle_money.gd")
const Words = preload("res://ui/words.gd")
signal dismissed
signal confirm
signal selected(sku: String)

var shop: Shop
var ads: Ads
var words: Words
var page := ""
var kind := ""
var offer := {}
var cards := {}
var header: Label
var close: Button
var scroll := ScrollContainer.new()
var content := VBoxContainer.new()
var primary: Button
var back: Button
var status: Label
var _detail: Label
var _retry: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", Paint.box(Style.INK, 24, Style.EDGE, 2))
	var box := VBoxContainer.new()
	add_child(Paint.margins(box, 16, 16))
	Paint.spacing(box, 10)
	var row := HBoxContainer.new()
	box.add_child(row)
	header = _text(row, "", Style.PAPER, 22, true)
	close = Style.button(row, "CloseOffer", "", dismissed.emit)
	close.custom_minimum_size = Vector2(48,48)
	Style.place(Style.mark(close, "close", Style.PAPER), 11,11,26,26)
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	Paint.spread(content)
	Paint.spacing(content, 12)
	scroll.add_child(content)
	var footer := HBoxContainer.new()
	box.add_child(footer)
	status = _text(footer, "", Style.DIM, 15, true)
	status.custom_minimum_size.x = 252
	_retry = Style.button(footer, "Retry", "", _reload, false, 15)
	_retry.custom_minimum_size = Vector2(128, 48)
	primary = Style.button(box, "Accept", "", confirm.emit, true)
	primary.custom_minimum_size.y = 56
	back = Style.button(box, "Back", "", dismissed.emit)
	back.custom_minimum_size.y = 52
	hide()


func _reload() -> void:
	shop.refresh()


func _text(parent: Control, value: String, tone: Color, pt: int, bold := false) -> Label:
	var label := Paint.label(pt, tone, bold, true)
	parent.add_child(label)
	label.size.x = 375
	label.text = value
	Paint.spread(label)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func present(which: String, key := "") -> void:
	page = which
	kind = key
	cards.clear()
	offer = {}
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	show()
	close.accessibility_name = words.text("close")
	scroll.scroll_vertical = 0
	back.visible = which != "store"
	back.text = words.text("continue" if page == "offline" else "cancel")
	_retry.hide()
	status.hide()
	primary.show()
	primary.disabled = false
	match page:
		"store":
			header.text = words.text("shop")
			_retry.text = words.text("shop_retry")
			for sku in Ledger.products:
				_product(sku)
			primary.text = words.text("shop_restore")
		"monument":
			header.text = words.text("idle_site_" + kind)
			_text(content, words.text("idle_district_" + kind), Style.GOLD, 18, true)
			_text(content, words.text("idle_speed"), Style.MINT, 20, true)
			_detail = _text(content, "", Style.PAPER, 17)
			primary.text = words.text("idle_build")
		"offline":
			header.text = words.text("idle_away")
			_detail = _text(content, "", Style.MINT, 22, true)
		"reward":
			header.text = words.text("idle_ad")
			offer = ads.quote(kind)
			if not offer.is_empty():
				_text(content, words.text("idle_offer_" + kind, {"n": Amount.full(offer.amount, words)}), Style.GOLD, 21, true)
				_text(content, words.text("idle_benefit_" + kind), Style.PAPER, 17)
			primary.text = words.text("idle_watch")
		"privacy":
			header.text = words.text("idle_privacy")
			_text(content, words.text("idle_data"), Style.PAPER, 17)
			_text(content, words.text("idle_report"), Style.DIM, 17)
			primary.text = words.text("idle_support")
			back.text = words.text("close")
	refresh()
	Paint.focus_order(Paint.focusable(self))
	close.grab_focus()


func _product(sku: String) -> void:
	var item: Dictionary = Ledger.products[sku]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Paint.box(Style.BASE,16, Style.MINT if sku == Ledger.REMOVE_ADS else Style.EDGE,1))
	content.add_child(panel)
	var box := VBoxContainer.new()
	Paint.spacing(box, 6)
	panel.add_child(Paint.margins(box,12,12))
	var title: String = item[words.language][0]
	var description: String = item[words.language][1]
	if item.has("credits"):
		title = words.text("idle_cash_pack", {"n": int(item.credits)})
		description = words.text("idle_paid")
	if sku == Ledger.REMOVE_ADS:
		description = words.text("idle_remove_detail")
	_text(box, title, Style.PAPER, 19, true)
	_text(box, description, Style.DIM, 16)
	var button := Style.button(box, "Buy_" + sku.get_slice(".", 3), "", selected.emit.bind(sku), true, 17)
	button.custom_minimum_size.y = 52
	cards[sku] = button


func refresh() -> void:
	if not visible:
		return
	var game := shop.idle
	match page:
		"store":
			primary.disabled = not shop.provider.supported or shop.busy() or game.native_active
			status.show()
			_retry.visible = shop.provider.supported and not shop.busy() and shop.status in ["failed","offline","unavailable","save_failed"]
			status.text = words.text("shop_" + shop.status)
			if shop.status == "available":
				status.text = words.text("idle_paid_left", {"n": Amount.full(game.state.paid, words)})
			elif shop.status == "restoring":
				status.text = words.text("idle_restoring")
			for sku in cards:
				var item: Dictionary = Ledger.products[sku]
				var button: Button = cards[sku]
				var owned: bool = item.type == "non_consumable" and Ledger.owns(game.state.shop, sku)
				var label := "—"
				button.disabled = not shop.can_buy(sku)
				if owned:
					label = words.text("idle_owned")
					if item.has("theme"):
						button.disabled = shop.busy()
						label = words.text("shop_default" if game.state.shop.selected == sku else "shop_use")
				elif shop.prices.has(sku):
					label = words.text("shop_buy") + " · " + shop.prices[sku]
				Style.fit_button(button, label)
				button.accessibility_name = item[words.language][0] + " · " + label
		"offline":
			var amount: String = game.state.ads.offline.amount
			_detail.text = words.text("idle_away_gain", {"n": Amount.full(amount, words)})
			offer = ads.quote("offline")
			primary.visible = not offer.is_empty()
			Style.fit_button(primary, words.text("idle_away_more", {"n": Amount.short(amount, words)}))
		"reward":
			var expired := offer.is_empty() or ads.quote(kind).is_empty()
			primary.disabled = expired
			status.visible = expired
			status.text = words.text("idle_no_ad")
		"monument":
			var active: bool = game.state.monuments[kind] == 2
			var cost := game.monument_cost(kind)
			_detail.text = words.text("idle_owned") if active else words.text("idle_site_cost", {"n": Amount.full(cost, words)})
			primary.visible = not active
			primary.disabled = Money.cmp(game.state.balance, cost) < 0
			back.text = words.text("close" if active else "cancel")
	if game.save_error != OK:
		status.show()
		status.text = words.text("idle_save_error")
