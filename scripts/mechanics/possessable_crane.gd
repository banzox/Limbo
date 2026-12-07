class_name PossessableCrane
extends Node2D

## Overhead heavy industrial crane possessed by Boy to traverse rails and Slam Drop through ReinforcedWalls.

signal slam_impacted(world_x: float)

@export var rail_min_x: float = 680.0
@export var rail_max_x: float = 1120.0
@export var slam_drop_distance: float = 215.0
@export var trolley_speed: float = 210.0
@export var max_stability: float = 9.0

var is_possessed: bool = false
var velocity: Vector2 = Vector2.ZERO

var _initial_pos: Vector2 = Vector2.ZERO
var _cable_drop: float = 44.0
var _slam_phase: int = 0 # 0=idle, 1=dropping, 2=retracting
var _stability: float = 9.0
var _possessor: Node2D = null
var _facing: float = 1.0
var _glow: Sprite2D = null


func _ready() -> void:
	_initial_pos = position
	add_to_group(&"resettable")
	add_to_group(&"possessable_hosts")
	z_index = 4
	_glow = ProceduralArt.build_additive_glow_sprite(46.0, Color("#e8a258", 0.42), 64, 2.0)
	_glow.position = Vector2(0.0, _cable_drop)
	add_child(_glow)
	reset_state()


func reset_state() -> void:
	position = _initial_pos
	velocity = Vector2.ZERO
	is_possessed = false
	_cable_drop = 44.0
	_slam_phase = 0
	_stability = max_stability
	_possessor = null
	_facing = 1.0
	_sync_glow()
	queue_redraw()


func can_be_possessed() -> bool:
	return not is_possessed


func get_possess_anchor() -> Vector2:
	return global_position + Vector2(0.0, 14.0)


func on_possessed(boy_node: Node2D) -> void:
	is_possessed = true
	_possessor = boy_node
	_stability = max_stability
	_sync_glow()
	queue_redraw()


func on_ejected(_forced: bool) -> void:
	is_possessed = false
	_possessor = null
	velocity = Vector2.ZERO
	_sync_glow()
	queue_redraw()


func trigger_slam() -> void:
	if _slam_phase != 0:
		return
	_slam_phase = 1
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"crane_hum", global_position, -2.0, 0.85)


func _physics_process(delta: float) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null or int(gm.get(&"state")) != 1:
		return

	if is_possessed:
		_stability -= delta
		if _stability <= 0.0 and is_instance_valid(_possessor):
			_possessor.call(&"eject_from_host", false)
			return

		var im: Node = get_node_or_null("/root/InputManager")
		var move_v: Vector2 = im.call(&"get_move_vector") as Vector2 if im != null else Vector2.ZERO
		if _slam_phase == 0 and absf(move_v.x) > 0.1:
			_facing = signf(move_v.x)
			velocity.x = _facing * trolley_speed
			position.x = clampf(position.x + velocity.x * delta, rail_min_x, rail_max_x)
		else:
			velocity.x = 0.0

		var action_pressed: bool = im != null and (bool(im.call(&"is_grab_just_pressed")) or bool(im.call(&"is_jump_just_pressed")))
		if action_pressed and _slam_phase == 0:
			trigger_slam()
	else:
		velocity = Vector2.ZERO

	if _slam_phase == 1:
		_cable_drop = move_toward(_cable_drop, slam_drop_distance, 860.0 * delta)
		if _cable_drop >= slam_drop_distance - 0.5:
			_on_slam_impact()
			_slam_phase = 2
	elif _slam_phase == 2:
		_cable_drop = move_toward(_cable_drop, 44.0, 340.0 * delta)
		if _cable_drop <= 44.5:
			_cable_drop = 44.0
			_slam_phase = 0

	if _glow != null:
		_glow.position = Vector2(0.0, _cable_drop + 10.0)
	queue_redraw()


func _on_slam_impact() -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.36, 0.28)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"land_heavy", global_position + Vector2(0.0, _cable_drop), 0.0, 0.78)

	if get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group(&"reinforced_walls"):
			if is_instance_valid(node) and node is Node2D:
				var wall: Node2D = node as Node2D
				if absf(wall.global_position.x - global_position.x) <= 78.0 and wall.has_method(&"shatter"):
					wall.call(&"shatter", _facing)
		for node: Node in get_tree().get_nodes_in_group(&"pursuers"):
			if is_instance_valid(node) and node is Node2D and node != self:
				var foe: Node2D = node as Node2D
				if absf(foe.global_position.x - global_position.x) <= 78.0 and foe.has_method(&"stun"):
					foe.call(&"stun", 4.0)
	slam_impacted.emit(global_position.x)


func _sync_glow() -> void:
	if _glow != null:
		_glow.modulate = Color("#5eeeff") if is_possessed else Color("#e8a258")


func _draw() -> void:
	# Fixed horizontal overhead beam in world X space
	var left_lx: float = rail_min_x - position.x - 40.0
	var right_lx: float = rail_max_x - position.x + 40.0
	draw_rect(Rect2(left_lx, -14.0, right_lx - left_lx, 12.0), Color("#10151b"))
	draw_line(Vector2(left_lx, -14.0), Vector2(right_lx, -14.0), Color("#465968"), 2.0, true)

	# Magnetic Trolley Carriage
	var accent: Color = Color("#58eeff") if is_possessed else Color("#f0a650")
	draw_rect(Rect2(-34.0, -24.0, 68.0, 32.0), Color("#141b22"))
	draw_rect(Rect2(-34.0, -24.0, 68.0, 32.0), Color("#586e7f"), false, 2.0)
	draw_circle(Vector2(0.0, -8.0), 5.5, accent, true, -1.0, true)

	# Heavy cable + Magnet Slam Weight
	draw_line(Vector2(0.0, 8.0), Vector2(0.0, _cable_drop), Color("#232d37"), 4.2, true)
	var m_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-26.0, _cable_drop),
		Vector2(26.0, _cable_drop),
		Vector2(20.0, _cable_drop + 26.0),
		Vector2(-20.0, _cable_drop + 26.0),
	])
	draw_colored_polygon(m_pts, Color("#182028"))
	draw_line(Vector2(-20.0, _cable_drop + 24.0), Vector2(20.0, _cable_drop + 24.0), accent, 2.6, true)

	# Diegetic stability arc while possessed
	if is_possessed:
		var ratio: float = clampf(_stability / max_stability, 0.0, 1.0)
		draw_arc(Vector2(0.0, -40.0), 16.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color("#62f2ff", 0.92), 2.8, true)
