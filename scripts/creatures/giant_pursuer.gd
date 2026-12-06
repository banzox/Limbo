class_name GiantPursuer
extends Node2D

enum Phase { DORMANT, REVEAL, PURSUIT, WINDUP, SWING, DISTRACTED, APPROACH_TRAP, PINNED, RETREAT }
enum Trap { TUNNEL, COUNTERWEIGHT, SLUICE }

class Encounter:
	var entry_x: float
	var exit_x: float
	var speed: float
	var route: Curve2D = Curve2D.new()
	var trap: Trap
	var released: Callable

const WINDUP_TIME: float = 0.46
const STRIKE_REACH: float = 106.0
const STRIKE_ORIGIN: Vector2 = Vector2(43.0, -30.0)
const TRAP_TINTS: Array[Color] = [Color("#a4aaa2"), Color("#d4a66e"), Color("#88dae6")]

var target: Boy
var phase: Phase = Phase.DORMANT
var resolved_count: int = 0

var _encounters: Array[Encounter] = []
var _next: int = 0
var _distance: float = 0.0
var _clock: float = 0.0
var _motion_phase: float = 0.0
var _velocity: float = 0.0
var _visual: GiantPursuerVisual
var _warning_played: bool = false


func add_encounter(entry: float, exit: float, speed: float, points: PackedVector2Array,
		trap: Trap, release_condition: Callable) -> void:
	var encounter: Encounter = Encounter.new()
	encounter.entry_x = entry
	encounter.exit_x = exit
	encounter.speed = speed
	encounter.trap = trap
	encounter.released = release_condition
	for point: Vector2 in points:
		encounter.route.add_point(point)
	_encounters.append(encounter)


func _ready() -> void:
	add_to_group(&"resettable")
	reset_state()


func reset_state() -> void:
	_next = 0
	while _next < _encounters.size() and GameManager.active_checkpoint_pos.x >= _encounters[_next].exit_x:
		_next += 1
	resolved_count = 0
	_motion_phase = 0.0
	_velocity = 0.0
	_warning_played = false
	_enter(Phase.DORMANT)


func threat() -> float:
	match phase:
		Phase.REVEAL: return 0.45
		Phase.PURSUIT: return 0.72
		Phase.WINDUP, Phase.SWING: return 1.0
		Phase.DISTRACTED: return 0.5
		Phase.APPROACH_TRAP: return 0.58
		Phase.PINNED: return 0.42
		Phase.RETREAT: return 0.18
	return 0.0


func get_phase_name() -> StringName:
	return StringName(Phase.keys()[phase])


func distract(sound_position: Vector2) -> bool:
	if phase != Phase.PURSUIT and phase != Phase.WINDUP:
		return false
	if global_position.distance_to(sound_position) > 540.0:
		return false
	_enter(Phase.DISTRACTED)
	return true


