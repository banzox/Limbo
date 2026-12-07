class_name ArcStalker
extends CharacterBody2D

## Physics-driven 6-legged IK cyber-arachnid predator with stealth vision cone, sound investigation, parkour leaps, and trap stuns.

signal stunned_by_overload
signal hunt_started
signal emp_emitted

enum State { DORMANT, PATROL, INVESTIGATE, STALK, WINDUP, POUNCE, STUNNED, POSSESSED, BERSERK }

const GRAVITY: float = 1380.0
const LEG_COUNT: int = 6

@export var patrol_min_x: float = 1480.0
@export var patrol_max_x: float = 2120.0
@export var roam_min_x: float = -200.0
@export var roam_max_x: float = 10000.0
@export var trigger_zone: Rect2 = Rect2(1465.0, 200.0, 660.0, 230.0)
@export var patrol_speed: float = 82.0
@export var stalk_speed: float = 195.0
@export var possessed_speed: float = 275.0
@export var pounce_vx: float = 315.0
@export var pounce_vy: float = -345.0
@export var vision_range: float = 380.0
@export var hearing_range: float = 420.0
@export var stun_duration: float = 4.5
@export var max_stability: float = 8.0
@export var accent_color: Color = Color("#8be9ff")

var target: Boy = null
var state: State = State.DORMANT

var _spawn_pos: Vector2 = Vector2.ZERO
var _facing: float = -1.0
var _patrol_dir: float = -1.0
var _clock: float = 0.0
var _lost_sight_timer: float = 0.0
var _investigate_timer: float = 0.0
var _investigate_pos: Vector2 = Vector2.ZERO
var _last_seen_pos: Vector2 = Vector2.ZERO
var _gait_phase: float = 0.0
var _stun_timer: float = 0.0
var _body_bob: float = 0.0
var _mandible_snap: float = 0.0
var _beam_angle: float = PI
var _was_on_floor: bool = true
var _stability: float = 8.0
var _berserk_timer: float = 0.0
var _emp_cooldown: float = 0.0
var _emp_wave: float = 0.0
var _possessor: Node2D = null

var _eye_glow: Sprite2D = null
var _foot_rays: Array[RayCast2D] = []
var _nav_wall_ray: RayCast2D = null
var _nav_edge_ray: RayCast2D = null
var _crush_area: Area2D = null

var _hips: Array[Vector2] = [
	Vector2(-24, -28), Vector2(-20, -30), Vector2(-2, -32),
	Vector2(2, -32), Vector2(18, -30), Vector2(22, -28),
]
var _knees: Array[Vector2] = []
var _ankles: Array[Vector2] = []
var _planted: Array[bool] = [false, false, false, false, false, false]
var _sparks: Array[Dictionary] = []


func _ready() -> void:
	_spawn_pos = position
	collision_layer = 256
	collision_mask = 1
	floor_max_angle = deg_to_rad(52.0)
	add_to_group(&"resettable")
	add_to_group(&"pursuers")
	add_to_group(&"possessable_hosts")
	add_to_group(&"sound_listeners")
	z_index = 4

	_knees.resize(LEG_COUNT)
	_ankles.resize(LEG_COUNT)
	for _i: int in range(LEG_COUNT):
		var ray: RayCast2D = RayCast2D.new()
		ray.collision_mask = 1
		ray.enabled = false
		add_child(ray)
		_foot_rays.append(ray)

	_nav_wall_ray = RayCast2D.new()
	_nav_wall_ray.collision_mask = 1 | 8
	_nav_wall_ray.enabled = false
	add_child(_nav_wall_ray)

	_nav_edge_ray = RayCast2D.new()
	_nav_edge_ray.collision_mask = 1
	_nav_edge_ray.enabled = false
	add_child(_nav_edge_ray)

	_crush_area = Area2D.new()
	_crush_area.collision_layer = 0
	_crush_area.collision_mask = 8
	_crush_area.monitoring = true
	_crush_area.monitorable = false
	var crush_col: CollisionShape2D = CollisionShape2D.new()
	var crush_shape: RectangleShape2D = RectangleShape2D.new()
	crush_shape.size = Vector2(50.0, 26.0)
	crush_col.shape = crush_shape
	crush_col.position = Vector2(0.0, -44.0)
	_crush_area.add_child(crush_col)
	add_child(_crush_area)

	_eye_glow = ProceduralArt.build_additive_glow_sprite(34.0, Color(accent_color, 0.72), 64, 2.0)
	add_child(_eye_glow)
	reset_state()


