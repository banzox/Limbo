extends Node

## Unified input manager blending keyboard, gamepad, virtual touch controls, and test input.

signal touch_visibility_changed(visible: bool)

const VIRTUAL_CONTROLS_SCENE_PATH: String = "res://scenes/ui/virtual_controls.tscn"
const AXIS_DEADZONE: float = 0.14

var move_vector: Vector2 = Vector2.ZERO
var touch_controls: CanvasLayer = null
var touch_enabled: bool = false
var input_blocked: bool = false

var _touch_axis: Vector2 = Vector2.ZERO
var _touch_held: Dictionary = {}
var _touch_just_pressed: Dictionary = {}
var _touch_just_released: Dictionary = {}

var _sim_active: bool = false
var _sim_axis: Vector2 = Vector2.ZERO
var _sim_held: Dictionary = {}
var _sim_just_pressed: Dictionary = {}
var _sim_just_released: Dictionary = {}


func _ready() -> void:
	# Run after Boy._physics_process (priority 0) so latched touch/sim edges stay visible for the frame.
	process_physics_priority = 100
	_ensure_input_actions()
	_spawn_virtual_controls()
	_apply_saved_touch_preference()
	if SaveManager != null and not SaveManager.settings_changed.is_connected(_on_settings_changed):
		SaveManager.settings_changed.connect(_on_settings_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"touch_toggle"):
		set_touch_enabled(not touch_enabled)


func _physics_process(_delta: float) -> void:
	if input_blocked:
		move_vector = Vector2.ZERO
	elif _sim_active:
		move_vector = _apply_deadzone(_sim_axis)
	else:
		var raw_axis: Vector2 = Vector2(
			Input.get_axis(&"move_left", &"move_right"),
			Input.get_axis(&"move_up", &"move_down")
		)
		if _touch_axis.length_squared() > raw_axis.length_squared():
			raw_axis = _touch_axis
		move_vector = _apply_deadzone(raw_axis)

	# Clear edge buffers AFTER scene physics nodes have processed this physics tick.
	_touch_just_pressed.clear()
	_touch_just_released.clear()
	_sim_just_pressed.clear()
	_sim_just_released.clear()


func set_input_blocked(blocked: bool) -> void:
	input_blocked = blocked
	move_vector = Vector2.ZERO
	if touch_controls != null:
		touch_controls.call(&"cancel_touches")
	_touch_axis = Vector2.ZERO
	_touch_held.clear()
	_touch_just_pressed.clear()
	_touch_just_released.clear()
	_apply_touch_visibility()


func set_touch_enabled(enabled: bool) -> void:
	touch_enabled = enabled
	if not enabled and touch_controls != null:
		touch_controls.call(&"cancel_touches")
	_apply_touch_visibility()
	touch_visibility_changed.emit(touch_enabled)


func set_touch_edit_mode(enabled: bool) -> void:
	if touch_controls != null and touch_controls.has_method(&"set_edit_mode"):
		touch_controls.call(&"set_edit_mode", enabled)


func set_touch_axis(vec: Vector2) -> void:
	_touch_axis = Vector2(clampf(vec.x, -1.0, 1.0), clampf(vec.y, -1.0, 1.0))


func set_touch_button(action: StringName, pressed: bool) -> void:
	var was_pressed: bool = bool(_touch_held.get(action, false))
	_touch_held[action] = pressed
	if pressed and not was_pressed:
		_touch_just_pressed[action] = true
	elif not pressed and was_pressed:
		_touch_just_released[action] = true


func set_simulated_input(axis: Vector2, buttons: Dictionary = {}, active: bool = true) -> void:
	_sim_active = active
	_sim_axis = Vector2(clampf(axis.x, -1.0, 1.0), clampf(axis.y, -1.0, 1.0))
	if not active:
		clear_simulated_input()
		return

	var tracked: Array[StringName] = [&"jump", &"grab", &"crouch", &"possess"]
	for action in tracked:
		var next_pressed: bool = bool(buttons.get(String(action), buttons.get(action, false)))
		var prev_pressed: bool = bool(_sim_held.get(action, false))
		_sim_held[action] = next_pressed
		if next_pressed and not prev_pressed:
			_sim_just_pressed[action] = true
		elif not next_pressed and prev_pressed:
			_sim_just_released[action] = true


func clear_simulated_input() -> void:
	_sim_active = false
	_sim_axis = Vector2.ZERO
	_sim_held.clear()
	_sim_just_pressed.clear()
	_sim_just_released.clear()


func get_move_vector() -> Vector2:
	if input_blocked:
		return Vector2.ZERO
	if _sim_active:
		return _apply_deadzone(_sim_axis)
	var raw_axis: Vector2 = Vector2(
		Input.get_axis(&"move_left", &"move_right"),
		Input.get_axis(&"move_up", &"move_down")
	)
	if _touch_axis.length_squared() > raw_axis.length_squared():
		raw_axis = _touch_axis
	return _apply_deadzone(raw_axis)


