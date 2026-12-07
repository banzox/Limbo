class_name GiantPursuer
extends Node2D

signal encounter_started(trap: Trap)
signal trap_triggered(trap: Trap)
signal encounter_resolved(trap: Trap)
signal step_shockwave(world_pos: Vector2, strength: float)
signal near_miss_dodged(world_pos: Vector2)

enum Phase { DORMANT, WARNING, PURSUIT, WINDUP, SWING, PINNED, RETREAT }
enum Trap { TUNNEL, COUNTERWEIGHT, SLUICE }

class Encounter:
	var trap: Trap
	var entry: Rect2
	var speed: float
	var route: Curve2D = Curve2D.new()
	var ready_to_start: Callable
	var spring_trap: Callable

const WARNING_TIME: float = 1.0
const WINDUP_TIME: float = 0.68
const SWING_TIME: float = 0.34
const TRAP_TINTS: Array[Color] = [Color("#c6bda5"), Color("#d5a36d"), Color("#8edee6")]
const FOOTSTEPS: Array[StringName] = [&"land_heavy", &"bridge_creak", &"splash"]

var target: Boy
var phase: Phase = Phase.DORMANT
var resolved_count: int = 0

var _encounters: Array[Encounter] = []
var _next: int = 0
var _distance: float = 0.0
var _clock: float = 0.0
var _motion_phase: float = 0.0
var _velocity: float = 0.0
var _swing_struck: bool = false
var _airborne: bool = false
var _visual: GiantPursuerVisual


func add_encounter(trap: Trap, entry: Rect2, speed: float, points: PackedVector2Array,
		ready_to_start: Callable, spring_trap: Callable) -> void:
	var encounter: Encounter = Encounter.new()
	encounter.trap = trap
	encounter.entry = entry
	encounter.speed = speed
	encounter.ready_to_start = ready_to_start
	encounter.spring_trap = spring_trap
	for point: Vector2 in points:
		encounter.route.add_point(point)
	_encounters.append(encounter)


func _ready() -> void:
	add_to_group(&"resettable")
	add_to_group(&"pursuers")
	reset_state()


func reset_state() -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	var cp_id: String = String(gm.get(&"active_checkpoint_id")) if gm != null else ""
	match cp_id:
		"cp_ruins", "cp_bridge": _next = 1
		"cp_chasm", "cp_bank": _next = 2
		"cp_spikes": _next = 3
		_: _next = 0
	resolved_count = 0
	_distance = 0.0
	_motion_phase = 0.0
	_velocity = 0.0
	_swing_struck = false
	_airborne = false
	if _visual != null:
		_visual.reset_pose()
	_enter(Phase.DORMANT)


func threat() -> float:
	match phase:
		Phase.WARNING: return lerpf(0.20, 0.62, _clock / WARNING_TIME)
		Phase.PURSUIT:
			return lerpf(0.51, 0.85, 1.0 - smoothstep(95.0, 315.0, global_position.distance_to(target.global_position)))
		Phase.WINDUP, Phase.SWING: return 1.0
		Phase.PINNED: return lerpf(0.66, 0.24, clampf(_clock, 0.0, 1.0))
		Phase.RETREAT: return 0.14
	return 0.0


func get_chase_focus() -> Dictionary:
	if phase in [Phase.WARNING, Phase.PURSUIT, Phase.WINDUP, Phase.SWING]:
		return {
			"active": true,
			"world_pos": global_position + Vector2(20.0, -54.0),
			"threat": threat(),
		}
	return {"active": false}


func get_phase_name() -> StringName:
	return StringName(Phase.keys()[phase])