func reset_state() -> void:
	position = _spawn_pos
	velocity = Vector2.ZERO
	state = State.DORMANT
	_facing = -1.0
	_patrol_dir = -1.0
	_clock = 0.0
	_lost_sight_timer = 0.0
	_investigate_timer = 0.0
	_gait_phase = 0.0
	_stun_timer = 0.0
	_mandible_snap = 0.0
	_beam_angle = PI
	_was_on_floor = true
	_stability = max_stability
	_berserk_timer = 0.0
	_emp_cooldown = 0.0
	_emp_wave = 0.0
	_possessor = null
	_planted = [false, false, false, false, false, false]
	_sparks.clear()
	_update_legs(0.016)
	queue_redraw()


func can_be_possessed() -> bool:
	return state != State.POSSESSED and state != State.BERSERK


func get_possess_anchor() -> Vector2:
	return global_position + Vector2(0.0, -34.0)


func on_possessed(boy_node: Node2D) -> void:
	state = State.POSSESSED
	_possessor = boy_node
	_stability = max_stability
	_stun_timer = 0.0
	_emp_cooldown = 0.0
	queue_redraw()


func on_ejected(forced_berserk: bool) -> void:
	_possessor = null
	if forced_berserk:
		state = State.BERSERK
		_berserk_timer = 3.5
		_clock = 0.0
	else:
		stun(1.2)
	queue_redraw()


func trigger_emp_pulse() -> void:
	if _emp_cooldown > 0.0:
		return
	_emp_cooldown = 0.85
	_emp_wave = 1.0
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"emp_pulse", global_position, -1.0, 1.0)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.24, 0.24)
	if get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group(&"emp_receivers"):
			if is_instance_valid(node) and node is Node2D:
				if (node as Node2D).global_position.distance_to(global_position) <= 250.0 and node.has_method(&"trigger_emp"):
					node.call(&"trigger_emp")
		for node: Node in get_tree().get_nodes_in_group(&"pursuers"):
			if is_instance_valid(node) and node != self and node is Node2D:
				if (node as Node2D).global_position.distance_to(global_position) <= 220.0 and node.has_method(&"stun"):
					node.call(&"stun", 4.5)
	emp_emitted.emit()
	queue_redraw()


func is_stalking() -> bool:
	return state in [State.STALK, State.WINDUP, State.POUNCE]


func is_stunned() -> bool:
	return state == State.STUNNED


func threat() -> float:
	if state in [State.WINDUP, State.POUNCE]:
		return 1.0
	if state == State.STALK and is_instance_valid(target):
		var d: float = absf(target.global_position.x - global_position.x)
		return lerpf(0.42, 0.88, 1.0 - smoothstep(85.0, 380.0, d))
	if state == State.INVESTIGATE:
		return 0.28
	return 0.0


func get_chase_focus() -> Dictionary:
	if state in [State.STALK, State.WINDUP, State.POUNCE]:
		return {
			"active": true,
			"world_pos": global_position + Vector2(_facing * 12.0, -34.0),
			"threat": threat(),
		}
	return {"active": false}


