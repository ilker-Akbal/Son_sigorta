extends RefCounted
## One step represents one second. Power is capacity per step, energy is stored power-seconds.

const Catalog = preload("res://sim/catalog.gd")
const Program = preload("res://sim/job_program.gd")
const IAPLedger = preload("res://sim/iap_ledger.gd")
const BATTERY_MODES = ["off", "charge", "assist"]
const PRESENTATION_DEFAULTS := {"reduced_motion": false, "large_text": false, "effects": true, "ambience": true}
const UNLIMITED := 2147483647

var catalog: Catalog
var state: Dictionary


func _init(content: Catalog, language: String = "tr") -> void:
	catalog = content
	state = {"profile": _new_profile({"language": language}), "ward": {}, "saved_wards": {}, "shop": IAPLedger.empty()}


func _new_profile(settings: Dictionary) -> Dictionary:
	return {
		"prestige": 0, "unspent": 0, "plans": [], "completed": [],
		"finals": [], "campaign_badge": false, "settings": PRESENTATION_DEFAULTS.merged(settings, true)
	}


func new_campaign() -> void:
	state.profile = _new_profile(state.profile.settings)
	state.saved_wards = {}
	_open_ward(catalog.data.first_district)


func _open_ward(id: String) -> void:
	state.ward = _fresh_ward(id)
	_begin(next_milestone().job)


func _fresh_ward(id: String) -> Dictionary:
	var lines := {}
	for line in catalog.buildings(id):
		lines[line] = catalog.data.lines[line].enabled
	return {
		"id": id, "cash": 0, "lines": lines, "upgrades": [], "milestone": 0,
		"routes": _default_routes(id), "transformer": "none", "board": false,
		"battery": {"installed": false, "mode": "off", "energy": 0},
		"active": {}, "last_result": {}, "milestone_result": {}
	}


func has_campaign() -> bool:
	return not state.ward.is_empty()


func district() -> Dictionary:
	return catalog.district(state.ward.id)


func buildings() -> Array:
	return catalog.buildings(state.ward.id)


func dispatch_order() -> Array:
	var order := catalog.dispatch_order(state.ward.id)
	var spec := active_program()
	if spec.is_empty():
		return order
	var priority: Array = spec.base.keys()
	for id in order:
		if not spec.base.has(id):
			priority.append(id)
	return priority


func offers_transformer() -> bool:
	return district().get("network", {}).get("owner") == "personal"


func has_second_feeder() -> bool:
	return state.ward.transformer != "none"


func _default_routes(district_id: String) -> Dictionary:
	var routes := {}
	for id in catalog.buildings(district_id):
		routes[id] = "A"
	return routes


func _feeder_capacities() -> Dictionary:
	var network: Dictionary = district().get("network", {})
	if network.is_empty() or (network.owner == "municipal" and not has_second_feeder()):
		return {}
	var capacities := {"A": int(network.A)}
	if has_second_feeder():
		capacities.B = int(network.B)
	return capacities


func set_routes(routes: Dictionary, dispatch: bool = false) -> bool:
	if not has_second_feeder() or not active_program().is_empty() or not _valid_routes(state.ward.id, routes, true):
		return false
	if dispatch and (not is_planning() or not state.ward.active.has("window")):
		return false
	if not dispatch and routes == state.ward.routes:
		return false
	state.ward.routes = routes.duplicate()
	if dispatch:
		state.ward.active.planning = false
	return true


func is_planning() -> bool:
	return state.ward.active.get("planning", false)


func active_program() -> Dictionary:
	var active: Dictionary = state.ward.active
	return catalog.job(active.id).program if active.has("plan") else {}


func set_program_choice(id: String, value: Variant) -> bool:
	var spec := active_program()
	var active: Dictionary = state.ward.active
	if not is_planning() or spec.is_empty() or not Program.choice_valid(spec, id, value):
		return false
	if active.plan[id] == value:
		return false
	active.plan[id] = value
	return true


func launch_program() -> bool:
	var spec := active_program()
	var active: Dictionary = state.ward.active
	if spec.is_empty() or not is_planning() or not Program.ready(spec, active):
		return false
	for id in spec.routes:
		state.ward.lines[id] = true
	active.planning = false
	return true


func departure_window(active: Dictionary) -> Dictionary:
	if not active.has("window"):
		return {}
	return catalog.job(active.id).windows[active.window]


