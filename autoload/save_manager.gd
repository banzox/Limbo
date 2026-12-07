extends Node

## Persistent settings and progression storage stored as JSON in user://umbra_save.json.

signal settings_changed(key: String, value: Variant)
signal save_loaded

const SAVE_PATH: String = "user://umbra_save.json"
const DEFAULT_DATA: Dictionary = {
	"version": 1,
	"settings": {
		"quality": 1,
		"target_fps": 60,
		"vibration": true,
		"camera_shake": true,
		"enhanced_mobile_effects": false,
		"language": "en",
		"touch_controls": -1,
		"volumes": {
			"master": 0.9,
			"ambience": 0.85,
			"sfx": 0.9,
			"music": 0.75,
		},
		"touch_layout": {
			"scale": 1.0,
			"opacity": 0.42,
			"jump_offset": [0.0, 0.0],
			"grab_offset": [0.0, 0.0],
			"crouch_offset": [0.0, 0.0],
		},
	},
	"progress": {
		"unlocked_level": 1,
		"current_level": 1,
		"checkpoints": {},
		"collectibles": {},
		"resolved_traps": {},
		"completed_levels": [],
	},
}

var data: Dictionary = {}
var _save_path: String = SAVE_PATH


func _ready() -> void:
	load_data()


func set_save_path_for_testing(path: String) -> void:
	_save_path = path


func load_data() -> void:
	data = DEFAULT_DATA.duplicate(true)
	if not FileAccess.file_exists(_save_path):
		save_data()
		save_loaded.emit()
		return

	var file: FileAccess = FileAccess.open(_save_path, FileAccess.READ)
	if file == null:
		save_loaded.emit()
		return

	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY:
		_deep_merge(data, parsed as Dictionary)
	save_loaded.emit()


func save_data() -> bool:
	var temporary_path: String = _save_path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return false
	var written: bool = file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if not written:
		return false
	return DirAccess.rename_absolute(temporary_path, _save_path) == OK


func get_setting(key: String, default_value: Variant = null) -> Variant:
	var settings: Dictionary = data.get("settings", {}) as Dictionary
	if settings.has(key):
		return settings[key]
	return default_value


func set_setting(key: String, value: Variant, persist: bool = true) -> void:
	if not data.has("settings"):
		data["settings"] = {}
	var settings: Dictionary = data["settings"] as Dictionary
	settings[key] = value
	if persist:
		save_data()
	settings_changed.emit(key, value)


func get_volume(bus_key: String) -> float:
	var volumes: Dictionary = get_setting("volumes", {}) as Dictionary
	return clampf(float(volumes.get(bus_key, 0.85)), 0.0, 1.0)


func set_volume(bus_key: String, linear_value: float, persist: bool = true) -> void:
	var volumes: Dictionary = (get_setting("volumes", {}) as Dictionary).duplicate()
	volumes[bus_key] = clampf(linear_value, 0.0, 1.0)
	set_setting("volumes", volumes, persist)


func get_touch_layout() -> Dictionary:
	return (get_setting("touch_layout", {}) as Dictionary).duplicate(true)


func set_touch_layout(layout: Dictionary, persist: bool = true) -> void:
	set_setting("touch_layout", layout.duplicate(true), persist)


func save_checkpoint(level_id: int, checkpoint_id: String, pos: Vector2) -> void:
	if not data.has("progress"):
		data["progress"] = DEFAULT_DATA["progress"].duplicate(true)
	var progress: Dictionary = data["progress"] as Dictionary
	var checkpoints: Dictionary = progress.get("checkpoints", {}) as Dictionary
	checkpoints[str(level_id)] = {
		"id": checkpoint_id,
		"x": pos.x,
		"y": pos.y,
	}
	progress["checkpoints"] = checkpoints
	progress["current_level"] = level_id
	if int(progress.get("unlocked_level", 1)) < level_id:
		progress["unlocked_level"] = level_id
	save_data()