func on_sound_heard(world_pos: Vector2, loudness: float) -> void:
	if state in [State.STUNNED, State.WINDUP, State.POUNCE] or loudness < 0.45:
		return
	var dist: float = global_position.distance_to(world_pos)
	if dist > hearing_range * clampf(loudness, 0.5, 1.3):
		return
	_investigate_pos = world_pos
	if state == State.DORMANT or state == State.PATROL:
		state = State.INVESTIGATE
		_investigate_timer = 2.4
		_clock = 0.0
	elif state == State.INVESTIGATE:
		_investigate_timer = 2.4


func stun(duration: float = stun_duration) -> void:
	if state == State.STUNNED or state == State.POSSESSED:
		return
	state = State.STUNNED
	_stun_timer = duration
	velocity.x = 0.0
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
	if not enabled:
		stun()


func _physics_process(delta: float) -> void:
	_tick_sparks(delta)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null or int(gm.get(&"state")) != 1 or not is_instance_valid(target) or int(target.get(&"state")) == 16:
		return

	var am: Node = get_node_or_null("/root/AudioManager")
	_clock += delta
	_emp_cooldown = maxf(0.0, _emp_cooldown - delta)
	_emp_wave = maxf(0.0, _emp_wave - delta * 2.2)

	# External hazard / crushing crate checks
	if state != State.STUNNED and state != State.POSSESSED:
		_check_external_stuns()

	var dx: float = target.global_position.x - global_position.x
	var dy: float = target.global_position.y - global_position.y
	var can_see: bool = _can_see_target()

	match state:
		State.DORMANT:
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			if trigger_zone.has_point(target.global_position) or can_see:
				_enter_stalk(am)
			elif absf(dx) <= vision_range + 180.0 and absf(dy) <= 160.0:
				state = State.PATROL
				_clock = 0.0

		State.PATROL:
			if trigger_zone.has_point(target.global_position) or can_see:
				_enter_stalk(am)
			else:
				if global_position.x <= patrol_min_x + 10.0:
					_patrol_dir = 1.0
				elif global_position.x >= patrol_max_x - 10.0:
					_patrol_dir = -1.0
				_facing = _patrol_dir
				velocity.x = move_toward(velocity.x, _patrol_dir * patrol_speed, 460.0 * delta)
				_try_parkour_jump(false, dx, dy)

		State.INVESTIGATE:
			if can_see:
				_enter_stalk(am)
			else:
				var inv_dx: float = _investigate_pos.x - global_position.x
				if absf(inv_dx) > 22.0 and _investigate_timer > 1.2:
					_facing = signf(inv_dx)
					velocity.x = move_toward(velocity.x, _facing * patrol_speed * 1.35, 520.0 * delta)
					_try_parkour_jump(false, inv_dx, _investigate_pos.y - global_position.y)
				else:
					velocity.x = move_toward(velocity.x, 0.0, 560.0 * delta)
				_investigate_timer -= delta
				if _investigate_timer <= 0.0:
					state = State.PATROL
					_clock = 0.0

		State.STALK:
			_facing = 1.0 if dx >= 0.0 else -1.0
			if can_see:
				_lost_sight_timer = 0.0
				_last_seen_pos = target.global_position
			else:
				_lost_sight_timer += delta

			if _lost_sight_timer >= 2.2 and not trigger_zone.has_point(target.global_position):
				state = State.INVESTIGATE
				_investigate_pos = _last_seen_pos
				_investigate_timer = 2.0
				_clock = 0.0
			elif absf(dx) <= 104.0 and absf(dy) <= 78.0 and _clock >= 0.42 and is_on_floor() and _has_line_of_sight():
				state = State.WINDUP
				_clock = 0.0
				if am != null:
					am.call(&"play_spatial_sfx", &"stalker_hiss", global_position, -2.5, 1.18)
			else:
				var target_vx: float = _facing * stalk_speed
				if global_position.x <= patrol_min_x and _facing < 0.0:
					target_vx = 0.0
				elif global_position.x >= patrol_max_x and _facing > 0.0:
					target_vx = 0.0
				velocity.x = move_toward(velocity.x, target_vx, 720.0 * delta)
				_try_parkour_jump(true, dx, dy)
				if absf(velocity.x) > 85.0:
					_notify_reactors(global_position + Vector2(_facing * 26.0, -24.0), 1.0)

		State.WINDUP:
			velocity.x = move_toward(velocity.x, -_facing * 45.0, 540.0 * delta)
			_mandible_snap = clampf(_clock / 0.42, 0.0, 1.0)
			if _clock >= 0.42:
				state = State.POUNCE
				_clock = 0.0
				velocity = Vector2(_facing * pounce_vx, pounce_vy)
				if am != null:
					am.call(&"play_spatial_sfx", &"pounce_leap", global_position, -3.5, 1.12)

		State.POUNCE:
			_mandible_snap = 1.0
			if absf(target.global_position.x - global_position.x) <= 36.0 and absf((target.global_position.y - 20.0) - (global_position.y - 22.0)) <= 32.0:
				if target.has_method(&"die"):
					target.die(&"electric", Vector2(_facing * 185.0, -145.0))
			if (is_on_floor() and _clock >= 0.14) or _clock >= 0.65:
				state = State.STALK
				_clock = 0.0
				_mandible_snap = 0.0
				_notify_reactors(global_position, 0.90)
				if gm != null:
					gm.call(&"request_camera_shake", 0.14, 0.18)

		State.STUNNED:
			_stun_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 650.0 * delta)
			if _stun_timer <= 0.0:
				state = State.STALK if can_see else State.PATROL
				_clock = 0.0

		State.POSSESSED:
			_stability -= delta
			if _stability <= 0.0 and is_instance_valid(_possessor):
				_possessor.call(&"eject_from_host", true)
				return
			var im: Node = get_node_or_null("/root/InputManager")
			var move_v: Vector2 = im.call(&"get_move_vector") as Vector2 if im != null else Vector2.ZERO
			if absf(move_v.x) > 0.1:
				_facing = signf(move_v.x)
				velocity.x = move_toward(velocity.x, _facing * possessed_speed, 1100.0 * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
			if im != null and bool(im.call(&"is_jump_just_pressed")) and is_on_floor():
				velocity.y = -530.0
				if am != null:
					am.call(&"play_spatial_sfx", &"pounce_leap", global_position, -3.5, 1.18)
			if im != null and bool(im.call(&"is_grab_just_pressed")):
				trigger_emp_pulse()

		State.BERSERK:
			_berserk_timer -= delta
			if _berserk_timer <= 0.0:
				state = State.PATROL
				_clock = 0.0
			else:
				_facing = 1.0 if dx >= 0.0 else -1.0
				velocity.x = move_toward(velocity.x, _facing * stalk_speed * 1.35, 920.0 * delta)
				_try_parkour_jump(true, dx, dy)
				if absf(dx) <= 38.0 and absf(dy) <= 44.0 and target.has_method(&"die"):
					target.die(&"electric", Vector2(_facing * 200.0, -155.0))

	if not is_on_floor():
		velocity.y = minf(840.0, velocity.y + GRAVITY * delta)
	elif velocity.y > 0.0:
		velocity.y = 0.0

	_was_on_floor = is_on_floor()
	move_and_slide()
	var min_b: float = roam_min_x if state in [State.POSSESSED, State.BERSERK] else patrol_min_x
	var max_b: float = roam_max_x if state in [State.POSSESSED, State.BERSERK] else patrol_max_x
	if global_position.x < min_b:
		global_position.x = min_b
		velocity.x = maxf(0.0, velocity.x)
	elif global_position.x > max_b:
		global_position.x = max_b
		velocity.x = minf(0.0, velocity.x)

	if not _was_on_floor and is_on_floor() and state != State.POUNCE:
		_notify_reactors(global_position, 0.50)

	_mandible_snap = lerpf(_mandible_snap, 0.0 if state not in [State.WINDUP, State.POUNCE] else 1.0, 1.0 - exp(-12.0 * delta))
	var target_beam: float = 0.0 if _facing > 0.0 else PI
	if state == State.INVESTIGATE:
		target_beam += sin(Time.get_ticks_msec() * 0.004) * 0.42
	elif state == State.STALK and is_instance_valid(target):
		target_beam = (target.global_position - (global_position + Vector2(_facing * 20.0, -32.0))).angle()
	_beam_angle = lerp_angle(_beam_angle, target_beam, 1.0 - exp(-8.0 * delta))

	_gait_phase += absf(velocity.x) * delta * 0.062
	_update_legs(delta)
	queue_redraw()


func _enter_stalk(am: Node) -> void:
	state = State.STALK
	_clock = 0.0
	_lost_sight_timer = 0.0
	_last_seen_pos = target.global_position
	if am != null:
		am.call(&"play_spatial_sfx", &"stalker_hiss", global_position, -3.5, 0.96)
	hunt_started.emit()


func _can_see_target() -> bool:
	if not is_instance_valid(target):
		return false
	if target.has_method(&"is_invulnerable") and bool(target.call(&"is_invulnerable")):
		return false
	if target.has_method(&"is_hidden_in_cover") and bool(target.call(&"is_hidden_in_cover")):
		return false
	if global_position.distance_to(target.global_position) > vision_range:
		return false
	return _has_line_of_sight()


func _has_line_of_sight() -> bool:
	if not is_instance_valid(target) or get_world_2d() == null:
		return false
	var from: Vector2 = global_position + Vector2(_facing * 18.0, -32.0)
	var to: Vector2 = target.global_position + Vector2(0.0, -24.0)
	var trace: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to, 1 | 8)
	return get_world_2d().direct_space_state.intersect_ray(trace).is_empty()