func next_milestone() -> Dictionary:
	var index: int = state.ward.milestone
	var milestones: Array = district().milestones
	return milestones[index] if index < milestones.size() else {}


func milestone_ready() -> bool:
	var milestone := next_milestone()
	if milestone.is_empty() or not state.ward.active.is_empty():
		return false
	for item in milestone.get("upgrades", []):
		if not state.ward.upgrades.has(item):
			return false
	return _requirements_met(milestone)


func setup_cash_needed(milestone: Dictionary) -> int:
	var ward: Dictionary = state.ward
	var cost := 0
	for id in milestone.get("upgrades", []):
		if not ward.upgrades.has(id):
			cost += int(catalog.upgrade(id).cost)
	if milestone.get("battery", false) and not ward.battery.installed:
		cost += int(catalog.data.battery.install_cost)
	if milestone.get("transformer", false) and ward.transformer != "personal":
		cost += int(catalog.data.transformer.install_cost)
	if milestone.get("board", false) and not ward.board:
		cost += int(catalog.data.board.install_cost)
	return maxi(0, cost - ward.cash)


func _requirements_met(milestone: Dictionary) -> bool:
	if milestone.get("battery", false) and not state.ward.battery.installed:
		return false
	if milestone.get("board", false) and not state.ward.board:
		return false
	return not milestone.get("transformer", false) or state.ward.transformer == "personal"


func start_milestone() -> bool:
	if not milestone_ready():
		return false
	_begin(next_milestone().job)
	return true


func start_side_job() -> bool:
	if state.ward.milestone < 1 or not state.ward.active.is_empty():
		return false
	_begin(district().side_job)
	return true


func start_final_replay() -> bool:
	if not state.profile.campaign_badge or not state.ward.active.is_empty():
		return false
	var final_id: String = district().final
	for milestone in district().milestones:
		if milestone.job == final_id and not _requirements_met(milestone):
			return false
	_begin(final_id)
	state.ward.active.replay = true
	return true


func _begin(id: String) -> void:
	var progress := {}
	var job := catalog.job(id)
	for goal in job.goals:
		progress[goal.id] = 0
	var active := {"id": id, "elapsed": 0, "progress": progress, "peak": 0, "battery_ticks": 0}
	if job.get("loan_transformer", false):
		state.ward.transformer = "municipal"
	if job.has("windows"):
		active.merge({
			"window": 0, "window_elapsed": 0, "planning": true, "failures": [],
			"generator_energy": 0, "battery_energy": 0
		})
	if job.has("program"):
		Program.prepare(job.program, active)
	state.ward.active = active


static func multiplier(prestige: int) -> float:
	return (2.0 + prestige) / 2.0


static func order_pay(base_pay: int, prestige: int) -> int:
	# Money is integral. A half coin rounds up, using the same integer rule for every order.
	@warning_ignore("integer_division")
	return (base_pay * (2 + prestige) + 1) / 2


func generation() -> int:
	var power := int(district().generation)
	for id in state.ward.upgrades:
		power += int(catalog.upgrade(id).get("generation", 0))
	return power


func goal_ticks(goal: Dictionary) -> int:
	var ticks := int(goal.ticks)
	if goal.has("upgrade"):
		for id in state.ward.upgrades:
			ticks -= int(catalog.upgrade(id).get("work_reduction", {}).get(goal.upgrade, 0))
	return maxi(1, ticks)


func toggle_line(id: String) -> bool:
	if not state.ward.lines.has(id):
		return false
	state.ward.lines[id] = not state.ward.lines[id]
	return true


func upgrade_unlocked(id: String) -> bool:
	if not district().upgrades.has(id):
		return false
	for item in catalog.upgrade(id).get("requires", {}).get(state.ward.id, []):
		if not state.ward.upgrades.has(item):
			return false
	return true


func buy_upgrade(id: String) -> bool:
	var ward: Dictionary = state.ward
	if not upgrade_unlocked(id) or ward.upgrades.has(id):
		return false
	var price := int(catalog.upgrade(id).cost)
	if ward.cash < price:
		return false
	ward.cash -= price
	ward.upgrades.append(id)
	return true


