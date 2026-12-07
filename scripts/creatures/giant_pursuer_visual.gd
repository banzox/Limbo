class_name GiantPursuerVisual
extends Node2D

## 100% procedural multi-jointed predator silhouette rig with 2-bone terrain IK, spine curvature, jaw, claws, and tendrils.

signal foot_impact(world_pos: Vector2, foot_side: int)

const BODY_DARK: Color = Color("#0c1011")
const BODY_MID: Color = Color("#161d1c")
const FAR_LIMB: Color = Color("#090d0e")
const RIM_LIGHT: Color = Color("#586961")
const EYE_COLOR: Color = Color("#ffbe72")
const THROAT_GLOW: Color = Color("#ff8a47")

const THIGH_LEN: float = 36.0
const SHIN_LEN: float = 40.0
const UPPER_ARM_LEN: float = 44.0
const FOREARM_LEN: float = 78.0
const TENDRIL_COUNT: int = 4
const TENDRIL_POINTS: int = 6
const TENDRIL_SEG_LEN: float = 11.5

var _eye: Sprite2D
var _effects: Node2D
var _foot_rays: Array[RayCast2D] = []
var _foot_planted: Array[bool] = [false, false]

# Procedural articulated joints (in local space where y=0 is ground contact)
var _pelvis: Vector2 = Vector2(0.0, -56.0)
var _mid_spine: Vector2 = Vector2(14.0, -70.0)
var _chest: Vector2 = Vector2(30.0, -78.0)
var _neck: Vector2 = Vector2(44.0, -84.0)
var _head: Vector2 = Vector2(56.0, -86.0)
var _head_angle: float = 0.0
var _jaw_open: float = 0.0

var _leg_hips: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _leg_knees: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _leg_ankles: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

var _back_shoulder: Vector2 = Vector2.ZERO
var _back_elbow: Vector2 = Vector2.ZERO
var _back_hand: Vector2 = Vector2.ZERO

var _front_shoulder: Vector2 = Vector2.ZERO
var _front_elbow: Vector2 = Vector2.ZERO
var _front_hand: Vector2 = Vector2.ZERO

var _tendrils: Array[Array] = []
var _tendrils_prev: Array[Array] = []
var _prev_world_pos: Vector2 = Vector2.ZERO
var _step_dust: Array[Dictionary] = []

var _breath: float = 0.0
var _stride_blend: float = 0.0
var _attack_pose: float = 0.0
var _recoil_pose: float = 0.0
var _air_blend: float = 0.0
var _head_gaze_offset: float = 0.0
var _terrain_slope: float = 0.0
var _trap_time: float = -1.0
var _trap_tint: Color = Color.WHITE
var _trap_kind: int = 0


func _ready() -> void:
	for _i: int in range(2):
		var ray: RayCast2D = RayCast2D.new()
		ray.collision_mask = 1
		ray.enabled = false
		add_child(ray)
		_foot_rays.append(ray)

	_eye = ProceduralArt.build_additive_glow_sprite(38.0, Color(EYE_COLOR, 0.78), 96, 2.0)
	add_child(_eye)

	_effects = Node2D.new()
	add_child(_effects)
	_effects.draw.connect(_draw_effects)
	_init_tendrils()
	reset_pose()


func _init_tendrils() -> void:
	_tendrils.clear()
	_tendrils_prev.clear()
	for t: int in range(TENDRIL_COUNT):
		var pts: Array[Vector2] = []
		var prev: Array[Vector2] = []
		for i: int in range(TENDRIL_POINTS):
			var p: Vector2 = Vector2(-float(i) * TENDRIL_SEG_LEN, -72.0 + float(t) * 6.0)
			pts.append(p)
			prev.append(p)
		_tendrils.append(pts)
		_tendrils_prev.append(prev)


