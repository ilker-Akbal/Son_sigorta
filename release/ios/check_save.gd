extends SceneTree

const Session = preload("res://sim/session.gd")


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 2:
		push_error("Supply the isolated simulator save directory and active or paid.")
		quit(2)
		return
	var session := Session.new(arguments[0], "tr")
	var ward: Dictionary = session.game.state.ward
	var active: Dictionary = ward.active
	var settled: Dictionary = ward.last_result
	var progress: int = active.get("progress", {}).get("bake", 0)
	var valid: bool = ward.id == "cinar" and session.store.sequence > 0 and session.store.loaded_version == session.SaveStore.VERSION
	match arguments[1]:
		"active":
			valid = valid and ward.cash == 0 and active.get("id") == "starter" and progress in range(1, 6) and active.get("elapsed", 0) >= progress
		"paid":
			valid = valid and ward.cash == 100 and active.is_empty() and settled.get("id") == "starter"
			valid = valid and settled.get("success") == true and settled.get("pay") == 100
		_:
			valid = false
	if valid:
		print(JSON.stringify({
			"phase": arguments[1], "format": session.store.loaded_version, "sequence": session.store.sequence,
			"active": active.get("id", ""), "elapsed": active.get("elapsed", 0), "bread_progress": progress,
			"funds": ward.cash, "last_payment": settled.get("pay", 0),
			"settled_elapsed": settled.get("elapsed", 0), "settled_bread": settled.get("progress", {}).get("bake", 0)
		}))
	else:
		push_error("Unexpected first-order state at " + arguments[1])
	quit(0 if valid else 1)
