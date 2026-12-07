extends CanvasLayer

## Floating virtual joystick and repositionable translucent action buttons for touch screens.

const JOY_RADIUS: float = 74.0
const JOY_KNOB_RADIUS: float = 28.0
const JOY_DEADZONE: float = 0.12

var edit_mode: bool = false
var allow_mouse_emulation: bool = false

var _joy_touch_id: int = -1
var _joy_center: Vector2 = Vector2(160.0, 560.0)
var _joy_knob_offset: Vector2 = Vector2.ZERO
var _joy_alpha: float = 0.0

var _button_touch_ids: Dictionary = {}
var _button_pressed: Dictionary = {
	&"jump": false,
	&"grab": false,
	&"crouch": false,
	&"possess": false,
}
var _button_radii: Dictionary = {
	&"jump": 48.0,
	&"grab": 42.0,
	&"crouch": 40.0,
	&"possess": 44.0,
}
var _button_offsets: Dictionary = {
	&"jump": Vector2.ZERO,
	&"grab": Vector2.ZERO,
	&"crouch": Vector2.ZERO,
	&"possess": Vector2.ZERO,
}
var _edit_drag_id: int = -1
var _edit_drag_button: StringName = &""
var _edit_drag_start_pos: Vector2 = Vector2.ZERO
var _edit_drag_start_offset: Vector2 = Vector2.ZERO

var _ui_scale: float = 1.0
var _ui_opacity: float = 0.42
var _effective_scale: float = 1.0
var _safe_rect: Rect2

@onready var _canvas: Control = $TouchCanvas


func _ready() -> void:
	_load_layout()
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and not sm.is_connected(&"settings_changed", _on_settings_changed):
		sm.connect(&"settings_changed", _on_settings_changed)
	if _canvas != null:
		_canvas.draw.connect(_on_canvas_draw)
		_canvas.resized.connect(_update_layout)
		_update_layout()
		_connect_mobile_layout.call_deferred()


func _process(delta: float) -> void:
	if not visible:
		return
	var target_alpha: float = 1.0 if _joy_touch_id != -1 else 0.0
	if not is_equal_approx(_joy_alpha, target_alpha):
		_joy_alpha = move_toward(_joy_alpha, target_alpha, delta * 5.5)
		_queue_redraw()


func set_edit_mode(enabled: bool) -> void:
	edit_mode = enabled
	_release_all_inputs()
	if not edit_mode:
		_save_layout()
	_queue_redraw()


func reset_layout() -> void:
	_button_offsets = {
		&"jump": Vector2.ZERO,
		&"grab": Vector2.ZERO,
		&"crouch": Vector2.ZERO,
		&"possess": Vector2.ZERO,
	}
	_save_layout()
	_queue_redraw()


func cancel_touches() -> void:
	_release_all_inputs()
	_queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_touches()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_update_layout.call_deferred()


func _input(event: InputEvent) -> void:
	if not visible or _canvas == null:
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		_handle_pointer(touch.index, touch.position, touch.pressed and not touch.canceled, false)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_pointer(drag.index, drag.position, true, true)
	elif allow_mouse_emulation:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_handle_pointer(99, mb.position, mb.pressed, false)
		elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			_handle_pointer(99, mm.position, true, true)


