extends RefCounted
## Stored in the same atomic snapshot as the district wallets.

const REMOVE_ADS := "com.sonsigorta.game.remove_ads"

static var products: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/iap_products.json"))


static func empty() -> Dictionary:
	return {"version": 1, "installation": "", "intents": {}, "receipts": {}, "owed": {}, "selected": ""}


static func owns(book: Dictionary, sku: String) -> bool:
	for receipt: Dictionary in book.receipts.values():
		if receipt.sku == sku and receipt.present and not receipt.revoked:
			return true
	return false


static func valid(book: Variant, districts: Dictionary) -> bool:
	if not book is Dictionary or book.get("version") != 1 or not book.get("selected") is String:
		return false
	if not book.get("installation") is String or not book.installation.length() in [0, 36]:
		return false
	for key in ["intents", "receipts", "owed"]:
		if not book.get(key) is Dictionary:
			return false
	for id in book.intents:
		var intent: Variant = book.intents[id]
		if not id is String or id.length() != 36 or not intent is Dictionary or not products.has(intent.get("sku")):
			return false
		if not (intent.get("ward") == "" or districts.has(intent.get("ward")) or (districts.is_empty() and intent.get("ward") is String)):
			return false
		if not intent.get("pending", false) is bool:
			return false
	for id in book.receipts:
		var row: Variant = book.receipts[id]
		if not id is String or id.length() != 64 or not id.is_valid_hex_number(false) or not row is Dictionary:
			return false
		if not products.has(row.get("sku")) or not row.get("revoked") is bool or not row.get("present") is bool:
			return false
		if not row.get("market") in ["ios", "android"] and not (OS.has_feature("editor") and row.get("market") == "test"):
			return false
	for key in book.owed:
		var receipt: Dictionary = book.receipts.get(key, {})
		if not districts.has(book.owed[key]) or receipt.is_empty() or receipt.revoked or not products[receipt.sku].has("credits"):
			return false
	return book.selected == "" or (products.get(book.selected, {}).has("theme") and owns(book, book.selected))


static func settle_owed(state: Dictionary) -> void:
	if state.profile.completed.is_empty():
		return
	for key in state.shop.owed.keys():
		var district: String = state.shop.owed[key]
		var wallet: Dictionary = state.ward if state.ward.get("id") == district else state.saved_wards.get(district, {})
		if not wallet.is_empty():
			wallet.cash += int(products[state.shop.receipts[key].sku].credits)
			state.shop.owed.erase(key)
