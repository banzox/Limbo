class_name GiantPursuerVisual
extends Node2D

## Articulated procedural colossus rig using 2-bone terrain-probing leg IK, claw articulation, and trailing tendrils.

signal foot_impact(world_pos: Vector2, foot_side: int)

const ATLAS_PATH: String = "res://assets/creatures/colossus_atlas.webp"
const ATLAS_RESCALE: float = 832.0 / 1254.0
const BODY: Rect2 = Rect2(110, 16, 457, 547)
const HEAD: Rect2 = Rect2(707, 39, 449, 475)
const ARM: Rect2 = Rect2(206, 611, 214, 630)
const LEG: Rect2 = Rect2(727, 619, 399, 596)
const FAR_SIDE: Color = Color("#89928f")
const EYE: Color = Color("#ffbe72")

const THIGH_LEN: float = 52.0
const SHIN_LEN: float = 56.0
const TENDRIL_COUNT: int = 3
const TENDRIL_POINTS: int = 5
const TENDRIL_SEG_LEN: float = 13.0

var _hips: Node2D
var _atlas: Texture2D
var _head: Sprite2D
var _front_arm: Sprite2D
var _back_arm: Sprite2D
var _legs: Array[Sprite2D] = []
var _eye: Sprite2D
var _effects: Node2D

var _foot_rays: Array[RayCast2D] = []
var _foot_planted: Array[bool] = [false, false]
var _leg_hips_local: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _leg_knees_local: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _leg_ankles_local: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

var _tendrils: Array[Array] = []
var _tendrils_prev: Array[Array] = []
var _prev_world_pos: Vector2 = Vector2.ZERO

var _breath: float = 0.0
var _stride_blend: float = 0.0
var _attack_pose: float = 0.0
var _recoil_pose: float = 0.0
var _head_gaze_offset: float = 0.0
var _trap_time: float = -1.0
var _trap_tint: Color = Color.WHITE
var _trap_kind: int = 0
var _step_dust: Array[Dictionary] = []


func _ready() -> void:
	_atlas = load(ATLAS_PATH) as Texture2D
	for i: int in range(2):
		var ray: RayCast2D = RayCast2D.new()
		ray.collision_mask = 1
		ray.enabled = false
		add_child(ray)
		_foot_rays.append(ray)

	var back_leg: Sprite2D = _add_piece(self, LEG, Vector2(106, 555), 0.125)
	back_leg.self_modulate = FAR_SIDE
	_legs.append(back_leg)
	_legs.append(_add_piece(self, LEG, Vector2(106, 555), 0.132))

	_hips = Node2D.new()
	add_child(_hips)
	_back_arm = _add_piece(_hips, ARM, Vector2(95, 38), 0.154)
	_back_arm.position = Vector2(-6, -74)
	_back_arm.self_modulate = FAR_SIDE
	_add_piece(_hips, BODY, Vector2(235, 493), 0.192)
	_head = _add_piece(_hips, HEAD, Vector2(251, 253), 0.158)
	_front_arm = _add_piece(_hips, ARM, Vector2(95, 38), 0.175)
	_eye = ProceduralArt.build_additive_glow_sprite(48.0, Color(EYE, 0.72), 96, 2.0)
	add_child(_eye)

	_effects = Node2D.new()
	add_child(_effects)
	_effects.draw.connect(_draw_effects)
	_init_tendrils()
	reset_pose()


func _add_piece(parent: Node2D, region: Rect2, anchor: Vector2, piece_scale: float) -> Sprite2D:
	var piece: Sprite2D = Sprite2D.new()
	piece.texture = _atlas
	piece.region_enabled = true
	piece.region_rect = Rect2(region.position * ATLAS_RESCALE, region.size * ATLAS_RESCALE)
	piece.region_filter_clip_enabled = true
	piece.centered = false
	piece.offset = -anchor * ATLAS_RESCALE
	piece.scale = Vector2.ONE * piece_scale / ATLAS_RESCALE
	parent.add_child(piece)
	return piece


