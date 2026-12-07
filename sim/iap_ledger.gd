extends RefCounted
## Stored in the same atomic snapshot as the district wallets.

static var products: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/iap_products.json"))


static func empty() -> Dictionary:
	return {"version": 1, "intents": {}, "receipts": {}, "owed": {}, "selected": ""}


static func owns(book: Dictionary, sku: String) -> bool:
	for receipt: Dictionary in book.receipts.values():
		if receipt.sku == sku and receipt.present and not receipt.revoked:
			return true
	return false


static func valid(book: Variant, districts: Dictionary) -> bool:
	if not book is Dictionary or book.get("version") != 1 or not book.get("selected") is String:
		return false
	for key in ["intents", "receipts", "owed"]:
		if not book.get(key) is Dictionary:
			return false
	for id in book.intents:
		var intent: Variant = book.intents[id]
		if not id is String or id.length() != 36 or not intent is Dictionary or not products.has(intent.get("sku")):
			return false
		if not (intent.get("ward") == "" or districts.has(intent.get("ward"))):
			return false
	for id in book.receipts:
		var row: Variant = book.receipts[id]
		if not id is String or id.length() != 64 or not id.is_valid_hex_number(false) or not row is Dictionary:
			return false
		if not products.has(row.get("sku")) or not row.get("revoked") is bool or not row.get("present") is bool or not row.get("market") in ["ios", "android", "test"]:
			return false
	for district in book.owed:
		if not districts.has(district) or not book.owed[district] is int or book.owed[district] <= 0:
			return false
	return book.selected == "" or (products.get(book.selected, {}).has("theme") and owns(book, book.selected))


static func settle_owed(state: Dictionary) -> void:
	if state.profile.completed.is_empty():
		return
	for district in state.shop.owed.keys():
		var wallet: Dictionary = state.ward if state.ward.get("id") == district else state.saved_wards.get(district, {})
		if not wallet.is_empty():
			wallet.cash += state.shop.owed[district]
			state.shop.owed.erase(district)
