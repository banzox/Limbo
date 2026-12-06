class_name HollowStalker
extends Node2D

enum Behaviour { PATROL, WARNING, LUNGE, RECOVER }

const PATROL_SPEED: float = 39.0
const CLAW_REACH: float = 36.0
const CLAW_CENTER_Y: float = -19.0
const SHELL: Color = Color("#101819")
const RIM: Color = Color("#43564e")

var target: Boy
var patrol_half_width: float = 35.0
var lunge_speed: float = 240.0
var warning_time: float = 0.47
var lunge_time: float = 0.33
var recover_time: float = 1.15
var eye_color: Color = Color("#9cdaa8")
var behaviour: Behaviour = Behaviour.PATROL
var _home: Vector2
var _direction: float = -1.0
var _motion: float = 0.0
var _clock: float = 0.0
var _step_phase: float = 0.0
var _timer: float = 0.0
var _warning_sound: AudioStreamPlayer2D
var _claw_query: PhysicsShapeQueryParameters2D


func _target_center() -> Vector2:
	return target.global_position + Vector2(0.0, -17.0 if target.is_crouching() else -30.0)


func _ready() -> void:
	add_to_group(&"resettable")
	_home = position
	var claw: RectangleShape2D = RectangleShape2D.new()
	claw.size = Vector2(CLAW_REACH, 24.0)
	_claw_query = PhysicsShapeQueryParameters2D.new()
	_claw_query.shape = claw
	_claw_query.collision_mask = 4
	_warning_sound = AudioStreamPlayer2D.new()
	_warning_sound.stream = AudioManager.get_stream(&"stalker_warning")
	_warning_sound.bus = &"SFX"
	_warning_sound.max_distance = 450.0
	_warning_sound.attenuation = 1.7
	_warning_sound.volume_db = -5.0
	_warning_sound.pitch_scale = lerpf(1.2, 0.87, inverse_lerp(0.47, 0.65, warning_time))
	add_child(_warning_sound)


func reset_state() -> void:
	position = _home
	_motion = 0.0
	_timer = 0.0
	_direction = -1.0
	behaviour = Behaviour.PATROL
	_warning_sound.stop()
	queue_redraw()


func threat() -> float:
	match behaviour:
		Behaviour.WARNING: return 0.76
		Behaviour.LUNGE: return 0.96
		Behaviour.RECOVER: return 0.25
	return 0.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or absf(target.global_position.x - global_position.x) > 780.0:
		return

	_clock += delta
	_timer -= delta
	var offset: Vector2 = target.global_position - global_position
	var desired_speed: float = 0.0
	match behaviour:
		Behaviour.PATROL:
			if position.x <= _home.x - patrol_half_width:
				_direction = 1.0
			elif position.x >= _home.x + patrol_half_width:
				_direction = -1.0
			desired_speed = _direction * PATROL_SPEED
			if _can_sense_target(offset):
				_direction = signf(offset.x) if absf(offset.x) > 1.0 else _direction
				behaviour = Behaviour.WARNING
				_timer = warning_time
				_warning_sound.play()
				desired_speed = 0.0
		Behaviour.WARNING:
			if _timer <= 0.0:
				behaviour = Behaviour.LUNGE
				_timer = lunge_time
		Behaviour.LUNGE:
			desired_speed = _direction * lunge_speed
			if _timer <= 0.0:
				behaviour = Behaviour.RECOVER
				_timer = recover_time
				desired_speed = 0.0
		Behaviour.RECOVER:
			if _timer <= 0.0:
				behaviour = Behaviour.PATROL

	var acceleration: float = 620.0 if behaviour == Behaviour.PATROL else 2000.0
	_motion = move_toward(_motion, desired_speed, delta * acceleration)
	var lane_limit: float = patrol_half_width + 18.0
	position.x = clampf(position.x + _motion * delta, _home.x - lane_limit, _home.x + lane_limit)
	_step_phase = fposmod(_step_phase + absf(_motion) * delta * 0.23, TAU)

	# Detection holds the facing direction for the whole windup and attack.
	if behaviour == Behaviour.LUNGE and target.state != Boy.State.DEAD:
		_strike_target()
	queue_redraw()


