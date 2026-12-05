extends RefCounted
## Authored content is shared by the simulation and presentation.

var data: Dictionary


func _init() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/grid.json"))


func district(id: String) -> Dictionary:
	return data.districts[id]


func job(id: String) -> Dictionary:
	return data.jobs[id]


func upgrade(id: String) -> Dictionary:
	return data.upgrades[id]


func buildings(district_id: String) -> Array:
	return district(district_id).get("buildings", data.line_order)


func dispatch_order(district_id: String) -> Array:
	return district(district_id).get("dispatch_order", data.dispatch_order)
