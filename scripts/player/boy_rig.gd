class_name BoyRig
extends Node2D

## Procedural Skeleton2D rig with analytical 2-bone IK (feet & hands), head-look, and scarf trail.

signal foot_planted(side: int)

const THIGH_LEN: float = 14.5
const SHIN_LEN: float = 14.5
const UPPER_ARM_LEN: float = 13.0
const FOREARM_LEN: float = 12.0
const FOOT_SOLE_OFFSET: float = 3.0

const IRIS_POSITION: Vector2 = Vector2(5.4, -2.3)
const HEM_UV: Array[Vector2] = [
	Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0), Vector2(1, 0.5),
	Vector2(1, 1), Vector2(0.5, 1), Vector2(0, 1), Vector2(0, 0.5), Vector2(0.5, 0.5),
]

var facing_dir: float = 1.0
var use_eye_light: bool = true

var skeleton: Skeleton2D = null
var bone_pelvis: Bone2D = null
var bone_torso: Bone2D = null
var bone_chest: Bone2D = null
var bone_neck: Bone2D = null
var bone_head: Bone2D = null

var bone_upper_arm_r: Bone2D = null
var bone_forearm_r: Bone2D = null
var bone_hand_r: Bone2D = null

var bone_upper_arm_l: Bone2D = null
var bone_forearm_l: Bone2D = null
var bone_hand_l: Bone2D = null

var bone_thigh_r: Bone2D = null
var bone_shin_r: Bone2D = null
var bone_foot_r: Bone2D = null

var bone_thigh_l: Bone2D = null
var bone_shin_l: Bone2D = null
var bone_foot_l: Bone2D = null

var _eye_glint: Polygon2D
var _eye_lid: Polygon2D
var _eye_light: PointLight2D = null
var _cloak_poly: Polygon2D = null
var _cloak_time: float = 0.0
var _cloak_lag_x: float = 0.0
var _cloak_lag_y: float = 0.0
var _hair_wisps: Array[Line2D] = []
var _hair_anchors: Array[Vector2] = [
	Vector2(-9.5, -8.5),
	Vector2(-7.2, -11.0),
	Vector2(-2.3, -12.4),
	Vector2(-10.0, -4.1),
]
var _scarf_line: Line2D = null
var _scarf_points: Array[Vector2] = []
var _scarf_previous: Array[Vector2] = []

var _foot_ray_l: RayCast2D = null
var _foot_ray_r: RayCast2D = null

var _walk_phase: float = 0.0
var _stride_blend: float = 0.0
var _planted_feet: Array[bool] = [false, false]
var _foot_world_x: Array[float] = [0.0, 0.0]
var _last_stance_x: Array[float] = [0.0, 0.0]
var _pending_footfalls: int = 0
var _swim_phase: float = 0.0
var _breath_phase: float = 0.0
var _blink_timer: float = 3.2
var _blink_remaining: float = 0.0

var _land_squash: float = 0.0
var _jump_stretch: float = 0.0
var _pelvis_ik_drop: float = 0.0
var _current_lean: float = 0.0
var _current_crouch: float = 0.0
var _current_head_angle: float = 0.0
var _last_head_look_world: Vector2 = Vector2.ZERO

var _hand_ik_enabled: bool = false
var _hand_ik_left_world: Vector2 = Vector2.ZERO
var _hand_ik_right_world: Vector2 = Vector2.ZERO
var _hand_ik_blend: float = 0.0

var _foot_ik_left_world: Vector2 = Vector2.ZERO
var _foot_ik_right_world: Vector2 = Vector2.ZERO


func _ready() -> void:
	_build_skeleton()
	_build_foot_rays()
	_init_scarf()


func trigger_land_squash(strength: float) -> void:
	_land_squash = maxf(_land_squash, clampf(strength, 0.1, 1.0))


func trigger_jump_stretch() -> void:
	_jump_stretch = 1.0


func reset_rig(spawn_world_pos: Vector2) -> void:
	_walk_phase = 0.0
	_stride_blend = 0.0
	_planted_feet.fill(false)
	_last_stance_x.fill(0.0)
	_swim_phase = 0.0
	_land_squash = 0.0
	_jump_stretch = 0.0
	_pelvis_ik_drop = 0.0
	_current_lean = 0.0
	_current_crouch = 0.0
	_current_head_angle = 0.0
	_hand_ik_enabled = false
	_hand_ik_blend = 0.0
	for i in range(_scarf_points.size()):
		_scarf_points[i] = spawn_world_pos + Vector2(-float(i) * 4.5 * facing_dir, -45.0 + float(i) * 1.5)
		_scarf_previous[i] = _scarf_points[i]


func set_hand_ik_targets(left_world: Vector2, right_world: Vector2, enabled: bool) -> void:
	_hand_ik_enabled = enabled
	_hand_ik_left_world = left_world
	_hand_ik_right_world = right_world


func get_foot_ik_targets() -> Dictionary:
	return {
		"left": _foot_ik_left_world,
		"right": _foot_ik_right_world,
	}