func update_pose(delta: float, stride: float, speed: float, attack: float, pinned: float,
		retreating: bool, target_world: Vector2 = Vector2.ZERO, airborne: bool = false) -> void:
	_breath += delta * (3.2 + clampf(speed / 150.0, 0.0, 2.0))
	_stride_blend = lerpf(_stride_blend, clampf(speed / 95.0, 0.0, 1.0), 1.0 - exp(-10.0 * delta))
	_attack_pose = lerpf(_attack_pose, attack, 1.0 - exp(-19.0 * delta))
	_recoil_pose = lerpf(_recoil_pose, pinned, 1.0 - exp(-12.0 * delta))
	_air_blend = lerpf(_air_blend, 1.0 if airborne else 0.0, 1.0 - exp(-14.0 * delta))

	var facing: float = -1.0 if retreating else 1.0
	transform = Transform2D(Vector2(facing, 0.0), Vector2.DOWN, Vector2.ZERO)

	var swipe: float = maxf(0.0, _attack_pose)
	var windup: float = maxf(0.0, -_attack_pose)
	var recoil: float = _recoil_pose

	# Probe ground under front & rear feet for real slope and terrain contact
	var foot_targets: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	var ground_ys: Array[float] = [0.0, 0.0]
	for index: int in range(2):
		var loop: float = fposmod(stride / TAU + 0.5 * index, 1.0)
		var is_stance: bool = loop < 0.52 and not airborne
		var stride_span: float = lerpf(28.0, 44.0, _stride_blend)
		var travel: float = lerpf(stride_span, -stride_span, loop / 0.52) if loop < 0.52 else lerpf(-stride_span, stride_span, (loop - 0.52) / 0.48)
		var lift: float = 0.0 if is_stance else sin(clampf((loop - 0.52) / 0.48, 0.0, 1.0) * PI) * 32.0
		var foot_x: float = (index * 2.0 - 1.0) * 10.0 + travel * _stride_blend + swipe * (16.0 if index == 1 else -10.0)
		var gy: float = _probe_ground(index, foot_x)
		ground_ys[index] = gy

		if airborne:
			var tuck_x: float = 22.0 if index == 1 else -24.0
			var tuck_y: float = -22.0 if index == 1 else -14.0
			foot_targets[index] = Vector2(tuck_x, tuck_y)
			_foot_planted[index] = false
		else:
			var ankle_local: Vector2 = Vector2(foot_x, gy - lift * _stride_blend - 3.0)
			foot_targets[index] = ankle_local
			if is_stance and _stride_blend > 0.30 and not _foot_planted[index] and lift < 2.0:
				_foot_planted[index] = true
				var world_foot: Vector2 = to_global(ankle_local + Vector2(0.0, 3.0))
				_spawn_dust(ankle_local + Vector2(0.0, 3.0), speed)
				foot_impact.emit(world_foot, index)
			elif not is_stance:
				_foot_planted[index] = false

	var avg_ground_y: float = (ground_ys[0] + ground_ys[1]) * 0.5 * (1.0 - _air_blend)
	var slope_est: float = clampf((ground_ys[1] - ground_ys[0]) / 68.0, -0.35, 0.35)
	_terrain_slope = lerpf(_terrain_slope, slope_est, 1.0 - exp(-9.0 * delta))

	# Dynamic hunched predator spine (~88-112px tall, leans forward aggressively while hunting)
	var run_crouch: float = _stride_blend * 10.0
	var bob: float = (sin(stride * 2.0) * 5.2 - absf(cos(stride)) * 2.2) * _stride_blend * (1.0 - _air_blend)
	var breath_heave: float = sin(_breath) * 2.1
	_pelvis = Vector2(
		-8.0 + swipe * 12.0 - windup * 10.0 - recoil * 14.0,
		avg_ground_y - 54.0 + run_crouch + bob + swipe * 10.0 + recoil * 14.0
	)
	var spine_pitch: float = 0.24 + _stride_blend * 0.24 + _terrain_slope * 0.6 + swipe * 0.28 - windup * 0.42 - recoil * 0.35
	var spine_dir: Vector2 = Vector2(cos(spine_pitch - 0.55), sin(spine_pitch - 0.55))
	_mid_spine = _pelvis + spine_dir * 23.0 + Vector2(0.0, breath_heave * 0.5)
	_chest = _mid_spine + spine_dir.rotated(0.18 + swipe * 0.18 - windup * 0.28) * 23.0 + Vector2(0.0, breath_heave)
	_neck = _chest + Vector2(14.0 + swipe * 6.0 - windup * 5.0, -7.0 - windup * 12.0 + swipe * 8.0)

	# Target-tracking head & roaring jaw
	if target_world != Vector2.ZERO:
		var head_world: Vector2 = to_global(_neck)
		var to_target: Vector2 = (target_world - head_world).normalized()
		var desired_gaze: float = clampf(atan2(to_target.y, maxf(0.25, absf(to_target.x))) * 0.72, -0.45, 0.52)
		_head_gaze_offset = lerpf(_head_gaze_offset, desired_gaze, 1.0 - exp(-9.0 * delta))

	_head = _neck + Vector2(12.0, -3.0 + sin(_breath * 1.1) * 1.4).rotated(_head_gaze_offset * 0.4)
	_head_angle = _head_gaze_offset * (1.0 - swipe * 0.4) + swipe * 0.28 - windup * 0.32 + sin(_breath) * 0.04
	_jaw_open = clampf(maxf(windup * 0.95, maxf(swipe * 0.65, recoil * 0.85)) + maxf(0.0, sin(_breath * 0.7)) * 0.14, 0.0, 1.0)

	# Solve 2-Bone IK legs
	for index: int in range(2):
		var hip: Vector2 = _pelvis + Vector2(6.0 if index == 1 else -6.0, 3.0)
		var ankle: Vector2 = foot_targets[index]
		var knee: Vector2 = _solve_2bone_joint(hip, ankle, THIGH_LEN, SHIN_LEN, 1.0)
		_leg_hips[index] = hip
		_leg_knees[index] = knee
		_leg_ankles[index] = ankle

	# Solve 2-Bone IK Back Arm (counter-swing balance)
	_back_shoulder = _chest + Vector2(-8.0, 6.0)
	var back_target: Vector2 = _back_shoulder + Vector2(
		-sin(stride) * 26.0 * _stride_blend - windup * 18.0 + swipe * 10.0,
		42.0 - absf(sin(stride)) * 10.0 - windup * 14.0
	)
	_back_elbow = _solve_2bone_joint(_back_shoulder, back_target, UPPER_ARM_LEN * 0.85, FOREARM_LEN * 0.65, -1.0)
	_back_hand = back_target

	# Solve 2-Bone IK Front Attack Arm (telegraphed windup -> exact low ground-level sweep at swing peak)
	_front_shoulder = _chest + Vector2(4.0, 8.0)
	var idle_hand: Vector2 = _front_shoulder + Vector2(
		14.0 + sin(stride) * 30.0 * _stride_blend,
		44.0 - maxf(0.0, sin(stride)) * 14.0 * _stride_blend
	)
	var windup_hand: Vector2 = _front_shoulder + Vector2(-26.0, -48.0)
	var recoil_hand: Vector2 = _front_shoulder + Vector2(-34.0, -26.0)
	var front_target: Vector2 = idle_hand
	if windup > 0.01:
		front_target = front_target.lerp(windup_hand, clampf(windup, 0.0, 1.0))
	if swipe > 0.01:
		var swing_target: Vector2 = Vector2(122.0, avg_ground_y - 4.0)
		front_target = front_target.lerp(swing_target, clampf(swipe, 0.0, 1.0))
	if recoil > 0.01:
		front_target = front_target.lerp(recoil_hand, clampf(recoil, 0.0, 1.0))

	var solved_elbow: Vector2 = _solve_2bone_joint(_front_shoulder, front_target, UPPER_ARM_LEN, FOREARM_LEN, -1.0)
	if swipe > 0.05:
		var swing_elbow: Vector2 = Vector2(86.0, avg_ground_y - 53.0)
		solved_elbow = solved_elbow.lerp(swing_elbow, clampf(swipe, 0.0, 1.0))
	_front_elbow = solved_elbow
	_front_hand = front_target

	# Glowing predator eye positioned at skull brow
	if _eye != null:
		var eye_local: Vector2 = _head + Vector2(10.0, -5.0).rotated(_head_angle)
		_eye.position = eye_local
		_eye.self_modulate.a = 0.62 + 0.36 * maxf(swipe, windup)
		_eye.scale = Vector2.ONE * (0.34 + windup * 0.30 + swipe * 0.14)

	_update_tendrils(delta)
	_tick_dust(delta)
	_trap_time = -1.0
	queue_redraw()
	_effects.queue_redraw()


