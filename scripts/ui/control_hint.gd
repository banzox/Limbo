class_name DiegeticHint
extends Node2D

## Proximity-fading world-space hint badge that adapts to English/Arabic and touch/keyboard input.

@export var trigger_radius: float = 130.0
@export var key_hint: String = "C"
@export var label_en: String = "Crouch"
@export var label_ar: String = "انحناء"
@export var touch_hint_en: String = "Crouch"
@export var touch_hint_ar: String = "زر الانحناء"
@export var auto_dismiss_after_pass: bool = true

var _alpha: float = 0.0
var _dismissed: bool = false
var _label: Label = null


func _ready() -> void:
	z_index = 20
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override(&"font_size", 12)
	_label.add_theme_color_override(&"font_color", Color("#eae6d8"))
	var sys_font: SystemFont = SystemFont.new()
	sys_font.font_names = PackedStringArray(["Segoe UI", "Tahoma", "Arial"])
	_label.add_theme_font_override(&"font", sys_font)
	_label.position = Vector2(-78.0, -34.0)
	_label.custom_minimum_size = Vector2(156.0, 22.0)
	_label.modulate.a = 0.0
	add_child(_label)


func _process(delta: float) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	var player: Node2D = gm.get(&"active_player") as Node2D if gm != null else null
	var target_alpha: float = 0.0
	if is_instance_valid(player) and not _dismissed:
		var dist: float = player.global_position.distance_to(global_position)
		if dist <= trigger_radius:
			target_alpha = 0.92
		elif auto_dismiss_after_pass and player.global_position.x > global_position.x + trigger_radius:
			_dismissed = true

	_alpha = move_toward(_alpha, target_alpha, delta * 3.2)
	if _label != null:
		_refresh_text()
		_label.modulate.a = _alpha
	if _alpha > 0.01:
		queue_redraw()


func _refresh_text() -> void:
	var sm: Node = get_node_or_null("/root/SaveManager")
	var lang: String = String(sm.call(&"get_setting", "language", "en")) if sm != null else "en"
	var im: Node = get_node_or_null("/root/InputManager")
	var is_touch: bool = im != null and bool(im.get(&"touch_enabled"))
	if lang == "ar":
		_label.text = touch_hint_ar if is_touch else ("%s (%s)" % [label_ar, key_hint])
	else:
		_label.text = touch_hint_en if is_touch else ("[%s] %s" % [key_hint, label_en])


func _draw() -> void:
	if _alpha <= 0.01:
		return
	var pill: Rect2 = Rect2(-64.0, -35.0, 128.0, 24.0)
	draw_rect(pill, Color(0.06, 0.09, 0.11, 0.68 * _alpha))
	draw_rect(pill, Color(0.84, 0.74, 0.52, 0.45 * _alpha), false, 1.2)
