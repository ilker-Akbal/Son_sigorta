extends RefCounted
## One-way compatibility adapter. Never start a campaign Session, which can
## upgrade its save in place. Import purchases into the idle snapshot only.

const SaveStore = preload("res://sim/save_store.gd")
const GridGame = preload("res://sim/grid_game.gd")
const Catalog = preload("res://sim/catalog.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Money = preload("res://sim/idle_money.gd")


static func read_v4(directory: String) -> Dictionary:
	var game := GridGame.new(Catalog.new())
	var source := SaveStore.new(directory, game.valid_snapshot, game.migrate_legacy)
	var old := source.load_latest()
	if old.is_empty() or source.loaded_version != 4:
		return {}
	return {"settings": old.profile.settings, "shop": old.shop}


static func merge_shop(candidate: Dictionary, legacy: Dictionary, restore_theme := true) -> void:
	# Never replay previously delivered consumables. Only the V4 "owed"
	# queue certifies a verified transaction was still awaiting delivery.
	var book: Dictionary = candidate.shop
	if book.installation.is_empty():
		book.installation = legacy.installation
	book.intents.merge(legacy.intents, false)
	for key in legacy.receipts:
		if book.receipts.has(key):
			continue
		var receipt: Dictionary = legacy.receipts[key]
		book.receipts[key] = receipt.duplicate()
		if legacy.owed.has(key) and not receipt.revoked:
			var credits := str(int(Ledger.products[receipt.sku].credits))
			candidate.balance = Money.add(candidate.balance, credits)
			candidate.paid = Money.add(candidate.paid, credits)
	if restore_theme and book.selected.is_empty() and Ledger.owns(book, legacy.selected):
		book.selected = legacy.selected