func _physics_process(delta: float) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null or int(gm.get(&"state")) != 1 or not is_instance_valid(target) or int(target.get(&"state")) == 16:
		return
	if phase == Phase.DORMANT:
		_start_next()
		return
	var encounter: Encounter = _encounters[_next]
	_clock += delta

	var motion: float = 0.0
	match phase:
		Phase.WARNING:
			_visual.modulate.a = smoothstep(0.10, 0.71, _clock)
			queue_redraw()
			if _clock >= WARNING_TIME:
				_enter(Phase.PURSUIT)
		Phase.PURSUIT:
			# Subtle rubber-banding keeps chases dramatic without violating trap distances
			var gap_x: float = target.global_position.x - global_position.x
			var pace_scale: float = 1.0
			if gap_x > 240.0:
				pace_scale = lerpf(1.0, 1.15, clampf((gap_x - 240.0) / 140.0, 0.0, 1.0))
			elif gap_x < 90.0:
				pace_scale = 0.94
			motion = encounter.speed * pace_scale
			if _clock >= 0.28 and _can_wind_up():
				_enter(Phase.WINDUP)
				motion = 0.0
		Phase.WINDUP:
			if _clock >= WINDUP_TIME:
				_swing_struck = false
				_enter(Phase.SWING)
		Phase.SWING:
			motion = encounter.speed * 0.52
			if _clock >= SWING_TIME:
				if not _swing_struck and int(target.get(&"state")) != 16 and global_position.distance_to(target.global_position) <= 108.0:
					near_miss_dodged.emit(target.global_position)
					var am_nm: Node = get_node_or_null("/root/AudioManager")
					if am_nm != null:
						am_nm.call(&"play_sfx", &"near_miss", 0.08, -4.0)
					if gm != null:
						gm.call(&"request_camera_shake", 0.22, 0.20)
				_enter(Phase.PURSUIT)
		Phase.PINNED:
			if _clock >= 0.92:
				_enter(Phase.RETREAT)
		Phase.RETREAT:
			motion = -200.0
			modulate.a = 1.0 - smoothstep(0.57, 1.42, _clock)
			if _clock >= 1.42:
				_next += 1
				_enter(Phase.DORMANT)
				encounter_resolved.emit(encounter.trap)
				return

	_velocity = move_toward(_velocity, motion, 970.0 * delta)
	var route_length: float = encounter.route.get_baked_length()
	var next_distance: float = clampf(_distance + _velocity * delta, 0.0, route_length)
	var distance_moved: float = absf(next_distance - _distance)
	_distance = next_distance
	var sampled_pos: Vector2 = encounter.route.sample_baked(_distance)
	var was_airborne: bool = _airborne
	_airborne = false
	if encounter.trap == Trap.TUNNEL and sampled_pos.x > 668.0 and sampled_pos.x < 774.0 and phase == Phase.PURSUIT:
		var t_leap: float = clampf((sampled_pos.x - 668.0) / 106.0, 0.0, 1.0)
		sampled_pos.y = lerpf(398.0, 397.0, t_leap) - sin(t_leap * PI) * 58.0
		_airborne = t_leap > 0.08 and t_leap < 0.92
	if was_airborne and not _airborne and phase == Phase.PURSUIT:
		_broadcast_shockwave(sampled_pos, 0.85)
		if gm != null:
			gm.call(&"request_camera_shake", 0.16, 0.22)
	global_position = sampled_pos

	if phase in [Phase.PURSUIT, Phase.WINDUP, Phase.SWING] and _distance >= route_length:
		if bool(encounter.spring_trap.call()):
			_enter(Phase.PINNED)
			_velocity = 0.0
			resolved_count += 1
			trap_triggered.emit(encounter.trap)
			_broadcast_shockwave(global_position, 1.0)
			if gm != null:
				gm.call(&"request_camera_shake", 0.28, 0.36)

	var previous_step: int = floori(_motion_phase / PI)
	_motion_phase += distance_moved / 32.0
	if floori(_motion_phase / PI) != previous_step and phase == Phase.PURSUIT:
		var am_step: Node = get_node_or_null("/root/AudioManager")
		if am_step != null:
			am_step.call(&"play_spatial_sfx", FOOTSTEPS[encounter.trap], global_position, -8.0, 0.68)
		if gm != null:
			gm.call(&"request_camera_shake", 0.09, 0.20)
		_broadcast_shockwave(global_position, 0.55)

	var attack: float = 0.0
	if phase == Phase.WINDUP:
		attack = -smoothstep(0.0, WINDUP_TIME * 0.77, _clock)
	elif phase == Phase.SWING:
		attack = sin(PI * clampf((_clock + 0.035) / (SWING_TIME + 0.035), 0.0, 1.0))
	var pinned: float = 0.92 if phase == Phase.PINNED else 0.0
	_visual.update_pose(delta, _motion_phase, distance_moved / maxf(delta, 0.001), attack,
		pinned, phase == Phase.RETREAT, target.global_position, _airborne)
	if encounter.trap == Trap.COUNTERWEIGHT:
		if phase == Phase.PINNED:
			_visual.position.y = 83.0 * smoothstep(0.12, 0.64, _clock)
		elif phase == Phase.RETREAT:
			_visual.position.y = 83.0 + 38.0 * smoothstep(0.0, 1.42, _clock)
	if phase == Phase.PINNED:
		_visual.show_trap(TRAP_TINTS[encounter.trap], encounter.trap, _clock)
	if phase == Phase.SWING and _clock >= 0.075 and _clock <= 0.24:
		_check_arm_contact()