func get_head_look_angle_rad() -> float:
	return _current_head_angle


func update_pose(delta: float, params: Dictionary) -> void:
	if skeleton == null:
		return

	var state: int = int(params.get("state", 0))
	var vel: Vector2 = params.get("velocity", Vector2.ZERO) as Vector2
	var is_grounded: bool = bool(params.get("is_grounded", true))
	var crouching: bool = bool(params.get("crouching", false))
	var new_facing: float = float(params.get("facing", facing_dir))
	var uses_travel_direction: bool = (state == 1 or state == 2 or state == 7 or state == 13) and absf(vel.x) > 44.0
	if uses_travel_direction:
		new_facing = vel.x
	if absf(new_facing) > 0.1 and signf(new_facing) != facing_dir:
		facing_dir = signf(new_facing)
		_planted_feet.fill(false)
		_last_stance_x.fill(0.0)
	scale.x = facing_dir

	_pending_footfalls = 0
	_breath_phase += delta * 2.2
	_land_squash = move_toward(_land_squash, 0.0, delta * 3.8)
	_jump_stretch = move_toward(_jump_stretch, 0.0, delta * 5.2)
	_hand_ik_blend = move_toward(_hand_ik_blend, 1.0 if _hand_ik_enabled else 0.0, delta * 12.0)

	var sliding: bool = bool(params.get("sliding", false))
	var chase_threat: float = clampf(float(params.get("chase_threat", 0.0)), 0.0, 1.0)
	var pursuer_world: Vector2 = params.get("pursuer_world", Vector2.ZERO) as Vector2

	var target_crouch: float = 1.0 if crouching else 0.0
	_current_crouch = lerpf(_current_crouch, target_crouch, 1.0 - exp(-14.0 * delta))

	# Determine pelvis crouch offset, lean, and cycle speeds from state & physics velocity.
	var horiz_speed: float = absf(vel.x)
	var target_lean: float = clampf(vel.x * facing_dir * (0.0013 + chase_threat * 0.0005), -0.25, 0.36)
	var pelvis_y: float = -27.6 + _current_crouch * (15.5 if sliding else 14.0) + _land_squash * 6.8 - _jump_stretch * 3.2 + sin(_breath_phase * (1.0 + chase_threat * 0.9)) * 0.52

	# State enum mirror (matches Boy.State):
	# 0:IDLE, 1:WALK, 2:RUN, 3:JUMP, 4:FALL, 5:LAND, 6:CROUCH, 7:CRAWL,
	# 8:LEDGE_HANG, 9:LEDGE_CLIMB, 10:LADDER_CLIMB, 11:ROPE_SWING, 12:PUSH_PULL,
	# 13:WADE, 14:SWIM_SURFACE, 15:SWIM_DIVE, 16:DEAD
	if state == 6 or state == 7:
		target_lean = 0.72 if sliding else (1.16 if state == 7 else 1.04)
	elif state == 12:
		var effort: float = float(params.get("push_effort", 1.0))
		target_lean = 0.28 * effort
	elif state == 8 or state == 9:
		target_lean = 0.14
	elif state == 3 or state == 4:
		target_lean += clampf(-vel.y / 1800.0, -0.22, 0.12)
	elif state == 14 or state == 15:
		target_lean = 1.15 if state == 15 else 0.78

	_current_lean = lerpf(_current_lean, target_lean, 1.0 - exp(-10.0 * delta))

	# In each stride, feet spend a different fraction of the cycle in contact for walk and run.
	var is_locomoting: bool = (state == 1 or state == 2 or state == 7 or state == 12 or state == 13) and horiz_speed > 12.0
	var run_weight: float = smoothstep(110.0, 245.0, horiz_speed)
	var stride: float = lerpf(10.5, 16.5, run_weight)
	var stance: float = lerpf(0.66, 0.43, run_weight)
	if state == 7 or state == 12:
		stride = 8.5
	var stride_weight: float = smoothstep(8.0, 68.0, horiz_speed) if is_locomoting else 0.0
	_stride_blend = lerpf(_stride_blend, stride_weight, 1.0 - exp(-16.0 * delta))
	if is_locomoting and is_grounded:
		var cycles_per_second: float = clampf(horiz_speed * stance / (2.0 * stride), 1.0, 3.5)
		_walk_phase = fposmod(_walk_phase + delta * cycles_per_second * TAU, TAU)
	else:
		_planted_feet.fill(false)

	if state == 14 or state == 15:
		_swim_phase = fmod(_swim_phase + delta * (4.5 + clampf(vel.length() * 0.03, 0.0, 5.0)), TAU)

	# Compute target foot positions in RigRoot local space (where +X is forward, y=0 is floor).
	var left_foot_rig: Vector2 = Vector2(5.0, -FOOT_SOLE_OFFSET)
	var right_foot_rig: Vector2 = Vector2(-5.0, -FOOT_SOLE_OFFSET)
	var left_slope: float = 0.0
	var right_slope: float = 0.0

	if state == 10:
		# Ladder climb alternating rungs
		var climb_y: float = float(params.get("climb_phase", 0.0))
		left_foot_rig = Vector2(3.0, -4.0 + sin(climb_y) * 7.0)
		right_foot_rig = Vector2(-2.0, -4.0 - sin(climb_y) * 7.0)
		_pelvis_ik_drop = lerpf(_pelvis_ik_drop, 0.0, 1.0 - exp(-12.0 * delta))
	elif state == 11:
		# Rope swing tucked legs
		var swing_trail: float = clampf(-vel.x * facing_dir * 0.035, -10.0, 10.0)
		left_foot_rig = Vector2(4.0 + swing_trail, -6.0)
		right_foot_rig = Vector2(-4.0 + swing_trail, -3.5)
		_pelvis_ik_drop = lerpf(_pelvis_ik_drop, 0.0, 1.0 - exp(-12.0 * delta))
	elif state == 8 or state == 9:
		# Brace one boot against the wall, then lead the mantle with that knee.
		var mantle: float = float(params.get("mantle_progress", 0.0))
		var lift_knee: float = sin(mantle * PI)
		left_foot_rig = Vector2(6.2 + lift_knee * 7.0, -8.0 - lift_knee * 11.0)
		right_foot_rig = Vector2(1.4 - lift_knee * 3.2, -2.5 + lift_knee)
		left_slope = -0.24 - lift_knee * 0.12
		_pelvis_ik_drop = lerpf(_pelvis_ik_drop, 0.0, 1.0 - exp(-12.0 * delta))
	elif state == 14 or state == 15:
		# Swim kick cycle
		var kick: float = sin(_swim_phase) * 9.0
		left_foot_rig = Vector2(-11.0, -4.0 + kick)
		right_foot_rig = Vector2(-14.0, -4.0 - kick)
		_pelvis_ik_drop = lerpf(_pelvis_ik_drop, 0.0, 1.0 - exp(-12.0 * delta))
	elif not is_grounded:
		# Jump / Fall dynamic leg tuck
		var rise_t: float = clampf(-vel.y / 420.0, -1.0, 1.0)
		var lead_fwd: float = clampf(vel.x * facing_dir * 0.025, -4.0, 7.0)
		left_foot_rig = Vector2(5.0 + lead_fwd, -6.0 - maxf(0.0, rise_t) * 6.0)
		right_foot_rig = Vector2(-6.0 + lead_fwd * 0.5, -2.0 + maxf(0.0, -rise_t) * 3.0)
		_pelvis_ik_drop = lerpf(_pelvis_ik_drop, 0.0, 1.0 - exp(-12.0 * delta))
	else:
		var lift: float = lerpf(4.2, 11.5, run_weight) * _stride_blend
		if state == 7:
			lift *= 0.54
		var phase: float = _walk_phase / TAU
		var step_l: Vector3 = _gait_foot(0, phase, stance, stride, lift, is_locomoting and state != 12)
		var step_r: Vector3 = _gait_foot(1, fposmod(phase + 0.5, 1.0), stance, stride, lift, is_locomoting and state != 12)
		var probe_l: Dictionary = _probe_foot_ray(_foot_ray_l, step_l.x)
		var probe_r: Dictionary = _probe_foot_ray(_foot_ray_r, step_r.x)
		var ground_y_l: float = float(probe_l["y"])
		var ground_y_r: float = float(probe_r["y"])
		left_slope = float(probe_l["slope"]) + step_l.z
		right_slope = float(probe_r["slope"]) + step_r.z
		if not bool(probe_l["hit"]):
			_pending_footfalls &= ~1
		if not bool(probe_r["hit"]):
			_pending_footfalls &= ~2
		var desired_drop: float = clampf(maxf(ground_y_l, ground_y_r), -2.0, 6.0)
		_pelvis_ik_drop = lerpf(_pelvis_ik_drop, desired_drop, 1.0 - exp(-18.0 * delta))
		left_foot_rig = Vector2(step_l.x, ground_y_l - FOOT_SOLE_OFFSET - step_l.y)
		right_foot_rig = Vector2(step_r.x, ground_y_r - FOOT_SOLE_OFFSET - step_r.y)

	# Pelvis and shoulders counter-rotate as weight travels from one foot to the other.
	var stride_bob: float = (0.25 - cos(_walk_phase * 2.0) * 0.9) * _stride_blend
	var counter_swing: float = sin(_walk_phase) * 0.013 * _stride_blend
	var hip_x: float = -cos(_walk_phase) * 0.85 * _stride_blend
	bone_pelvis.position = Vector2(hip_x, pelvis_y + _pelvis_ik_drop - stride_bob)
	bone_pelvis.rotation = _current_lean * 0.31 + counter_swing
	bone_torso.rotation = _current_lean * 0.61 - counter_swing * 2.0
	bone_chest.rotation = _current_lean * 0.43

	# Solve Legs via Analytical 2-Bone IK in Pelvis space (knee bends forward: bend_dir = +1.0)
	_solve_leg_ik(bone_thigh_l, bone_shin_l, bone_foot_l, left_foot_rig, left_slope, 1.0)
	_solve_leg_ik(bone_thigh_r, bone_shin_r, bone_foot_r, right_foot_rig, right_slope, 1.0)
	_foot_ik_left_world = to_global(left_foot_rig)
	_foot_ik_right_world = to_global(right_foot_rig)
	if _pending_footfalls & 1:
		foot_planted.emit(0)
	if _pending_footfalls & 2:
		foot_planted.emit(1)

	# Solve Arms via Analytical 2-Bone IK in Chest space (elbow bends backward: bend_dir = -1.0)
	var default_arm_l: Vector2 = _compute_procedural_hand_target(state, vel, is_locomoting, true)
	var default_arm_r: Vector2 = _compute_procedural_hand_target(state, vel, is_locomoting, false)

	var target_l_chest: Vector2 = default_arm_l
	var target_r_chest: Vector2 = default_arm_r
	if _hand_ik_blend > 0.01:
		var ik_l_chest: Vector2 = bone_chest.to_local(_hand_ik_left_world) - bone_upper_arm_l.position
		var ik_r_chest: Vector2 = bone_chest.to_local(_hand_ik_right_world) - bone_upper_arm_r.position
		target_l_chest = target_l_chest.lerp(ik_l_chest, _hand_ik_blend)
		target_r_chest = target_r_chest.lerp(ik_r_chest, _hand_ik_blend)

	_solve_two_bone_ik(bone_upper_arm_l, bone_forearm_l, target_l_chest, UPPER_ARM_LEN, FOREARM_LEN, -1.0)
	_solve_two_bone_ik(bone_upper_arm_r, bone_forearm_r, target_r_chest, UPPER_ARM_LEN, FOREARM_LEN, -1.0)

	# Procedural Head-Look toward nearest POIMarker or threat glance during active pursuit
	_update_head_look(delta, vel, params.get("poi_world_override", null), pursuer_world, chase_threat)
	_update_eyes_blink(delta)
	_update_scarf(delta, vel)
	_update_cloak_and_hair(delta, vel, crouching)


