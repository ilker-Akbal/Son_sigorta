extends "res://sim/idle_economy.gd"
## Each transaction settles production at the old rate, then publishes the
## new balances and ownership together after an atomic two-slot commit.

const SaveStore = preload("res://sim/save_store.gd")
const Ledger = preload("res://sim/iap_ledger.gd")
const Legacy = preload("res://sim/idle_legacy.gd")
signal cycle_paid(id: String)

const VERSION := 31
const DIRECTORY := "idle-v3-1"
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
var _migration_from := 0
var _migration_rate := "0"


func _init(directory := SaveStore.player_directory(), language := "tr", now := int(Time.get_unix_time_from_system() * 1000.0)) -> void:
	super()
	store = SaveStore.new(directory.path_join(DIRECTORY), _valid_snapshot, _reject_legacy)
	state = store.load_latest()
	damaged = store.damaged
	if state.is_empty():
		state = _new_state(language, now)
		if not damaged:
			_load_previous(directory, 3)
		if _migration_from == 0 and not damaged:
			_load_previous(directory, 2)
		if _migration_from == 0 and not damaged:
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
	var cycles := {}
	var district_ranks := {}
	for row in data.buildings:
		if not districts.has(row.district):
			districts[row.district] = {"levels": {}}
			district_ranks[row.district] = 0
		districts[row.district].levels[row.id] = 0
		ranks[row.id] = 0
		cycles[row.id] = {"phase": 0, "bank": "0"}
	var settings := SETTINGS.duplicate()
	if language == "en":
		settings.language = language
	return {
		"idle_version": VERSION, "districts": districts, "cycles": cycles,
		"district_rank": district_ranks, "anchor_earned": "0", "anchor_points": "0",
		"prior_anchor": "", "old_plans": {}, "v3_plans": {}, "carry": 0, "earned_carry": 0,
		"balance": "0", "fraction": 0, "earned": "0", "earned_fraction": 0,
		"claimed": "0", "unspent": "0", "centre": int(data.centre.start_level),
		"global_rank": 0, "power_rank": 0, "building_rank": ranks,
		"prestige_unlocked": false, "goal": "income",
		"accounted_until": maxi(0, now), "settled_ranges": [], "settings": settings,
		"legacy_imported": false, "shop": Ledger.empty()
	}


func _v2_points(earned: String) -> int:
	var previous: Dictionary = data.v2_prestige
	var low := 0
	var high := int(previous.max_lifetime_points)
	while low < high:
		var q := (low + high + 1) >> 1
		if Money.cmp(earned, previous.thresholds[str(q)]) >= 0:
			low = q
		else:
			high = q - 1
	return low


func _previous_points(earned: String, prior_anchor: String) -> int:
	# A V3 profile can itself have a V2 starting point. In that case the
	# old earned award was already offset. Preserve both offsets exactly.
	if prior_anchor == "":
		return _v2_points(earned)
	return _v2_points(prior_anchor) + Curves.v3_points(earned) - Curves.v3_points(prior_anchor)


func _anchor(snapshot: Dictionary) -> void:
	snapshot.anchor_earned = snapshot.earned
	snapshot.anchor_points = str(_previous_points(snapshot.earned, snapshot.prior_anchor))


func _load_previous(directory: String, version: int) -> void:
	var source := SaveStore.new(directory.path_join("idle-v%d" % version), _valid_grid.bind(version), _reject_legacy)
	var old := source.load_latest()
	damaged = source.damaged
	if old.is_empty():
		return
	# Copy only fields validated for the outgoing version. All previous
	# slots remain untouched, including when the first V3.1 write fails.
	for key in ["balance", "fraction", "earned", "earned_fraction",
				"centre", "districts", "global_rank", "power_rank", "building_rank",
				"prestige_unlocked", "goal", "accounted_until", "settled_ranges",
				"legacy_imported", "settings", "shop"]:
		state[key] = old[key]
	state.claimed = str(old.claimed)
	state.unspent = str(old.unspent)
	_migration_from = version
	if version == 3:
		state.prior_anchor = old.anchor_earned
		state.old_plans = old.old_plans
		state.district_rank = old.district_rank
		# Thirds of a millisecond for S=3 require three times as many
		# subdivisions. The phase and monetary value are unchanged.
		state.carry = old.carry * 3
		state.earned_carry = old.earned_carry * 3
		for id in ids:
			var cycle: Dictionary = old.cycles[id]
			state.cycles[id] = {"phase": cycle.phase, "bank": Money.mul(cycle.bank, 3)}
	else:
		for id in ids:
			_migration_rate = Money.add(_migration_rate, v3_income(id))
	# The two cumulative rank ledgers let validation price each historical
	# plan under the rules in force at the time of its purchase.
	var bought: Dictionary = {"income": old.global_rank, "power": old.power_rank}
	for id in ids:
		if old.building_rank[id] > 0:
			bought[id] = old.building_rank[id]
	if version == 2:
		state.old_plans = bought.duplicate()
	else:
		bought.merge(old.district_rank)
	state.v3_plans = bought
	# Show the pre-settlement entitlement if an interrupted migration
	# leaves the old state displayed. The final anchor is committed below.
	_anchor(state)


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
	_migration_from = 1
	for id in OLD_RATES:
		var previous: int = old.districts.cinar.levels[id]
		_levels(state, id)[id] = previous
		_migration_rate = Money.add(_migration_rate, str(OLD_RATES[id][previous]))
	while capacity() < used():
		state.centre += 1
	state.prestige_unlocked = level(ids[int(data.prestige.unlock_connected_buildings) - 1]) > 0