func _handle_pointer(pointer_id: int, pos: Vector2, pressed: bool, is_drag: bool) -> void:
	if not _safe_rect.has_area():
		return
	if pressed and not is_drag and not _safe_rect.has_point(pos):
		return

	if edit_mode:
		_handle_edit_pointer(pointer_id, pos, pressed, is_drag)
		return

	var im: Node = get_node_or_null("/root/InputManager")
	if not is_drag:
		if pressed:
			var hit_btn: StringName = _find_button_at(pos)
			if hit_btn != &"":
				_button_touch_ids[pointer_id] = hit_btn
				_update_button_states()
				if im != null:
					im.call(&"haptic_pulse", 16, 0.42)
				_queue_redraw()
				return

			if pos.x <= _safe_rect.position.x + _safe_rect.size.x * 0.48 and _joy_touch_id == -1:
				_joy_touch_id = pointer_id
				var margin: float = (JOY_RADIUS + 22.0) * _effective_scale
				_joy_center = Vector2(
					clampf(pos.x, _safe_rect.position.x + margin, _safe_rect.position.x + _safe_rect.size.x * 0.45),
					clampf(pos.y, _safe_rect.position.y + margin, _safe_rect.end.y - margin)
				)
				_joy_knob_offset = Vector2.ZERO
				_joy_alpha = 1.0
				if im != null:
					im.call(&"set_touch_axis", Vector2.ZERO)
					im.call(&"haptic_pulse", 10, 0.25)
				_queue_redraw()
		else:
			if pointer_id == _joy_touch_id:
				_joy_touch_id = -1
				_joy_knob_offset = Vector2.ZERO
				if im != null:
					im.call(&"set_touch_axis", Vector2.ZERO)
				_queue_redraw()
			if _button_touch_ids.has(pointer_id):
				_button_touch_ids.erase(pointer_id)
				_update_button_states()
				_queue_redraw()
	else:
		if pointer_id == _joy_touch_id:
			var max_r: float = JOY_RADIUS * _effective_scale
			var delta_vec: Vector2 = pos - _joy_center
			if delta_vec.length() > max_r:
				delta_vec = delta_vec.normalized() * max_r
			_joy_knob_offset = delta_vec
			var normalized: Vector2 = delta_vec / maxf(1.0, max_r)
			if normalized.length() < JOY_DEADZONE:
				normalized = Vector2.ZERO
			if im != null:
				im.call(&"set_touch_axis", normalized)
			_queue_redraw()


func _handle_edit_pointer(pointer_id: int, pos: Vector2, pressed: bool, is_drag: bool) -> void:
	if not is_drag:
		if pressed and _edit_drag_id == -1:
			var hit_btn: StringName = _find_button_at(pos)
			if hit_btn != &"":
				_edit_drag_id = pointer_id
				_edit_drag_button = hit_btn
				_edit_drag_start_pos = pos
				_edit_drag_start_offset = _button_offsets.get(hit_btn, Vector2.ZERO) as Vector2
		elif not pressed and pointer_id == _edit_drag_id:
			_edit_drag_id = -1
			_edit_drag_button = &""
			_save_layout()
	elif pointer_id == _edit_drag_id and _edit_drag_button != &"":
		var next_offset: Vector2 = _edit_drag_start_offset + (pos - _edit_drag_start_pos)
		next_offset.x = clampf(next_offset.x, -360.0, 120.0)
		next_offset.y = clampf(next_offset.y, -280.0, 60.0)
		_button_offsets[_edit_drag_button] = next_offset
		_queue_redraw()


func _update_button_states() -> void:
	var im: Node = get_node_or_null("/root/InputManager")
	for btn_name in _button_pressed.keys():
		var is_down: bool = false
		for fid in _button_touch_ids.keys():
			if _button_touch_ids[fid] == btn_name:
				is_down = true
				break
		if bool(_button_pressed[btn_name]) != is_down:
			_button_pressed[btn_name] = is_down
			if im != null:
				im.call(&"set_touch_button", btn_name, is_down)


func _release_all_inputs() -> void:
	_joy_touch_id = -1
	_joy_knob_offset = Vector2.ZERO
	_joy_alpha = 0.0
	_button_touch_ids.clear()
	_update_button_states()
	var im: Node = get_node_or_null("/root/InputManager")
	if im != null:
		im.call(&"set_touch_axis", Vector2.ZERO)