func _probe_ground(ray_idx: int, local_x: float) -> float:
	if ray_idx >= _foot_rays.size() or not is_inside_tree():
		return 0.0
	var ray: RayCast2D = _foot_rays[ray_idx]
	ray.position = Vector2(local_x, -58.0)
	ray.target_position = Vector2(0.0, 108.0)
	ray.force_raycast_update()
	if not ray.is_colliding():
		return 0.0
	return clampf(to_local(ray.get_collision_point()).y, -26.0, 28.0)


func _solve_2bone_joint(root_pt: Vector2, tip_pt: Vector2, l1: float, l2: float, bend_dir: float) -> Vector2:
	var delta_v: Vector2 = tip_pt - root_pt
	var min_d: float = absf(l1 - l2) + 2.0
	var max_d: float = (l1 + l2) - 1.5
	var d: float = clampf(delta_v.length(), min_d, max_d)
	var dir: Vector2 = delta_v.normalized() if d > 0.001 else Vector2.DOWN
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var perp: Vector2 = Vector2(-dir.y, dir.x) * bend_dir
	return root_pt + (dir * cos_a + perp * sin_a) * l1


func _update_tendrils(delta: float) -> void:
	if _tendrils.is_empty():
		return
	var anchors: Array[Vector2] = [
		_chest + Vector2(-8.0, -10.0),
		_mid_spine + Vector2(-4.0, -8.0),
		_pelvis + Vector2(-8.0, -4.0),
		_neck + Vector2(-4.0, -8.0),
	]
	var world_vel: Vector2 = (global_position - _prev_world_pos) / maxf(delta, 0.001)
	_prev_world_pos = global_position
	var drag: Vector2 = Vector2(-78.0 - absf(world_vel.x) * 0.55, 190.0 + sin(_breath * 1.5) * 42.0)
	for t: int in range(TENDRIL_COUNT):
		var pts: Array = _tendrils[t]
		var prev: Array = _tendrils_prev[t]
		pts[0] = anchors[t]
		prev[0] = anchors[t]
		for i: int in range(1, TENDRIL_POINTS):
			var cur: Vector2 = pts[i]
			var vel: Vector2 = (cur - (prev[i] as Vector2)) * 0.80
			prev[i] = cur
			pts[i] = cur + vel + drag * delta * delta
		for _iter: int in range(2):
			for i: int in range(1, TENDRIL_POINTS):
				var seg: Vector2 = (pts[i] as Vector2) - (pts[i - 1] as Vector2)
				var len_s: float = seg.length()
				if len_s > 0.001:
					pts[i] = (pts[i - 1] as Vector2) + seg / len_s * TENDRIL_SEG_LEN