func get_checkpoint(level_id: int) -> Dictionary:
	var progress: Dictionary = data.get("progress", {}) as Dictionary
	var checkpoints: Dictionary = progress.get("checkpoints", {}) as Dictionary
	var key: String = str(level_id)
	if checkpoints.has(key) and typeof(checkpoints[key]) == TYPE_DICTIONARY:
		return (checkpoints[key] as Dictionary).duplicate()
	return {}


func mark_collectible(level_id: int, item_id: String) -> void:
	var progress: Dictionary = data.get("progress", {}) as Dictionary
	var collectibles: Dictionary = progress.get("collectibles", {}) as Dictionary
	var key: String = str(level_id)
	var list: Array = []
	if collectibles.has(key) and typeof(collectibles[key]) == TYPE_ARRAY:
		list = (collectibles[key] as Array).duplicate()
	if not list.has(item_id):
		list.append(item_id)
	collectibles[key] = list
	progress["collectibles"] = collectibles
	save_data()


func get_collectibles(level_id: int) -> Array:
	var progress: Dictionary = data["progress"]
	var collectibles: Dictionary = progress["collectibles"]
	var items: Variant = collectibles.get(str(level_id), [])
	return items.duplicate() if items is Array else []


func is_level_completed(level_id: int) -> bool:
	var progress: Dictionary = data["progress"]
	var completed: Array = progress["completed_levels"]
	return completed.has(level_id)


func mark_level_completed(level_id: int, unlock_next: bool = true) -> void:
	var progress: Dictionary = data.get("progress", {}) as Dictionary
	var completed: Array = (progress.get("completed_levels", []) as Array).duplicate()
	if not completed.has(level_id):
		completed.append(level_id)
	progress["completed_levels"] = completed
	var next_level: int = mini(6, level_id + 1)
	if unlock_next and int(progress.get("unlocked_level", 1)) < next_level:
		progress["unlocked_level"] = next_level
	save_data()


func mark_trap_resolved(level_id: int, trap_id: String) -> void:
	if level_id <= 0 or trap_id.is_empty():
		return
	var progress: Dictionary = data.get("progress", {}) as Dictionary
	var traps: Dictionary = progress.get("resolved_traps", {}) as Dictionary
	var key: String = str(level_id)
	var list: Array = []
	if traps.has(key) and typeof(traps[key]) == TYPE_ARRAY:
		list = (traps[key] as Array).duplicate()
	if not list.has(trap_id):
		list.append(trap_id)
	traps[key] = list
	progress["resolved_traps"] = traps
	save_data()


func is_trap_resolved(level_id: int, trap_id: String) -> bool:
	if level_id <= 0:
		return false
	var progress: Dictionary = data.get("progress", {}) as Dictionary
	var traps: Dictionary = progress.get("resolved_traps", {}) as Dictionary
	var items: Variant = traps.get(str(level_id), [])
	return items is Array and (items as Array).has(trap_id)


func clear_level_progress(level_id: int) -> bool:
	var progress: Dictionary = data.get("progress", {}) as Dictionary
	var key: String = str(level_id)
	var checkpoints: Dictionary = progress.get("checkpoints", {}) as Dictionary
	checkpoints.erase(key)
	var collectibles: Dictionary = progress.get("collectibles", {}) as Dictionary
	collectibles.erase(key)
	var traps: Dictionary = progress.get("resolved_traps", {}) as Dictionary
	traps.erase(key)
	var completed: Array = (progress.get("completed_levels", []) as Array).duplicate()
	completed.erase(level_id)
	progress["completed_levels"] = completed
	return save_data()


func reset_progress() -> bool:
	var previous: Dictionary = data["progress"] as Dictionary
	data["progress"] = DEFAULT_DATA["progress"].duplicate(true)
	if save_data():
		return true
	data["progress"] = previous
	return false


func _deep_merge(target: Dictionary, source: Dictionary) -> void:
	for k in source.keys():
		if target.has(k) and target[k] is Dictionary:
			if source[k] is Dictionary:
				_deep_merge(target[k] as Dictionary, source[k] as Dictionary)
		elif target.has(k) and target[k] is Array:
			if source[k] is Array:
				target[k] = source[k]
		else:
			target[k] = source[k]
