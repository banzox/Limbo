extends Node

## Central game state, quality preset, checkpoint tracking, death/respawn flow, and camera signals.

enum GameState {
	MENU,
	PLAYING,
	PAUSED,
	DEAD,
	TRANSITION,
	CUTSCENE,
}

enum QualityPreset {
	LOW,
	MEDIUM,
	HIGH,
}

signal state_changed(new_state: GameState)
signal quality_changed(preset: QualityPreset)
signal checkpoint_reached(pos: Vector2, checkpoint_id: String)
signal player_died(cause: StringName, pos: Vector2)
signal player_respawned(pos: Vector2)
signal camera_shake_requested(intensity: float, duration: float)
signal camera_zone_entered(zone_data: Dictionary)
signal camera_zone_exited(zone_id: StringName)
signal collectible_found(level_id: int, collectible_id: String)

const JOURNEY_ID: int = 1
const ROOM_SCENE: String = "res://scenes/test/movement_test_room.tscn"
const TITLE_SCENE: String = "res://scenes/ui/title.tscn"
const STARTUP_REPORT_PATH: String = "user://journey-startup.txt"
const STARTUP_SETTLED_SECONDS: float = 4.0
const DEATH_HOLD_SECONDS: float = 0.18
const DEATH_FADE_SECONDS: float = 0.08
const SCREEN_TRANSITION_SCENE: PackedScene = preload("res://scenes/ui/screen_transition.tscn")

var state: GameState = GameState.PLAYING
var quality_preset: QualityPreset = QualityPreset.MEDIUM
var current_level_id: int = 0
var active_player: Node2D = null
var active_camera: Camera2D = null
var active_checkpoint_pos: Vector2 = Vector2.ZERO
var active_checkpoint_id: String = ""
var screen_transition: ScreenTransition

var journey_active: bool = false
var resume_journey: bool = false
var startup_report: String = ""
var journey_error: String = ""

var _respawn_in_progress: bool = false
var _startup_remaining: float = 0.0


func _ready() -> void:
	screen_transition = SCREEN_TRANSITION_SCENE.instantiate() as ScreenTransition
	add_child(screen_transition)
	_apply_settings_from_save()
	_read_interrupted_startup()
	set_process(false)
	if SaveManager != null and not SaveManager.settings_changed.is_connected(_on_settings_changed):
		SaveManager.settings_changed.connect(_on_settings_changed)


func _process(delta: float) -> void:
	_startup_remaining -= delta
	if _startup_remaining <= 0.0:
		_clear_startup_marker()


func has_mobile_profile() -> bool:
	return OS.has_feature("android") or OS.get_cmdline_user_args().has("--mobile-profile")


func uses_safe_graphics() -> bool:
	return has_mobile_profile() and not bool(SaveManager.get_setting("enhanced_mobile_effects", false))


func _read_interrupted_startup() -> void:
	if not has_mobile_profile() or not FileAccess.file_exists(STARTUP_REPORT_PATH):
		return
	startup_report = FileAccess.get_file_as_string(STARTUP_REPORT_PATH)
	_clear_startup_marker()
	SaveManager.set_setting("enhanced_mobile_effects", false)


func record_startup_step(stage: String) -> void:
	if not has_mobile_profile() or not journey_active:
		return
	var report: FileAccess = FileAccess.open(STARTUP_REPORT_PATH, FileAccess.WRITE)
	if report != null:
		report.store_string("Umbra %s\n%s | %s\nRenderer: %s\nCompatibility effects: %s\nStartup: %s" % [
			ProjectSettings.get_setting("application/config/version", ""),
			OS.get_model_name(), OS.get_version(),
			RenderingServer.get_video_adapter_name(),
			"on" if uses_safe_graphics() else "off",
			stage,
		])


func begin_startup_check() -> void:
	if has_mobile_profile() and journey_active:
		record_startup_step("World ready; waiting for stable gameplay")
		_startup_remaining = STARTUP_SETTLED_SECONDS
		set_process(true)


func _clear_startup_marker() -> void:
	set_process(false)
	if FileAccess.file_exists(STARTUP_REPORT_PATH):
		DirAccess.remove_absolute(STARTUP_REPORT_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"quick_respawn") and state == GameState.PLAYING:
		respawn_immediately()


func set_state(new_state: GameState) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


func set_quality_preset(preset: QualityPreset) -> void:
	quality_preset = preset
	if SaveManager != null and int(SaveManager.get_setting("quality", 1)) != int(preset):
		SaveManager.set_setting("quality", int(preset))
	else:
		quality_changed.emit(quality_preset)