func _get_button_center(btn_name: StringName) -> Vector2:
	var base: Vector2 = Vector2.ZERO
	match btn_name:
		&"jump":
			base = Vector2(-108.0, -112.0)
		&"grab":
			base = Vector2(-220.0, -88.0)
		&"crouch":
			base = Vector2(-118.0, -220.0)
		&"possess":
			base = Vector2(-228.0, -196.0)
	var center: Vector2 = _safe_rect.end + base * _effective_scale + (_button_offsets.get(btn_name, Vector2.ZERO) as Vector2)
	var edge: Vector2 = Vector2.ONE * float(_button_radii[btn_name]) * _effective_scale * 1.18
	return center.clamp(_safe_rect.position + edge, _safe_rect.end - edge)


func _find_button_at(pos: Vector2) -> StringName:
	for btn_name in [&"jump", &"grab", &"crouch", &"possess"]:
		var center: Vector2 = _get_button_center(btn_name)
		var r: float = float(_button_radii[btn_name]) * _effective_scale * 1.18
		if pos.distance_to(center) <= r:
			return btn_name
	return &""


func _on_canvas_draw() -> void:
	if _canvas == null:
		return

	# Draw floating virtual joystick (subtle idle hint when untouched, full ring when active).
	if _joy_alpha > 0.01:
		var r: float = JOY_RADIUS * _effective_scale
		var kr: float = JOY_KNOB_RADIUS * _effective_scale
		var fill_col: Color = Color(0.08, 0.10, 0.14, _ui_opacity * 0.55 * _joy_alpha)
		var rim_col: Color = Color(0.86, 0.90, 0.98, _ui_opacity * 1.1 * _joy_alpha)
		_canvas.draw_circle(_joy_center, r, fill_col)
		_canvas.draw_arc(_joy_center, r, 0.0, TAU, 40, rim_col, 2.0, true)
		var knob_pos: Vector2 = _joy_center + _joy_knob_offset
		_canvas.draw_circle(knob_pos, kr, Color(0.92, 0.95, 1.0, _ui_opacity * 1.25 * _joy_alpha))
	elif not edit_mode and _safe_rect.has_area():
		var hint_r: float = JOY_RADIUS * _effective_scale * 0.72
		var hint_center: Vector2 = Vector2(
			_safe_rect.position.x + 128.0 * _effective_scale,
			_safe_rect.end.y - 116.0 * _effective_scale
		)
		var hint_col: Color = Color(0.86, 0.90, 0.98, _ui_opacity * 0.34)
		_canvas.draw_arc(hint_center, hint_r, 0.0, TAU, 32, hint_col, 1.6, true)
		_canvas.draw_circle(hint_center, 11.0 * _effective_scale, Color(0.86, 0.90, 0.98, _ui_opacity * 0.28))

	# Draw right-hand translucent action buttons with procedural minimalist icons.
	for btn_name in [&"jump", &"grab", &"crouch", &"possess"]:
		var center: Vector2 = _get_button_center(btn_name)
		var r: float = float(_button_radii[btn_name]) * _effective_scale
		var pressed: bool = bool(_button_pressed.get(btn_name, false))
		var alpha_mult: float = 1.65 if pressed else 1.0
		var bg_col: Color = Color(0.07, 0.09, 0.13, clampf(_ui_opacity * 0.72 * alpha_mult, 0.0, 0.85))
		var ring_col: Color = Color(0.92, 0.94, 1.0, clampf(_ui_opacity * 1.15 * alpha_mult, 0.0, 0.95))
		if btn_name == &"possess":
			ring_col = Color(0.46, 0.90, 1.0, clampf(_ui_opacity * 1.25 * alpha_mult, 0.0, 0.95))
		if edit_mode:
			ring_col = Color(1.0, 0.78, 0.40, 0.90)
		_canvas.draw_circle(center, r, bg_col)
		_canvas.draw_arc(center, r, 0.0, TAU, 36, ring_col, 2.2, true)
		_draw_button_icon(btn_name, center, r * 0.42, ring_col)