func get_bone_world_poses() -> Dictionary:
	var result: Dictionary = {}
	var map: Dictionary = {
		"Pelvis": bone_pelvis,
		"Torso": bone_torso,
		"Head": bone_head,
		"UpperArmR": bone_upper_arm_r,
		"ForearmR": bone_forearm_r,
		"UpperArmL": bone_upper_arm_l,
		"ForearmL": bone_forearm_l,
		"ThighR": bone_thigh_r,
		"ShinR": bone_shin_r,
		"ThighL": bone_thigh_l,
		"ShinL": bone_shin_l,
	}
	for k in map.keys():
		var b: Bone2D = map[k] as Bone2D
		if b != null:
			result[k] = b.global_transform
	return result


func _gait_foot(side: int, phase: float, stance: float, stride: float, lift: float, can_plant: bool) -> Vector3:
	var rest_x: float = 3.2 if side == 0 else -3.2
	var amplitude: float = stride * _stride_blend
	if phase < stance:
		var progress: float = phase / stance
		var contact_x: float = rest_x + lerpf(amplitude, -amplitude, progress)
		if can_plant and _stride_blend > 0.2:
			if not _planted_feet[side]:
				_planted_feet[side] = true
				_foot_world_x[side] = to_global(Vector2(contact_x, 0.0)).x
				if _stride_blend > 0.48:
					_pending_footfalls |= 1 << side
			var pinned_x: float = (_foot_world_x[side] - global_position.x) * facing_dir
			contact_x = clampf(pinned_x, rest_x - stride - 2.0, rest_x + stride + 2.0)
		_last_stance_x[side] = contact_x
		var heel_toe: float = (-0.18 * (1.0 - smoothstep(0.0, 0.32, progress))
			+ 0.25 * smoothstep(0.68, 1.0, progress)) * _stride_blend
		return Vector3(contact_x, 0.0, heel_toe)

	_planted_feet[side] = false
	var swing: float = (phase - stance) / (1.0 - stance)
	var rear: float = _last_stance_x[side] if can_plant and _stride_blend > 0.32 else rest_x - amplitude
	var swing_x: float = lerpf(rear, rest_x + amplitude, smoothstep(0.0, 1.0, swing))
	var flex: float = lerpf(0.25, -0.22, swing) * _stride_blend
	return Vector3(swing_x, sin(swing * PI) * lift, flex)


