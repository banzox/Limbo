class_name ArcStalker
extends Node2D

## Four-legged articulated IK mechanical hunter for Chapter 2 that stalks metal decks and can be stunned by electricity.

signal stunned_by_overload
signal hunt_started

enum State { DORMANT, STALK, WINDUP, LUNGE, STUNNED }

@export var patrol_min_x: float = 1480.0
@export var patrol_max_x: float = 2120.0
@export var trigger_zone: Rect2 = Rect2(1465.0, 200.0, 660.0, 230.0)
@export var stalk_speed: float = 162.0
@export var lunge_speed: float = 290.0
@export var stun_duration: float = 4.5

var target: Boy = null
var state: State = State.DORMANT

var _spawn_pos: Vector2 = Vector2.ZERO
var _facing: float = -1.0
var _vel_x: float = 0.0
var _clock: float = 0.0
var _gait_phase: float = 0.0
var _stun_timer: float = 0.0
var _body_bob: float = 0.0
var _eye_glow: Sprite2D = null

var _foot_rays: Array[RayCast2D] = []
var _hips: Array[Vector2] = [Vector2(-18, -32), Vector2(-6, -34), Vector2(8, -34), Vector2(20, -32)]
var _knees: Array[Vector2] = []
var _ankles: Array[Vector2] = []
var _planted: Array[bool] = [false, false, false, false]
var _sparks: Array[Dictionary] = []


func _ready() -> void:
	_spawn_pos = position
	add_to_group(&"resettable")
	add_to_group(&"pursuers")
	z_index = 4
	_knees.resize(4)
	_ankles.resize(4)
	for i: int in range(4):
		var ray: RayCast2D = RayCast2D.new()
		ray.collision_mask = 1
		ray.enabled = false
		add_child(ray)
		_foot_rays.append(ray)
	_eye_glow = ProceduralArt.build_additive_glow_sprite(34.0, Color("#8be9ff", 0.72), 64, 2.0)
	add_child(_eye_glow)
	reset_state()


func reset_state() -> void:
	position = _spawn_pos
	state = State.DORMANT
	_facing = -1.0
	_vel_x = 0.0
	_clock = 0.0
	_gait_phase = 0.0
	_stun_timer = 0.0
	_planted = [false, false, false, false]
	_sparks.clear()
	_update_legs(0.016)
	queue_redraw()


func threat() -> float:
	if state == State.STALK and is_instance_valid(target):
		var d: float = absf(target.global_position.x - global_position.x)
		return lerpf(0.38, 0.85, 1.0 - smoothstep(80.0, 360.0, d))
	if state in [State.WINDUP, State.LUNGE]:
		return 1.0
	return 0.0


func get_chase_focus() -> Dictionary:
	if state in [State.STALK, State.WINDUP, State.LUNGE]:
		return {
			"active": true,
			"world_pos": global_position + Vector2(_facing * 12.0, -34.0),
			"threat": threat(),
		}
	return {"active": false}


func stun(duration: float = stun_duration) -> void:
	if state == State.STUNNED:
		return
	state = State.STUNNED
	_stun_timer = duration
	_vel_x = 0.0
	_clock = 0.0
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"electric_zap", global_position, -2.0, 0.85)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.22, 0.28)
	for i: int in range(10):
		_sparks.append({
			"pos": Vector2(lerpf(-20.0, 20.0, float(i) / 9.0), -28.0),
			"vel": Vector2(lerpf(-140.0, 140.0, float(i) / 9.0), -lerpf(80.0, 210.0, float(i % 3) / 2.0)),
			"life": 0.6,
		})
	stunned_by_overload.emit()
	queue_redraw()


func set_active(enabled: bool) -> void:
	# Allows ToggleSwitch overload triggers (invert_targets = true calls set_active(false) when switched ON)
	if not enabled:
		stun()


