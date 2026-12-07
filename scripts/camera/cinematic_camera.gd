class_name CinematicCamera
extends Camera2D

## Atmospheric follow camera with velocity look-ahead, dynamic zoom, zone blending, and trauma shake.

@export var target_path: NodePath
@export var base_zoom: Vector2 = Vector2(1.18, 1.18)
@export var follow_speed: float = 7.5
@export var lookahead_x_distance: float = 115.0
@export var lookahead_y_offset: float = -58.0
@export var max_shake_offset: Vector2 = Vector2(18.0, 14.0)
@export var max_shake_angle_rad: float = 0.025

var _target: Node2D = null
var _lookahead_x: float = 0.0
var _lookahead_y: float = 0.0
var _facing_dir: float = 1.0
var _current_zoom: Vector2 = Vector2(1.18, 1.18)
var _base_pos: Vector2 = Vector2.ZERO

var _trauma: float = 0.0
var _trauma_decay: float = 1.8
var _noise: FastNoiseLite = FastNoiseLite.new()
var _noise_t: float = 0.0

var _active_zones: Array[Dictionary] = []


func _ready() -> void:
	ignore_rotation = false
	enabled = true
	_noise.seed = 417
	_noise.frequency = 1.9
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX

	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node2D
	if _target == null:
		_find_player_target()

	_current_zoom = base_zoom
	zoom = _current_zoom
	if _target != null:
		_base_pos = _target.global_position + Vector2(0.0, lookahead_y_offset)
		global_position = _base_pos

	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"register_camera", self)
		if not gm.is_connected(&"camera_shake_requested", _on_shake_requested):
			gm.connect(&"camera_shake_requested", _on_shake_requested)
		if not gm.is_connected(&"camera_zone_entered", _on_zone_entered):
			gm.connect(&"camera_zone_entered", _on_zone_entered)
		if not gm.is_connected(&"camera_zone_exited", _on_zone_exited):
			gm.connect(&"camera_zone_exited", _on_zone_exited)


func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		_find_player_target()
		if _target == null:
			return

	var vel: Vector2 = Vector2.ZERO
	var target_vel: Variant = _target.get(&"velocity")
	if target_vel is Vector2:
		vel = target_vel as Vector2
	var facing_prop: Variant = _target.get(&"facing_dir")
	if typeof(facing_prop) == TYPE_INT or typeof(facing_prop) == TYPE_FLOAT:
		if absf(float(facing_prop)) > 0.1:
			_facing_dir = signf(float(facing_prop))
	elif absf(vel.x) > 25.0:
		_facing_dir = signf(vel.x)

	# Smooth look-ahead driven by facing direction + velocity.
	var speed_ratio: float = clampf(absf(vel.x) / 250.0, 0.0, 1.0)
	var desired_lx: float = _facing_dir * lerpf(48.0, lookahead_x_distance, speed_ratio)
	var desired_ly: float = lookahead_y_offset + clampf(vel.y * 0.11, -38.0, 82.0)

	var zone: Dictionary = _get_highest_priority_zone()
	var desired_zoom: Vector2 = base_zoom * lerpf(1.0, 0.90, speed_ratio * 0.75)

	var target_world: Vector2 = _target.global_position
	var chase_data: Dictionary = _find_active_chase()
	if bool(chase_data.get("active", false)):
		var threat: float = clampf(float(chase_data.get("threat", 0.0)), 0.0, 1.0)
		var pursuer_pos: Vector2 = chase_data.get("world_pos", target_world) as Vector2
		target_world = target_world.lerp(pursuer_pos, 0.22 * threat)
		desired_zoom *= lerpf(1.0, 0.87, threat)
		desired_lx *= lerpf(1.0, 0.62, threat)

	if not zone.is_empty():
		var z_zoom: Variant = zone.get("target_zoom", Vector2.ZERO)
		if z_zoom is Vector2 and (z_zoom as Vector2).x > 0.1:
			desired_zoom = z_zoom as Vector2
		var z_offset: Variant = zone.get("offset_override", Vector2.ZERO)
		if z_offset is Vector2:
			desired_lx += (z_offset as Vector2).x
			desired_ly += (z_offset as Vector2).y
		var poi_pos: Variant = zone.get("poi_world_pos", null)
		var poi_blend: float = float(zone.get("poi_blend", 0.0))
		if poi_pos is Vector2 and poi_blend > 0.0:
			target_world = target_world.lerp(poi_pos as Vector2, clampf(poi_blend, 0.0, 0.85))

	_lookahead_x = lerpf(_lookahead_x, desired_lx, 1.0 - exp(-3.4 * delta))
	_lookahead_y = lerpf(_lookahead_y, desired_ly, 1.0 - exp(-4.2 * delta))

	var goal_pos: Vector2 = target_world + Vector2(_lookahead_x, _lookahead_y)
	_base_pos = _base_pos.lerp(goal_pos, 1.0 - exp(-follow_speed * delta))
	_current_zoom = _current_zoom.lerp(desired_zoom, 1.0 - exp(-3.2 * delta))
	zoom = _current_zoom

	# Trauma noise shake
	var shake_offset: Vector2 = Vector2.ZERO
	var shake_rot: float = 0.0
	if _trauma > 0.001:
		_noise_t += delta * 26.0
		var shake_amt: float = _trauma * _trauma
		shake_offset.x = max_shake_offset.x * shake_amt * _noise.get_noise_2d(_noise_t, 11.3)
		shake_offset.y = max_shake_offset.y * shake_amt * _noise.get_noise_2d(_noise_t, 73.7)
		shake_rot = max_shake_angle_rad * shake_amt * _noise.get_noise_2d(_noise_t, 137.1)
		_trauma = maxf(0.0, _trauma - _trauma_decay * delta)

	global_position = _base_pos + shake_offset
	rotation = shake_rot