func buy_plan(id: String = "battery") -> bool:
	match id:
		"battery":
			if not district().get("battery", false):
				return false
		"transformer":
			if not offers_transformer():
				return false
		"board":
			if not district().get("board", false):
				return false
		_:
			return false
	var profile: Dictionary = state.profile
	var price := int(catalog.data[id].plan_cost)
	if profile.plans.has(id) or profile.unspent < price:
		return false
	profile.unspent -= price
	profile.plans.append(id)
	return true


func install_battery() -> bool:
	var ward: Dictionary = state.ward
	var price := int(catalog.data.battery.install_cost)
	if not district().get("battery", false) or not state.profile.plans.has("battery"):
		return false
	if ward.battery.installed or ward.cash < price:
		return false
	ward.cash -= price
	ward.battery.installed = true
	return true


func install_transformer() -> bool:
	var ward: Dictionary = state.ward
	var price := int(catalog.data.transformer.install_cost)
	if not offers_transformer() or not state.profile.plans.has("transformer"):
		return false
	if ward.transformer != "none" or ward.cash < price:
		return false
	ward.cash -= price
	ward.transformer = "personal"
	return true


func install_board() -> bool:
	var ward: Dictionary = state.ward
	var price := int(catalog.data.board.install_cost)
	if not district().get("board", false) or not state.profile.plans.has("board"):
		return false
	if ward.board or ward.cash < price:
		return false
	ward.cash -= price
	ward.board = true
	return true


func set_battery_mode(mode: String) -> bool:
	var battery: Dictionary = state.ward.battery
	if not battery.installed or not BATTERY_MODES.has(mode) or battery.mode == mode:
		return false
	battery.mode = mode
	return true


func transfer_offer() -> Dictionary:
	var offer: Dictionary = district().get("transfer", {})
	if offer.is_empty() or not next_milestone().is_empty() or not state.ward.active.is_empty():
		return {}
	return {} if state.profile.completed.has(state.ward.id) else offer


func transfer() -> bool:
	var offer := transfer_offer()
	if offer.is_empty():
		return false
	state.profile.completed.append(state.ward.id)
	state.profile.prestige += int(offer.award)
	state.profile.unspent += int(offer.award)
	state.saved_wards[state.ward.id] = state.ward
	_open_ward(offer.district)
	return true


func visit(id: String) -> bool:
	var ward: Dictionary = state.ward
	if not state.profile.campaign_badge or not ward.active.is_empty() or id == ward.id or not catalog.data.campaign.has(id):
		return false
	state.saved_wards[ward.id] = ward
	if state.saved_wards.has(id):
		state.ward = state.saved_wards[id]
		state.saved_wards.erase(id)
	else:
		var restore: Dictionary = catalog.district(id)
		var setup: Dictionary = restore.get("return_setup", {})
		state.ward = _fresh_ward(id)
		state.ward.milestone = restore.milestones.size()
		state.ward.upgrades = setup.get("upgrades", []).duplicate()
		state.ward.battery.installed = setup.get("battery", false)
		state.ward.transformer = setup.get("transformer", "none")
	return true


func _power_request(id: String, active: Dictionary) -> int:
	var window := departure_window(active)
	if not window.is_empty():
		return int(window.loads.get(id, 0))
	var line: Dictionary = catalog.data.lines[id]
	if line.steady:
		return int(line.power)
	if active.is_empty():
		return 0
	var job := catalog.job(active.id)
	if not job.loads.has(id):
		return 0
	var load: Dictionary = job.loads[id]
	if active.elapsed < int(load.get("start", 0)) or active.elapsed >= int(load.get("end", UNLIMITED)):
		return 0
	for goal in job.goals:
		if goal.id == load.get("until_goal", "") and active.progress[goal.id] >= goal_ticks(goal):
			return 0
	return int(line.power)