func can_buy(id: String, mode := "one") -> bool:
	if damaged or _pending_resume >= 0 or mode not in MODES or not unlocked(id):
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
	if not state.prestige_unlocked or award == "0":
		return false
	var candidate := state.duplicate(true)
	candidate.claimed = Money.add(candidate.claimed, award)
	candidate.unspent = Money.add(candidate.unspent, award)
	candidate.centre = int(data.centre.start_level)
	candidate.balance = "0"
	candidate.fraction = 0
	candidate.carry = 0
	for id in ids:
		_levels(candidate, id)[id] = 1 if id == ids[0] else 0
		candidate.cycles[id] = {"phase": 0, "bank": "0"}
	return _commit(candidate)


func buy_plan(key: String, now: int) -> bool:
	tick(now)
	var cost := plan_cost(key)
	if cost == "0" or Money.cmp(state.unspent, cost) < 0:
		return false
	var candidate := state.duplicate(true)
	candidate.unspent = Money.sub(candidate.unspent, cost)
	match key:
		"income": candidate.global_rank += 1
		"power": candidate.power_rank += 1
		_:
			if candidate.district_rank.has(key):
				candidate.district_rank[key] += 1
			else:
				candidate.building_rank[key] += 1
	if candidate.goal == key and _plan_cost(candidate, key) == "0":
		candidate.goal = ""
	return _commit(candidate)


func pick_plan(key: String, now: int) -> bool:
	tick(now)
	if key != "" and plan_cost(key) == "0":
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


# Keep V2 millifractions in their original units. A progress-preserving
# duration change can end a cycle between two milliseconds, so also carry
# sub-millisecond credit units. Local and lifetime balances are independent.
func _credit(snapshot: Dictionary, amount: String, eligible := true) -> String:
	if amount == "0":
		return "0"
	var split := Money.divmod_small(amount, CREDIT_UNITS)
	var gain: String = split[0]
	var fraction: int = snapshot.fraction * SUBUNITS + snapshot.carry + split[1]
	if fraction >= CREDIT_UNITS:
		fraction -= CREDIT_UNITS
		gain = Money.add(gain, "1")
	@warning_ignore("integer_division")
	snapshot.fraction = fraction / SUBUNITS
	snapshot.carry = fraction % SUBUNITS
	snapshot.balance = Money.add(snapshot.balance, gain)
	if eligible:
		var produced: String = split[0]
		fraction = snapshot.earned_fraction * SUBUNITS + snapshot.earned_carry + split[1]
		if fraction >= CREDIT_UNITS:
			fraction -= CREDIT_UNITS
			produced = Money.add(produced, "1")
		@warning_ignore("integer_division")
		snapshot.earned_fraction = fraction / SUBUNITS
		snapshot.earned_carry = fraction % SUBUNITS
		snapshot.earned = Money.add(snapshot.earned, produced)
	return gain


