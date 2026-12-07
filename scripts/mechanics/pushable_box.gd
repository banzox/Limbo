class_name PushableBox
extends RigidBody2D

## Physics-driven heavy crate supporting pushing, pulling, buoyancy, and checkpoint resets.

@export var box_size: Vector2 = Vector2(52.0, 52.0)
@export var box_mass: float = 8.0
@export var buoyancy_factor: float = 1.25
@export var surface_type: SurfaceTag.SurfaceType = SurfaceTag.SurfaceType.WOOD

var _initial_transform: Transform2D
var _visual_root: Node2D = null
var _collision: CollisionShape2D = null
var _pending_body_transform: bool = false
var _target_body_transform: Transform2D
var _target_body_velocity: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group(&"resettable")
	add_to_group(&"pushable")
	collision_layer = 8
	collision_mask = 1 | 2 | 8
	lock_rotation = true
	mass = maxf(1.0, box_mass)
	linear_damp = 1.5
	can_sleep = true

	var mat: PhysicsMaterial = PhysicsMaterial.new()
	mat.friction = 0.55
	mat.rough = true
	physics_material_override = mat

	SurfaceTag.set_node_surface(self, surface_type)
	_initial_transform = global_transform
	_rebuild_box()


func get_surface_type() -> int:
	return int(surface_type)


func get_half_size() -> Vector2:
	return box_size * 0.5


func apply_push_velocity(target_vx: float) -> void:
	sleeping = false
	linear_velocity.x = lerpf(linear_velocity.x, target_vx, 0.45)


func place_at(world_pos: Vector2, vel: Vector2 = Vector2.ZERO) -> void:
	var target_xform: Transform2D = Transform2D(0.0, world_pos)
	_target_body_transform = target_xform
	_target_body_velocity = vel
	_pending_body_transform = true
	sleeping = false
	linear_velocity = vel
	angular_velocity = 0.0
	global_transform = target_xform
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, target_xform)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, vel)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_SLEEPING, false)


func reset_state() -> void:
	place_at(_initial_transform.origin, Vector2.ZERO)


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if _pending_body_transform:
		_pending_body_transform = false
		state.transform = _target_body_transform
		state.linear_velocity = _target_body_velocity
		state.angular_velocity = 0.0
		state.sleeping = false


func _rebuild_box() -> void:
	_collision = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _collision == null:
		_collision = CollisionShape2D.new()
		_collision.name = "CollisionShape2D"
		add_child(_collision)
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = box_size
	_collision.shape = rect

	_visual_root = get_node_or_null("Visual") as Node2D
	if _visual_root == null:
		_visual_root = Node2D.new()
		_visual_root.name = "Visual"
		add_child(_visual_root)
	for child in _visual_root.get_children():
		child.queue_free()

	var hw: float = box_size.x * 0.5
	var hh: float = box_size.y * 0.5

	# Outer dark silhouette frame
	var body_poly: Polygon2D = Polygon2D.new()
	body_poly.color = Color(0.04, 0.045, 0.055, 1.0)
	body_poly.polygon = PackedVector2Array([
		Vector2(-hw, -hh),
		Vector2(hw, -hh),
		Vector2(hw, hh),
		Vector2(-hw, hh),
	])
	_visual_root.add_child(body_poly)

	# Recessed wooden plank panel + horizontal plank grooves
	var inset: float = 6.0
	var inner_poly: Polygon2D = Polygon2D.new()
	inner_poly.color = Color(0.095, 0.105, 0.125, 1.0)
	inner_poly.polygon = PackedVector2Array([
		Vector2(-hw + inset, -hh + inset),
		Vector2(hw - inset, -hh + inset),
		Vector2(hw - inset, hh - inset),
		Vector2(-hw + inset, hh - inset),
	])
	_visual_root.add_child(inner_poly)

	for p_i in range(1, 4):
		var py: float = lerpf(-hh + inset, hh - inset, float(p_i) / 4.0)
		var seam: Line2D = Line2D.new()
		seam.width = 1.6
		seam.default_color = Color(0.025, 0.028, 0.035, 0.90)
		seam.points = PackedVector2Array([
			Vector2(-hw + inset, py),
			Vector2(hw - inset, py),
		])
		_visual_root.add_child(seam)

	# Diagonal timber brace plank + cross highlight
	var brace: Line2D = Line2D.new()
	brace.width = 5.2
	brace.default_color = Color(0.042, 0.048, 0.058, 1.0)
	brace.points = PackedVector2Array([
		Vector2(-hw + inset, hh - inset),
		Vector2(hw - inset, -hh + inset),
	])
	_visual_root.add_child(brace)

	# Iron corner straps & rivets
	var strap_col: Color = Color(0.14, 0.16, 0.20, 1.0)
	var strap_len: float = minf(12.0, hw * 0.45)
	var corners: Array[Vector2] = [
		Vector2(-1.0, -1.0), Vector2(1.0, -1.0),
		Vector2(1.0, 1.0), Vector2(-1.0, 1.0),
	]
	for c_dir in corners:
		var cx: float = c_dir.x * hw
		var cy: float = c_dir.y * hh
		var bracket: Line2D = Line2D.new()
		bracket.width = 2.4
		bracket.default_color = strap_col
		bracket.points = PackedVector2Array([
			Vector2(cx - c_dir.x * strap_len, cy),
			Vector2(cx, cy),
			Vector2(cx, cy - c_dir.y * strap_len),
		])
		_visual_root.add_child(bracket)

		var rivet: Polygon2D = Polygon2D.new()
		rivet.color = Color(0.28, 0.32, 0.40, 0.8)
		rivet.position = Vector2(cx - c_dir.x * 3.5, cy - c_dir.y * 3.5)
		rivet.polygon = PackedVector2Array([
			Vector2(-1.2, -1.2), Vector2(1.2, -1.2), Vector2(1.2, 1.2), Vector2(-1.2, 1.2),
		])
		_visual_root.add_child(rivet)

	# Subtle top/side rim highlight so the silhouette crate reads cleanly
	var rim: Line2D = Line2D.new()
	rim.width = 1.6
	rim.default_color = Color(0.40, 0.46, 0.56, 0.52)
	rim.points = PackedVector2Array([
		Vector2(-hw + 1.0, hh - 1.0),
		Vector2(-hw + 1.0, -hh + 1.0),
		Vector2(hw - 1.0, -hh + 1.0),
		Vector2(hw - 1.0, hh - 1.0),
	])
	_visual_root.add_child(rim)
