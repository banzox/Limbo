class_name BoyRagdoll
extends Node2D

## Articulated non-gory silhouette ragdoll spawned at the Boy's exact pose on death.

var _parts: Dictionary = {}
var _joints: Array[PinJoint2D] = []
var _eye_l: Polygon2D = null
var _eye_r: Polygon2D = null
var _dust_particles: Array[Dictionary] = []
var _death_cause: StringName = &"spike"
var _time: float = 0.0
var _electric_flicker_timer: float = 0.0


func spawn_from_poses(poses: Dictionary, base_velocity: Vector2, facing_dir: float, cause: StringName, impulse: Vector2) -> void:
	_death_cause = cause
	_build_ragdoll(poses, facing_dir)

	var is_drown: bool = cause == &"drown"
	var is_electric: bool = cause == &"electric"
	if is_electric:
		_electric_flicker_timer = 0.35

	for part_name in _parts.keys():
		var rb: RigidBody2D = _parts[part_name] as RigidBody2D
		rb.linear_velocity = base_velocity * (0.45 if is_drown else 0.78) + impulse
		if is_drown:
			rb.linear_damp = 4.2
			rb.angular_damp = 4.5
			rb.gravity_scale = 0.25
			rb.add_to_group(&"ragdoll_drown")
		elif is_electric:
			rb.apply_central_impulse(Vector2(randf_range(-90.0, 90.0), randf_range(-160.0, -40.0)))
			rb.apply_torque_impulse(randf_range(-600.0, 600.0))
		else:
			rb.apply_torque_impulse(randf_range(-280.0, 280.0))

	if cause == &"spike" or cause == &"fall" or cause == &"crush":
		_spawn_shadow_wisps(global_position + Vector2(0.0, -28.0))


func _process(delta: float) -> void:
	_time += delta
	# Fade glowing eyes gently after death (silhouette-friendly non-gory cue).
	var eye_alpha: float = clampf(1.0 - _time * 1.15, 0.0, 1.0)
	if _electric_flicker_timer > 0.0:
		_electric_flicker_timer -= delta
		eye_alpha = 1.0 if int(_time * 40.0) % 2 == 0 else 0.15
	if _eye_l != null:
		_eye_l.modulate.a = eye_alpha
	if _eye_r != null:
		_eye_r.modulate.a = eye_alpha

	if not _dust_particles.is_empty():
		for p in _dust_particles:
			p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
			p["vel"] = (p["vel"] as Vector2) * (1.0 - 2.2 * delta) + Vector2(0.0, -24.0 * delta)
			p["life"] = float(p["life"]) - delta
		for i in range(_dust_particles.size() - 1, -1, -1):
			if float(_dust_particles[i]["life"]) <= 0.0:
				_dust_particles.remove_at(i)
		queue_redraw()


func _draw() -> void:
	for p in _dust_particles:
		var life_t: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var col: Color = Color(0.05, 0.06, 0.08, 0.72 * life_t)
		draw_circle(to_local(p["pos"] as Vector2), float(p["radius"]) * (1.4 - 0.4 * life_t), col)


func get_part_count() -> int:
	return _parts.size()


func get_pelvis_world_position() -> Vector2:
	if _parts.has("Pelvis") and is_instance_valid(_parts["Pelvis"]):
		return (_parts["Pelvis"] as RigidBody2D).global_position
	return global_position