func _draw_button_icon(btn_name: StringName, c: Vector2, s: float, col: Color) -> void:
	match btn_name:
		&"jump":
			# Upward chevron
			var pts: PackedVector2Array = PackedVector2Array([
				c + Vector2(-s * 0.85, s * 0.35),
				c + Vector2(0.0, -s * 0.65),
				c + Vector2(s * 0.85, s * 0.35),
			])
			_canvas.draw_polyline(pts, col, 2.8, true)
		&"grab":
			# Diamond grip glyph + inner core
			var d_pts: PackedVector2Array = PackedVector2Array([
				c + Vector2(0.0, -s * 0.85),
				c + Vector2(s * 0.85, 0.0),
				c + Vector2(0.0, s * 0.85),
				c + Vector2(-s * 0.85, 0.0),
				c + Vector2(0.0, -s * 0.85),
			])
			_canvas.draw_polyline(d_pts, col, 2.4, true)
			_canvas.draw_circle(c, s * 0.25, col)
		&"crouch":
			# Downward chevron
			var c_pts: PackedVector2Array = PackedVector2Array([
				c + Vector2(-s * 0.85, -s * 0.35),
				c + Vector2(0.0, s * 0.65),
				c + Vector2(s * 0.85, -s * 0.35),
			])
			_canvas.draw_polyline(c_pts, col, 2.8, true)
		&"possess":
			# Spirit-eye & shadow vortex glyph
			_canvas.draw_arc(c, s * 0.68, 0.0, TAU, 24, col, 2.2, true)
			_canvas.draw_circle(c, s * 0.28, col)
			_canvas.draw_line(c + Vector2(-s * 0.95, 0.0), c + Vector2(-s * 0.55, 0.0), col, 2.0, true)
			_canvas.draw_line(c + Vector2(s * 0.55, 0.0), c + Vector2(s * 0.95, 0.0), col, 2.0, true)


func _queue_redraw() -> void:
	if _canvas != null:
		_canvas.queue_redraw()


func _update_layout() -> void:
	_safe_rect = ScreenLayout.safe_rect(get_viewport()).intersection(Rect2(Vector2.ZERO, _canvas.size))
	_effective_scale = minf(_ui_scale, minf(_safe_rect.size.x / 540.0, _safe_rect.size.y / 410.0))
	cancel_touches()


func _connect_mobile_layout() -> void:
	GameManager.mobile_layout_changed.connect(_update_layout)


func _load_layout() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	var layout: Dictionary = sm.call(&"get_touch_layout") as Dictionary
	_ui_scale = clampf(float(layout.get("scale", 1.0)), 0.7, 1.5)
	_ui_opacity = clampf(float(layout.get("opacity", 0.42)), 0.15, 0.85)
	for btn_name in [&"jump", &"grab", &"crouch", &"possess"]:
		var key: String = "%s_offset" % String(btn_name)
		if layout.has(key) and layout[key] is Array:
			var arr: Array = layout[key] as Array
			if arr.size() >= 2:
				_button_offsets[btn_name] = Vector2(float(arr[0]), float(arr[1]))


func _save_layout() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	var layout: Dictionary = sm.call(&"get_touch_layout") as Dictionary
	layout["scale"] = _ui_scale
	layout["opacity"] = _ui_opacity
	for btn_name in [&"jump", &"grab", &"crouch", &"possess"]:
		var off: Vector2 = _button_offsets.get(btn_name, Vector2.ZERO) as Vector2
		layout["%s_offset" % String(btn_name)] = [off.x, off.y]
	sm.call(&"set_touch_layout", layout)


func set_layout_scale(new_scale: float) -> void:
	_ui_scale = clampf(new_scale, 0.7, 1.5)
	_save_layout()
	_update_layout()


func set_layout_opacity(new_opacity: float) -> void:
	_ui_opacity = clampf(new_opacity, 0.15, 0.85)
	_save_layout()
	_queue_redraw()


func _on_settings_changed(key: String, _value: Variant) -> void:
	if key == "touch_layout":
		_load_layout()
		_update_layout()