func open_journey(continue_saved: bool) -> void:
	if state == GameState.TRANSITION:
		return
	journey_active = true
	resume_journey = continue_saved
	journey_error = ""
	record_startup_step("Opening journey scene")
	var error: Error = _switch_scene(ROOM_SCENE)
	if error != OK:
		_clear_startup_marker()
		journey_active = false
		resume_journey = false
		journey_error = "Could not open the journey (%s)" % error_string(error)
		set_state(GameState.MENU)
		AudioManager.start_level_ambience("title")


func open_title() -> void:
	_clear_startup_marker()
	journey_active = false
	resume_journey = false
	_switch_scene(TITLE_SCENE)


func _switch_scene(path: String) -> Error:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return ERR_CANT_OPEN
	get_tree().paused = false
	set_state(GameState.TRANSITION)
	InputManager.set_input_blocked(true)
	AudioManager.stop_level_ambience()
	AudioManager.stop_sfx()
	AudioManager.set_reverb_preset(AudioManager.ReverbPreset.OPEN_AIR)
	return get_tree().change_scene_to_packed(packed)


func register_player(player: Node2D, default_spawn: Vector2) -> void:
	active_player = player
	if active_checkpoint_id.is_empty():
		active_checkpoint_pos = default_spawn
	set_state(GameState.PLAYING)


func register_camera(cam: Camera2D) -> void:
	active_camera = cam


func set_checkpoint(pos: Vector2, checkpoint_id: String, persist: bool = true) -> void:
	active_checkpoint_pos = pos
	active_checkpoint_id = checkpoint_id
	if persist and current_level_id > 0 and SaveManager != null:
		SaveManager.save_checkpoint(current_level_id, checkpoint_id, pos)
	checkpoint_reached.emit(pos, checkpoint_id)


func request_camera_shake(intensity: float, duration: float = 0.25) -> void:
	if bool(SaveManager.get_setting("camera_shake", true)):
		camera_shake_requested.emit(intensity, duration)


func notify_camera_zone_entered(zone_data: Dictionary) -> void:
	camera_zone_entered.emit(zone_data)


func notify_camera_zone_exited(zone_id: StringName) -> void:
	camera_zone_exited.emit(zone_id)


func on_player_died(cause: StringName, pos: Vector2, auto_respawn: bool = true) -> void:
	if _respawn_in_progress:
		return
	set_state(GameState.DEAD)
	player_died.emit(cause, pos)
	if auto_respawn:
		_run_respawn_sequence()


func can_pause() -> bool:
	return state == GameState.PLAYING and not _respawn_in_progress


func respawn_immediately() -> void:
	if _respawn_in_progress or not is_instance_valid(active_player):
		return
	_perform_respawn_reset()


func _run_respawn_sequence() -> void:
	_respawn_in_progress = true
	screen_transition.play_respawn(DEATH_HOLD_SECONDS, DEATH_FADE_SECONDS,
		_perform_respawn_reset, _on_respawn_complete)


func _on_respawn_complete() -> void:
	_respawn_in_progress = false


func _perform_respawn_reset() -> void:
	var reset_nodes: Array[Node] = get_tree().get_nodes_in_group(&"resettable")
	for node in reset_nodes:
		if is_instance_valid(node) and node.has_method(&"reset_state"):
			node.call(&"reset_state")
	if is_instance_valid(active_player) and active_player.has_method(&"respawn_at"):
		active_player.call(&"respawn_at", active_checkpoint_pos)
	if is_instance_valid(active_camera) and active_camera.has_method(&"snap_to_target"):
		active_camera.call(&"snap_to_target")
	set_state(GameState.PLAYING)
	player_respawned.emit(active_checkpoint_pos)


func _apply_settings_from_save() -> void:
	if SaveManager == null:
		return
	var fps_val: int = int(SaveManager.get_setting("target_fps", 60))
	Engine.max_fps = 30 if fps_val == 30 else 60
	var q: int = clampi(int(SaveManager.get_setting("quality", 1)), 0, 2)
	quality_preset = q as QualityPreset


func _on_settings_changed(key: String, value: Variant) -> void:
	if key == "target_fps":
		Engine.max_fps = 30 if int(value) == 30 else 60
	elif key == "quality":
		quality_preset = clampi(int(value), 0, 2) as QualityPreset
		quality_changed.emit(quality_preset)