func _compute_procedural_hand_target(state: int, vel: Vector2, is_locomoting: bool, is_front: bool) -> Vector2:
	# Target expressed relative to shoulder origin in Chest space (+X forward, +Y down)
	if state == 7:
		# Crawling reach alternating with walk phase
		var p: float = _walk_phase + (PI if is_front else 0.0)
		return Vector2(10.0 + sin(p) * 5.0, 12.0 - maxf(0.0, -cos(p)) * 3.0)
	if state == 14 or state == 15:
		var sp: float = _swim_phase + (PI if is_front else 0.0)
		return Vector2(12.0 + cos(sp) * 8.0, 2.0 + sin(sp) * 8.0)
	if state == 3 or state == 4:
		# Airborne reach / balance
		var rise: float = clampf(-vel.y / 490.0, -1.0, 1.0)
		var lead: float = 8.0 if is_front else -7.5
		return Vector2(lead + rise * (3.0 if is_front else -3.0), 10.0 - rise * (9.0 if is_front else 4.0))
	if is_locomoting:
		var p: float = _walk_phase + (PI if is_front else 0.0)
		var amp: float = clampf(absf(vel.x) / 240.0, 0.35, 1.0) * 13.0 * _stride_blend
		var reach: float = cos(p) * amp
		return Vector2(reach + 1.5, 20.0 - absf(reach) * 0.45)
	# Idle relaxed swing with subtle breath
	var side_x: float = 2.5 if is_front else -1.5
	return Vector2(side_x, 20.0 + sin(_breath_phase + (0.6 if is_front else 0.0)) * 0.9)


