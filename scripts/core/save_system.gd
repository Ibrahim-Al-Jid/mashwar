class_name SaveSystem
extends RefCounted
## One JSON file in the app's private storage, written to a temporary file and renamed into
## place, with the previous save kept as a backup. A half-written save can never replace a
## good one.

const SAVE_PATH := "user://mashwar_save.json"
const BACKUP_PATH := "user://mashwar_save.bak.json"
const VERSION := 1


static func save_game(data: Dictionary) -> bool:
	var payload := data.duplicate(true)
	payload["version"] = VERSION
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	var text := JSON.stringify(payload)
	var temp_path := SAVE_PATH + ".tmp"

	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveSystem: cannot write %s" % temp_path)
		return false
	file.store_string(text)
	file.close()

	if FileAccess.file_exists(SAVE_PATH):
		var previous := FileAccess.get_file_as_string(SAVE_PATH)
		var backup := FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
		if backup != null:
			backup.store_string(previous)
			backup.close()

	var error := DirAccess.rename_absolute(temp_path, SAVE_PATH)
	if error != OK:
		push_error("SaveSystem: rename failed with %d" % error)
		return false
	return true


static func load_game() -> Dictionary:
	for path in [SAVE_PATH, BACKUP_PATH]:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			var data: Dictionary = parsed
			if int(data.get("version", 0)) >= 1:
				return data
	push_warning("SaveSystem: no readable save")
	return {}


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func clear() -> void:
	for path in [SAVE_PATH, BACKUP_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