func _init_tendrils() -> void:
	_tendrils.clear()
	_tendrils_prev.clear()
	for _t: int in range(TENDRIL_COUNT):
		var pts: Array[Vector2] = []
		var prev: Array[Vector2] = []
		for i: int in range(TENDRIL_POINTS):
			var p: Vector2 = Vector2(-float(i) * TENDRIL_SEG_LEN, -90.0 + float(i) * 8.0)
			pts.append(p)
			prev.append(p)
		_tendrils.append(pts)
		_tendrils_prev.append(prev)


func update_pose(delta: float, stride: float, speed: float, attack: float, pinned: float,
		retreating: bool, target_world: Vector2 = Vector2.ZERO) -> void:
	_breath += delta * (2.6 + clampf(speed / 180.0, 0.0, 1.4))
	_stride_blend = lerpf(_stride_blend, clampf(speed / 104.0, 0.0, 1.0), 1.0 - exp(-8.5 * delta))
	_attack_pose = lerpf(_attack_pose, attack, 1.0 - exp(-17.0 * delta))
	_recoil_pose = lerpf(_recoil_pose, pinned, 1.0 - exp(-11.0 * delta))
	var facing: float = -1.0 if retreating else 1.0
	transform = Transform2D(Vector2(facing, 0.0), Vector2.DOWN, Vector2.ZERO)

	var swipe: float = maxf(0.0, _attack_pose)
	var windup: float = maxf(0.0, -_attack_pose)
	var recoil: float = _recoil_pose

	if target_world != Vector2.ZERO and _head != null:
		var head_world: Vector2 = to_global(_hips.position + _head.position)
		var to_target: Vector2 = (target_world - head_world).normalized()
		var desired_gaze: float = clampf(atan2(to_target.y, maxf(0.25, absf(to_target.x))) * 0.65, -0.35, 0.42)
		_head_gaze_offset = lerpf(_head_gaze_offset, desired_gaze, 1.0 - exp(-7.0 * delta))

	var arm_active: float = maxf(swipe, windup)
	var stride_bob: float = sin(stride * 2.0) * _stride_blend * 5.2
	_hips.position = Vector2(9.0 + swipe * 19.0 - recoil * 17.0, -108.0 + stride_bob + swipe * 32.0 + recoil * 18.0)
	_hips.rotation = 0.09 + lerpf(clampf(speed / 220.0, 0.0, 1.0) * 0.07, 0.0, arm_active) + sin(_breath) * 0.027 + swipe * 0.27 - windup * 0.19 - recoil * 0.19

	_head.position = Vector2(21.0 + swipe * 14.0, -84.0 + windup * 8.0 + sin(_breath * 1.1) * 1.8)
	_head.rotation = -0.09 + _head_gaze_offset * (1.0 - swipe) + sin(_breath + stride) * 0.05 + swipe * 0.30

	_front_arm.position = Vector2(15.0 + swipe * 16.0, -77.0 + swipe * 58.0)
	_front_arm.rotation = sin(stride) * _stride_blend * 0.59 + windup * 1.04 - swipe * 0.98 - recoil * 1.24
	_back_arm.position = Vector2(-6.0 + recoil * 5.0, -74.0 + sin(_breath) * 2.0)
	_back_arm.rotation = -sin(stride) * _stride_blend * 0.54 - 0.14 - windup * 0.25

	# Articulated 2-Bone IK legs tracking real terrain contours
	for index: int in range(_legs.size()):
		var loop: float = fposmod(stride / TAU + 0.5 * index, 1.0)
		var is_stance: bool = loop < 0.54
		var travel: float = lerpf(49.0, -54.0, loop / 0.54) if is_stance else lerpf(-54.0, 49.0, (loop - 0.54) / 0.46)
		var lift: float = 0.0 if is_stance else sin((loop - 0.54) / 0.46 * PI) * 44.0
		var foot_x: float = (index * 2.0 - 1.0) * 14.0 + travel * _stride_blend
		var ground_y: float = _probe_ground(index, foot_x)
		var ankle_local: Vector2 = Vector2(foot_x, ground_y - lift * _stride_blend - 6.0)
		var hip_local: Vector2 = _hips.position + Vector2(8.0 if index == 1 else -8.0, -2.0)

		if is_stance and _stride_blend > 0.35 and not _foot_planted[index] and absf(lift) < 2.0:
			_foot_planted[index] = true
			var world_foot: Vector2 = to_global(ankle_local + Vector2(0.0, 6.0))
			_spawn_dust(ankle_local + Vector2(0.0, 6.0), speed)
			foot_impact.emit(world_foot, index)
		elif not is_stance:
			_foot_planted[index] = false

		var knee_local: Vector2 = _solve_2bone_knee(hip_local, ankle_local, THIGH_LEN, SHIN_LEN, 1.0)
		_leg_hips_local[index] = hip_local
		_leg_knees_local[index] = knee_local
		_leg_ankles_local[index] = ankle_local

		var leg: Sprite2D = _legs[index]
		leg.position = ankle_local + Vector2(0.0, 6.0)
		var shin_dir: Vector2 = ankle_local - knee_local
		var shin_angle: float = atan2(-shin_dir.x, shin_dir.y)
		leg.rotation = clampf(shin_angle * 0.45, -0.34, 0.34) + recoil * (0.14 if index == 0 else -0.11)

	if _eye != null:
		_eye.position = _hips.transform * (_head.transform * (Vector2(121.0, 7.0) * ATLAS_RESCALE))
		_eye.self_modulate.a = 0.56 + 0.42 * maxf(swipe, windup)
		_eye.scale = Vector2.ONE * (0.38 + windup * 0.32 + swipe * 0.14)

	_update_tendrils(delta)
	_tick_dust(delta)
	_trap_time = -1.0
	queue_redraw()
	_effects.queue_redraw()