func _produce(snapshot: Dictionary, milliseconds: int, live := false, previous := false) -> String:
	if milliseconds <= 0:
		return "0"
	var paid := "0"
	var notify: Array[String] = []
	for id in ids:
		if level(id) == 0:
			continue
		var duration := v3_cycle_ms(id) * 3 if previous else cycle_ticks(id)
		var cycle: Dictionary = snapshot.cycles[id]
		var average := v3_income(id) if previous else income(id)
		# Durations are in thirds of a millisecond. A whole duration in
		# milliseconds is exactly three cycles, so taking this modulus
		# removes only complete cycles, even for a 4/3-second period.
		assert(SUBUNITS % duration == 0)
		@warning_ignore("integer_division")
		var delta := (milliseconds % duration) * (SUBUNITS / duration)
		var phase: int = cycle.phase + delta
		cycle.phase = phase % PHASE_UNITS
		# Value at this rate for the elapsed interval, before any upgrades.
		# Only crossed boundaries release money. All full cycles are paid
		# with a single operation, even if the player was away for hours.
		var accrued := Money.mul(Money.mul(average, milliseconds), SUBUNITS)
		var bank := Money.add(cycle.bank, accrued)
		if milliseconds * 3 < duration and phase < PHASE_UNITS:
			cycle.bank = bank
			continue
		var tail := Money.mul(average, cycle.phase * duration)
		paid = Money.add(paid, Money.sub(bank, tail))
		cycle.bank = tail
		if live:
			notify.append(id)
	var gain := _credit(snapshot, paid)
	for id in notify:
		cycle_paid.emit(id)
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
	if level(ids[0]) == 0:
		return false
	var gain := _produce(state, elapsed, true)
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
	var migrating := _migration_from != 0
	if level(ids[0]) == 0 and not migrating:
		state.accounted_until = _last_tick
		return false
	var candidate := state.duplicate(true)
	var elapsed := mini(_advance_clock(candidate, _last_tick), offline_limit * 1000)
	if not migrating and candidate.accounted_until == state.accounted_until:
		return false
	var gain: String
	if _migration_from in [1, 2]:
		# Only V1 and V2 used continuous production.
		gain = _credit(candidate, Money.mul(_migration_rate, elapsed * SUBUNITS), _migration_from == 2)
	else:
		gain = _produce(candidate, elapsed, false, _migration_from == 3)
	if migrating:
		_anchor(candidate)
	# Never show or spend an award until its interval is durable too.
	if not _commit(candidate):
		_pending_resume = _last_tick
		_retry_after = _last_tick + 1000
		return false
	_migration_from = 0
	_migration_rate = "0"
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
	return _valid_grid(snapshot, VERSION)


func _valid_cycles(snapshot: Dictionary, version: int) -> bool:
	if not snapshot.get("cycles") is Dictionary or snapshot.cycles.size() != ids.size():
		return false
	for id in ids:
		var cycle: Variant = snapshot.cycles.get(id)
		if not cycle is Dictionary or not _bounded(cycle.get("phase"), PHASE_UNITS - 1) or not Money.valid(cycle.get("bank")):
			return false
		if (cycle.phase == 0) != (cycle.bank == "0") or (cycle.phase > 0 and not _levels(snapshot, id)[id]):
			return false
	var units := PHASE_UNITS if version == 3 else SUBUNITS
	return _bounded(snapshot.get("carry"), units - 1) and _bounded(snapshot.get("earned_carry"), units - 1)


func _valid_points(snapshot: Dictionary, version: int) -> bool:
	if version == 2:
		return _bounded(snapshot.get("claimed"), _v2_points(snapshot.earned)) and _bounded(snapshot.get("unspent"), snapshot.claimed)
	if not Money.valid(snapshot.get("anchor_earned")) or Money.cmp(snapshot.anchor_earned, snapshot.earned) > 0:
		return false
	if not snapshot.get("old_plans") is Dictionary or not snapshot.get("district_rank") is Dictionary:
		return false
	if version == 3:
		if not snapshot.get("anchor_points") is int or snapshot.anchor_points != _v2_points(snapshot.anchor_earned):
			return false
		var earned := _previous_points(snapshot.earned, snapshot.anchor_earned)
		return _bounded(snapshot.get("claimed"), earned) and _bounded(snapshot.get("unspent"), snapshot.claimed)
	if not snapshot.get("v3_plans") is Dictionary or not snapshot.get("prior_anchor") is String:
		return false
	if snapshot.prior_anchor != "" and (not Money.valid(snapshot.prior_anchor) or Money.cmp(snapshot.prior_anchor, snapshot.anchor_earned) > 0):
		return false
	if not Money.valid(snapshot.get("anchor_points")) or not Money.valid(snapshot.get("claimed")) or not Money.valid(snapshot.get("unspent")):
		return false
	if snapshot.anchor_points != str(_previous_points(snapshot.anchor_earned, snapshot.prior_anchor)):
		return false
	return Money.cmp(snapshot.unspent, snapshot.claimed) <= 0 and Money.cmp(snapshot.claimed, _entitlement(snapshot)) <= 0


# Cumulative spend under V3, before accounting for any V2 ranks.
# Closed sums keep malformed or very large ranks away from unbounded loops.
func _v3_total(key: String, rank: int) -> String:
	if rank == 0:
		return "0"
	var rules: Dictionary = data.v3_prestige
	if key == "power":
		return str(int(rules.power_perk_price))
	if key in _businesses:
		return str(int(rules.building_prices[_businesses[key].district]))
	var n := str(rank)
	var product := Money.mul_big(n, Money.add(n, "1"))
	var squares: String = Money.divmod_small(Money.mul_big(product, Money.add(Money.mul(n, 2), "1")), 6)[0]
	if key == "income":
		# V3 global rank j cost j × (j+2).
		return Money.add(squares, product)
	return Money.mul(squares, int(rules.district_bases[key]))