func _build_ragdoll(poses: Dictionary, facing_dir: float) -> void:
	var front_col: Color = Color(0.035, 0.04, 0.052, 1.0)
	var back_col: Color = Color(0.11, 0.13, 0.17, 1.0)

	var specs: Array[Dictionary] = [
		{"name": "Pelvis", "size": Vector2(12.0, 10.0), "mass": 1.6, "col": front_col, "z": 5, "offset": Vector2(0.0, -28.0)},
		{"name": "Torso", "size": Vector2(13.0, 18.0), "mass": 2.2, "col": front_col, "z": 5, "offset": Vector2(0.0, -40.0)},
		{"name": "Head", "size": Vector2(16.0, 17.0), "mass": 1.4, "col": front_col, "z": 6, "offset": Vector2(0.0, -58.0)},
		{"name": "UpperArmR", "size": Vector2(5.5, 13.0), "mass": 0.6, "col": back_col, "z": 4, "offset": Vector2(-3.0 * facing_dir, -40.0)},
		{"name": "ForearmR", "size": Vector2(4.8, 12.0), "mass": 0.45, "col": back_col, "z": 4, "offset": Vector2(-3.0 * facing_dir, -28.0)},
		{"name": "UpperArmL", "size": Vector2(5.5, 13.0), "mass": 0.6, "col": front_col, "z": 7, "offset": Vector2(3.0 * facing_dir, -40.0)},
		{"name": "ForearmL", "size": Vector2(4.8, 12.0), "mass": 0.45, "col": front_col, "z": 7, "offset": Vector2(3.0 * facing_dir, -28.0)},
		{"name": "ThighR", "size": Vector2(6.5, 14.5), "mass": 0.9, "col": back_col, "z": 4, "offset": Vector2(-2.0 * facing_dir, -19.0)},
		{"name": "ShinR", "size": Vector2(5.2, 14.5), "mass": 0.7, "col": back_col, "z": 4, "offset": Vector2(-2.0 * facing_dir, -6.0)},
		{"name": "ThighL", "size": Vector2(6.5, 14.5), "mass": 0.9, "col": front_col, "z": 6, "offset": Vector2(2.0 * facing_dir, -19.0)},
		{"name": "ShinL", "size": Vector2(5.2, 14.5), "mass": 0.7, "col": front_col, "z": 6, "offset": Vector2(2.0 * facing_dir, -6.0)},
	]

	for spec in specs:
		var pname: String = String(spec["name"])
		var rb: RigidBody2D = RigidBody2D.new()
		rb.name = pname
		rb.collision_layer = 2048
		rb.collision_mask = 1 | 2 | 8
		rb.mass = float(spec["mass"])
		rb.linear_damp = 0.45
		rb.angular_damp = 1.6
		rb.z_index = int(spec["z"])

		if poses.has(pname) and poses[pname] is Transform2D:
			var t: Transform2D = poses[pname] as Transform2D
			rb.position = to_local(t.origin)
			rb.rotation = atan2(t.x.y, t.x.x) if facing_dir >= 0.0 else atan2(-t.x.y, -t.x.x)
		else:
			rb.position = spec["offset"] as Vector2

		var col: CollisionShape2D = CollisionShape2D.new()
		var cap: CapsuleShape2D = CapsuleShape2D.new()
		var sz: Vector2 = spec["size"] as Vector2
		cap.radius = maxf(2.4, sz.x * 0.5)
		cap.height = maxf(cap.radius * 2.0 + 1.0, sz.y)
		col.shape = cap
		if pname == "UpperArmR" or pname == "ForearmR" or pname == "UpperArmL" or pname == "ForearmL" or pname == "ThighR" or pname == "ShinR" or pname == "ThighL" or pname == "ShinL":
			col.position = Vector2(0.0, sz.y * 0.5)
		rb.add_child(col)

		var poly: Polygon2D = Polygon2D.new()
		poly.color = spec["col"] as Color
		if pname == "Head":
			poly.polygon = _make_head_polygon(facing_dir)
			_eye_l = _make_eye_polygon(Vector2(2.8 * facing_dir, -0.5))
			_eye_r = _make_eye_polygon(Vector2(6.5 * facing_dir, -0.5))
			poly.add_child(_eye_l)
			poly.add_child(_eye_r)
		elif pname == "Pelvis" or pname == "Torso":
			poly.polygon = _make_rounded_box(sz.x, sz.y)
		else:
			poly.polygon = _make_limb_polygon(sz.x * 0.5, sz.y)
		rb.add_child(poly)

		add_child(rb)
		_parts[pname] = rb

	# Pin joints linking skeleton hierarchy cleanly
	_connect_joint("Pelvis", "Torso", Vector2(0.0, -2.0), -0.45, 0.45)
	_connect_joint("Torso", "Head", Vector2(0.0, -9.0), -0.65, 0.65)
	_connect_joint("Torso", "UpperArmR", Vector2(0.0, -6.0), -2.4, 2.4)
	_connect_joint("UpperArmR", "ForearmR", Vector2(0.0, 12.5), -2.2, 0.4)
	_connect_joint("Torso", "UpperArmL", Vector2(0.0, -6.0), -2.4, 2.4)
	_connect_joint("UpperArmL", "ForearmL", Vector2(0.0, 12.5), -2.2, 0.4)
	_connect_joint("Pelvis", "ThighR", Vector2(0.0, 2.0), -1.8, 1.8)
	_connect_joint("ThighR", "ShinR", Vector2(0.0, 14.0), -0.3, 2.3)
	_connect_joint("Pelvis", "ThighL", Vector2(0.0, 2.0), -1.8, 1.8)
	_connect_joint("ThighL", "ShinL", Vector2(0.0, 14.0), -0.3, 2.3)


