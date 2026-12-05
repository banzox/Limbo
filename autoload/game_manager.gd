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

var _respawn_in_progress: bool = false


func _ready() -> void:
	screen_transition = SCREEN_TRANSITION_SCENE.instantiate() as ScreenTransition
	add_child(screen_transition)
	_apply_settings_from_save()
	if SaveManager != null and not SaveManager.settings_changed.is_connected(_on_settings_changed):
		SaveManager.settings_changed.connect(_on_settings_changed)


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
	journey_active = true
	resume_journey = continue_saved
	_switch_scene(ROOM_SCENE)


func open_title() -> void:
	journey_active = false
	resume_journey = false
	_switch_scene(TITLE_SCENE)


func _switch_scene(path: String) -> void:
	get_tree().paused = false
	set_state(GameState.TRANSITION)
	InputManager.set_input_blocked(true)
	AudioManager.stop_level_ambience()
	AudioManager.stop_sfx()
	AudioManager.set_reverb_preset(AudioManager.ReverbPreset.OPEN_AIR)
	var error: Error = get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("Could not open %s (%s)" % [path, error_string(error)])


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