func _spawn_dust(foot_local: Vector2, speed: float) -> void:
	if speed < 35.0:
		return
	for i: int in range(4):
		var spread: float = lerpf(-22.0, 16.0, float(i) / 3.0)
		_step_dust.append({
			"pos": foot_local + Vector2(spread * 0.35, -2.0),
			"vel": Vector2(spread * 1.7 - 22.0, -24.0 - float(i) * 7.0),
			"life": 0.40,
			"max": 0.40,
			"r": 4.2 + float(i % 2) * 2.0,
		})
	if _step_dust.size() > 16:
		_step_dust = _step_dust.slice(_step_dust.size() - 16)


func _tick_dust(delta: float) -> void:
	for i: int in range(_step_dust.size() - 1, -1, -1):
		var d: Dictionary = _step_dust[i]
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0:
			_step_dust.remove_at(i)
		else:
			d["pos"] = (d["pos"] as Vector2) + (d["vel"] as Vector2) * delta
			d["vel"] = (d["vel"] as Vector2) * 0.91


func reset_pose() -> void:
	position = Vector2.ZERO
	_breath = 0.0
	_stride_blend = 0.0
	_attack_pose = 0.0
	_recoil_pose = 0.0
	_air_blend = 0.0
	_head_gaze_offset = 0.0
	_terrain_slope = 0.0
	_foot_planted = [false, false]
	_step_dust.clear()
	_prev_world_pos = global_position
	_init_tendrils()
	update_pose(0.016, 0.0, 0.0, 0.0, 0.0, false)


func forearm_start() -> Vector2:
	return to_global(_front_elbow)


func forearm_end() -> Vector2:
	return to_global(_front_hand)


func show_trap(tint: Color, kind: int, elapsed: float) -> void:
	_trap_tint = tint
	_trap_kind = kind
	_trap_time = elapsed