func _v2_total(key: String, rank: int) -> String:
	var rules: Dictionary = data.v2_prestige
	if key == "income":
		var total := 0
		for i in rank:
			total += int(rules.global_income_rank_prices[i])
		return str(total)
	return str(int(rules.power_perk_price if key == "power" else rules.per_building_income_perk_price))


func _valid_spending(snapshot: Dictionary, version: int) -> bool:
	var ranks: Dictionary = snapshot.building_rank.duplicate()
	ranks.income = snapshot.global_rank
	ranks.power = snapshot.power_rank
	if version != 2:
		if snapshot.district_rank.size() != data.prestige.district_bases.size():
			return false
		for region in data.prestige.district_bases:
			if not snapshot.district_rank.has(region):
				return false
			ranks[region] = snapshot.district_rank[region]
	var old: Dictionary = ranks if version == 2 else snapshot.old_plans
	var carried: Dictionary = snapshot.v3_plans if version == VERSION else ranks
	var claimed := str(snapshot.claimed)
	var past := "0"
	var current := "0"
	for key in ranks:
		var rank: Variant = ranks[key]
		if not rank is int or rank < 0:
			return false
		var previous: Variant = carried.get(key, 0)
		if not _bounded(previous, rank):
			return false
		var original: Variant = old.get(key, 0)
		if not _bounded(original, previous):
			return false
		if original and (key in data.prestige.district_bases or (key == "income" and original > data.v2_prestige.global_income_rank_prices.size())):
			return false
		if not rank:
			continue
		if original:
			past = Money.add(past, _v2_total(key, original))
		if previous > original:
			past = Money.add(past, Money.sub(_v3_total(key, previous), _v3_total(key, original)))
		if rank > previous:
			# Each price at least doubles. Reject impossible ranks before
			# expanding powers of two, with a bound derived from real H.
			if rank > 4 * claimed.length():
				return false
			var base := _first_cost(key)
			current = Money.add(current, Money.sub(Money.twice(base, rank), Money.twice(base, previous)))
	if version == VERSION and Money.cmp(past, snapshot.anchor_points) > 0:
		return false
	return Money.add(past, current) == Money.sub(claimed, str(snapshot.unspent))


func _valid_grid(snapshot: Dictionary, version: int) -> bool:
	if snapshot.get("idle_version") != version or not _valid_common(snapshot):
		return false
	if not Money.valid(snapshot.get("balance")) or not Money.valid(snapshot.get("earned")):
		return false
	if not _bounded(snapshot.get("fraction"), 999) or not _bounded(snapshot.get("earned_fraction"), 999):
		return false
	if not _valid_points(snapshot, version):
		return false
	if not _bounded(snapshot.get("centre"), data.centre.ordinary_next_upgrade_prices.size()):
		return false
	if not snapshot.get("global_rank") is int or not _bounded(snapshot.get("power_rank"), int(data.prestige.power_perk_max_rank)):
		return false
	if not snapshot.get("building_rank") is Dictionary or snapshot.building_rank.size() != ids.size():
		return false
	if not snapshot.get("districts") is Dictionary or not snapshot.get("prestige_unlocked") is bool:
		return false
	var count := 0
	var load := 0
	var seen := {}
	for id in ids:
		var district: String = _businesses[id].district
		var saved: Variant = snapshot.districts.get(district)
		if not saved is Dictionary or not saved.get("levels") is Dictionary:
			return false
		seen[district] = seen.get(district, 0) + 1
		var value: Variant = saved.levels.get(id)
		if not value is int or value < 0 or (version == 2 and value > int(data.parameters.physical_final_level)):
			return false
		if value > 0:
			if ids[count] != id:
				return false
			count += 1
			load += power(id)
		if not _bounded(snapshot.building_rank.get(id), int(data.prestige.per_building_income_perk_max_rank)):
			return false
	if snapshot.districts.size() != seen.size():
		return false
	for district in seen:
		if snapshot.districts[district].levels.size() != seen[district]:
			return false
	if load > _capacity(snapshot.centre, snapshot.power_rank) or not _valid_spending(snapshot, version):
		return false
	var claimed := str(snapshot.claimed) != "0"
	if snapshot.prestige_unlocked != (claimed or count >= int(data.prestige.unlock_connected_buildings)):
		return false
	if claimed and count == 0:
		return false
	if not snapshot.get("goal") is String:
		return false
	if version == 2:
		# V2 had no district ranks and its last global rank was final.
		if snapshot.goal == "income":
			return snapshot.global_rank < data.v2_prestige.global_income_rank_prices.size()
		if snapshot.goal == "power":
			return snapshot.power_rank == 0
		return snapshot.goal == "" or snapshot.building_rank.get(snapshot.goal, -1) == 0
	if snapshot.goal != "" and _plan_cost(snapshot, snapshot.goal) == "0":
		return false
	return _valid_cycles(snapshot, version)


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