func _physics_process(delta: float) -> void:
	_tick_sparks(delta)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null or int(gm.get(&"state")) != 1 or not is_instance_valid(target) or int(target.get(&"state")) == 16:
		return

	var am: Node = get_node_or_null("/root/AudioManager")
	_clock += delta
	match state:
		State.DORMANT:
			if trigger_zone.has_point(target.global_position):
				state = State.STALK
				_clock = 0.0
				if am != null:
					am.call(&"play_spatial_sfx", &"stalker_hiss", global_position, -3.5, 0.95)
				hunt_started.emit()
		State.STALK:
			var dx: float = target.global_position.x - global_position.x
			_facing = 1.0 if dx >= 0.0 else -1.0
			if absf(dx) <= 98.0 and absf(target.global_position.y - global_position.y) <= 78.0 and _clock >= 0.45:
				state = State.WINDUP
				_clock = 0.0
				if am != null:
					am.call(&"play_spatial_sfx", &"stalker_hiss", global_position, -2.5, 1.18)
			elif trigger_zone.has_point(target.global_position) or absf(dx) <= 240.0:
				var desired: float = _facing * stalk_speed
				_vel_x = move_toward(_vel_x, desired, 640.0 * delta)
			else:
				_vel_x = move_toward(_vel_x, 0.0, 480.0 * delta)
		State.WINDUP:
			_vel_x = move_toward(_vel_x, -_facing * 40.0, 500.0 * delta)
			if _clock >= 0.46:
				state = State.LUNGE
				_clock = 0.0
				_vel_x = _facing * lunge_speed
				if am != null:
					am.call(&"play_spatial_sfx", &"giant_sweep", global_position, -4.5, 1.45)
		State.LUNGE:
			if absf(target.global_position.x - global_position.x) <= 34.0 and absf((target.global_position.y - 20.0) - (global_position.y - 22.0)) <= 30.0:
				target.die(&"electric", Vector2(_facing * 185.0, -140.0))
			if _clock >= 0.36:
				state = State.STALK
				_clock = 0.0
		State.STUNNED:
			_stun_timer -= delta
			_vel_x = move_toward(_vel_x, 0.0, 600.0 * delta)
			if _stun_timer <= 0.0:
				state = State.STALK
				_clock = 0.0

	global_position.x = clampf(global_position.x + _vel_x * delta, patrol_min_x, patrol_max_x)
	_gait_phase += absf(_vel_x) * delta * 0.055
	_update_legs(delta)
	queue_redraw()


func _update_legs(delta: float) -> void:
	var speed_norm: float = clampf(absf(_vel_x) / stalk_speed, 0.0, 1.4)
	_body_bob = sin(_gait_phase * 2.0) * 3.5 * speed_norm + (sin(Time.get_ticks_msec() * 0.03) * 2.2 if state == State.STUNNED else 0.0)
	var offsets_x: Array[float] = [-38.0, -16.0, 16.0, 38.0]
	var phase_shifts: Array[float] = [0.0, 0.5, 0.25, 0.75]

	for i: int in range(4):
		var loop: float = fposmod(_gait_phase / TAU + phase_shifts[i], 1.0)
		var stance: bool = loop < 0.56
		var stride_x: float = lerpf(18.0, -18.0, loop / 0.56) if stance else lerpf(-18.0, 18.0, (loop - 0.56) / 0.44)
		var lift: float = 0.0 if stance else sin((loop - 0.56) / 0.44 * PI) * 22.0
		var target_x: float = offsets_x[i] + stride_x * minf(1.0, speed_norm)
		var gy: float = _probe_ground(i, target_x)
		var foot_local: Vector2 = Vector2(target_x, gy - lift * minf(1.0, speed_norm))

		if stance and speed_norm > 0.25 and not _planted[i]:
			_planted[i] = true
			if state in [State.STALK, State.LUNGE]:
				var am: Node = get_node_or_null("/root/AudioManager")
				if am != null:
					am.call(&"play_spatial_sfx", &"stalker_step", global_position + foot_local, -9.0, 0.92 + float(i) * 0.07)
				_notify_reactors(global_position + foot_local, 0.35)
		elif not stance:
			_planted[i] = false

		var hip: Vector2 = _hips[i] + Vector2(0.0, _body_bob + (8.0 if state == State.STUNNED else 0.0))
		var bend: float = -1.0 if i < 2 else 1.0
		_hips[i] = _hips[i]
		_knees[i] = _solve_spider_knee(hip, foot_local, 32.0, 34.0, bend)
		_ankles[i] = foot_local

	if _eye_glow != null:
		_eye_glow.position = Vector2(_facing * 18.0, -34.0 + _body_bob + (8.0 if state == State.STUNNED else 0.0))
		_eye_glow.visible = state != State.STUNNED or (int(Time.get_ticks_msec() / 90) % 2 == 0)
		_eye_glow.scale = Vector2.ONE * (0.48 if state == State.WINDUP or state == State.LUNGE else 0.32)