func _solve_leg_ik(thigh: Bone2D, shin: Bone2D, foot: Bone2D, foot_rig_target: Vector2, slope_angle: float, bend_dir: float) -> void:
	var world_target: Vector2 = to_global(foot_rig_target)
	var pelvis_local_target: Vector2 = bone_pelvis.to_local(world_target) - thigh.position
	_solve_two_bone_ik(thigh, shin, pelvis_local_target, THIGH_LEN, SHIN_LEN, bend_dir)
	var chain_angle: float = bone_pelvis.rotation + thigh.rotation + shin.rotation
	foot.rotation = clampf(slope_angle - chain_angle, -0.75, 0.75)


func _solve_two_bone_ik(upper: Bone2D, lower: Bone2D, target_vec: Vector2, l1: float, l2: float, bend_dir: float) -> void:
	# Rest limbs hang along +Y; vector (0, 1) rotated by theta is (-sin(theta), cos(theta)).
	var min_d: float = absf(l1 - l2) + 0.08
	var max_d: float = (l1 + l2) - 0.08
	var d: float = clampf(target_vec.length(), min_d, max_d)
	var base_angle: float = atan2(-target_vec.x, target_vec.y)

	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var angle_a: float = acos(cos_a)

	var cos_c: float = clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0)
	var angle_c: float = acos(cos_c)

	upper.rotation = base_angle - bend_dir * angle_a
	lower.rotation = bend_dir * (PI - angle_c)


func _probe_foot_ray(ray: RayCast2D, local_x: float) -> Dictionary:
	if ray == null:
		return {"y": 0.0, "slope": 0.0, "hit": false}
	ray.position = Vector2(local_x, -26.0)
	ray.target_position = Vector2(0.0, 38.0)
	ray.force_raycast_update()
	if not ray.is_colliding():
		return {"y": 0.0, "slope": 0.0, "hit": false}

	var hit_world: Vector2 = ray.get_collision_point()
	var hit_local: Vector2 = to_local(hit_world)
	var n: Vector2 = ray.get_collision_normal()
	var local_n: Vector2 = Vector2(n.x * facing_dir, n.y)
	var slope: float = clampf(atan2(local_n.x, -local_n.y), -0.65, 0.65)
	return {"y": clampf(hit_local.y, -9.0, 9.0), "slope": slope, "hit": n.y < -0.4}


func _update_head_look(delta: float, vel: Vector2, poi_override: Variant, pursuer_world: Vector2 = Vector2.ZERO, chase_threat: float = 0.0) -> void:
	var best_world: Vector2 = Vector2.ZERO
	var found_poi: bool = false
	if poi_override is Vector2:
		best_world = poi_override as Vector2
		found_poi = true
	elif get_tree() != null:
		var best_score: float = -INF
		var head_pos: Vector2 = bone_head.global_position
		for node in get_tree().get_nodes_in_group(&"poi_markers"):
			if not (node is POIMarker):
				continue
			var marker: POIMarker = node as POIMarker
			if not marker.active:
				continue
			var dist: float = head_pos.distance_to(marker.global_position)
			if dist <= marker.radius:
				var score: float = marker.priority * (1.0 - dist / maxf(1.0, marker.radius))
				if score > best_score:
					best_score = score
					best_world = marker.global_position
					found_poi = true

	var target_angle: float = 0.0
	var gaze_shift: Vector2 = Vector2.ZERO
	if chase_threat >= 0.45 and pursuer_world != Vector2.ZERO and poi_override == null:
		var glance_pulse: float = maxf(0.0, sin(_cloak_time * 3.8))
		var p_local: Vector2 = to_local(pursuer_world) - Vector2(0.0, -54.0)
		var back_glint: float = -0.95 * glance_pulse if p_local.x < 0.0 else 0.95 * glance_pulse
		target_angle = lerpf(-_current_lean * 0.35, -0.34, glance_pulse * chase_threat)
		gaze_shift = Vector2(back_glint, clampf(p_local.y * 0.01, -0.5, 0.5))
	elif found_poi:
		_last_head_look_world = best_world
		var dir_local: Vector2 = (to_local(best_world) - Vector2(0.0, -58.0)).normalized()
		var pitch: float = atan2(dir_local.y, maxf(0.25, absf(dir_local.x)))
		target_angle = clampf(pitch * 0.65, -0.52, 0.45)
		gaze_shift = Vector2(clampf(dir_local.x, -0.5, 1.0) * 1.1, clampf(dir_local.y, -1.0, 1.0) * 1.1)
	else:
		var vel_pitch: float = clampf(vel.y * 0.00055, -0.28, 0.34)
		target_angle = vel_pitch - _current_lean * 0.42
		gaze_shift = Vector2(0.4, clampf(vel.y * 0.002, -0.8, 0.8))

	_current_head_angle = lerpf(_current_head_angle, clampf(target_angle, -0.60, 0.55), 1.0 - exp(-8.0 * delta))
	bone_neck.rotation = _current_head_angle * 0.4
	bone_head.rotation = _current_head_angle * 0.6

	if _eye_glint != null:
		var target: Vector2 = IRIS_POSITION + gaze_shift * 0.29
		_eye_glint.position = _eye_glint.position.lerp(target, 1.0 - exp(-14.0 * delta))


