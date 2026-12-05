class_name PhysicsRope
extends Node2D

## Multi-segment joint-based rope supporting momentum swings, climbing, and reset.

@export var segment_count: int = 10
@export var segment_length: float = 24.0
@export var rope_width: float = 4.2

var _anchor: StaticBody2D = null
var _segments: Array[RigidBody2D] = []
var _joints: Array[PinJoint2D] = []
var _line: Line2D = null
var _knot: Polygon2D = null


func _ready() -> void:
	add_to_group(&"resettable")
	_build_rope()


func _process(_delta: float) -> void:
	_update_visuals()


func get_segment_count() -> int:
	return _segments.size()


func get_segment_length() -> float:
	return segment_length


func get_segment_world_point(idx: int, t: float) -> Vector2:
	if _segments.is_empty():
		return global_position
	var safe_idx: int = clampi(idx, 0, _segments.size() - 1)
	var seg: RigidBody2D = _segments[safe_idx]
	var local_y: float = lerpf(-segment_length * 0.5, segment_length * 0.5, clampf(t, 0.0, 1.0))
	return seg.to_global(Vector2(0.0, local_y))


func get_segment_direction(idx: int) -> Vector2:
	if _segments.is_empty():
		return Vector2.DOWN
	var safe_idx: int = clampi(idx, 0, _segments.size() - 1)
	var seg: RigidBody2D = _segments[safe_idx]
	return Vector2.DOWN.rotated(seg.global_rotation).normalized()


func get_segment_velocity(idx: int) -> Vector2:
	if _segments.is_empty():
		return Vector2.ZERO
	var safe_idx: int = clampi(idx, 0, _segments.size() - 1)
	return _segments[safe_idx].linear_velocity


func apply_swing_force(idx: int, force: Vector2) -> void:
	if _segments.is_empty():
		return
	var safe_idx: int = clampi(idx, 0, _segments.size() - 1)
	for seg in _segments:
		seg.sleeping = false
	_segments[safe_idx].apply_central_force(force)
	if safe_idx > 0:
		_segments[safe_idx - 1].apply_central_force(force * 0.35)
	if safe_idx + 1 < _segments.size():
		_segments[safe_idx + 1].apply_central_force(force * 0.35)


func apply_grab_impulse(idx: int, impulse: Vector2) -> void:
	if _segments.is_empty():
		return
	var safe_idx: int = clampi(idx, 0, _segments.size() - 1)
	for seg in _segments:
		seg.sleeping = false
	_segments[safe_idx].apply_central_impulse(impulse)


func find_closest_segment(world_pos: Vector2) -> Dictionary:
	var best_idx: int = 0
	var best_t: float = 0.5
	var best_dist: float = INF
	var best_pt: Vector2 = global_position

	for i in range(_segments.size()):
		var p0: Vector2 = get_segment_world_point(i, 0.0)
		var p1: Vector2 = get_segment_world_point(i, 1.0)
		var ab: Vector2 = p1 - p0
		var ab_len_sq: float = maxf(0.001, ab.length_squared())
		var t: float = clampf((world_pos - p0).dot(ab) / ab_len_sq, 0.0, 1.0)
		var pt: Vector2 = p0 + ab * t
		var d: float = world_pos.distance_to(pt)
		if d < best_dist:
			best_dist = d
			best_idx = i
			best_t = t
			best_pt = pt

	return {
		"index": best_idx,
		"t": best_t,
		"point": best_pt,
		"distance": best_dist,
	}


func get_segment_index_for_collider(collider: Object) -> int:
	for i in range(_segments.size()):
		if _segments[i] == collider:
			return i
	return -1


func reset_state() -> void:
	for i in range(_segments.size()):
		var seg: RigidBody2D = _segments[i]
		seg.sleeping = false
		seg.linear_velocity = Vector2.ZERO
		seg.angular_velocity = 0.0
		seg.position = Vector2(0.0, (float(i) + 0.5) * segment_length)
		seg.rotation = 0.0
	_update_visuals()


func _build_rope() -> void:
	for child in get_children():
		child.queue_free()
	_segments.clear()
	_joints.clear()

	# Ceiling mount bracket visual
	var mount: Polygon2D = Polygon2D.new()
	mount.color = Color(0.05, 0.055, 0.07, 1.0)
	mount.polygon = PackedVector2Array([
		Vector2(-10.0, -4.0),
		Vector2(10.0, -4.0),
		Vector2(6.0, 6.0),
		Vector2(-6.0, 6.0),
	])
	add_child(mount)

	_anchor = StaticBody2D.new()
	_anchor.name = "AnchorBody"
	_anchor.collision_layer = 0
	_anchor.collision_mask = 0
	add_child(_anchor)

	var prev_body: PhysicsBody2D = _anchor
	for i in range(maxi(2, segment_count)):
		var seg: RigidBody2D = RigidBody2D.new()
		seg.name = "RopeSeg_%d" % i
		seg.position = Vector2(0.0, (float(i) + 0.5) * segment_length)
		seg.collision_layer = 32
		seg.collision_mask = 1
		seg.mass = 0.7
		seg.linear_damp = 0.25
		seg.angular_damp = 0.9
		seg.can_sleep = false
		seg.set_meta(&"rope_owner", self)
		seg.set_meta(&"rope_index", i)

		var col: CollisionShape2D = CollisionShape2D.new()
		var cap: CapsuleShape2D = CapsuleShape2D.new()
		cap.radius = 7.0
		cap.height = segment_length + 6.0
		col.shape = cap
		seg.add_child(col)

		add_child(seg)
		_segments.append(seg)

		var joint: PinJoint2D = PinJoint2D.new()
		joint.name = "RopeJoint_%d" % i
		joint.position = Vector2(0.0, float(i) * segment_length)
		joint.bias = 0.35
		joint.softness = 0.0
		joint.angular_limit_enabled = true
		joint.angular_limit_lower = -0.85
		joint.angular_limit_upper = 0.85
		add_child(joint)
		joint.node_a = joint.get_path_to(prev_body)
		joint.node_b = joint.get_path_to(seg)
		_joints.append(joint)

		prev_body = seg

	_line = Line2D.new()
	_line.name = "RopeVisual"
	_line.width = rope_width
	_line.default_color = Color(0.06, 0.07, 0.09, 1.0)
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_line)

	_knot = Polygon2D.new()
	_knot.name = "RopeKnot"
	_knot.color = Color(0.06, 0.07, 0.09, 1.0)
	_knot.polygon = PackedVector2Array([
		Vector2(-5.0, -3.0),
		Vector2(5.0, -3.0),
		Vector2(4.0, 5.0),
		Vector2(-4.0, 5.0),
	])
	add_child(_knot)

	_update_visuals()


func _update_visuals() -> void:
	if _line == null or _segments.is_empty():
		return
	var pts: PackedVector2Array = PackedVector2Array()
	pts.append(Vector2.ZERO)
	for i in range(_segments.size()):
		var world_bottom: Vector2 = get_segment_world_point(i, 1.0)
		pts.append(to_local(world_bottom))
	_line.points = pts
	if _knot != null:
		_knot.position = pts[pts.size() - 1]