func set_target(node: Node2D) -> void:
	_target = node
	snap_to_target()


func set_follow_target_smooth(new_target: Node2D) -> void:
	_target = new_target


func snap_to_target() -> void:
	if _target == null or not is_instance_valid(_target):
		_find_player_target()
	if _target == null:
		return
	_lookahead_x = _facing_dir * 48.0
	_lookahead_y = lookahead_y_offset
	_base_pos = _target.global_position + Vector2(_lookahead_x, _lookahead_y)
	global_position = _base_pos
	rotation = 0.0
	_trauma = 0.0
	reset_smoothing()


func set_level_limits(left: int, top: int, right: int, bottom: int) -> void:
	limit_left = left
	limit_top = top
	limit_right = right
	limit_bottom = bottom


func _find_player_target() -> void:
	if get_tree() == null:
		return
	var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
	if not players.is_empty() and players[0] is Node2D:
		_target = players[0] as Node2D


func _on_shake_requested(intensity: float, duration: float) -> void:
	_trauma = clampf(maxf(_trauma, intensity), 0.0, 1.0)
	_trauma_decay = clampf(1.0 / maxf(0.12, duration), 0.6, 5.0)


func _on_zone_entered(zone_data: Dictionary) -> void:
	var zid: StringName = zone_data.get("zone_id", &"") as StringName
	for i in range(_active_zones.size()):
		if _active_zones[i].get("zone_id", &"") == zid:
			_active_zones[i] = zone_data
			return
	_active_zones.append(zone_data)


func _on_zone_exited(zone_id: StringName) -> void:
	for i in range(_active_zones.size() - 1, -1, -1):
		if _active_zones[i].get("zone_id", &"") == zone_id:
			_active_zones.remove_at(i)


func _get_highest_priority_zone() -> Dictionary:
	if _active_zones.is_empty():
		return {}
	var best: Dictionary = _active_zones[0]
	var best_p: int = int(best.get("priority", 0))
	for z in _active_zones:
		var p: int = int(z.get("priority", 0))
		if p >= best_p:
			best = z
			best_p = p
	return best


func _find_active_chase() -> Dictionary:
	if get_tree() == null:
		return {}
	var best: Dictionary = {}
	var best_threat: float = 0.0
	for p: Node in get_tree().get_nodes_in_group(&"pursuers"):
		if is_instance_valid(p) and p.has_method(&"get_chase_focus"):
			var focus: Dictionary = p.call(&"get_chase_focus") as Dictionary
			var threat: float = float(focus.get("threat", 0.0))
			if bool(focus.get("active", false)) and threat > best_threat:
				best_threat = threat
				best = focus
	return best