func _update_eyes_blink(delta: float) -> void:
	if _blink_remaining > 0.0:
		_blink_remaining = maxf(0.0, _blink_remaining - delta)
		var closure: float = sin(_blink_remaining / 0.15 * PI)
		_eye_lid.scale.y = maxf(0.02, closure)
		_eye_lid.modulate.a = closure
		_eye_glint.modulate.a = 1.0 - closure
	else:
		_blink_timer -= delta
		_eye_lid.modulate.a = 0.0
		_eye_glint.modulate.a = 1.0
		if _blink_timer <= 0.0:
			_blink_remaining = 0.15
			_blink_timer = randf_range(2.8, 5.6)


func _update_scarf(delta: float, vel: Vector2) -> void:
	if _scarf_line == null or _scarf_points.is_empty():
		return
	var anchor_world: Vector2 = bone_chest.to_global(Vector2(-2.0, -7.0))
	_scarf_points[0] = anchor_world
	var breeze: float = sin(_cloak_time * 5.0) * 120.0
	var wind: Vector2 = Vector2(-facing_dir * (178.0 + absf(vel.x) * 1.8) + breeze, 240.0 - vel.y * 0.23)
	for index: int in range(1, _scarf_points.size()):
		var point: Vector2 = _scarf_points[index]
		var momentum: Vector2 = (point - _scarf_previous[index]) * 0.84
		_scarf_previous[index] = point
		_scarf_points[index] = point + momentum + wind * delta * delta
	for pass_index: int in range(2):
		for index: int in range(1, _scarf_points.size()):
			var parent_point: Vector2 = _scarf_points[index - 1]
			var offset: Vector2 = _scarf_points[index] - parent_point
			_scarf_points[index] = parent_point + offset.normalized() * 5.1

	var local_pts: PackedVector2Array = PackedVector2Array()
	for p in _scarf_points:
		local_pts.append(to_local(p))
	_scarf_line.points = local_pts


func _update_cloak_and_hair(delta: float, vel: Vector2, crouching: bool) -> void:
	_cloak_time += delta
	var target_lag_x: float = clampf(-vel.x * facing_dir * 0.032 - 2.4, -10.5, 8.5)
	var target_lag_y: float = clampf(-vel.y * 0.016, -5.5, 6.5) + (3.2 if crouching else 0.0)
	_cloak_lag_x = lerpf(_cloak_lag_x, target_lag_x, 1.0 - exp(-10.0 * delta))
	_cloak_lag_y = lerpf(_cloak_lag_y, target_lag_y, 1.0 - exp(-10.0 * delta))

	if _cloak_poly != null:
		var bend: float = _cloak_lag_x + sin(_cloak_time * 6.2) * (0.9 + absf(vel.x) / 180.0)
		var hem_y: float = 13.0 + _cloak_lag_y * 0.7
		var middle_x: float = bend * 0.45
		_cloak_poly.polygon = PackedVector2Array([
			Vector2(-16, -9), Vector2(-4, -9), Vector2(8, -9),
			Vector2(8 + middle_x, 2), Vector2(8 + bend, hem_y),
			Vector2(-4 + bend, hem_y + 1.1), Vector2(-16 + bend, hem_y),
			Vector2(-16 + middle_x, 2), Vector2(-4 + middle_x, 2),
		])

	if _hair_wisps.size() == _hair_anchors.size():
		var wind_push: float = clampf(-vel.x * facing_dir * 0.010 - 0.8, -3.8, 3.2)
		var lift: float = clampf(vel.y * 0.008, -2.4, 2.8)
		for i in range(_hair_wisps.size()):
			var wisp: Line2D = _hair_wisps[i]
			if wisp == null:
				continue
			var base: Vector2 = _hair_anchors[i]
			var wave: float = sin(_cloak_time * 6.8 + float(i) * 1.7) * (0.7 + clampf(absf(vel.x) / 240.0, 0.0, 1.0))
			var dir_x: float = -1.0 if i != 2 else 0.35
			var mid: Vector2 = base + Vector2(dir_x * 2.0 + wind_push * 0.45, -1.2 + lift * 0.4 + wave * 0.45)
			var tip: Vector2 = base + Vector2(dir_x * 3.8 + wind_push, -0.85 + lift + wave)
			wisp.points = PackedVector2Array([base, mid, tip])