func _try_parkour_jump(aggressive: bool, dx: float, dy: float) -> void:
	if not is_on_floor() or not is_inside_tree():
		return
	var wall_hit: bool = is_on_wall()
	if _nav_wall_ray != null:
		_nav_wall_ray.position = Vector2(_facing * 24.0, -18.0)
		_nav_wall_ray.target_position = Vector2(_facing * 32.0, 0.0)
		_nav_wall_ray.force_raycast_update()
		wall_hit = wall_hit or _nav_wall_ray.is_colliding()

	var pit_ahead: bool = false
	if _nav_edge_ray != null and absf(velocity.x) > 30.0:
		_nav_edge_ray.position = Vector2(_facing * 38.0, -8.0)
		_nav_edge_ray.target_position = Vector2(0.0, 44.0)
		_nav_edge_ray.force_raycast_update()
		pit_ahead = not _nav_edge_ray.is_colliding()

	var target_high: bool = aggressive and dy < -52.0 and absf(dx) < 185.0 and absf(dx) > 24.0
	if wall_hit or pit_ahead or target_high:
		velocity.y = -465.0


func _check_external_stuns() -> void:
	if get_tree() == null:
		return
	for node: Node in get_tree().get_nodes_in_group(&"electric_hazards"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		if node.has_method(&"is_live") and bool(node.call(&"is_live")):
			var h_pos: Vector2 = (node as Node2D).global_position
			var h_len: float = float(node.get(&"hazard_length")) * 0.55
			if absf(global_position.x - h_pos.x) <= maxf(26.0, h_len) and absf(global_position.y - h_pos.y) <= 44.0:
				stun()
				return
	if _crush_area != null:
		for body: Node2D in _crush_area.get_overlapping_bodies():
			if body is RigidBody2D and (body as RigidBody2D).linear_velocity.y > 95.0:
				stun()
				return


func _update_legs(_delta: float) -> void:
	var airborne: bool = not is_on_floor()
	var speed_norm: float = clampf(absf(velocity.x) / stalk_speed, 0.0, 1.4)
	_body_bob = sin(_gait_phase * 2.0) * 3.8 * speed_norm * (0.2 if airborne else 1.0)
	if state == State.STUNNED:
		_body_bob = 9.0 + sin(Time.get_ticks_msec() * 0.03) * 2.2
	elif state == State.WINDUP:
		_body_bob = 7.0

	var offsets_x: Array[float] = [-38.0, -34.0, -8.0, 8.0, 34.0, 38.0]
	var phase_shifts: Array[float] = [0.0, 0.5, 0.33, 0.83, 0.16, 0.66]

	for i: int in range(LEG_COUNT):
		var loop: float = fposmod(_gait_phase / TAU + phase_shifts[i], 1.0)
		var stance: bool = loop < 0.55 and not airborne
		var stride_x: float = lerpf(16.0, -16.0, loop / 0.55) if loop < 0.55 else lerpf(-16.0, 16.0, (loop - 0.55) / 0.45)
		var lift: float = 0.0 if stance else sin((loop - 0.55) / 0.45 * PI) * 21.0
		var target_x: float = offsets_x[i] + stride_x * minf(1.0, speed_norm)
		var gy: float = -12.0 if airborne else _probe_ground(i, target_x)
		var foot_local: Vector2 = Vector2(target_x, gy - lift * minf(1.0, speed_norm))

		if stance and speed_norm > 0.22 and not _planted[i] and lift < 1.5:
			_planted[i] = true
			if state in [State.STALK, State.INVESTIGATE, State.PATROL]:
				var am: Node = get_node_or_null("/root/AudioManager")
				if am != null:
					am.call(&"play_spatial_sfx", &"stalker_step", global_position + foot_local, -11.0 if state == State.PATROL else -8.5, 0.90 + float(i) * 0.05)
				if state == State.STALK:
					_notify_reactors(global_position + foot_local, 0.35)
		elif not stance:
			_planted[i] = false

		var hip: Vector2 = _hips[i] + Vector2(0.0, _body_bob)
		var bend: float = -1.0 if i < 3 else 1.0
		_knees[i] = _solve_spider_knee(hip, foot_local, 28.0, 32.0, bend)
		_ankles[i] = foot_local

	if _eye_glow != null:
		_eye_glow.position = Vector2(_facing * 20.0, -34.0 + _body_bob)
		_eye_glow.visible = state != State.STUNNED or (int(Time.get_ticks_msec() / 90) % 2 == 0)
		_eye_glow.scale = Vector2.ONE * (0.50 if state in [State.WINDUP, State.POUNCE] else 0.34)
		_eye_glow.modulate = Color("#5ceeff") if state == State.POSSESSED else (Color("#ff4646") if state == State.BERSERK else Color.WHITE)


func _probe_ground(idx: int, local_x: float) -> float:
	if idx >= _foot_rays.size() or not is_inside_tree():
		return 0.0
	var ray: RayCast2D = _foot_rays[idx]
	ray.position = Vector2(local_x, -38.0)
	ray.target_position = Vector2(0.0, 58.0)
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
	var metal: Color = Color("#11171b")
	var far_metal: Color = Color("#090d10")
	var edge: Color = Color("#4d626e")
	var core: Vector2 = Vector2(0.0, -32.0 + _body_bob)

	# Translucent Volumetric Vision Cone (zero PointLight2D cost)
	if state in [State.PATROL, State.INVESTIGATE, State.STALK, State.WINDUP]:
		var cone_len: float = 230.0 if state == State.PATROL else 300.0
		var half_fov: float = 0.22 if state in [State.STALK, State.WINDUP] else 0.30
		var cone_col: Color = Color("#ffb35c", 0.11) if state == State.INVESTIGATE else (
			Color("#ffffff", 0.15) if state == State.WINDUP else Color(accent_color, 0.10 if state == State.PATROL else 0.14)
		)
		var origin: Vector2 = core + Vector2(_facing * 20.0, -2.0)
		var p1: Vector2 = origin + Vector2.from_angle(_beam_angle - half_fov) * cone_len
		var p2: Vector2 = origin + Vector2.from_angle(_beam_angle + half_fov) * cone_len
		draw_colored_polygon(PackedVector2Array([origin, p1, p2]), cone_col)

	# Far 3 legs (even indices)
	for i: int in [0, 2, 4]:
		var hip: Vector2 = _hips[i] + Vector2(0.0, _body_bob)
		draw_line(hip, _knees[i], far_metal, 5.5, true)
		draw_line(_knees[i], _ankles[i], far_metal, 3.6, true)

	# Rear segmented abdomen + Armored thorax
	var abd: Vector2 = core + Vector2(-_facing * 24.0, -2.0)
	draw_colored_polygon(PackedVector2Array([
		abd + Vector2(-13.0 * _facing, 6.0), abd + Vector2(-8.0 * _facing, -11.0),
		abd + Vector2(11.0 * _facing, -13.0), abd + Vector2(12.0 * _facing, 7.0),
	]), metal.darkened(0.15))
	draw_circle(abd + Vector2(0, -3), 4.0, Color(accent_color, 0.25 if state == State.STUNNED else 0.65), true, -1.0, true)

	draw_colored_polygon(PackedVector2Array([
		core + Vector2(-16.0 * _facing, 7.0), core + Vector2(-12.0 * _facing, -14.0),
		core + Vector2(12.0 * _facing, -16.0), core + Vector2(22.0 * _facing, 3.0),
		core + Vector2(2.0 * _facing, 11.0),
	]), metal)
	draw_arc(core + Vector2(0, -3), 13.0, PI * 1.1, PI * 1.9, 10, edge, 2.0, true)

	# Articulated Mandibles
	var jaw_spread: float = 0.22 + _mandible_snap * 0.45
	var m_root: Vector2 = core + Vector2(_facing * 18.0, 2.0)
	for s_sign: float in [-1.0, 1.0]:
		var fang: Vector2 = m_root + Vector2(_facing * 11.0, s_sign * (3.0 + jaw_spread * 7.0))
		draw_line(m_root, fang, edge, 2.5, true)

	if state != State.STUNNED:
		var eye_pos: Vector2 = core + Vector2(_facing * 18.0, -3.0)
		draw_circle(eye_pos, 3.8, accent_color, true, -1.0, true)
		draw_circle(eye_pos - Vector2(_facing * 6.0, -5.0), 2.1, accent_color.lightened(0.3), true, -1.0, true)

	# Near 3 legs (odd indices) with rim highlight & claw tips
	for i: int in [1, 3, 5]:
		var hip: Vector2 = _hips[i] + Vector2(0.0, _body_bob)
		draw_line(hip, _knees[i], metal, 6.4, true)
		draw_line(_knees[i], _ankles[i], metal, 4.4, true)
		draw_circle(_knees[i], 4.2, edge, true, -1.0, true)

	# Overload stun sparks
	for s: Dictionary in _sparks:
		var a: float = clampf(float(s["life"]) / 0.6, 0.0, 1.0)
		var p: Vector2 = s["pos"] as Vector2
		draw_line(p, p + Vector2(4.0, -7.0), Color(accent_color, a), 2.0, true)

	if _emp_wave > 0.0:
		var r: float = (1.0 - _emp_wave) * 240.0
		draw_arc(Vector2(0.0, -28.0), r, 0.0, TAU, 36, Color(0.36, 0.92, 1.0, _emp_wave * 0.85), 3.0, true)

	if state == State.POSSESSED:
		var ratio: float = clampf(_stability / max_stability, 0.0, 1.0)
		draw_arc(Vector2(0.0, -68.0), 14.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color("#62f2ff", 0.92), 2.6, true)
