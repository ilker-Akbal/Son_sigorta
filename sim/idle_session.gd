extends "res://sim/idle_economy.gd"
## Each transaction settles production at the old rate, then publishes the
## new balances and ownership together after an atomic two-slot commit.

const SaveStore = preload("res://sim/save_store.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Legacy = preload("res://sim/idle_legacy.gd")
const VERSION := 2
const DIRECTORY := "idle-v2"
const CHECKPOINT_MS := 30000
const CLOCK_JUMP := 24 * 3600000
const SETTINGS := {"language": "tr", "large_text": false, "reduced_motion": false, "effects": true, "ambience": true}
# Frozen V1 production rates are consulted only for the last V1 offline period.
const OLD_RATES := {
	"bakery": [0, 2, 4, 7, 11, 17, 26], "apartment": [0, 3, 6, 10, 16, 24, 36],
	"grocery": [0, 5, 9, 15, 23, 35, 52], "tea": [0, 8, 14, 23, 36, 54, 81],
	"workshop": [0, 12, 21, 34, 52, 78, 117], "tram": [0, 20, 35, 56, 86, 129, 194]
}

var offline_gain := "0"
var offline_seconds := 0
var save_error: Error = OK
var damaged := false
var store: SaveStore

var _legacy: Dictionary
var _last_tick: int
var _unsaved_ms := 0
var _pending_resume := -1
var _retry_after := 0
var _migration_rate := -1


func _init(directory := SaveStore.player_directory(), language := "tr", now := int(Time.get_unix_time_from_system() * 1000.0)) -> void:
	super()
	store = SaveStore.new(directory.path_join(DIRECTORY), _valid_snapshot, _reject_legacy)
	state = store.load_latest()
	damaged = store.damaged
	if state.is_empty():
		state = _new_state(language, now)
		if not damaged:
			_load_v1(directory)
	if damaged:
		save_error = ERR_FILE_CORRUPT
		return
	if not state.legacy_imported and (FileAccess.file_exists(directory.path_join("slot-a.save"))
			or FileAccess.file_exists(directory.path_join("slot-b.save"))):
		_legacy = Legacy.read_v4(directory)
	resume(now)


func _new_state(language: String, now: int) -> Dictionary:
	var districts := {}
	var ranks := {}
	for row in data.buildings:
		if not districts.has(row.district):
			districts[row.district] = {"levels": {}}
		districts[row.district].levels[row.id] = 0
		ranks[row.id] = 0
	var settings := SETTINGS.duplicate()
	if language == "en":
		settings.language = language
	return {
		"idle_version": VERSION, "districts": districts,
		"balance": "0", "fraction": 0, "earned": "0", "earned_fraction": 0,
		"claimed": 0, "unspent": 0, "centre": int(data.centre.start_level),
		"global_rank": 0, "power_rank": 0, "building_rank": ranks,
		"prestige_unlocked": false, "goal": "income",
		"accounted_until": maxi(0, now), "settled_ranges": [], "settings": settings,
		"legacy_imported": false, "shop": Ledger.empty()
	}


func _load_v1(directory: String) -> void:
	var source := SaveStore.new(directory.path_join("idle-v1"), _valid_v1, _reject_legacy)
	var old := source.load_latest()
	damaged = source.damaged
	if old.is_empty():
		return
	# The old slots remain untouched, including after interrupted upgrades.
	state.balance = str(old.balance)
	state.accounted_until = old.accounted_until * 1000
	for span in old.settled_ranges:
		state.settled_ranges.append([span[0] * 1000, span[1] * 1000])
	for key in ["settings", "legacy_imported", "shop"]:
		state[key] = old[key]
	_migration_rate = 0
	for id in OLD_RATES:
		var previous: int = old.districts.cinar.levels[id]
		_levels(state, id)[id] = previous
		_migration_rate += OLD_RATES[id][previous]
	while capacity() < used():
		state.centre += 1
	state.prestige_unlocked = level(ids[int(data.prestige.unlock_connected_buildings) - 1]) > 0


func can_buy(id: String, mode := "one") -> bool:
	if damaged or _pending_resume >= 0 or mode not in MODES or not unlocked(id) or level(id) >= max_level(id):
		return false
	if level(id) == 0 and used() + power(id) > capacity():
		return false
	return Money.cmp(state.balance, price(id, mode)) >= 0


func buy(id: String, now: int, mode := "one") -> bool:
	tick(now)
	if not can_buy(id, mode):
		return false
	var candidate := state.duplicate(true)
	candidate.balance = Money.sub(state.balance, price(id, mode))
	_levels(candidate, id)[id] = target_level(id, mode)
	if id == ids[int(data.prestige.unlock_connected_buildings) - 1]:
		candidate.prestige_unlocked = true
	return _commit(candidate)


func upgrade_centre(now: int) -> bool:
	tick(now)
	if centre_full() or Money.cmp(state.balance, centre_price()) < 0:
		return false
	var candidate := state.duplicate(true)
	candidate.balance = Money.sub(state.balance, centre_price())
	candidate.centre += 1
	return _commit(candidate)


func reset(now: int) -> bool:
	tick(now)
	var award := pending()
	if not state.prestige_unlocked or award <= 0:
		return false
	var candidate := state.duplicate(true)
	candidate.claimed += award
	candidate.unspent += award
	candidate.centre = int(data.centre.start_level)
	candidate.balance = "0"
	candidate.fraction = 0
	for id in ids:
		_levels(candidate, id)[id] = 1 if id == ids[0] else 0
	return _commit(candidate)


func buy_plan(key: String, now: int) -> bool:
	tick(now)
	var cost := plan_cost(key)
	if cost <= 0 or state.unspent < cost:
		return false
	var candidate := state.duplicate(true)
	candidate.unspent -= cost
	match key:
		"income": candidate.global_rank += 1
		"power": candidate.power_rank += 1
		_: candidate.building_rank[key] += 1
	if candidate.goal == key and _plan_cost(candidate, key) == 0:
		candidate.goal = ""
	return _commit(candidate)


func pick_plan(key: String, now: int) -> bool:
	tick(now)
	if key != "" and plan_cost(key) == 0:
		return false
	var candidate := state.duplicate(true)
	candidate.goal = key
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


# The rate fits int64 even with every plan, but rate × elapsed does not.
# Fractional thousandths for local cash and lifetime production are distinct:
# a reset clears only local cash, and V1 migration never enters prestige E.
func _produce(snapshot: Dictionary, milliseconds: int, per_second: int, eligible := true) -> String:
	if milliseconds <= 0 or per_second == 0:
		return "0"
	var split := Money.divmod_small(Money.mul(str(milliseconds), per_second), 1000)
	var gain: String = split[0]
	snapshot.fraction += split[1]
	if snapshot.fraction >= 1000:
		gain = Money.add(gain, "1")
		snapshot.fraction -= 1000
	snapshot.balance = Money.add(snapshot.balance, gain)
	if eligible:
		snapshot.earned_fraction += split[1]
		var produced: String = split[0]
		if snapshot.earned_fraction >= 1000:
			produced = Money.add(produced, "1")
			snapshot.earned_fraction -= 1000
		snapshot.earned = Money.add(snapshot.earned, produced)
	return gain


func tick(now: int) -> bool:
	# The screen supplies active monotonic milliseconds anchored at resume.
	if damaged or now <= _last_tick:
		return false
	if _pending_resume >= 0:
		if now < _retry_after:
			return false
		resume(_pending_resume)
		if _pending_resume >= 0:
			_retry_after = now + 1000
			return false
	var elapsed := now - _last_tick
	_last_tick = now
	_advance_clock(state, now)
	var per_second := rate()
	if per_second == 0:
		return false
	var gain := _produce(state, elapsed, per_second)
	_unsaved_ms += elapsed
	# Failed background writes should not cause disk I/O every frame.
	if _unsaved_ms >= CHECKPOINT_MS and now >= _retry_after and not _commit(state):
		_retry_after = now + 1000
	return gain != "0"


func flush(now: int) -> bool:
	if _pending_resume >= 0:
		resume(_pending_resume)
		if _pending_resume >= 0:
			return false
	tick(now)
	return _commit(state) if _unsaved_ms > 0 else save_error == OK


func resume(now: int) -> bool:
	offline_seconds = 0
	offline_gain = "0"
	if damaged:
		return false
	_last_tick = maxi(now, 0)
	_pending_resume = -1
	var migrating := _migration_rate >= 0
	var per_second := _migration_rate if migrating else rate()
	if per_second == 0 and not migrating:
		state.accounted_until = _last_tick
		return false
	var candidate := state.duplicate(true)
	var elapsed := mini(_advance_clock(candidate, _last_tick), offline_limit * 1000)
	if not migrating and candidate.accounted_until == state.accounted_until:
		return false
	var gain := _produce(candidate, elapsed, per_second, not migrating)
	# Never show or spend an award until its interval is durable too.
	if not _commit(candidate):
		_pending_resume = _last_tick
		_retry_after = _last_tick + 1000
		return false
	_migration_rate = -1
	@warning_ignore("integer_division")
	offline_seconds = elapsed / 1000
	offline_gain = gain
	return gain != "0"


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
	var start := previous if now - previous <= CLOCK_JUMP else now - offline_limit * 1000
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
	_unsaved_ms = 0
	_retry_after = 0
	return true


func _reject_legacy(_snapshot: Dictionary, _version: int) -> Dictionary:
	return {}


func _valid_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.get("idle_version") != VERSION or not _valid_common(snapshot):
		return false
	if not Money.valid(snapshot.get("balance")) or not Money.valid(snapshot.get("earned")):
		return false
	var plans: Dictionary = data.prestige
	if not _bounded(snapshot.get("fraction"), 999) or not _bounded(snapshot.get("earned_fraction"), 999):
		return false
	if not _bounded(snapshot.get("claimed"), points(snapshot.earned)) or not _bounded(snapshot.get("unspent"), snapshot.claimed):
		return false
	if not _bounded(snapshot.get("centre"), data.centre.ordinary_next_upgrade_prices.size()):
		return false
	if not _bounded(snapshot.get("global_rank"), plans.global_income_rank_prices.size()):
		return false
	if not _bounded(snapshot.get("power_rank"), int(plans.power_perk_max_rank)):
		return false
	if not snapshot.get("building_rank") is Dictionary or snapshot.building_rank.size() != ids.size():
		return false
	if not snapshot.get("districts") is Dictionary or not snapshot.get("prestige_unlocked") is bool:
		return false
	var count := 0
	var load := 0
	var seen := {}
	var spent := int(plans.power_perk_price) * int(snapshot.power_rank)
	for rank in range(snapshot.global_rank):
		spent += int(plans.global_income_rank_prices[rank])
	for id in ids:
		var district: String = _businesses[id].district
		var saved: Variant = snapshot.districts.get(district)
		if not saved is Dictionary or not saved.get("levels") is Dictionary:
			return false
		seen[district] = seen.get(district, 0) + 1
		var value: Variant = saved.levels.get(id)
		if not _bounded(value, max_level(id)):
			return false
		if value > 0:
			if ids[count] != id:
				return false
			count += 1
			load += power(id)
		if not _bounded(snapshot.building_rank.get(id), int(plans.per_building_income_perk_max_rank)):
			return false
		spent += int(plans.per_building_income_perk_price) * int(snapshot.building_rank[id])
	if snapshot.districts.size() != seen.size():
		return false
	for district in seen:
		if snapshot.districts[district].levels.size() != seen[district]:
			return false
	if load > _capacity(snapshot.centre, snapshot.power_rank) or spent != snapshot.claimed - snapshot.unspent:
		return false
	if snapshot.prestige_unlocked != (snapshot.claimed > 0 or count >= int(plans.unlock_connected_buildings)):
		return false
	if snapshot.claimed > 0 and count == 0:
		return false
	return snapshot.get("goal") is String and (snapshot.goal == "" or _plan_cost(snapshot, snapshot.goal) > 0)


func _valid_v1(snapshot: Dictionary) -> bool:
	if snapshot.get("idle_version") != 1 or not _valid_common(snapshot):
		return false
	if not snapshot.get("balance") is int or snapshot.balance < 0:
		return false
	if not snapshot.get("districts") is Dictionary or snapshot.districts.size() != 1:
		return false
	var district: Variant = snapshot.districts.get("cinar")
	if not district is Dictionary or not district.get("levels") is Dictionary or district.levels.size() != OLD_RATES.size():
		return false
	var available := true
	for id in OLD_RATES:
		var previous: Variant = district.levels.get(id)
		if not _bounded(previous, OLD_RATES[id].size() - 1) or (previous > 0 and not available):
			return false
		available = previous > 0
	return true


func _bounded(value: Variant, upper: int) -> bool:
	return value is int and value >= 0 and value <= upper


func _valid_common(snapshot: Dictionary) -> bool:
	if not snapshot.get("legacy_imported") is bool:
		return false
	# V1 seconds must fit after exact conversion to milliseconds.
	var latest := 9223372036854775 if snapshot.idle_version == 1 else 9223372036854775807
	if not _bounded(snapshot.get("accounted_until"), latest):
		return false
	if not snapshot.get("settled_ranges") is Array:
		return false
	var previous_end := -1
	for span in snapshot.settled_ranges:
		if not span is Array or span.size() != 2 or not span[0] is int or not span[1] is int:
			return false
		if span[0] <= previous_end or span[0] >= span[1] or span[1] > latest:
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
	return true