func _draw_tapered_limb(a: Vector2, b: Vector2, r_a: float, r_b: float, fill: Color, rim: Color) -> void:
	var seg: Vector2 = b - a
	var length: float = seg.length()
	if length < 0.5:
		return
	var n: Vector2 = Vector2(-seg.y, seg.x) / length
	var poly: PackedVector2Array = PackedVector2Array([
		a + n * r_a, b + n * r_b, b - n * r_b, a - n * r_a,
	])
	draw_colored_polygon(poly, fill)
	draw_circle(a, r_a * 0.94, fill, true, -1.0, true)
	draw_circle(b, r_b * 0.92, fill, true, -1.0, true)
	if rim.a > 0.01:
		draw_line(a - n * (r_a * 0.85), b - n * (r_b * 0.85), rim, 1.8, true)


func _draw_claws(wrist: Vector2, elbow: Vector2, col: Color, glint: Color) -> void:
	var dir: Vector2 = (wrist - elbow).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.DOWN
	for f: int in range(-1, 2):
		var spread: Vector2 = dir.rotated(float(f) * 0.28)
		var mid: Vector2 = wrist + spread * 12.0
		var tip: Vector2 = mid + spread.rotated(0.32) * 11.0
		draw_line(wrist, mid, col, 3.6, true)
		draw_line(mid, tip, col, 2.0, true)
		if glint.a > 0.05:
			draw_line(mid, tip, glint, 1.5, true)


func _draw() -> void:
	for t: int in range(_tendrils.size()):
		var pts: Array = _tendrils[t]
		var poly: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in pts:
			poly.append(p)
		draw_polyline(poly, Color("#111716", 0.88), 3.8 - float(t) * 0.55, true)

	_draw_tapered_limb(_leg_hips[0], _leg_knees[0], 10.5, 7.5, FAR_LIMB, Color.TRANSPARENT)
	_draw_tapered_limb(_leg_knees[0], _leg_ankles[0], 7.0, 4.5, FAR_LIMB, Color.TRANSPARENT)
	draw_colored_polygon(PackedVector2Array([
		_leg_ankles[0] + Vector2(-7, 3), _leg_ankles[0] + Vector2(14, 3), _leg_ankles[0] + Vector2(6, -5),
	]), FAR_LIMB)
	_draw_tapered_limb(_back_shoulder, _back_elbow, 8.5, 6.0, FAR_LIMB, Color.TRANSPARENT)
	_draw_tapered_limb(_back_elbow, _back_hand, 5.5, 3.6, FAR_LIMB, Color.TRANSPARENT)

	_draw_tapered_limb(_pelvis, _mid_spine, 14.5, 17.5, BODY_DARK, Color(RIM_LIGHT, 0.55))
	_draw_tapered_limb(_mid_spine, _chest, 17.5, 22.5, BODY_DARK, Color(RIM_LIGHT, 0.72))
	_draw_tapered_limb(_chest, _neck, 14.0, 9.5, BODY_DARK, Color(RIM_LIGHT, 0.65))
	for s: int in range(4):
		var frac: float = float(s) / 3.0
		var base: Vector2 = _pelvis.lerp(_chest, frac) + Vector2(-6.0, -14.0 - frac * 5.0)
		var spike_tip: Vector2 = base + Vector2(-11.0 - frac * 5.0, -9.0 - frac * 4.0)
		draw_colored_polygon(PackedVector2Array([
			base + Vector2(-5, 4), spike_tip, base + Vector2(6, -1),
		]), BODY_MID)

	var fwd: Vector2 = Vector2.from_angle(_head_angle)
	var up: Vector2 = Vector2(fwd.y, -fwd.x)
	var skull_poly: PackedVector2Array = PackedVector2Array([
		_head - fwd * 14.0 + up * 9.0,
		_head + fwd * 8.0 + up * 13.0,
		_head + fwd * 24.0 + up * 2.0,
		_head + fwd * 18.0 - up * 3.0,
		_head - fwd * 8.0 - up * 4.0,
	])
	draw_colored_polygon(skull_poly, BODY_DARK)
	draw_line(_head - fwd * 12.0 + up * 9.0, _head + fwd * 22.0 + up * 2.0, Color(RIM_LIGHT, 0.78), 1.8, true)
	draw_colored_polygon(PackedVector2Array([
		_head - fwd * 6.0 + up * 10.0,
		_head - fwd * 24.0 + up * 22.0,
		_head - fwd * 14.0 + up * 6.0,
	]), BODY_MID)
	var jaw_angle: float = _head_angle + 0.14 + _jaw_open * 0.58
	var jaw_fwd: Vector2 = Vector2.from_angle(jaw_angle)
	var jaw_dn: Vector2 = Vector2(-jaw_fwd.y, jaw_fwd.x)
	if _jaw_open > 0.18:
		draw_circle(_head + fwd * 8.0 - up * 4.0, 5.5 * _jaw_open, Color(THROAT_GLOW, _jaw_open * 0.48), true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([
		_head - fwd * 4.0 - up * 3.0,
		_head + jaw_fwd * 19.0 - up * 2.0,
		_head + jaw_fwd * 14.0 + jaw_dn * 5.0 - up * 2.0,
		_head - fwd * 7.0 + jaw_dn * 6.0,
	]), BODY_DARK)
	var eye_pt: Vector2 = _head + fwd * 10.0 + up * 5.0
	draw_circle(eye_pt, 3.0, EYE_COLOR, true, -1.0, true)
	draw_circle(eye_pt + fwd * 1.2, 1.5, Color("#fff7dc"), true, -1.0, true)

	_draw_tapered_limb(_leg_hips[1], _leg_knees[1], 11.5, 8.2, BODY_DARK, Color(RIM_LIGHT, 0.65))
	_draw_tapered_limb(_leg_knees[1], _leg_ankles[1], 7.8, 4.8, BODY_DARK, Color(RIM_LIGHT, 0.65))
	draw_colored_polygon(PackedVector2Array([
		_leg_ankles[1] + Vector2(-8, 3), _leg_ankles[1] + Vector2(16, 3), _leg_ankles[1] + Vector2(8, -6),
	]), BODY_DARK)

	_draw_tapered_limb(_front_shoulder, _front_elbow, 10.0, 7.2, BODY_DARK, Color(RIM_LIGHT, 0.72))
	_draw_tapered_limb(_front_elbow, _front_hand, 7.0, 4.4, BODY_DARK, Color(RIM_LIGHT, 0.78))
	var claw_glint: Color = Color("#ffd59c", clampf(absf(_attack_pose), 0.0, 1.0) * 0.75)
	_draw_claws(_front_hand, _front_elbow, BODY_DARK, claw_glint)