func grid(flip_line: String = "", proposal: Dictionary = {}) -> Dictionary:
	var ward: Dictionary = state.ward
	var battery: Dictionary = ward.battery
	var spec: Dictionary = catalog.data.battery
	var generated := generation()
	var reserve := 0
	if battery.installed and battery.mode == "assist":
		reserve = mini(battery.energy, int(spec.max_discharge))
	var available := generated + reserve
	var delivered := 0
	var demand := 0
	var lines := {}
	var feeders := {}
	var capacities := _feeder_capacities()
	var routes: Dictionary = ward.routes if proposal.is_empty() else proposal
	var program := active_program()
	var scheduled := {}
	if not program.is_empty():
		routes = program.routes
		scheduled = Program.loads(program, ward.active)
	for id in capacities:
		feeders[id] = {"capacity": capacities[id], "request": 0, "delivered": 0}
	for id in dispatch_order():
		var request := int(scheduled.get(id, 0)) if not program.is_empty() else _power_request(id, ward.active)
		var enabled: bool = (ward.lines[id] or (not program.is_empty() and ward.active.planning and program.routes.has(id))) != (id == flip_line)
		var feeder: String = routes[id]
		var branch: Dictionary = feeders.get(feeder, {})
		var status := "off"
		var reason := "switch"
		if enabled:
			reason = ""
			if request == 0:
				status = "idle"
			else:
				if not branch.is_empty():
					branch.request += request
				if not branch.is_empty() and branch.delivered + request > branch.capacity:
					reason = "capacity"
				elif delivered + request > available:
					reason = "supply"
				status = "online" if reason.is_empty() else "shed"
				if status == "online":
					delivered += request
					if not branch.is_empty():
						branch.delivered += request
		demand += request
		lines[id] = {
			"request": request, "enabled": enabled, "status": status,
			"powered": status == "online", "feeder": feeder, "reason": reason
		}
	var discharge := maxi(0, delivered - generated)
	var charge := 0
	if battery.installed and battery.mode == "charge":
		charge = mini(int(spec.max_charge), mini(generated - delivered, int(spec.capacity) - battery.energy))
	return {
		"generation": generated, "demand": demand, "delivered": delivered, "lines": lines,
		"charge": charge, "discharge": discharge, "energy": battery.energy,
		"feeders": feeders, "buildings": buildings(), "transformer": ward.transformer,
		"duty": "" if program.is_empty() else Program.task_at(program, ward.active.elapsed, "crane")
	}


func step() -> bool:
	var active: Dictionary = state.ward.active
	var battery: Dictionary = state.ward.battery
	if active.is_empty() and (not battery.installed or battery.mode != "charge"):
		return false
	if is_planning():
		return false
	var flow := grid()
	battery.energy += flow.charge - flow.discharge
	if active.is_empty():
		return flow.charge > 0
	var job := catalog.job(active.id)
	active.peak = maxi(active.peak, flow.delivered)
	if flow.discharge > 0:
		active.battery_ticks += 1
	if job.has("program"):
		Program.measure(job.program, active, flow)
		active.elapsed += 1
		var success := Program.successful(job.program, active)
		if active.elapsed >= int(job.program.deadline) or (success and job.program.kind == "production"):
			_settle(job, success)
		return true
	var finished := true
	for goal in job.goals:
		var ticks := goal_ticks(goal)
		if active.progress[goal.id] < ticks:
			_measure_goal(active.progress, goal, flow)
		finished = finished and active.progress[goal.id] >= ticks
	active.elapsed += 1
	if job.has("windows"):
		_record_window(job, active, flow, finished)
	elif finished or active.elapsed >= int(job.get("deadline", UNLIMITED)):
		_settle(job, finished)
	return true


func _record_window(job: Dictionary, active: Dictionary, flow: Dictionary, finished: bool) -> void:
	active.generator_energy += mini(flow.generation, flow.delivered)
	active.battery_energy += flow.discharge
	if flow.delivered < flow.demand:
		var previous: Array = active.failures
		if previous.is_empty() or previous.back().window != active.window:
			previous.append(_window_failure(active.window, flow))
	active.window_elapsed += 1
	if active.window_elapsed < int(job.windows[active.window].ticks):
		return
	if active.window + 1 == job.windows.size():
		_settle(job, finished and active.failures.is_empty())
	else:
		active.window += 1
		active.window_elapsed = 0
		active.planning = true


func _window_failure(index: int, flow: Dictionary) -> Dictionary:
	# Prefer the distribution cause when both generation and a feeder are constrained.
	for reason in ["capacity", "supply", "switch"]:
		for id in buildings():
			var line: Dictionary = flow.lines[id]
			if line.request == 0 or line.reason != reason:
				continue
			var branch: Dictionary = flow.feeders.get(line.feeder, {})
			return {
				"window": index, "reason": reason, "building": id, "feeder": line.feeder,
				"request": branch.get("request", 0), "capacity": branch.get("capacity", 0),
				"empty": flow.energy == 0 and state.ward.battery.mode == "assist"
			}
	return {}


