extends RefCounted
## Read-only quotes for the current state. The UI and purchasing code use the
## same individually rounded price table, integer rates and point thresholds.

const Money = preload("res://sim/idle_money.gd")
const MODES := ["one", "ten", "milestone", "max"]

static var _content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/idle.json"))
static var _prefix: Dictionary = {}

var data := _content
var state: Dictionary
var ids: Array[String] = []
var visual_levels: Array[int] = [1]
var offline_limit := int(data.parameters.offline_limit_seconds)
var _businesses: Dictionary = {}
var _max_power := 0


func _init() -> void:
	for milestone in data.income_milestones:
		visual_levels.append(int(milestone.level))
	for row in data.buildings:
		ids.append(row.id)
		_businesses[row.id] = row
		_max_power += int(row.fixed_power)
		if _prefix.has(row.id):
			continue
		# Prefix at 1 is zero. A connection is never a level upgrade.
		var costs: Array[String] = ["0", "0"]
		for current in range(1, int(data.parameters.max_level)):
			costs.append(Money.add(costs[current], row.upgrade_price_by_current_level[str(current)]))
		_prefix[row.id] = costs


func _levels(snapshot: Dictionary, id: String) -> Dictionary:
	return snapshot.districts[_businesses[id].district].levels


func level(id: String) -> int:
	return _levels(state, id)[id] if _businesses.has(id) else 0


func max_level(id: String) -> int:
	return int(data.parameters.max_level) if _businesses.has(id) else 0


func stage(id: String) -> int:
	return visual_levels.bsearch(level(id), false)


func upgrade_cost(id: String, current: int, target: int) -> String:
	if current < 1 or target <= current or target > max_level(id):
		return "0"
	return Money.sub(_prefix[id][target], _prefix[id][current])


func target_level(id: String, mode := "one") -> int:
	var current := level(id)
	var cap := max_level(id)
	if current >= cap or not mode in MODES:
		return current
	if current == 0:
		return 1
	match mode:
		"ten":
			return mini(current + 10, cap)
		"milestone":
			return visual_levels[stage(id)]
		"max":
			# If nothing is affordable yet, quote the cost of the next level.
			var low := current + 1
			while low < cap:
				var middle := (low + cap + 1) >> 1
				if Money.cmp(upgrade_cost(id, current, middle), state.balance) <= 0:
					low = middle
				else:
					cap = middle - 1
			return low
	return current + 1


func price(id: String, mode := "one") -> String:
	if not _businesses.has(id):
		return "0"
	if level(id) == 0:
		return _businesses[id].connection_price
	return upgrade_cost(id, level(id), target_level(id, mode))


func revenue(id: String, at_level: int) -> int:
	if at_level <= 0 or at_level > max_level(id):
		return 0
	var result := int(_businesses[id].base_income_per_second) * at_level
	for milestone in data.income_milestones:
		if at_level < int(milestone.level):
			break
		@warning_ignore("integer_division")
		result = result * int(milestone.additional_multiplier_numerator) / int(milestone.additional_multiplier_denominator)
	if state.building_rank[id] > 0:
		result *= int(data.prestige.building_multiplier)
	return result * int(data.prestige.global_income_multipliers[state.global_rank])


func income(id: String) -> int:
	return revenue(id, level(id))


func next_income(id: String, mode := "one") -> int:
	return revenue(id, target_level(id, mode))


func rate() -> int:
	var total := 0
	for id in ids:
		total += income(id)
	return total


func unlocked(id: String) -> bool:
	var index := ids.find(id)
	return index == 0 or (index > 0 and level(ids[index - 1]) > 0)


func power(id: String) -> int:
	return int(_businesses[id].fixed_power) if _businesses.has(id) else 0


func used() -> int:
	var load := 0
	for id in ids:
		if level(id) > 0:
			load += power(id)
	return load


func _capacity(centre: int, rank: int) -> int:
	var base := int(data.centre.capacity_base) + centre * int(data.centre.capacity_per_level)
	return base * int(data.centre.power_perk_multiplier) if rank else base


func capacity() -> int:
	return _capacity(state.centre, state.power_rank)


func centre_full() -> bool:
	return capacity() >= _max_power


func centre_cost(at_level: int) -> String:
	return data.centre.ordinary_next_upgrade_prices.get(str(at_level), "0")


func centre_price() -> String:
	return "0" if centre_full() else centre_cost(state.centre)


func points(earned: String) -> int:
	var low := 0
	var high := int(data.prestige.max_lifetime_points)
	while low < high:
		var middle := (low + high + 1) >> 1
		if Money.cmp(earned, data.prestige.thresholds[str(middle)]) >= 0:
			low = middle
		else:
			high = middle - 1
	return low


func pending() -> int:
	return maxi(0, points(state.earned) - state.claimed)


func _plan_cost(snapshot: Dictionary, key: String) -> int:
	var catalogue: Dictionary = data.prestige
	if key == "income":
		var prices: Array = catalogue.global_income_rank_prices
		return int(prices[snapshot.global_rank]) if snapshot.global_rank < prices.size() else 0
	if key == "power":
		return int(catalogue.power_perk_price) if snapshot.power_rank < int(catalogue.power_perk_max_rank) else 0
	if _businesses.has(key) and snapshot.building_rank[key] < int(catalogue.per_building_income_perk_max_rank):
		return int(catalogue.per_building_income_perk_price)
	return 0


func plan_cost(key: String) -> int:
	return _plan_cost(state, key)


func plan_target(key: String) -> String:
	var needed := maxi(0, plan_cost(key) - state.unspent)
	var threshold: String = data.prestige.thresholds[str(state.claimed + needed)]
	return Money.sub(threshold, state.earned) if Money.cmp(threshold, state.earned) > 0 else "0"
