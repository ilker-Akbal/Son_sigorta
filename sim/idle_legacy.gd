extends RefCounted
## One-way compatibility adapter. Never start a campaign Session, which can
## upgrade its save in place, or settle orders against the new shared wallet.

const SaveStore = preload("res://sim/save_store.gd")
const GridGame = preload("res://sim/grid_game.gd")
const Catalog = preload("res://sim/catalog.gd")
const Ledger = preload("res://sim/iap_ledger.gd")


static func read_v4(directory: String) -> Dictionary:
	var game := GridGame.new(Catalog.new())
	var source := SaveStore.new(directory, game.valid_snapshot, game.migrate_legacy)
	var old := source.load_latest()
	if old.is_empty() or source.loaded_version != 4:
		return {}
	# Keep the complete original ledger, including pending purchases and owed
	# cash, in V4. Only theme history is meaningful to the idle economy.
	var shop := Ledger.empty()
	for key in old.shop.receipts:
		var receipt: Dictionary = old.shop.receipts[key]
		if Ledger.products[receipt.sku].has("theme"):
			shop.receipts[key] = receipt
	shop.selected = old.shop.selected
	return {"settings": old.profile.settings, "shop": shop}