func is_jump_pressed() -> bool:
	return _is_action_pressed(&"jump")


func is_jump_just_pressed() -> bool:
	return _is_action_just_pressed(&"jump")


func is_jump_just_released() -> bool:
	return _is_action_just_released(&"jump")


func is_grab_pressed() -> bool:
	return _is_action_pressed(&"grab")


func is_grab_just_pressed() -> bool:
	return _is_action_just_pressed(&"grab")


func is_crouch_pressed() -> bool:
	return _is_action_pressed(&"crouch")


func is_crouch_just_pressed() -> bool:
	return _is_action_just_pressed(&"crouch")


func is_possess_pressed() -> bool:
	return _is_action_pressed(&"possess")


func is_possess_just_pressed() -> bool:
	return _is_action_just_pressed(&"possess")


func is_dive_pressed() -> bool:
	return is_crouch_pressed() or get_move_vector().y > 0.45


func haptic_pulse(duration_ms: int = 18, amplitude: float = 0.4) -> void:
	if DisplayServer.get_name() == "headless" or GameManager.recovery_active:
		return
	if SaveManager != null and not bool(SaveManager.get_setting("vibration", true)):
		return
	Input.vibrate_handheld(duration_ms, amplitude)


func _is_action_pressed(action: StringName) -> bool:
	if input_blocked:
		return false
	if _sim_active:
		return bool(_sim_held.get(action, false))
	return Input.is_action_pressed(action) or bool(_touch_held.get(action, false))


func _is_action_just_pressed(action: StringName) -> bool:
	if input_blocked:
		return false
	if _sim_active:
		return bool(_sim_just_pressed.get(action, false))
	return Input.is_action_just_pressed(action) or bool(_touch_just_pressed.get(action, false))


func _is_action_just_released(action: StringName) -> bool:
	if input_blocked:
		return false
	if _sim_active:
		return bool(_sim_just_released.get(action, false))
	return Input.is_action_just_released(action) or bool(_touch_just_released.get(action, false))


func _apply_deadzone(vec: Vector2) -> Vector2:
	var mag: float = vec.length()
	if mag < AXIS_DEADZONE:
		return Vector2.ZERO
	var scaled: float = clampf((mag - AXIS_DEADZONE) / (1.0 - AXIS_DEADZONE), 0.0, 1.0)
	return vec.normalized() * scaled


func _spawn_virtual_controls() -> void:
	if not ResourceLoader.exists(VIRTUAL_CONTROLS_SCENE_PATH):
		return
	var packed: PackedScene = load(VIRTUAL_CONTROLS_SCENE_PATH) as PackedScene
	if packed == null:
		return
	touch_controls = packed.instantiate() as CanvasLayer
	if touch_controls != null:
		add_child(touch_controls)


func _apply_saved_touch_preference() -> void:
	var pref: int = -1
	if SaveManager != null:
		pref = int(SaveManager.get_setting("touch_controls", -1))
	if pref == 0:
		touch_enabled = false
	elif pref == 1:
		touch_enabled = true
	else:
		touch_enabled = DisplayServer.is_touchscreen_available()
	_apply_touch_visibility()


func _on_settings_changed(key: String, _value: Variant) -> void:
	if key == "touch_controls":
		_apply_saved_touch_preference()
		touch_visibility_changed.emit(touch_enabled)


func _apply_touch_visibility() -> void:
	if touch_controls != null:
		touch_controls.visible = touch_enabled and not input_blocked


func _ensure_input_actions() -> void:
	var required: Dictionary = {
		&"move_left": [KEY_A, KEY_LEFT],
		&"move_right": [KEY_D, KEY_RIGHT],
		&"move_up": [KEY_W, KEY_UP],
		&"move_down": [KEY_S, KEY_DOWN],
		&"jump": [KEY_SPACE, KEY_Z],
		&"grab": [KEY_SHIFT, KEY_E, KEY_F, KEY_X],
		&"crouch": [KEY_CTRL, KEY_C, KEY_S, KEY_DOWN],
		&"possess": [KEY_Q, KEY_V],
		&"pause": [KEY_ESCAPE],
		&"debug_toggle": [KEY_F1],
		&"touch_toggle": [KEY_F2],
		&"quick_respawn": [KEY_R],
	}
	for action_name in required.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, 0.2)
			for key_code in required[action_name]:
				var ev: InputEventKey = InputEventKey.new()
				ev.keycode = int(key_code) as Key
				InputMap.action_add_event(action_name, ev)
			if action_name == &"possess":
				var mb: InputEventMouseButton = InputEventMouseButton.new()
				mb.button_index = MOUSE_BUTTON_RIGHT
				InputMap.action_add_event(action_name, mb)
