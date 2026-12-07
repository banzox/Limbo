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
signal mobile_layout_changed
signal checkpoint_reached(pos: Vector2, checkpoint_id: String)
signal player_died(cause: StringName, pos: Vector2)
signal player_respawned(pos: Vector2)
signal camera_shake_requested(intensity: float, duration: float)
signal camera_zone_entered(zone_data: Dictionary)
signal camera_zone_exited(zone_id: StringName)
signal collectible_found(level_id: int, collectible_id: String)

const JOURNEY_ID: int = 1
const ROOM_SCENE: String = "res://scenes/levels/campaign_01_facility.tscn"
const CHAPTER_SCENES: Array[String] = [
	"res://scenes/levels/campaign_01_facility.tscn",
	"res://scenes/levels/chapter_02.tscn",
	"res://scenes/levels/chapter_03.tscn",
]
const TITLE_SCENE: String = "res://scenes/ui/title.tscn"
const STARTUP_REPORT_PATH: String = "user://journey-startup.txt"
const INTERRUPTED_REPORT_PATH: String = "user://journey-interrupted.txt"
const STARTUP_SETTLED_SECONDS: float = 4.0
const STARTUP_MILESTONES: Array[float] = [0.15, 0.65, 1.6, 3.5]
const RECOVERY_VIEWPORT: Vector2i = Vector2i(1152, 648)
const RECOVERY_FPS: int = 30
const MOBILE_MIN_ASPECT: float = 1.2
const MOBILE_MAX_ASPECT: float = 2.4
const MOBILE_VIEWPORT_HEIGHT: int = 720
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
var active_chapter_id: int = JOURNEY_ID
var startup_report: String = ""
var journey_error: String = ""
var recovery_active: bool = false

var _respawn_in_progress: bool = false
var _startup_elapsed: float = 0.0
var _startup_milestone: int = 0
var _startup_started_ms: int = -1
var _startup_trace: String = ""
var _restart_journey: bool = false
var _last_window_size: Vector2i
var _last_display_safe: Rect2i


func _ready() -> void:
	screen_transition = SCREEN_TRANSITION_SCENE.instantiate() as ScreenTransition
	add_child(screen_transition)
	_apply_settings_from_save()
	_read_interrupted_startup()
	if has_mobile_profile():
		_check_mobile_layout()
		# A physical resize can leave the letterboxed viewport size unchanged.
		var layout_timer: Timer = Timer.new()
		layout_timer.wait_time = 0.1
		layout_timer.process_mode = Node.PROCESS_MODE_ALWAYS
		layout_timer.timeout.connect(_check_mobile_layout)
		add_child(layout_timer)
		layout_timer.start()
	set_process(false)
	if SaveManager != null and not SaveManager.settings_changed.is_connected(_on_settings_changed):
		SaveManager.settings_changed.connect(_on_settings_changed)


func _process(delta: float) -> void:
	_startup_elapsed += delta
	if _startup_milestone < STARTUP_MILESTONES.size() and _startup_elapsed >= STARTUP_MILESTONES[_startup_milestone]:
		_startup_milestone += 1
		record_startup_step("Gameplay running (frame %d, draw calls %d)" % [
			Engine.get_frames_drawn(),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		])
	if _startup_elapsed >= STARTUP_SETTLED_SECONDS:
		_clear_startup_marker()


func _notification(what: int) -> void:
	if _startup_started_ms < 0:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			record_startup_step("Android activity paused")
		NOTIFICATION_APPLICATION_RESUMED:
			record_startup_step("Android activity resumed")
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			record_startup_step("Application lost focus")
		NOTIFICATION_WM_GO_BACK_REQUEST:
			record_startup_step("Android Back request")


func has_mobile_profile() -> bool:
	return OS.has_feature("android") or OS.get_cmdline_user_args().has("--mobile-profile")


func uses_safe_graphics() -> bool:
	return has_mobile_profile() and (recovery_active or not bool(SaveManager.get_setting("enhanced_mobile_effects", false)))


func should_use_recovery() -> bool:
	if not has_mobile_profile():
		return false
	var preference: Variant = SaveManager.get_setting("startup_recovery")
	if preference is bool:
		return bool(preference)
	return not startup_report.is_empty() or OS.has_feature("32")


func _apply_recovery(enabled: bool) -> void:
	if recovery_active == enabled:
		return
	recovery_active = enabled
	_apply_frame_rate()
	_update_mobile_viewport()


func _update_mobile_viewport() -> void:
	var window: Window = get_tree().root
	var screen_size: Vector2i = window.size
	if screen_size.x < 1 or screen_size.y < 1:
		return
	var height: int = RECOVERY_VIEWPORT.y if recovery_active else MOBILE_VIEWPORT_HEIGHT
	var max_aspect: float = float(RECOVERY_VIEWPORT.x) / RECOVERY_VIEWPORT.y if recovery_active else MOBILE_MAX_ASPECT
	var aspect: float = clampf(float(screen_size.x) / screen_size.y, MOBILE_MIN_ASPECT, max_aspect)
	var viewport_size: Vector2i = Vector2i(roundi(height * aspect), height)
	if window.content_scale_size != viewport_size:
		window.content_scale_size = viewport_size
	if window.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_KEEP:
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP


