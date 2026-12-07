class_name PowerConduitLock
extends Node2D

## Security conduit pylon unlocked by ArcStalker EMP Pulse to open BlastDoors and shut off hazards.

signal unlocked

@export var target_door_path: NodePath
@export var disable_hazard_paths: Array[NodePath] = []
@export var start_locked: bool = true

var locked: bool = true
var _pulse: float = 0.0
var _glow: Sprite2D = null


func _ready() -> void:
	add_to_group(&"resettable")
	add_to_group(&"emp_receivers")
	z_index = 4
	_glow = ProceduralArt.build_additive_glow_sprite(42.0, Color("#e0684b", 0.55), 64, 2.0)
	_glow.position = Vector2(0.0, -56.0)
	add_child(_glow)
	reset_state()


func reset_state() -> void:
	locked = start_locked
	_pulse = 0.0
	_sync_visuals()
	queue_redraw()


func trigger_emp() -> void:
	if not locked:
		return
	locked = false
	_pulse = 1.0

	if not target_door_path.is_empty():
		var door: Node = get_node_or_null(target_door_path)
		if door != null:
			if door.has_method(&"open"):
				door.call(&"open")
			elif door.has_method(&"set_active"):
				door.call(&"set_active", true)

	for h_path: NodePath in disable_hazard_paths:
		if not h_path.is_empty():
			var haz: Node = get_node_or_null(h_path)
			if haz != null and haz.has_method(&"set_active"):
				haz.call(&"set_active", false)

	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"switch_click", global_position, -2.0, 1.15)
	_sync_visuals()
	unlocked.emit()
	queue_redraw()


func _process(delta: float) -> void:
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta * 2.2)
		queue_redraw()


func _sync_visuals() -> void:
	if _glow != null:
		_glow.modulate = Color("#e0684b") if locked else Color("#5ce8ff")


func _draw() -> void:
	# Floor-anchored industrial conduit cabinet
	draw_rect(Rect2(-15.0, -78.0, 30.0, 78.0), Color("#11171e"))
	draw_rect(Rect2(-15.0, -78.0, 30.0, 78.0), Color("#465969"), false, 1.8)
	draw_line(Vector2(-6.0, -78.0), Vector2(-6.0, -116.0), Color("#26323d"), 3.5, true)
	draw_line(Vector2(6.0, -78.0), Vector2(6.0, -116.0), Color("#26323d"), 3.5, true)
	var status_col: Color = Color("#ef6548") if locked else Color("#66eeff")
	draw_circle(Vector2(0.0, -56.0), 6.5, status_col, true, -1.0, true)
	if _pulse > 0.0:
		draw_arc(Vector2(0.0, -56.0), 12.0 + (1.0 - _pulse) * 44.0, 0.0, TAU, 24, Color("#66eeff", _pulse), 2.2, true)