func _probe_ground(idx: int, local_x: float) -> float:
	if idx >= _foot_rays.size() or not is_inside_tree():
		return 0.0
	var ray: RayCast2D = _foot_rays[idx]
	ray.position = Vector2(local_x, -40.0)
	ray.target_position = Vector2(0.0, 62.0)
	ray.force_raycast_update()
	if not ray.is_colliding():
		return 0.0
	return clampf(to_local(ray.get_collision_point()).y, -16.0, 16.0)


func _solve_spider_knee(hip: Vector2, foot: Vector2, l1: float, l2: float, bend_dir: float) -> Vector2:
	var delta_v: Vector2 = foot - hip
	var d: float = clampf(delta_v.length(), absf(l1 - l2) + 2.0, l1 + l2 - 2.0)
	var dir: Vector2 = delta_v.normalized() if d > 0.001 else Vector2.DOWN
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var perp: Vector2 = Vector2(-dir.y, dir.x) * bend_dir
	return hip + (dir * cos_a + perp * sqrt(maxf(0.0, 1.0 - cos_a * cos_a))) * l1


func _notify_reactors(at_pos: Vector2, strength: float) -> void:
	if get_tree() == null:
		return
	for reactor: Node in get_tree().get_nodes_in_group(&"world_reactors"):
		if is_instance_valid(reactor) and reactor.has_method(&"react_to_shockwave"):
			reactor.call(&"react_to_shockwave", at_pos, strength)


func _tick_sparks(delta: float) -> void:
	for i: int in range(_sparks.size() - 1, -1, -1):
		var s: Dictionary = _sparks[i]
		s["life"] = float(s["life"]) - delta
		if float(s["life"]) <= 0.0:
			_sparks.remove_at(i)
		else:
			s["vel"] = (s["vel"] as Vector2) + Vector2(0.0, 620.0) * delta
			s["pos"] = (s["pos"] as Vector2) + (s["vel"] as Vector2) * delta


func _draw() -> void:
	var metal: Color = Color("#13181c")
	var edge: Color = Color("#4d626e")
	var drop_y: float = _body_bob + (8.0 if state == State.STUNNED else 0.0)

	# Four 2-bone articulated IK legs
	for i: int in range(4):
		var hip: Vector2 = _hips[i] + Vector2(0.0, drop_y)
		var knee: Vector2 = _knees[i]
		var foot: Vector2 = _ankles[i]
		var leg_col: Color = metal.lightened(0.05) if i % 2 == 1 else metal.darkened(0.1)
		draw_line(hip, knee, leg_col, 6.2, true)
		draw_line(knee, foot, leg_col, 4.2, true)
		draw_circle(knee, 4.0, edge, true, -1.0, true)

	# Hunched carapace & sensor visor
	var core: Vector2 = Vector2(0.0, -33.0 + drop_y)
	draw_colored_polygon(PackedVector2Array([
		core + Vector2(-24, 6), core + Vector2(-14, -14), core + Vector2(12, -16),
		core + Vector2(24 * _facing + (14.0 if _facing < 0.0 else 0.0), 4), core + Vector2(0, 12),
	]), metal)
	draw_arc(core + Vector2(0, -2), 13.0, PI * 1.1, PI * 1.9, 10, edge, 2.0, true)
	if state != State.STUNNED:
		var eye_pos: Vector2 = core + Vector2(_facing * 17.0, -2.0)
		draw_circle(eye_pos, 3.6, Color("#8be9ff"), true, -1.0, true)

	# Overload stun sparks
	for s: Dictionary in _sparks:
		var a: float = clampf(float(s["life"]) / 0.6, 0.0, 1.0)
		var p: Vector2 = s["pos"] as Vector2
		draw_line(p, p + Vector2(4.0, -7.0), Color("#8be9ff", a), 2.0, true)
