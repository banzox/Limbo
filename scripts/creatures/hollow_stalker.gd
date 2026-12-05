class_name HollowStalker
extends Node2D

enum Behaviour { PATROL, WARNING, LUNGE, RECOVER }

const PATROL_SPEED: float = 39.0
const LUNGE_TIME: float = 0.33
const RECOVER_TIME: float = 1.15
const SHELL: Color = Color("#101819")
const RIM: Color = Color("#43564e")

var target: Boy
var patrol_half_width: float = 35.0
var lunge_speed: float = 240.0
var warning_time: float = 0.47
var eye_color: Color = Color("#9cdaa8")
var behaviour: Behaviour = Behaviour.PATROL
var _home: Vector2
var _direction: float = -1.0
var _motion: float = 0.0
var _clock: float = 0.0
var _step_phase: float = 0.0
var _timer: float = 0.0
var _warning_sound: AudioStreamPlayer2D


func _ready() -> void:
	add_to_group(&"resettable")
	_home = position
	_warning_sound = AudioStreamPlayer2D.new()
	_warning_sound.stream = AudioManager.get_stream(&"stalker_warning")
	_warning_sound.bus = &"SFX"
	_warning_sound.max_distance = 450.0
	_warning_sound.attenuation = 1.7
	_warning_sound.volume_db = -9.0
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
				_timer = LUNGE_TIME
		Behaviour.LUNGE:
			desired_speed = _direction * lunge_speed
			if _timer <= 0.0:
				behaviour = Behaviour.RECOVER
				_timer = RECOVER_TIME
				desired_speed = 0.0
		Behaviour.RECOVER:
			if _timer <= 0.0:
				behaviour = Behaviour.PATROL

	_motion = move_toward(_motion, desired_speed, delta * (2000.0 if behaviour == Behaviour.LUNGE else 620.0))
	var lane_limit: float = patrol_half_width + 18.0
	position.x = clampf(position.x + _motion * delta, _home.x - lane_limit, _home.x + lane_limit)
	_step_phase = fposmod(_step_phase + absf(_motion) * delta * 0.23, TAU)

	# The claws are dangerous only on the forward stroke. The anticipation and recovery are safe.
	if behaviour == Behaviour.LUNGE and target.state != Boy.State.DEAD:
		offset = target.global_position - global_position
		var reach: float = offset.x * _direction
		if reach > -10.0 and reach < 36.0 and offset.y > -29.0 and offset.y < 22.0:
			target.die(&"stalker", Vector2(_direction * 150.0, -65.0))
	queue_redraw()


func _can_sense_target(offset: Vector2) -> bool:
	if target.state == Boy.State.DEAD or absf(offset.y) > 22.0:
		return false
	if target.is_crouching():
		return absf(offset.x) < 11.0
	var facing_player: bool = offset.x * _direction > 0.0
	return absf(offset.x) < (102.0 if facing_player else 55.0)


func _draw() -> void:
	var warning: float = 1.0 - clampf(_timer / warning_time, 0.0, 1.0) if behaviour == Behaviour.WARNING else 0.0
	var attack: float = sin(clampf(_timer / LUNGE_TIME, 0.0, 1.0) * PI) if behaviour == Behaviour.LUNGE else 0.0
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