func _on_visual_foot_impact(world_pos: Vector2, _foot_side: int) -> void:
	if phase != Phase.PURSUIT:
		return
	_broadcast_shockwave(world_pos, 0.42)


func _broadcast_shockwave(at_pos: Vector2, strength: float) -> void:
	step_shockwave.emit(at_pos, strength)
	if get_tree() == null:
		return
	for reactor: Node in get_tree().get_nodes_in_group(&"world_reactors"):
		if is_instance_valid(reactor) and reactor.has_method(&"react_to_shockwave"):
			reactor.call(&"react_to_shockwave", at_pos, strength)


func _start_next() -> void:
	if _next >= _encounters.size():
		return
	var encounter: Encounter = _encounters[_next]
	if not encounter.entry.has_point(target.global_position) or not bool(encounter.ready_to_start.call()):
		return
	if _visual == null:
		_visual = GiantPursuerVisual.new()
		_visual.foot_impact.connect(_on_visual_foot_impact)
		add_child(_visual)
	_visual.reset_pose()
	_visual.modulate.a = 0.0
	global_position = encounter.route.sample_baked(0.0)
	_distance = 0.0
	_motion_phase = 0.0
	_velocity = 0.0
	_enter(Phase.WARNING)
	var am_start: Node = get_node_or_null("/root/AudioManager")
	if am_start != null:
		am_start.call(&"play_spatial_sfx", FOOTSTEPS[encounter.trap], global_position, -2.0, 0.57)
		am_start.call(&"play_spatial_sfx", &"colossus_roar", global_position, -5.0, 0.62)
	var gm_start: Node = get_node_or_null("/root/GameManager")
	if gm_start != null:
		gm_start.call(&"request_camera_shake", 0.18, 0.38)
	_broadcast_shockwave(global_position, 0.72)
	encounter_started.emit(encounter.trap)


func _enter(next_phase: Phase) -> void:
	phase = next_phase
	_clock = 0.0
	visible = phase != Phase.DORMANT
	modulate.a = 1.0
	queue_redraw()
	var am_enter: Node = get_node_or_null("/root/AudioManager")
	if am_enter != null:
		if phase == Phase.WINDUP:
			am_enter.call(&"play_spatial_sfx", &"colossus_roar", global_position, -3.5, 0.82)
		elif phase == Phase.SWING:
			am_enter.call(&"play_spatial_sfx", &"giant_sweep", global_position, -4.0)


func _can_wind_up() -> bool:
	var offset: Vector2 = target.global_position - global_position
	if offset.x < -9.0 or offset.x > 137.0 or absf(offset.y) > 59.0:
		return false
	return _clear_to_player(global_position + Vector2(39.0, -31.0), target.global_position + Vector2.UP * 25.0)


func _check_arm_contact() -> void:
	var arm: Vector2 = _visual.forearm_start()
	var fist: Vector2 = _visual.forearm_end()
	var torso_height: float = 30.0 if target.is_crouching() else 56.0
	for height: float in [8.0, torso_height * 0.55, torso_height - 5.0]:
		var point: Vector2 = target.global_position + Vector2.UP * height
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(point, arm, fist)
		if nearest.distance_squared_to(point) <= 19.0 * 19.0 and _clear_to_player(arm, point):
			_swing_struck = true
			target.die(&"giant", Vector2(175.0, -75.0))
			return


func _clear_to_player(from: Vector2, to: Vector2) -> bool:
	var trace: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to, 1)
	trace.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(trace).is_empty()


func _draw() -> void:
	if phase != Phase.WARNING:
		return
	var pulse: float = sin(PI * clampf(_clock / WARNING_TIME, 0.0, 1.0))
	var tint: Color = Color(TRAP_TINTS[_encounters[_next].trap], 0.46 * pulse)
	for i: int in range(6):
		var drift: float = float(i) * 26.0 + _clock * 38.0
		var grain: Vector2 = Vector2(drift - 49.0, -absf(sin(float(i) * 1.3)) * (15.0 + _clock * 32.0))
		draw_line(grain, grain + Vector2(2.5, -9.0), tint, 2.0, true)