func _probe_ground(ray_idx: int, local_x: float) -> float:
	if ray_idx >= _foot_rays.size() or not is_inside_tree():
		return 0.0
	var ray: RayCast2D = _foot_rays[ray_idx]
	ray.position = Vector2(local_x, -68.0)
	ray.target_position = Vector2(0.0, 118.0)
	ray.force_raycast_update()
	if not ray.is_colliding():
		return 0.0
	var hit_local: Vector2 = to_local(ray.get_collision_point())
	return clampf(hit_local.y, -28.0, 32.0)


func _solve_2bone_knee(hip: Vector2, ankle: Vector2, l1: float, l2: float, bend_dir: float) -> Vector2:
	var delta_v: Vector2 = ankle - hip
	var min_d: float = absf(l1 - l2) + 2.0
	var max_d: float = (l1 + l2) - 2.0
	var d: float = clampf(delta_v.length(), min_d, max_d)
	var dir: Vector2 = delta_v.normalized() if d > 0.001 else Vector2.DOWN
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var angle_a: float = acos(cos_a)
	var perp: Vector2 = Vector2(-dir.y, dir.x) * bend_dir
	return hip + (dir * cos_a + perp * sin(angle_a)) * l1


func _update_tendrils(delta: float) -> void:
	if _tendrils.is_empty():
		return
	var anchor_bases: Array[Vector2] = [
		_hips.position + Vector2(-24.0, -78.0),
		_hips.position + Vector2(-32.0, -52.0),
		_hips.position + Vector2(-20.0, -30.0),
	]
	var world_shift: Vector2 = (global_position - _prev_world_pos)
	_prev_world_pos = global_position
	var world_vel: Vector2 = world_shift / maxf(delta, 0.001)
	var gust: Vector2 = Vector2(-55.0 - absf(world_vel.x) * 0.45, 220.0 + sin(_breath * 1.4) * 38.0)
	for t: int in range(TENDRIL_COUNT):
		var pts: Array = _tendrils[t]
		var prev: Array = _tendrils_prev[t]
		pts[0] = anchor_bases[t]
		prev[0] = anchor_bases[t]
		for i: int in range(1, TENDRIL_POINTS):
			var cur: Vector2 = pts[i]
			var vel: Vector2 = (cur - (prev[i] as Vector2)) * 0.80
			prev[i] = cur
			pts[i] = cur + vel + gust * delta * delta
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
		var spread: float = lerpf(-26.0, 18.0, float(i) / 3.0)
		_step_dust.append({
			"pos": foot_local + Vector2(spread * 0.4, -2.0),
			"vel": Vector2(spread * 1.6 - 24.0, -22.0 - float(i) * 8.0),
			"life": 0.42,
			"max": 0.42,
			"r": 4.5 + float(i % 2) * 2.2,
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
			d["vel"] = (d["vel"] as Vector2) * 0.92


func reset_pose() -> void:
	position = Vector2.ZERO
	_breath = 0.0
	_stride_blend = 0.0
	_attack_pose = 0.0
	_recoil_pose = 0.0
	_head_gaze_offset = 0.0
	_foot_planted = [false, false]
	_step_dust.clear()
	_prev_world_pos = global_position
	_init_tendrils()
	update_pose(0.016, 0.0, 0.0, 0.0, 0.0, false)


func forearm_start() -> Vector2:
	return _front_arm.to_global(Vector2.DOWN * (218.0 * ATLAS_RESCALE))


func forearm_end() -> Vector2:
	return _front_arm.to_global(Vector2.DOWN * (574.0 * ATLAS_RESCALE))


func show_trap(tint: Color, kind: int, elapsed: float) -> void:
	_trap_tint = tint
	_trap_kind = kind
	_trap_time = elapsed


func _draw() -> void:
	# Shadow tendrils trailing behind the back
	for t: int in range(_tendrils.size()):
		var pts: Array = _tendrils[t]
		var poly: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in pts:
			poly.append(p)
		draw_polyline(poly, Color("#1c2421", 0.85), 4.6 - float(t) * 0.7, true)

	# Articulated 2-Bone Thigh & Knee segments
	for index: int in range(_leg_hips_local.size()):
		var hip: Vector2 = _leg_hips_local[index]
		var knee: Vector2 = _leg_knees_local[index]
		var ankle: Vector2 = _leg_ankles_local[index]
		var col: Color = Color("#202925") if index == 1 else Color("#181f1c")
		var rim: Color = Color("#526057") if index == 1 else Color("#36423b")
		draw_line(hip, knee, col, 24.0 if index == 1 else 18.0, true)
		draw_line(hip + Vector2(6.0, -1.0), knee + Vector2(4.0, -3.0), rim, 3.2, true)
		draw_circle(knee, 10.5 if index == 1 else 8.0, col, true, -1.0, true)
		draw_line(knee, ankle, col, 16.0 if index == 1 else 12.0, true)


func _draw_effects() -> void:
	# Claw glint arcs on attack arm
	if absf(_attack_pose) > 0.12 and _front_arm != null:
		var tip_local: Vector2 = to_local(_front_arm.to_global(Vector2.DOWN * (560.0 * ATLAS_RESCALE)))
		var claw_col: Color = Color("#ffd59c", clampf(absf(_attack_pose), 0.0, 1.0) * 0.52)
		for f: int in range(-1, 2):
			var spread: Vector2 = Vector2(float(f) * 8.0, 14.0)
			_effects.draw_line(tip_local + Vector2(float(f) * 3.0, -4.0), tip_local + spread, claw_col, 2.2, true)

	# Foot-impact dust clouds
	for d: Dictionary in _step_dust:
		var a: float = float(d["life"]) / float(d["max"])
		_effects.draw_circle(d["pos"] as Vector2, float(d["r"]) * (1.3 - a * 0.4), Color(0.68, 0.71, 0.65, a * 0.34), true, -1.0, true)

	if _trap_time < 0.0:
		return
	var fade: float = 1.0 - smoothstep(0.18, 0.72, _trap_time)
	if _trap_kind == 1:
		var snag: Vector2 = Vector2(79.0, -34.0)
		var shoulder: Vector2 = _hips.position + Vector2(13.0, -61.0)
		_effects.draw_line(snag, shoulder, Color("#2c2926"), 7.0, true)
		for link: int in range(8):
			var point: Vector2 = snag.lerp(shoulder, float(link) / 8.0)
			_effects.draw_arc(point, 5.0, 0.0, TAU, 12, Color(_trap_tint, fade), 2.1, true)
	for index: int in range(9):
		var direction: Vector2 = Vector2.from_angle(-0.24 - float(index) * 0.24)
		var drift: Vector2 = direction * _trap_time * float(52 + index * 9)
		var shard: Vector2 = Vector2(55.0, -40.0) + drift + Vector2.DOWN * _trap_time * _trap_time * 55.0
		_effects.draw_line(shard, shard + direction * 9.0 * fade, Color(_trap_tint, fade * 0.72),
			3.0 - float(index % 3) * 0.65, true)