func _measure_goal(progress: Dictionary, goal: Dictionary, flow: Dictionary) -> void:
	var supplied: bool = not goal.get("battery", false) or flow.discharge > 0
	for id in goal.lines:
		supplied = supplied and flow.lines[id].powered
	if supplied:
		progress[goal.id] += 1
	elif goal.get("consecutive", false):
		progress[goal.id] = 0


func _settle(job: Dictionary, success: bool) -> void:
	var ward: Dictionary = state.ward
	var result: Dictionary = ward.active
	result.success = success
	result.base = int(job.base_pay)
	if job.has("program"):
		result.optional_bonus = Program.bonus(job.program, result)
		result.base += result.optional_bonus
		result.finish_energy = ward.battery.energy
	result.pay = order_pay(result.base, state.profile.prestige) if success else 0
	if job.has("windows"):
		result.finish_energy = ward.battery.energy
	ward.cash += result.pay
	ward.last_result = result
	ward.active = {}
	if success and next_milestone().get("job") == result.id:
		ward.milestone += 1
		ward.milestone_result = result
	if success and result.id == district().final:
		if not state.profile.finals.has(ward.id):
			state.profile.finals.append(ward.id)
		if not state.profile.campaign_badge and state.profile.finals.size() == catalog.data.campaign.size():
			state.profile.campaign_badge = true
			result.earned_badge = true
		if result.get("replay", false):
			ward.milestone_result = result


func migrate_legacy(snapshot: Dictionary, version: int) -> Dictionary:
	snapshot.shop = IAPLedger.empty()
	if version == 3:
		return snapshot
	var ward: Variant = snapshot.get("ward")
	var profile: Variant = snapshot.get("profile")
	if not profile is Dictionary or not profile.get("completed") is Array:
		return {}
	profile.finals = []
	profile.campaign_badge = false
	snapshot.saved_wards = {}
	for id in catalog.data.campaign:
		if profile.completed.has(id) and id != "industry":
			profile.finals.append(id)
	if ward is Dictionary and not ward.is_empty() and catalog.data.districts.has(ward.get("id")):
		if version == 1:
			ward.routes = _default_routes(ward.id)
			ward.transformer = "none"
		ward.board = false
		var spec := catalog.district(ward.id)
		for index in range(spec.milestones.size()):
			if spec.milestones[index].job == spec.final and ward.get("milestone", 0) > index and not profile.finals.has(ward.id):
				profile.finals.append(ward.id)
	return snapshot


func valid_snapshot(snapshot: Dictionary) -> bool:
	if not IAPLedger.valid(snapshot.get("shop"), catalog.data.districts):
		return false
	if not snapshot.get("profile") is Dictionary or not snapshot.get("ward") is Dictionary:
		return false
	if not snapshot.get("saved_wards") is Dictionary:
		return false
	var profile: Dictionary = snapshot.profile
	if not _nonnegative(profile.get("prestige")) or not _nonnegative(profile.get("unspent")):
		return false
	if profile.unspent > profile.prestige or not profile.get("plans") is Array or not profile.get("completed") is Array:
		return false
	if not profile.get("settings") is Dictionary or not ["tr", "en"].has(profile.settings.get("language")):
		return false
	if not profile.settings.get("reduced_motion") is bool:
		return false
	for key in PRESENTATION_DEFAULTS:
		if not profile.settings.get(key, PRESENTATION_DEFAULTS[key]) is bool:
			return false
	if not profile.get("campaign_badge") is bool or not profile.get("finals") is Array:
		return false
	var seen := {}
	for id in profile.finals:
		if not catalog.data.campaign.has(id) or seen.has(id):
			return false
		seen[id] = true
	if profile.campaign_badge != (seen.size() == catalog.data.campaign.size()):
		return false
	var ward: Dictionary = snapshot.ward
	if ward.is_empty():
		return snapshot.saved_wards.is_empty()
	if not _valid_ward(ward):
		return false
	for id in snapshot.saved_wards:
		var archived: Variant = snapshot.saved_wards[id]
		if not archived is Dictionary or archived.get("id") != id or id == ward.id or not _valid_ward(archived):
			return false
		if not archived.active.is_empty():
			return false
	return true


