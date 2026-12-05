extends RefCounted
## The applied plan and its preview share the authored loads and start times.


static func prepare(spec: Dictionary, active: Dictionary) -> void:
	active.plan = {}
	active.planning = true
	active.generator_energy = 0
	active.battery_energy = 0
	active.base_interrupted = false
	active.power_gap = false
	for task in spec.tasks:
		active.progress[task.id] = 0
		active.plan[task.id] = not task.has("bonus") if spec.kind == "ferry" else int(task.start)


static func choice_valid(spec: Dictionary, id: String, value: Variant, allow_required: bool = false) -> bool:
	for task in spec.tasks:
		if task.id != id:
			continue
		if spec.kind == "ferry":
			return value is bool and (task.has("bonus") or (allow_required and value))
		for slot in spec.starts:
			if value is int and value == int(slot):
				return true
	return false


static func ready(spec: Dictionary, active: Dictionary) -> bool:
	if spec.kind != "ferry":
		return true
	for task in spec.tasks:
		if task.has("bonus") and active.plan[task.id]:
			return true
	return false


static func _start(spec: Dictionary, plan: Dictionary, task: Dictionary) -> int:
	return (int(task.start) if plan[task.id] else -1) if spec.kind == "ferry" else plan[task.id]


static func _scheduled(spec: Dictionary, active: Dictionary, task: Dictionary) -> bool:
	var start := _start(spec, active.plan, task)
	if start < 0 or active.elapsed < start or active.progress[task.id] >= int(task.seconds):
		return false
	return spec.kind != "ferry" or active.elapsed < start + int(task.seconds)


static func loads(spec: Dictionary, active: Dictionary) -> Dictionary:
	var request: Dictionary = spec.base.duplicate()
	for task in spec.tasks:
		if _scheduled(spec, active, task):
			request[task.building] = int(task.power)
	return request


static func task_at(spec: Dictionary, second: int, building: String) -> String:
	if spec.kind != "ferry":
		return ""
	for task in spec.tasks:
		if task.building == building and second >= int(task.start) and second < int(task.start + task.seconds):
			return task.id
	return ""


static func forecast(spec: Dictionary, plan: Dictionary, generation: int) -> Dictionary:
	var result := {"finish": 0, "peak": 0, "energy": 0, "bonus": 0}
	var base := 0
	var schedules: Array = []
	for power in spec.base.values():
		base += int(power)
	for task in spec.tasks:
		var start := _start(spec, plan, task)
		if start < 0:
			continue
		var end := start + int(task.seconds)
		result.finish = maxi(result.finish, end)
		result.bonus += int(task.get("bonus", 0))
		schedules.append({"start": start, "end": end, "power": int(task.power)})
	for tick in range(result.finish):
		var demand := base
		for shift in schedules:
			if tick >= shift.start and tick < shift.end:
				demand += shift.power
		result.peak = maxi(result.peak, demand)
		result.energy += maxi(0, demand - generation)
	return result


static func measure(spec: Dictionary, active: Dictionary, flow: Dictionary) -> void:
	active.generator_energy += mini(flow.generation, flow.delivered)
	active.battery_energy += flow.discharge
	for id in spec.base:
		if not flow.lines[id].powered:
			active.base_interrupted = true
	for task in spec.tasks:
		if not _scheduled(spec, active, task):
			continue
		if flow.lines[task.building].powered:
			active.progress[task.id] += 1
		else:
			active.progress[task.id] = 0
			active.power_gap = true


static func successful(spec: Dictionary, active: Dictionary) -> bool:
	if active.base_interrupted:
		return false
	var optional_complete := false
	for task in spec.tasks:
		var done: bool = active.progress[task.id] == int(task.seconds)
		if task.has("bonus"):
			optional_complete = optional_complete or done
		elif not done:
			return false
	return spec.kind != "ferry" or optional_complete


static func bonus(spec: Dictionary, result: Dictionary) -> int:
	var paid := 0
	for task in spec.tasks:
		if result.progress[task.id] == int(task.seconds):
			paid += int(task.get("bonus", 0))
	return paid
