extends RefCounted
## Each commit atomically replaces the older of two full snapshots.

const VERSION := 4
const LEGACY_VERSION := 1
const MAX_BYTES := 8388608

var directory: String
var validator: Callable
var migrate: Callable
var sequence := 0
var slot := -1
var loaded_version := VERSION
var recovered := false
var damaged := false


func _init(path: String, validate: Callable, migrate_legacy: Callable) -> void:
	directory = ProjectSettings.globalize_path(path)
	validator = validate
	migrate = migrate_legacy


static func player_directory() -> String:
	var isolated := OS.get_environment("SON_SIGORTA_TEST_SAVE_DIR")
	return isolated if OS.has_feature("pc") and isolated.is_absolute_path() else "user://"


func slot_path(index: int) -> String:
	return directory.path_join("slot-a.save" if index == 0 else "slot-b.save")


func load_latest() -> Dictionary:
	var latest := _latest()
	damaged = latest.invalid > 0 and latest.slot == -1
	recovered = latest.invalid > 0 and not damaged
	sequence = latest.sequence
	slot = latest.slot
	loaded_version = latest.version
	return latest.state


func mirror_shop(snapshot: Dictionary) -> Error:
	# Withhold store finalization until either valid slot can recover this delivery.
	for index in range(2):
		var other := _read(slot_path(index))
		if other.is_empty() or other.state.get("shop") != snapshot.shop:
			return commit(snapshot)
	return OK


func commit(snapshot: Dictionary) -> Error:
	if not validator.call(snapshot):
		return ERR_INVALID_DATA
	var created := DirAccess.make_dir_recursive_absolute(directory)
	if created != OK and created != ERR_ALREADY_EXISTS:
		return created
	var latest := _latest()
	if latest.sequence != sequence or latest.slot != slot:
		return ERR_BUSY
	var target_slot := 1 if slot == 0 else 0
	var target := slot_path(target_slot)
	var temporary := "%s.tmp-%d" % [target, OS.get_process_id()]
	var payload := Marshalls.raw_to_base64(var_to_bytes(snapshot))
	var next_sequence := sequence + 1
	var envelope := {
		"version": VERSION, "sequence": next_sequence, "payload": payload,
		"digest": _digest(VERSION, next_sequence, payload)
	}
	var handle := FileAccess.open(temporary, FileAccess.WRITE)
	if handle == null:
		return FileAccess.get_open_error()
	handle.store_string(JSON.stringify(envelope))
	handle.flush()
	var written := handle.get_error()
	handle.close()
	if written != OK:
		return written
	if _read(temporary).get("sequence", 0) != next_sequence:
		return ERR_FILE_CORRUPT
	var current := _latest()
	if current.sequence != sequence or current.slot != slot:
		return ERR_BUSY
	var replaced := DirAccess.rename_absolute(temporary, target)
	if replaced != OK:
		return replaced
	slot = target_slot
	sequence = next_sequence
	loaded_version = VERSION
	recovered = false
	damaged = false
	return OK


func _latest() -> Dictionary:
	var latest := {"slot": -1, "sequence": 0, "state": {}, "invalid": 0, "version": VERSION}
	for index in range(2):
		var path := slot_path(index)
		if not FileAccess.file_exists(path):
			continue
		var candidate := _read(path)
		if candidate.is_empty():
			latest.invalid += 1
		elif candidate.sequence > latest.sequence:
			latest.slot = index
			latest.sequence = candidate.sequence
			latest.state = candidate.state
			latest.version = candidate.version
	return latest


func _read(path: String) -> Dictionary:
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null or handle.get_length() > MAX_BYTES:
		return {}
	var parser := JSON.new()
	if parser.parse(handle.get_as_text()) != OK:
		return {}
	var envelope: Variant = parser.data
	if not envelope is Dictionary:
		return {}
	var recorded_version: Variant = envelope.get("version")
	if not (recorded_version is float or recorded_version is int):
		return {}
	if recorded_version != int(recorded_version) or recorded_version < LEGACY_VERSION or recorded_version > VERSION:
		return {}
	var version := int(recorded_version)
	var stored_sequence: Variant = envelope.get("sequence")
	var payload: Variant = envelope.get("payload")
	if not (stored_sequence is float or stored_sequence is int) or not payload is String:
		return {}
	var number := int(stored_sequence)
	if number < 1 or number != stored_sequence or envelope.get("digest") != _digest(version, number, payload):
		return {}
	var decoded: Variant = bytes_to_var(Marshalls.base64_to_raw(payload))
	if not decoded is Dictionary:
		return {}
	if version < VERSION:
		decoded = migrate.call(decoded, version)
	if not validator.call(decoded):
		return {}
	return {"sequence": number, "state": decoded, "version": version}


func _digest(version: int, number: int, payload: String) -> String:
	return ("%d/%d/%s" % [version, number, payload]).sha256_text()