func _valid_ward(ward: Dictionary) -> bool:
	if not catalog.data.districts.has(ward.get("id")) or not _nonnegative(ward.get("cash")):
		return false
	if not _nonnegative(ward.get("milestone")) or ward.milestone > catalog.district(ward.id).milestones.size():
		return false
	if not ward.get("upgrades") is Array or not ward.get("lines") is Dictionary:
		return false
	if not ward.get("board") is bool or (ward.board and not catalog.district(ward.id).get("board", false)):
		return false
	for id in ward.upgrades:
		if not catalog.district(ward.id).upgrades.has(id):
			return false
	var owner: Variant = ward.get("transformer")
	var permitted: String = catalog.district(ward.id).get("network", {}).get("owner", "none")
	if not ["none", permitted].has(owner) or not _valid_routes(ward.id, ward.get("routes"), owner != "none"):
		return false
	for id in catalog.buildings(ward.id):
		if not ward.lines.get(id) is bool:
			return false
	return (
		_valid_battery(ward.get("battery")) and _valid_order(ward.get("active"), false)
		and _valid_order(ward.get("last_result"), true) and _valid_order(ward.get("milestone_result"), true)
	)


func _valid_routes(id: String, routes: Variant, second_feeder: bool) -> bool:
	var ids := catalog.buildings(id)
	if not routes is Dictionary or routes.size() != ids.size():
		return false
	for building in ids:
		var feeder: Variant = routes.get(building)
		if feeder != "A" and (feeder != "B" or not second_feeder):
			return false
	return true


func _valid_battery(battery: Variant) -> bool:
	return (
		battery is Dictionary and battery.get("installed") is bool and BATTERY_MODES.has(battery.get("mode"))
		and _nonnegative(battery.get("energy")) and battery.energy <= int(catalog.data.battery.capacity)
	)


func _valid_order(order: Variant, settled: bool) -> bool:
	if not order is Dictionary:
		return false
	if order.is_empty():
		return true
	if not catalog.data.jobs.has(order.get("id")) or not order.get("progress") is Dictionary:
		return false
	for key in ["elapsed", "peak", "battery_ticks"]:
		if not _nonnegative(order.get(key)):
			return false
	var job := catalog.job(order.id)
	for goal in job.goals:
		if not _nonnegative(order.progress.get(goal.id)):
			return false
	if job.has("windows") and not _valid_window_order(order, job.windows, settled):
		return false
	if job.has("program") and not _valid_program(order, job.program, settled):
		return false
	return not settled or (order.get("success") is bool and _nonnegative(order.get("base")) and _nonnegative(order.get("pay")))


func _valid_window_order(order: Dictionary, windows: Array, settled: bool) -> bool:
	for key in ["window", "window_elapsed", "generator_energy", "battery_energy"]:
		if not _nonnegative(order.get(key)):
			return false
	if order.window >= windows.size() or not order.get("planning") is bool or not order.get("failures") is Array:
		return false
	if order.window_elapsed > int(windows[order.window].ticks) or (order.planning and (settled or order.window_elapsed != 0)):
		return false
	if settled and not _nonnegative(order.get("finish_energy")):
		return false
	for failure in order.failures:
		if not failure is Dictionary or not _nonnegative(failure.get("window")):
			return false
		if not catalog.data.lines.has(failure.get("building")) or not ["capacity", "supply", "switch"].has(failure.get("reason")):
			return false
		if failure.window >= windows.size() or not _nonnegative(failure.get("request")) or not _nonnegative(failure.get("capacity")):
			return false
		if not ["A", "B"].has(failure.get("feeder")) or not failure.get("empty") is bool:
			return false
	return true


func _valid_program(order: Dictionary, spec: Dictionary, settled: bool) -> bool:
	for key in ["generator_energy", "battery_energy"]:
		if not _nonnegative(order.get(key)):
			return false
	for key in ["planning", "base_interrupted", "power_gap"]:
		if not order.get(key) is bool:
			return false
	if not order.get("plan") is Dictionary or order.plan.size() != spec.tasks.size():
		return false
	if order.elapsed > int(spec.deadline) or (order.planning and (settled or order.elapsed != 0)):
		return false
	if settled and (not _nonnegative(order.get("finish_energy")) or not _nonnegative(order.get("optional_bonus"))):
		return false
	for task in spec.tasks:
		if not Program.choice_valid(spec, task.id, order.plan.get(task.id), true):
			return false
		var ticks: Variant = order.progress.get(task.id)
		if not _nonnegative(ticks) or ticks > int(task.seconds):
			return false
	return true


func _nonnegative(value: Variant) -> bool:
	return value is int and value >= 0
