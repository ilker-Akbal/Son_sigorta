extends RefCounted
## Integer credits and seconds. All districts contribute to one wallet.
## SaveStore supplies the checksummed, two-slot envelope. The idle payload
## has its own version and directory, independent of the campaign format.

const SaveStore = preload("res://sim/save_store.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Legacy = preload("res://sim/idle_legacy.gd")
const VERSION := 1
const DIRECTORY := "idle-v1"
const DISTRICT := "cinar"
const CHECKPOINT_SECONDS := 30
const CLOCK_JUMP := 24 * 3600
const SETTINGS := {"language": "tr", "large_text": false, "reduced_motion": false, "effects": true, "ambience": true}

var state: Dictionary
var ids: Array[String] = []
var visual_levels: Array[int] = []
var offline_limit: int
var offline_gain := 0
var offline_seconds := 0
var save_error: Error = OK
var damaged := false
var store: SaveStore

var _districts: Dictionary
var _legacy: Dictionary
var _last_tick: int
var _unsaved_seconds := 0
var _pending_resume := -1


func _init(directory := SaveStore.player_directory(), language := "tr", now := int(Time.get_unix_time_from_system())) -> void:
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/idle.json"))
	_districts = content.districts
	ids.assign(_districts[DISTRICT].order)
	for threshold in content.visual_levels:
		visual_levels.append(int(threshold))
	offline_limit = int(content.offline_limit)
	store = SaveStore.new(directory.path_join(DIRECTORY), _valid_snapshot, _reject_legacy)
	state = store.load_latest()
	damaged = store.damaged
	if state.is_empty():
		state = _new_state(language, now)
	if damaged:
		save_error = ERR_FILE_CORRUPT
		return
	if not state.legacy_imported and (FileAccess.file_exists(directory.path_join("slot-a.save"))
			or FileAccess.file_exists(directory.path_join("slot-b.save"))):
		_legacy = Legacy.read_v4(directory)
	resume(now)


func _new_state(language: String, now: int) -> Dictionary:
	var districts := {}
	for district in _districts:
		var levels := {}
		for id in _districts[district].order:
			levels[id] = 0
		districts[district] = {"levels": levels}
	var settings := SETTINGS.duplicate()
	if language == "en":
		settings.language = language
	return {
		"idle_version": VERSION, "districts": districts, "balance": 0,
		"accounted_until": maxi(0, now), "settled_ranges": [], "settings": settings,
		"legacy_imported": false, "shop": Ledger.empty()
	}


func level(id: String) -> int:
	return state.districts[DISTRICT].levels.get(id, 0)


func max_level(id: String) -> int:
	return _districts[DISTRICT].businesses[id].income.size() if id in ids else 0


func stage(id: String) -> int:
	return visual_levels.bsearch(level(id), false)


func price(id: String) -> int:
	var current := level(id)
	return int(_districts[DISTRICT].businesses[id].price[current]) if current < max_level(id) else 0


func income(id: String) -> int:
	return _income(DISTRICT, id, level(id))


func next_income(id: String) -> int:
	return _income(DISTRICT, id, mini(level(id) + 1, max_level(id)))


func _income(district: String, id: String, at_level: int) -> int:
	return int(_districts[district].businesses[id].income[at_level - 1]) if at_level > 0 else 0


func rate() -> int:
	var total := 0
	for district in state.districts:
		var levels: Dictionary = state.districts[district].levels
		for id in levels:
			total += _income(district, id, levels[id])
	return total


func unlocked(id: String) -> bool:
	var index := ids.find(id)
	return index == 0 or (index > 0 and level(ids[index - 1]) > 0)


func target() -> String:
	# Independent of the clock and wallet, including when saving for a purchase.
	var best := ""
	for id in ids:
		if unlocked(id) and level(id) < max_level(id) and (best.is_empty() or price(id) < price(best)):
			best = id
	return best


func completed() -> bool:
	return target().is_empty()


func can_buy(id: String) -> bool:
	return not damaged and _pending_resume < 0 and unlocked(id) and level(id) < max_level(id) and state.balance >= price(id)


func buy(id: String, now: int) -> bool:
	# Settle all elapsed seconds at the old rate before changing production.
	tick(now)
	if not can_buy(id):
		return false
	var candidate := state.duplicate(true)
	candidate.balance -= price(id)
	candidate.districts[DISTRICT].levels[id] += 1
	return _commit(candidate)


func set_option(key: String, value: Variant, now: int) -> bool:
	tick(now)
	var candidate := state.duplicate(true)
	if key == "theme":
		if not value is String or (value != "" and not Ledger.owns(state.shop, value)):
			return false
		candidate.shop.selected = value
	elif key == "language" and value in ["tr", "en"]:
		candidate.settings.language = value
	elif key != "language" and SETTINGS.has(key) and value is bool:
		candidate.settings[key] = value
	else:
		return false
	return _commit(candidate)


func has_legacy() -> bool:
	return not _legacy.is_empty()


func import_legacy(now: int) -> bool:
	if not has_legacy():
		return false
	tick(now)
	var candidate := state.duplicate(true)
	for key in SETTINGS:
		candidate.settings[key] = _legacy.settings.get(key, SETTINGS[key])
	candidate.shop = _legacy.shop
	candidate.legacy_imported = true
	if not _commit(candidate):
		return false
	_legacy = {}
	return true


func tick(now: int) -> bool:
	# Active time uses monotonic seconds, even when wall time moved back.
	if damaged or now <= _last_tick:
		return false
	if _pending_resume >= 0:
		resume(_pending_resume)
		if _pending_resume >= 0:
			return false
	var elapsed := now - _last_tick
	_last_tick = now
	_advance_clock(state, now)
	var gain := rate() * elapsed
	if gain == 0:
		return false
	state.balance += gain
	_unsaved_seconds += elapsed
	if _unsaved_seconds >= CHECKPOINT_SECONDS:
		_commit(state)
	return true


func flush(now: int) -> bool:
	if _pending_resume >= 0:
		resume(_pending_resume)
		if _pending_resume >= 0:
			return false
	tick(now)
	return _commit(state) if _unsaved_seconds > 0 else save_error == OK


func resume(now: int) -> bool:
	offline_seconds = 0
	offline_gain = 0
	if damaged:
		return false
	_last_tick = maxi(now, 0)
	_pending_resume = -1
	if rate() == 0:
		state.accounted_until = _last_tick
		return false
	var candidate := state.duplicate(true)
	var elapsed := mini(_advance_clock(candidate, _last_tick), offline_limit)
	if candidate.accounted_until == state.accounted_until:
		return false
	var gain := elapsed * rate()
	candidate.balance += gain
	# Never show or spend an award until its interval is durable too.
	if not _commit(candidate):
		_pending_resume = _last_tick
		return false
	offline_seconds = elapsed
	offline_gain = gain
	return gain > 0


func _advance_clock(snapshot: Dictionary, now: int) -> int:
	var previous: int = snapshot.accounted_until
	if now <= previous:
		if previous - now > CLOCK_JUMP:
			snapshot.accounted_until = now
		return 0
	snapshot.accounted_until = now
	# Ordinary intervals are consumed in full, even over the payout cap.
	# For a possible future-date jump, reserve only the paid window at its
	# destination so play can resume after correction to the real date.
	var start := previous if now - previous <= CLOCK_JUMP else now - offline_limit
	var elapsed := now - start
	var spans: Array = snapshot.settled_ranges
	var low := start
	var high := now
	var insert_at := spans.size()
	# Subtract already settled seconds and coalesce touching intervals.
	# A normal clock keeps one range regardless of the number of sessions.
	for index in range(spans.size() - 1, -1, -1):
		var span: Array = spans[index]
		if span[1] < low:
			break
		insert_at = index
		if span[0] > high:
			continue
		elapsed -= maxi(0, mini(now, span[1]) - maxi(start, span[0]))
		low = mini(low, span[0])
		high = maxi(high, span[1])
		spans.remove_at(index)
	spans.insert(insert_at, [low, high])
	return elapsed


func _commit(candidate: Dictionary) -> bool:
	if damaged or _pending_resume >= 0:
		return false
	save_error = store.commit(candidate)
	if save_error != OK:
		return false
	state = candidate
	_unsaved_seconds = 0
	return true


func _reject_legacy(_snapshot: Dictionary, _version: int) -> Dictionary:
	return {}


func _valid_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.get("idle_version") != VERSION or not snapshot.get("legacy_imported") is bool:
		return false
	for key in ["balance", "accounted_until"]:
		if not snapshot.get(key) is int or snapshot[key] < 0:
			return false
	if not snapshot.get("settled_ranges") is Array:
		return false
	var previous_end := -1
	for span in snapshot.settled_ranges:
		if not span is Array or span.size() != 2 or not span[0] is int or not span[1] is int:
			return false
		if span[0] <= previous_end or span[0] >= span[1]:
			return false
		previous_end = span[1]
	if not snapshot.get("settings") is Dictionary or snapshot.settings.get("language") not in ["tr", "en"]:
		return false
	for key in SETTINGS:
		if typeof(snapshot.settings.get(key)) != typeof(SETTINGS[key]):
			return false
	if not Ledger.valid(snapshot.get("shop"), {}) or not snapshot.shop.intents.is_empty():
		return false
	for receipt in snapshot.shop.receipts.values():
		if not Ledger.products[receipt.sku].has("theme"):
			return false
	if not snapshot.get("districts") is Dictionary or snapshot.districts.size() != _districts.size():
		return false
	for district in _districts:
		var saved: Variant = snapshot.districts.get(district)
		var spec: Dictionary = _districts[district]
		if not saved is Dictionary or not saved.get("levels") is Dictionary or saved.levels.size() != spec.order.size():
			return false
		var available := true
		for id in spec.order:
			var value: Variant = saved.levels.get(id)
			if not value is int or value < 0 or value > spec.businesses[id].income.size():
				return false
			if value > 0 and not available:
				return false
			available = value > 0
	return true