func _connect_joint(name_a: String, name_b: String, local_anchor_on_a: Vector2, low: float, high: float) -> void:
	if not _parts.has(name_a) or not _parts.has(name_b):
		return
	var a: RigidBody2D = _parts[name_a] as RigidBody2D
	var b: RigidBody2D = _parts[name_b] as RigidBody2D
	var joint: PinJoint2D = PinJoint2D.new()
	joint.position = to_local(a.to_global(local_anchor_on_a))
	joint.softness = 0.12
	joint.bias = 0.25
	joint.angular_limit_enabled = true
	joint.angular_limit_lower = low
	joint.angular_limit_upper = high
	add_child(joint)
	joint.node_a = joint.get_path_to(a)
	joint.node_b = joint.get_path_to(b)
	_joints.append(joint)


func _make_head_polygon(facing_dir: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-8.2 * facing_dir, 3.2),
		Vector2(-9.2 * facing_dir, -2.5),
		Vector2(-8.8 * facing_dir, -7.2),
		Vector2(-4.4 * facing_dir, -10.8),
		Vector2(-2.2 * facing_dir, -14.2),
		Vector2(1.4 * facing_dir, -10.2),
		Vector2(5.2 * facing_dir, -13.2),
		Vector2(6.6 * facing_dir, -8.4),
		Vector2(9.4 * facing_dir, -4.0),
		Vector2(9.0 * facing_dir, 1.5),
		Vector2(8.0 * facing_dir, 5.2),
		Vector2(2.8 * facing_dir, 8.6),
		Vector2(-4.8 * facing_dir, 7.6),
	])


func _make_eye_polygon(offset: Vector2) -> Polygon2D:
	var poly: Polygon2D = Polygon2D.new()
	poly.position = offset
	poly.color = Color(0.95, 0.97, 1.0, 1.0)
	poly.polygon = PackedVector2Array([
		Vector2(-1.4, 0.0),
		Vector2(0.0, -2.1),
		Vector2(1.4, 0.0),
		Vector2(0.0, 2.1),
	])
	return poly


func _make_rounded_box(w: float, h: float) -> PackedVector2Array:
	var hw: float = w * 0.5
	var hh: float = h * 0.5
	return PackedVector2Array([
		Vector2(-hw * 0.78, -hh),
		Vector2(hw * 0.78, -hh),
		Vector2(hw * 1.06, -hh * 0.45),
		Vector2(hw * 1.02, hh * 0.25),
		Vector2(hw * 0.92, hh),
		Vector2(hw * 0.35, hh * 1.12),
		Vector2(-hw * 0.25, hh * 0.95),
		Vector2(-hw * 0.92, hh * 1.10),
		Vector2(-hw * 1.04, hh * 0.30),
		Vector2(-hw * 1.06, -hh * 0.45),
	])


func _make_limb_polygon(r: float, length: float) -> PackedVector2Array:
	var r_mid: float = r * 1.06
	var r_tip: float = r * 0.68
	return PackedVector2Array([
		Vector2(-r * 0.88, 0.0),
		Vector2(-r * 0.60, -r * 0.72),
		Vector2(0.0, -r * 0.92),
		Vector2(r * 0.60, -r * 0.72),
		Vector2(r * 0.88, 0.0),
		Vector2(r_mid, length * 0.34),
		Vector2(r * 0.84, length * 0.72),
		Vector2(r_tip, length),
		Vector2(r_tip * 0.45, length + r_tip * 0.68),
		Vector2(-r_tip * 0.45, length + r_tip * 0.68),
		Vector2(-r_tip, length),
		Vector2(-r * 0.84, length * 0.72),
		Vector2(-r_mid, length * 0.34),
	])


func _spawn_shadow_wisps(world_pos: Vector2) -> void:
	for i in range(14):
		var ang: float = randf_range(0.0, TAU)
		var spd: float = randf_range(28.0, 110.0)
		var max_l: float = randf_range(0.45, 0.95)
		_dust_particles.append({
			"pos": world_pos + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"radius": randf_range(2.5, 6.0),
			"life": max_l,
			"max_life": max_l,
		})