func _check_mobile_layout() -> void:
	var physical_size: Vector2i = get_tree().root.size
	var display_safe: Rect2i = DisplayServer.get_display_safe_area() if OS.has_feature("android") else Rect2i()
	if physical_size == _last_window_size and display_safe == _last_display_safe:
		return
	_last_window_size = physical_size
	_last_display_safe = display_safe
	_update_mobile_viewport()
	mobile_layout_changed.emit()


func _read_interrupted_startup() -> void:
	if not has_mobile_profile():
		return
	if FileAccess.file_exists(STARTUP_REPORT_PATH):
		startup_report = FileAccess.get_file_as_string(STARTUP_REPORT_PATH)
		if _write_report(INTERRUPTED_REPORT_PATH, startup_report):
			_clear_startup_marker()
		if bool(SaveManager.get_setting("enhanced_mobile_effects", false)):
			SaveManager.set_setting("enhanced_mobile_effects", false)
	elif FileAccess.file_exists(INTERRUPTED_REPORT_PATH):
		startup_report = FileAccess.get_file_as_string(INTERRUPTED_REPORT_PATH)


func get_startup_report() -> String:
	var report: String = _startup_header(recovery_active)
	if not startup_report.is_empty():
		report += "\nPrevious interrupted journey\n" + startup_report
	var exit_report: String = _android_exit_report()
	if not exit_report.is_empty():
		report += "\n" + exit_report
	return report


func _android_exit_report() -> String:
	if not OS.has_feature("android") or not Engine.has_singleton(&"AndroidRuntime"):
		return ""
	if not Engine.has_singleton(&"JavaClassWrapper"):
		return ""
	var java: Object = Engine.get_singleton(&"JavaClassWrapper")
	var version: Object = java.call(&"wrap", "android.os.Build$VERSION") as Object
	if version == null or int(version.get(&"SDK_INT")) < 30:
		return "Android exit history requires Android 11 or later."
	var android: Object = Engine.get_singleton(&"AndroidRuntime")
	var context: Object = android.call(&"getApplicationContext") as Object
	if context == null:
		return ""
	var manager: Object = context.call(&"getSystemService", "activity") as Object
	if manager == null:
		return ""
	var process_id: int = 0
	for line: String in startup_report.split("\n"):
		if line.begins_with("Process: "):
			process_id = int(line.trim_prefix("Process: "))
			break
	var history: Object = manager.call(&"getHistoricalProcessExitReasons",
		String(context.call(&"getPackageName")), 0, 1) as Object
	if history == null or int(history.call(&"size")) == 0:
		return "Android has no matching process exit record."
	var info: Object = history.call(&"get", 0) as Object
	if info == null:
		return ""
	var reason: int = int(info.call(&"getReason"))
	var reason_label: String = {
		1: "app exited", 2: "signal", 3: "low memory", 4: "Java crash",
		5: "native crash", 6: "app not responding", 10: "user requested",
	}.get(reason, "other")
	@warning_ignore("integer_division")
	var exit_time: int = int(info.call(&"getTimestamp")) / 1000
	var description: String = str(info.call(&"getDescription")).strip_edges()
	var exit_pid: int = int(info.call(&"getPid"))
	var status: int = int(info.call(&"getStatus"))
	var rss: int = int(info.call(&"getRss"))
	var status_label: String = "9 (SIGKILL)" if reason == 2 and status == 9 else str(status)
	var details: String = "Latest Android process exit: %s (%d), status %s, PID %d, RSS %s, %s UTC" % [
		reason_label, reason, status_label, exit_pid, str(rss) + " KiB" if rss > 0 else "unavailable",
		Time.get_datetime_string_from_unix_time(exit_time, true),
	]
	if process_id == exit_pid:
		details += "\nExit matches the interrupted journey above."
	if not description.is_empty() and description != "<null>":
		details += "\n" + description.left(300)
	return details


func _startup_header(recovery: bool) -> String:
	return "Umbra %s\n%s | %s\nRenderer: %s\nCompatibility effects: %s\nRecovery: %s\nProcess: %d\nUTC: %s\n" % [
		ProjectSettings.get_setting("application/config/version", ""),
		OS.get_model_name(), OS.get_version(),
		RenderingServer.get_video_adapter_name(),
		"on" if recovery or uses_safe_graphics() else "off",
		"on" if recovery else "off",
		OS.get_process_id(),
		Time.get_datetime_string_from_system(true, true),
	]


func record_startup_step(stage: String) -> void:
	if _startup_started_ms < 0:
		return
	_startup_trace += "\n+%d ms  %s" % [Time.get_ticks_msec() - _startup_started_ms, stage]
	_write_report(STARTUP_REPORT_PATH, _startup_trace)


func _write_report(path: String, contents: String) -> bool:
	var pending_path: String = path + ".tmp"
	var report: FileAccess = FileAccess.open(pending_path, FileAccess.WRITE)
	if report == null:
		return false
	var written: bool = report.store_string(contents)
	report.close()
	return written and DirAccess.rename_absolute(pending_path, path) == OK


