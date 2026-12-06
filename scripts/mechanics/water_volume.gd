class_name WaterVolume
extends Area2D

## Buoyant water zone with spring-animated surface waves, drag, and underwater currents.

@export var water_size: Vector2 = Vector2(720.0, 230.0)
@export var current_velocity: Vector2 = Vector2.ZERO
@export var water_tint: Color = Color(0.06, 0.11, 0.17, 0.72)
@export var surface_rim_color: Color = Color(0.68, 0.82, 0.94, 0.58)
@export var buoyancy_strength: float = 1950.0

var safe_graphics: bool = false

var _wave_heights: PackedFloat32Array = PackedFloat32Array()
var _wave_velocities: PackedFloat32Array = PackedFloat32Array()
var _left_deltas: PackedFloat32Array = PackedFloat32Array()
var _right_deltas: PackedFloat32Array = PackedFloat32Array()
var _column_count: int = 24
var _time: float = 0.0

var _collision: CollisionShape2D = null
var _fill_poly: Polygon2D = null
var _surface_line: Line2D = null
var _water_visibility: VisibleOnScreenNotifier2D


func _ready() -> void:
	add_to_group(&"water_volumes")
	collision_layer = 64
	collision_mask = 4 | 8 | 2048
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_rebuild_water()


func _physics_process(delta: float) -> void:
	_time += delta
	_step_waves(delta)
	_apply_buoyancy_to_bodies(delta)
	if _water_visibility.is_on_screen():
		_update_water_polygon()


func get_surface_y_at(world_x: float) -> float:
	if _wave_heights.is_empty():
		return global_position.y
	var hw: float = water_size.x * 0.5
	var t: float = clampf((world_x - (global_position.x - hw)) / maxf(1.0, water_size.x), 0.0, 1.0)
	var f_idx: float = t * float(_wave_heights.size() - 1)
	var i0: int = clampi(int(floorf(f_idx)), 0, _wave_heights.size() - 1)
	var i1: int = clampi(i0 + 1, 0, _wave_heights.size() - 1)
	var frac: float = f_idx - float(i0)
	return global_position.y + lerpf(_wave_heights[i0], _wave_heights[i1], frac)


func get_bottom_y() -> float:
	return global_position.y + water_size.y


func get_submersion_depth(world_pos: Vector2) -> float:
	return maxf(0.0, world_pos.y - get_surface_y_at(world_pos.x))


func contains_point(world_pos: Vector2) -> bool:
	var hw: float = water_size.x * 0.5
	if world_pos.x < global_position.x - hw or world_pos.x > global_position.x + hw:
		return false
	var surf_y: float = get_surface_y_at(world_pos.x)
	return world_pos.y >= surf_y - 2.0 and world_pos.y <= get_bottom_y() + 8.0


func splash_at(world_x: float, strength: float) -> void:
	if _wave_velocities.is_empty():
		return
	var hw: float = water_size.x * 0.5
	var t: float = clampf((world_x - (global_position.x - hw)) / maxf(1.0, water_size.x), 0.0, 1.0)
	var idx: int = clampi(int(roundf(t * float(_wave_velocities.size() - 1))), 0, _wave_velocities.size() - 1)
	_wave_velocities[idx] += clampf(strength, -220.0, 220.0)
	if idx > 0:
		_wave_velocities[idx - 1] += clampf(strength * 0.45, -120.0, 120.0)
	if idx + 1 < _wave_velocities.size():
		_wave_velocities[idx + 1] += clampf(strength * 0.45, -120.0, 120.0)


func _on_body_entered(body: Node2D) -> void:
	var impact_v: float = 95.0
	var vel_prop: Variant = body.get(&"velocity")
	if vel_prop is Vector2:
		impact_v = (vel_prop as Vector2).y * 0.35
	elif body is RigidBody2D:
		impact_v = (body as RigidBody2D).linear_velocity.y * 0.35
	if absf(impact_v) > 20.0:
		splash_at(body.global_position.x, clampf(impact_v, -160.0, 160.0))


func _on_body_exited(body: Node2D) -> void:
	splash_at(body.global_position.x, -55.0)


func _apply_buoyancy_to_bodies(delta: float) -> void:
	for body in get_overlapping_bodies():
		if not (body is RigidBody2D):
			continue
		var rb: RigidBody2D = body as RigidBody2D
		var surf_y: float = get_surface_y_at(rb.global_position.x)
		var submersion: float = rb.global_position.y - surf_y
		if submersion <= -8.0:
			continue
		var b_factor: float = 1.0
		var bf_prop: Variant = rb.get(&"buoyancy_factor")
		if typeof(bf_prop) == TYPE_FLOAT or typeof(bf_prop) == TYPE_INT:
			b_factor = float(bf_prop)
		elif rb.is_in_group(&"ragdoll_drown"):
			b_factor = 1.08

		var ratio: float = clampf((submersion + 14.0) / 36.0, 0.0, 1.35)
		var up_force: float = -buoyancy_strength * rb.mass * b_factor * ratio
		rb.apply_central_force(Vector2(0.0, up_force))
		# Water drag & flowing current
		var rel_vel: Vector2 = rb.linear_velocity - current_velocity
		rb.apply_central_force(-rel_vel * rb.mass * 3.8 * delta * 60.0 * 0.08)