func _draw_effects() -> void:
	if _attack_pose > 0.12:
		var slash_alpha: float = clampf(_attack_pose, 0.0, 1.0) * 0.55
		_effects.draw_line(_front_elbow, _front_hand + Vector2(12.0, 4.0), Color("#ffcf87", slash_alpha), 3.2, true)

	for d: Dictionary in _step_dust:
		var a: float = float(d["life"]) / float(d["max"])
		_effects.draw_circle(d["pos"] as Vector2, float(d["r"]) * (1.35 - a * 0.35), Color(0.66, 0.70, 0.64, a * 0.36), true, -1.0, true)

	if _trap_time < 0.0:
		return
	var fade: float = 1.0 - smoothstep(0.18, 0.72, _trap_time)
	if _trap_kind == 1:
		var snag: Vector2 = Vector2(72.0, -34.0)
		var shoulder: Vector2 = _chest
		_effects.draw_line(snag, shoulder, Color("#2c2926"), 6.0, true)
		for link: int in range(8):
			var point: Vector2 = snag.lerp(shoulder, float(link) / 8.0)
			_effects.draw_arc(point, 4.5, 0.0, TAU, 12, Color(_trap_tint, fade), 2.0, true)
	for index: int in range(9):
		var direction: Vector2 = Vector2.from_angle(-0.24 - float(index) * 0.24)
		var drift: Vector2 = direction * _trap_time * float(52 + index * 9)
		var shard: Vector2 = Vector2(52.0, -36.0) + drift + Vector2.DOWN * _trap_time * _trap_time * 55.0
		_effects.draw_line(shard, shard + direction * 9.0 * fade, Color(_trap_tint, fade * 0.72),
			2.8 - float(index % 3) * 0.6, true)