func begin_startup_check(room: Node) -> void:
	if _startup_started_ms >= 0 or _restart_journey:
		record_startup_step("World built; waiting for first frame")
		if DisplayServer.get_name() == "headless":
			await get_tree().process_frame
		else:
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
		if not is_instance_valid(room) or not room.is_inside_tree():
			return
		var view: Vector2i = Vector2i(get_tree().root.get_visible_rect().size)
		record_startup_step("First frame rendered (%d x %d, %d FPS cap)" % [view.x, view.y, Engine.max_fps])
	record_startup_step("Activating gameplay audio")
	AudioManager.start_level_ambience("forest")
	if recovery_active:
		if DisplayServer.get_name() == "headless":
			await get_tree().process_frame
		else:
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
		if not is_instance_valid(room) or not room.is_inside_tree():
			return
		record_startup_step("Recovery frame rendered after audio started")
	if _restart_journey:
		var cleared: bool = SaveManager.reset_progress() if active_chapter_id == JOURNEY_ID else SaveManager.clear_level_progress(active_chapter_id)
		if not cleared:
			journey_error = "Could not replace the save. Try again after freeing storage."
			open_title()
			return
	_restart_journey = false
	record_startup_step("Enabling gameplay and touch controls")
	InputManager.set_input_blocked(false)
	set_state(GameState.PLAYING)
	if _startup_started_ms >= 0:
		_startup_elapsed = 0.0
		_startup_milestone = 0
		set_process(true)


func _clear_startup_marker() -> void:
	set_process(false)
	_startup_started_ms = -1
	_startup_trace = ""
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


func get_chapter_count() -> int:
	return CHAPTER_SCENES.size()


func get_chapter_scene(chapter_id: int) -> String:
	var index: int = clampi(chapter_id - 1, 0, CHAPTER_SCENES.size() - 1)
	return CHAPTER_SCENES[index]


func open_journey(continue_saved: bool, replace_saved: bool = false) -> void:
	open_chapter(JOURNEY_ID, continue_saved, replace_saved)


func open_chapter(chapter_id: int, continue_saved: bool, replace_saved: bool = false) -> void:
	if state == GameState.TRANSITION:
		return
	set_state(GameState.TRANSITION)
	active_chapter_id = clampi(chapter_id, 1, CHAPTER_SCENES.size())
	journey_active = true
	resume_journey = continue_saved
	_restart_journey = replace_saved and not continue_saved
	journey_error = ""
	_enter_journey.call_deferred()


func _enter_journey() -> void:
	if not journey_active:
		return
	var recovery: bool = should_use_recovery()
	if has_mobile_profile():
		_startup_started_ms = Time.get_ticks_msec()
		var route: String = "Continue" if resume_journey else "Begin Journey"
		if _restart_journey:
			route = "New Journey"
		_startup_trace = _startup_header(recovery) + "Requested: " + route
		record_startup_step("Configuring startup profile")
	_apply_recovery(recovery)
	record_startup_step("Opening journey scene")
	var target_scene: String = get_chapter_scene(active_chapter_id)
	var error: Error = _switch_scene(target_scene, true)
	if error != OK:
		_clear_startup_marker()
		journey_active = false
		resume_journey = false
		_restart_journey = false
		_apply_recovery(false)
		journey_error = "Could not open the journey (%s)" % error_string(error)
		_switch_scene(TITLE_SCENE)


func open_title() -> void:
	_clear_startup_marker()
	journey_active = false
	resume_journey = false
	_restart_journey = false
	_apply_recovery(false)
	_switch_scene(TITLE_SCENE)


func _switch_scene(path: String, keep_ambience: bool = false) -> Error:
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return ERR_CANT_OPEN
	get_tree().paused = false
	set_state(GameState.TRANSITION)
	InputManager.set_input_blocked(true)
	if not keep_ambience:
		AudioManager.stop_level_ambience()
	AudioManager.stop_sfx()
	AudioManager.set_reverb_preset(AudioManager.ReverbPreset.OPEN_AIR)
	return get_tree().change_scene_to_packed(packed)


func register_player(player: Node2D, default_spawn: Vector2) -> void:
	active_player = player
	if active_checkpoint_id.is_empty():
		active_checkpoint_pos = default_spawn
	if not journey_active:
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
	_apply_frame_rate()
	var q: int = clampi(int(SaveManager.get_setting("quality", 1)), 0, 2)
	quality_preset = q as QualityPreset


func _on_settings_changed(key: String, value: Variant) -> void:
	if key == "target_fps":
		_apply_frame_rate()
	elif key == "quality":
		quality_preset = clampi(int(value), 0, 2) as QualityPreset
		quality_changed.emit(quality_preset)


func _apply_frame_rate() -> void:
	var saved_fps: int = int(SaveManager.get_setting("target_fps", 60))
	Engine.max_fps = RECOVERY_FPS if recovery_active or saved_fps == 30 else 60