func _build_foot_rays() -> void:
	_foot_ray_l = RayCast2D.new()
	_foot_ray_l.name = "FootRayL"
	_foot_ray_l.collision_mask = 1 | 2 | 8
	_foot_ray_l.enabled = true
	add_child(_foot_ray_l)

	_foot_ray_r = RayCast2D.new()
	_foot_ray_r.name = "FootRayR"
	_foot_ray_r.collision_mask = 1 | 2 | 8
	_foot_ray_r.enabled = true
	add_child(_foot_ray_r)


func _init_scarf() -> void:
	_scarf_line = Line2D.new()
	_scarf_line.name = "ScarfTail"
	_scarf_line.width = 5.2
	_scarf_line.antialiased = true
	var cloth: AtlasTexture = AtlasTexture.new()
	cloth.atlas = CourierSkin.ATLAS
	cloth.region = CourierSkin.SCARF_PATCH
	cloth.filter_clip = true
	_scarf_line.texture = cloth
	_scarf_line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	_scarf_line.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_scarf_line.default_color = Color(1.17, 1.13, 1.03)
	_scarf_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_scarf_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_scarf_line.z_index = 5
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.35))
	_scarf_line.width_curve = curve
	add_child(_scarf_line)

	_scarf_points.clear()
	for i in range(6):
		var point: Vector2 = global_position + Vector2(-float(i) * 4.5, -45.0)
		_scarf_points.append(point)
		_scarf_previous.append(point)


func _build_skeleton() -> void:
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	bone_pelvis = _make_bone("Pelvis", skeleton, Vector2(0.0, -28.0), 10.0, -PI * 0.5, 1)
	bone_torso = _make_bone("Torso", bone_pelvis, Vector2(0.0, -4.0), 10.0, -PI * 0.5, 1)
	bone_chest = _make_bone("Chest", bone_torso, Vector2(0.0, -10.0), 8.0, -PI * 0.5, 1)
	bone_neck = _make_bone("Neck", bone_chest, Vector2(0.0, -9.0), 4.0, -PI * 0.5, 1)
	bone_head = _make_bone("Head", bone_neck, Vector2(0.0, -7.0), 10.0, -PI * 0.5, 2)

	# Back arm (R)
	bone_upper_arm_r = _make_bone("UpperArmR", bone_chest, Vector2(-1.5, -7.0), UPPER_ARM_LEN, PI * 0.5, -1)
	bone_forearm_r = _make_bone("ForearmR", bone_upper_arm_r, Vector2(0.0, UPPER_ARM_LEN), FOREARM_LEN, PI * 0.5, -1)
	bone_hand_r = _make_bone("HandR", bone_forearm_r, Vector2(0.0, FOREARM_LEN), 4.0, PI * 0.5, -1)

	# Front arm (L)
	bone_upper_arm_l = _make_bone("UpperArmL", bone_chest, Vector2(1.5, -7.0), UPPER_ARM_LEN, PI * 0.5, 3)
	bone_forearm_l = _make_bone("ForearmL", bone_upper_arm_l, Vector2(0.0, UPPER_ARM_LEN), FOREARM_LEN, PI * 0.5, 3)
	bone_hand_l = _make_bone("HandL", bone_forearm_l, Vector2(0.0, FOREARM_LEN), 4.0, PI * 0.5, 3)

	# Back leg (R)
	bone_thigh_r = _make_bone("ThighR", bone_pelvis, Vector2(-1.5, 2.0), THIGH_LEN, PI * 0.5, -1)
	bone_shin_r = _make_bone("ShinR", bone_thigh_r, Vector2(0.0, THIGH_LEN), SHIN_LEN, PI * 0.5, -1)
	bone_foot_r = _make_bone("FootR", bone_shin_r, Vector2(0.0, SHIN_LEN), 7.5, 0.0, -1)

	# Front leg (L)
	bone_thigh_l = _make_bone("ThighL", bone_pelvis, Vector2(1.5, 2.0), THIGH_LEN, PI * 0.5, 2)
	bone_shin_l = _make_bone("ShinL", bone_thigh_l, Vector2(0.0, THIGH_LEN), SHIN_LEN, PI * 0.5, 2)
	bone_foot_l = _make_bone("FootL", bone_shin_l, Vector2(0.0, SHIN_LEN), 7.5, 0.0, 2)

	_build_painted_costume()