func _physics_process(delta: float) -> void:
	if GameManager.state != GameManager.GameState.PLAYING or not is_instance_valid(target):
		return
	if phase == Phase.DORMANT:
		_start_next()
		return

	var encounter: Encounter = _encounters[_next]
	if phase < Phase.APPROACH_TRAP and (target.global_position.x >= encounter.exit_x or bool(encounter.released.call())):
		_enter(Phase.APPROACH_TRAP)
		resolved_count += 1

	_clock += delta
	var motion: float = 0.0
	match phase:
		Phase.REVEAL:
			if _clock >= 0.38:
				_enter(Phase.PURSUIT)
		Phase.PURSUIT:
			motion = encounter.speed
			if _clock >= 0.24 and _can_reach_target(STRIKE_REACH + 30.0):
				_enter(Phase.WINDUP)
		Phase.WINDUP:
			if _clock >= WINDUP_TIME:
				_enter(Phase.SWING)
		Phase.SWING:
			motion = encounter.speed * 0.80
			if _can_reach_target(STRIKE_REACH):
				target.die(&"giant", Vector2(175.0, -75.0))
			if _clock >= 0.24:
				_enter(Phase.PURSUIT)
		Phase.DISTRACTED:
			if _clock >= maxf(0.75, 2.1 - _next * 0.55):
				_enter(Phase.PURSUIT)
		Phase.APPROACH_TRAP:
			motion = maxf(245.0, encounter.speed * 1.55)
		Phase.PINNED:
			if _clock >= 0.72:
				_enter(Phase.RETREAT)
		Phase.RETREAT:
			motion = -220.0
			modulate.a = 1.0 - smoothstep(0.36, 1.15, _clock)
			if _clock >= 1.15:
				_next += 1
				_warning_played = false
				_enter(Phase.DORMANT)
				return

	_velocity = move_toward(_velocity, motion, 870.0 * delta)
	var route_length: float = encounter.route.get_baked_length()
	var next_distance: float = clampf(_distance + _velocity * delta, 0.0, route_length)
	var distance_moved: float = absf(next_distance - _distance)
	_distance = next_distance
	global_position = encounter.route.sample_baked(_distance)
	if phase == Phase.APPROACH_TRAP and _distance >= route_length:
		_velocity = 0.0
		_enter(Phase.PINNED)
		AudioManager.play_spatial_sfx(&"land_heavy", global_position, -2.0, 0.56)
		GameManager.request_camera_shake(0.25, 0.34)
	var previous_step: int = floori(_motion_phase / PI)
	_motion_phase += distance_moved / 39.0
	if floori(_motion_phase / PI) != previous_step and phase == Phase.PURSUIT:
		AudioManager.play_spatial_sfx(&"land_heavy", global_position, -9.0, 0.64)

	var attack: float = 0.0
	if phase == Phase.WINDUP:
		attack = -clampf(_clock / WINDUP_TIME, 0.0, 1.0)
	elif phase == Phase.SWING:
		attack = 1.0 - smoothstep(0.0, 0.24, _clock)
	var pinned: float = 1.0 - smoothstep(0.18, 0.76, _clock) if phase == Phase.PINNED else 0.0
	if phase == Phase.DISTRACTED:
		pinned = 0.35 + 0.12 * sin(_clock * 4.0)
	_visual.update_pose(delta, _motion_phase, distance_moved / maxf(delta, 0.001), attack, pinned, phase == Phase.RETREAT)
	if phase == Phase.PINNED:
		_visual.show_trap(TRAP_TINTS[encounter.trap], encounter.trap == Trap.COUNTERWEIGHT, _clock)


func _start_next() -> void:
	var player_x: float = target.global_position.x
	while _next < _encounters.size() and player_x >= _encounters[_next].exit_x:
		_next += 1
		_warning_played = false
	if _next >= _encounters.size():
		return
	var encounter: Encounter = _encounters[_next]
	if not _warning_played and player_x >= encounter.entry_x - 150.0:
		_warning_played = true
		AudioManager.play_spatial_sfx(&"colossus_roar", encounter.route.sample_baked(0.0), -11.0, 0.48)
	if player_x < encounter.entry_x:
		return
	if bool(encounter.released.call()):
		_next += 1
		_warning_played = false
		return
	_distance = 0.0
	_motion_phase = 0.0
	_velocity = 0.0
	if _visual == null:
		_visual = GiantPursuerVisual.new()
		add_child(_visual)
	global_position = encounter.route.sample_baked(0.0)
	_enter(Phase.REVEAL)
	AudioManager.play_spatial_sfx(&"colossus_roar", global_position, 0.0, 0.62)
	GameManager.request_camera_shake(0.19, 0.32)


func _enter(next_phase: Phase) -> void:
	phase = next_phase
	_clock = 0.0
	visible = phase != Phase.DORMANT
	modulate.a = 1.0
	if phase == Phase.WINDUP:
		AudioManager.play_spatial_sfx(&"colossus_roar", global_position, -3.5, 0.82)


func _can_reach_target(reach: float) -> bool:
	if target.state == Boy.State.DEAD:
		return false
	var local: Vector2 = target.global_position - global_position
	if local.x < -19.0 or local.x > reach or local.y < -55.0 or local.y > 26.0:
		return false
	var start: Vector2 = global_position + STRIKE_ORIGIN
	var player_center: Vector2 = target.global_position + Vector2.UP * (16.0 if target.is_crouching() else 31.0)
	var trace: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(start, player_center, 1)
	trace.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(trace).is_empty()