func _step_waves(delta: float) -> void:
	var n: int = _wave_heights.size()
	if n < 3:
		return
	var dt: float = minf(delta, 0.033)
	var stiffness: float = 95.0
	var damping: float = 4.8
	# Keep spread * dt < 0.25 per pass so explicit neighbor coupling remains unconditionally stable.
	var spread: float = 10.0

	for i in range(n):
		var ambient: float = sin(_time * 2.1 + float(i) * 0.55) * 1.4
		var force: float = -stiffness * (_wave_heights[i] - ambient) - damping * _wave_velocities[i]
		_wave_velocities[i] = clampf(_wave_velocities[i] + force * dt, -220.0, 220.0)
		_wave_heights[i] = clampf(_wave_heights[i] + _wave_velocities[i] * dt, -22.0, 22.0)

	for _pass in range(2):
		for i in range(n):
			if i > 0:
				_left_deltas[i] = spread * (_wave_heights[i] - _wave_heights[i - 1]) * dt
				_wave_velocities[i - 1] = clampf(_wave_velocities[i - 1] + _left_deltas[i], -220.0, 220.0)
			if i + 1 < n:
				_right_deltas[i] = spread * (_wave_heights[i] - _wave_heights[i + 1]) * dt
				_wave_velocities[i + 1] = clampf(_wave_velocities[i + 1] + _right_deltas[i], -220.0, 220.0)
		for i in range(n):
			if i > 0:
				_wave_heights[i - 1] = clampf(_wave_heights[i - 1] + _left_deltas[i], -22.0, 22.0)
			if i + 1 < n:
				_wave_heights[i + 1] = clampf(_wave_heights[i + 1] + _right_deltas[i], -22.0, 22.0)


func _rebuild_water() -> void:
	_column_count = clampi(int(water_size.x / 20.0), 12, 56)
	_wave_heights.resize(_column_count)
	_wave_velocities.resize(_column_count)
	_left_deltas.resize(_column_count)
	_right_deltas.resize(_column_count)
	_wave_heights.fill(0.0)
	_wave_velocities.fill(0.0)

	_collision = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _collision == null:
		_collision = CollisionShape2D.new()
		_collision.name = "CollisionShape2D"
		add_child(_collision)
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = water_size
	_collision.shape = rect
	_collision.position = Vector2(0.0, water_size.y * 0.5)

	_fill_poly = get_node_or_null("WaterFill") as Polygon2D
	if _fill_poly == null:
		_fill_poly = Polygon2D.new()
		_fill_poly.name = "WaterFill"
		add_child(_fill_poly)
	_fill_poly.color = water_tint
	_fill_poly.z_index = 1
	if safe_graphics:
		var colors: PackedColorArray = PackedColorArray()
		var shallow: Color = water_tint.lightened(0.16)
		shallow.a = 0.53
		var deep: Color = water_tint.darkened(0.27)
		deep.a = 0.82
		colors.resize(_column_count + 2)
		colors.fill(shallow)
		colors[_column_count] = deep
		colors[_column_count + 1] = deep
		_fill_poly.vertex_colors = colors
	else:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = preload("res://shaders/water.gdshader")
		mat.set_shader_parameter("shallow_color", water_tint)
		mat.set_shader_parameter("deep_color", Color(water_tint.r * 0.42, water_tint.g * 0.48, water_tint.b * 0.58, minf(0.92, water_tint.a + 0.24)))
		mat.set_shader_parameter("rim_color", surface_rim_color)
		mat.set_shader_parameter("caustic_color", Color(0.58, 0.80, 0.94, 0.22))
		_fill_poly.material = mat

	_surface_line = get_node_or_null("WaterSurface") as Line2D
	if _surface_line == null:
		_surface_line = Line2D.new()
		_surface_line.name = "WaterSurface"
		add_child(_surface_line)
	_surface_line.width = 2.6
	_surface_line.default_color = surface_rim_color
	_surface_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_surface_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_surface_line.z_index = 2
	_water_visibility = VisibleOnScreenNotifier2D.new()
	_water_visibility.rect = Rect2(Vector2(-water_size.x * 0.5, -22.0), water_size + Vector2(0.0, 22.0))
	add_child(_water_visibility)
	_update_water_polygon()


func _update_water_polygon() -> void:
	if _fill_poly == null or _surface_line == null or _wave_heights.is_empty():
		return
	var hw: float = water_size.x * 0.5
	var h_safe: float = maxf(1.0, water_size.y)
	var top_pts: PackedVector2Array = PackedVector2Array()
	var poly_pts: PackedVector2Array = PackedVector2Array()
	var uv_pts: PackedVector2Array = PackedVector2Array()
	for i in range(_wave_heights.size()):
		var t: float = float(i) / float(_wave_heights.size() - 1)
		var x: float = lerpf(-hw, hw, t)
		var y: float = _wave_heights[i]
		top_pts.append(Vector2(x, y))
		poly_pts.append(Vector2(x, y))
		if not safe_graphics:
			uv_pts.append(Vector2(t, clampf(y / h_safe, 0.0, 1.0)))
	poly_pts.append(Vector2(hw, water_size.y))
	poly_pts.append(Vector2(-hw, water_size.y))
	_surface_line.points = top_pts
	_fill_poly.polygon = poly_pts
	if not safe_graphics:
		uv_pts.append(Vector2(1.0, 1.0))
		uv_pts.append(Vector2(0.0, 1.0))
		_fill_poly.uv = uv_pts