func _can_sense_target(offset: Vector2) -> bool:
	if target.state == Boy.State.DEAD or absf(offset.y) > 22.0:
		return false
	var facing_player: bool = offset.x * _direction > 0.0
	var sense_distance: float = 102.0 if facing_player else 55.0
	if target.is_crouching():
		sense_distance = 11.0
	return absf(offset.x) < sense_distance and _has_clear_path(_target_center())


func _has_clear_path(destination: Vector2) -> bool:
	var eye: Vector2 = global_position + Vector2(_direction * 14.0, -26.0)
	if eye.is_equal_approx(destination):
		return true
	var trace: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(eye, destination, 1 | 8)
	trace.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(trace).is_empty()


func _lunge_extension() -> float:
	return sin(clampf(_timer / lunge_time, 0.0, 1.0) * PI) if behaviour == Behaviour.LUNGE else 0.0


func _strike_target() -> void:
	var offset: Vector2 = _target_center() - global_position
	var extension: float = _lunge_extension() * 11.0
	if absf(offset.x) > CLAW_REACH + extension + 12.0 or absf(offset.y - CLAW_CENTER_Y) > 54.0:
		return
	var center: Vector2 = global_position + Vector2((CLAW_REACH * 0.5 + extension) * _direction, CLAW_CENTER_Y)
	_claw_query.transform = Transform2D(0.0, center)
	for hit: Dictionary in get_world_2d().direct_space_state.intersect_shape(_claw_query, 2):
		if hit.get(&"collider") == target and _has_clear_path(_target_center()):
			target.die(&"stalker", Vector2(_direction * 150.0, -65.0))
			return


func _draw() -> void:
	var warning: float = 1.0 - clampf(_timer / warning_time, 0.0, 1.0) if behaviour == Behaviour.WARNING else 0.0
	var attack: float = _lunge_extension()
	if behaviour == Behaviour.WARNING:
		var tell: Color = Color(1.0, 0.72, 0.39, lerpf(0.18, 0.72, warning))
		draw_line(Vector2(_direction * 9.0, -1.0), Vector2(_direction * lerpf(22.0, 47.0, warning), -1.0), tell, 1.7, true)
	var body_y: float = -26.0 + sin(_clock * 3.5) * 1.4 + warning * 5.0
	var body_x: float = attack * 11.0 * _direction
	draw_set_transform(Vector2(body_x, body_y), 0.0, Vector2(_direction, 1.0))
	for index: int in range(4):
		var phase: float = _step_phase + float(index) * PI
		var anchor: Vector2 = Vector2(-14.0 + float(index) * 9.0, 3.0)
		var knee: Vector2 = anchor + Vector2(-10.0 + sin(phase) * 8.0, 8.0 - attack * 5.0)
		var toe: Vector2 = Vector2(anchor.x + (sin(phase) * 13.0) + attack * 15.0, -body_y - maxf(0.0, cos(phase)) * 6.0)
		draw_polyline(PackedVector2Array([anchor, knee, toe]), RIM.darkened(0.45), 5.0, true)
		draw_polyline(PackedVector2Array([anchor, knee, toe, toe + Vector2(4.0, 0.0)]), SHELL, 3.0, true)
	var carapace: PackedVector2Array = PackedVector2Array([
		Vector2(-35, -2), Vector2(-26, -14), Vector2(-5, -17), Vector2(15, -10),
		Vector2(24, -5 - warning * 8), Vector2(34, 1 - warning * 8), Vector2(24, 10),
		Vector2(12, 8), Vector2(-2, 11), Vector2(-17, 7), Vector2(-30, 5),
	])
	draw_colored_polygon(carapace, SHELL)
	draw_polyline(carapace.slice(0, 6), RIM, 1.2, true)
	for index: int in range(3):
		var x: float = -17.0 + index * 9.0
		draw_line(Vector2(x - 4.0, -13.0), Vector2(x + 1.0, -1.0), RIM.darkened(0.37), 1.0, true)
	var eye: Vector2 = Vector2(24.0, -1.0 - warning * 8.0)
	var glow: Color = Color("#ffc886") if warning > 0.0 or attack > 0.0 else eye_color
	draw_circle(eye, 10.0 + warning * 7.0, Color(glow, 0.13 + warning * 0.14), true, -1.0, true)
	draw_line(eye + Vector2(-2.5, 1.0), eye + Vector2(2.5, -1.0), glow, 2.8, true)