func _build_painted_costume() -> void:
	var rear: Color = CourierSkin.REAR_TINT
	CourierSkin.attach(bone_thigh_r, CourierSkin.Part.THIGH, 2, rear)
	CourierSkin.attach(bone_shin_r, CourierSkin.Part.SHIN, 2, rear)
	CourierSkin.attach(bone_foot_r, CourierSkin.Part.BOOT, 2, rear)
	CourierSkin.attach(bone_upper_arm_r, CourierSkin.Part.SLEEVE, 3, rear)
	CourierSkin.attach(bone_forearm_r, CourierSkin.Part.CUFF, 3, rear)
	CourierSkin.attach(bone_hand_r, CourierSkin.Part.HAND, 3, rear)

	_build_coat_hem()
	CourierSkin.attach(bone_thigh_l, CourierSkin.Part.THIGH, 4)
	CourierSkin.attach(bone_shin_l, CourierSkin.Part.SHIN, 4)
	CourierSkin.attach(bone_foot_l, CourierSkin.Part.BOOT, 4)
	CourierSkin.attach(bone_chest, CourierSkin.Part.COAT, 6)
	CourierSkin.attach(bone_upper_arm_l, CourierSkin.Part.SLEEVE, 7)
	CourierSkin.attach(bone_forearm_l, CourierSkin.Part.CUFF, 7)
	CourierSkin.attach(bone_hand_l, CourierSkin.Part.HAND, 7)
	CourierSkin.attach(bone_head, CourierSkin.Part.HEAD, 8)

	var wisp_curve: Curve = Curve.new()
	wisp_curve.add_point(Vector2(0.0, 1.0))
	wisp_curve.add_point(Vector2(1.0, 0.12))
	var wisp_colors: Array[Color] = [Color("#332427"), Color("#4c3230"), Color("#55362d"), Color("#23191d")]
	for i: int in range(_hair_anchors.size()):
		var wisp: Line2D = Line2D.new()
		wisp.name = "HairWisp_%d" % i
		wisp.width = 1.6 if i < 2 else 1.15
		wisp.width_curve = wisp_curve
		wisp.default_color = wisp_colors[i]
		wisp.antialiased = true
		wisp.z_as_relative = false
		wisp.z_index = 7
		bone_head.add_child(wisp)
		_hair_wisps.append(wisp)

	_eye_lid = _face_detail(Color("#986649"), PackedVector2Array([
		Vector2(-1.25, -0.45), Vector2(1.18, -0.7), Vector2(1.05, 0.23), Vector2(-1.25, 0.48),
	]))
	_eye_lid.modulate.a = 0.0
	_eye_glint = _face_detail(Color("#ffe3a7"), PackedVector2Array([
		Vector2(-0.31, 0), Vector2(0, -0.34), Vector2(0.41, 0), Vector2(0, 0.32),
	]))
	if use_eye_light:
		_eye_light = PointLight2D.new()
		_eye_light.name = "BoyEyeGlow"
		_eye_light.position = IRIS_POSITION
		_eye_light.texture = ProceduralArt.make_radial_light_texture(64, 2.1)
		_eye_light.texture_scale = 0.62
		_eye_light.color = Color("#f4c589")
		_eye_light.energy = 0.29
		_eye_light.shadow_enabled = false
		_eye_light.range_z_min = -64
		_eye_light.range_z_max = 64
		bone_head.add_child(_eye_light)


func _build_coat_hem() -> void:
	_cloak_poly = Polygon2D.new()
	_cloak_poly.name = "PaintedCoatHem"
	_cloak_poly.z_as_relative = false
	_cloak_poly.z_index = 3
	_cloak_poly.texture = CourierSkin.ATLAS
	_cloak_poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var region: Rect2 = CourierSkin.REGIONS[CourierSkin.Part.HEM]
	var uv: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in HEM_UV:
		uv.append(region.position + region.size * point)
	_cloak_poly.uv = uv
	_cloak_poly.polygon = PackedVector2Array([
		Vector2(-16, -9), Vector2(-4, -9), Vector2(8, -9), Vector2(8, 2),
		Vector2(8, 13), Vector2(-4, 14), Vector2(-16, 13), Vector2(-16, 2), Vector2(-4, 2),
	])
	_cloak_poly.internal_vertex_count = 1
	_cloak_poly.polygons = [
		PackedInt32Array([0, 1, 8, 7]), PackedInt32Array([1, 2, 3, 8]),
		PackedInt32Array([8, 3, 4, 5]), PackedInt32Array([7, 8, 5, 6]),
	]
	bone_torso.add_child(_cloak_poly)


func _face_detail(color: Color, points: PackedVector2Array) -> Polygon2D:
	var piece: Polygon2D = Polygon2D.new()
	piece.position = IRIS_POSITION
	piece.color = color
	piece.polygon = points
	piece.z_as_relative = false
	piece.z_index = 9
	bone_head.add_child(piece)
	return piece


func _make_bone(bname: String, parent_node: Node, pos: Vector2, length: float, angle: float, z_idx: int) -> Bone2D:
	var b: Bone2D = Bone2D.new()
	b.name = bname
	b.position = pos
	b.rest = Transform2D(0.0, pos)
	b.set_autocalculate_length_and_angle(false)
	b.set_length(length)
	b.set_bone_angle(angle)
	b.z_index = z_idx
	parent_node.add_child(b)
	return b
