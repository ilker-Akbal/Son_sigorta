extends PanelContainer

signal changed(key: String, value: Variant)
signal dismissed
signal import_confirmed
signal more(page: String)
var privacy_required := false

const Style = preload("res://ui/idle_style.gd")
const Paint = preload("res://ui/palette.gd")
const Session = preload("res://sim/idle_session.gd")
const Words = preload("res://ui/words.gd")
const Ledger = preload("res://sim/iap_ledger.gd")

var session: Session
var words: Words
var confirming := false
var content: VBoxContainer
var scroll := ScrollContainer.new()


func _ready() -> void:
	add_theme_stylebox_override("panel", Paint.box(Style.INK, 24, Style.EDGE, 2))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(Paint.margins(scroll, 16, 14))


func back() -> void:
	if confirming:
		show_options(false)
	else:
		dismissed.emit()


func show_options(confirm := false) -> void:
	var focus_name := ""
	if content:
		var focused := get_viewport().gui_get_focus_owner()
		if focused and content.is_ancestor_of(focused):
			focus_name = focused.name
		scroll.remove_child(content)
		content.queue_free()
	confirming = confirm
	content = VBoxContainer.new()
	Paint.spread(content)
	Paint.spacing(content, 10)
	scroll.add_child(content)
	var top := HBoxContainer.new()
	content.add_child(top)
	var heading := Style.label(top, words.text("idle_import_title" if confirm else "settings"), 22, Style.PAPER, true)
	Paint.spread(heading)
	var close := Style.button(top, "CloseSettings", "", back)
	close.custom_minimum_size = Vector2(50, 50)
	close.accessibility_name = words.text("close")
	Style.place(Style.mark(close, "close", Style.PAPER), 12, 12, 26, 26)
	if confirm:
		_note(words.text("idle_confirm"))
		_command("Confirm", words.text("idle_apply"), import_confirmed.emit, true)
		_command("Cancel", words.text("cancel"), back)
	else:
		_command("Shop", words.text("idle_store"), more.emit.bind("store"), true)
		var settings: Dictionary = session.state.settings
		var language := "Türkçe" if words.language == "tr" else "English"
		_row("language", "idle_language", language, "en" if words.language == "tr" else "tr")
		for key in ["large_text", "reduced_motion", "effects", "ambience"]:
			_row(key, "idle_motion" if key == "reduced_motion" else key, words.text("idle_on" if settings[key] else "idle_off"), not settings[key])
		var themes := [""]
		for sku in Ledger.products:
			if Ledger.products[sku].has("theme") and Ledger.owns(session.state.shop, sku):
				themes.append(sku)
		if themes.size() > 1:
			var selected: String = session.state.shop.selected
			var theme_id: String = Ledger.products[selected].theme if selected in Ledger.products else "default"
			_row("theme", "idle_theme", words.text("idle_" + theme_id), themes[(themes.find(selected) + 1) % themes.size()])
		if privacy_required:
			_command("Choices", words.text("idle_choices"), more.emit.bind("choices"))
		_command("Privacy", words.text("idle_privacy"), more.emit.bind("privacy"))
		if session.has_legacy():
			_command("Import", words.text("idle_import"), show_options.bind(true))
		_note(words.text("idle_limit", {"n": int(session.offline_limit / 3600.0)}))
	var buttons := Paint.focusable(content)
	Paint.focus_order(buttons)
	for btn in buttons:
		if btn.name == focus_name:
			btn.grab_focus()
			return
	close.grab_focus()


func _row(key: String, label_key: String, value: String, next: Variant) -> void:
	var row := HBoxContainer.new()
	Paint.spacing(row, 8)
	content.add_child(row)
	var caption := Paint.label(17, Style.PAPER, false, true)
	caption.text = words.text(label_key)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Paint.spread(caption)
	row.add_child(caption)
	var btn := Style.button(row, key, value, changed.emit.bind(key, next), false, 17)
	btn.accessibility_name = caption.text + " · " + value
	btn.custom_minimum_size = Vector2(134, 52)


func _command(id: String, title: String, action: Callable, accent := false) -> void:
	var btn := Style.button(content, id, title, action, accent, 16)
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.custom_minimum_size.y = 56


func _note(text: String) -> void:
	var note := Paint.label(16, Style.DIM, false, true)
	note.text = text
	content.add_child(note)
