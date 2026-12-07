class_name BasinSluice
extends Node2D

## A flooded valve and its linked grate. Art uses ordinary canvas draws in both graphics profiles.

const GRATE_TOP: Vector2 = Vector2(105.0, -238.0)
const GRATE_SIZE: Vector2 = Vector2(22.0, 202.0)
const TRAVEL: float = 204.0
const OPEN_TIME: float = 0.78
const REACH: float = 58.0
const REAR_TOP: Vector2 = Vector2(-105.0, -62.0)
const REAR_TRAVEL: float = 120.0
const REAR_SECONDS: float = 0.30
const STEEL: Color = Color("#20353a")
const SIGNAL_LOW: Color = Color("#69858a")
const SIGNAL_HIGH: Color = Color("#baf4df")

var player: Boy
var latched: bool = false
var _lift: float = 0.0
var _clock: float = 0.0
var _near_valve: bool = false
var _gate: AnimatableBody2D
var _shape: CollisionShape2D
var _rear: AnimatableBody2D
var _rear_drop: float = 0.0


func _ready() -> void:
	add_to_group(&"resettable")
	_gate = AnimatableBody2D.new()
	_gate.name = "Grate"
	_gate.collision_layer = 1
	_gate.collision_mask = 0
	_gate.position = GRATE_TOP
	_shape = CollisionShape2D.new()
	_shape.name = "CollisionShape2D"
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = GRATE_SIZE
	_shape.shape = rectangle
	_shape.position.y = GRATE_SIZE.y * 0.5
	_gate.add_child(_shape)
	add_child(_gate)

	_rear = AnimatableBody2D.new()
	_rear.name = "RearGrate"
	_rear.collision_layer = 1
	_rear.collision_mask = 0
	var rear_shape: CollisionShape2D = CollisionShape2D.new()
	var rear_rectangle: RectangleShape2D = RectangleShape2D.new()
	rear_rectangle.size = Vector2(18.0, 135.0)
	rear_shape.shape = rear_rectangle
	rear_shape.position.y = 67.5
	_rear.add_child(rear_shape)
	_rear.position = REAR_TOP + Vector2.UP * REAR_TRAVEL
	add_child(_rear)


func reset_state() -> void:
	latched = GameManager.active_checkpoint_id == "cp_spikes"
	_lift = TRAVEL if latched else 0.0
	_near_valve = false
	_clock = 0.0
	_rear_drop = REAR_TRAVEL if latched else 0.0
	_update_grate()


func spring_at_contact() -> bool:
	return latched and _rear_drop >= REAR_TRAVEL


func _physics_process(delta: float) -> void:
	if GameManager.state != GameManager.GameState.PLAYING or not is_instance_valid(player):
		return
	if latched:
		if _rear_drop < REAR_TRAVEL:
			_rear_drop = move_toward(_rear_drop, REAR_TRAVEL, REAR_TRAVEL * delta / REAR_SECONDS)
			if _rear_drop >= REAR_TRAVEL:
				AudioManager.play_spatial_sfx(&"sluice_release", global_position + REAR_TOP, -3.0, 0.70)
			_update_grate()
		elif _lift < TRAVEL:
			_lift = move_toward(_lift, TRAVEL, TRAVEL * delta / OPEN_TIME)
			_update_grate()
		return
	var can_reach: bool = player.state == Boy.State.SWIM_DIVE and (
		player.global_position.x >= global_position.x - 40.0
		and (player.global_position + Vector2.UP * 28.0).distance_to(global_position) <= REACH
	)
	if can_reach and InputManager.is_grab_just_pressed():
		latched = true
		_near_valve = false
		AudioManager.play_spatial_sfx(&"gate_latch", global_position, -5.0, 1.18)
		AudioManager.play_spatial_sfx(&"bubble", global_position, -4.0)
		queue_redraw()
		return
	if can_reach or _near_valve:
		_clock += delta
		_near_valve = can_reach
		queue_redraw()


func _update_grate() -> void:
	_gate.position = GRATE_TOP + Vector2.UP * _lift
	_rear.position = REAR_TOP + Vector2.UP * (REAR_TRAVEL - _rear_drop)
	var clear_path: bool = latched and _lift >= TRAVEL
	if _shape.disabled != clear_path:
		_shape.set_deferred(&"disabled", clear_path)
	queue_redraw()


func _draw() -> void:
	var progress: float = _lift / TRAVEL
	var cue: Color = SIGNAL_LOW.lerp(SIGNAL_HIGH, 0.44 + sin(_clock * 5.5) * 0.18) if _near_valve else SIGNAL_LOW
	if latched:
		cue = SIGNAL_LOW.lerp(SIGNAL_HIGH, 0.44 + progress * 0.56)

	var pipe: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -8.0), Vector2(0.0, -35.0), Vector2(19.0, -62.0),
		Vector2(65.0, -62.0), Vector2(86.0, -97.0), Vector2(86.0, -212.0),
		GRATE_TOP + Vector2(-6.0, 14.0),
	])
	draw_polyline(pipe, STEEL, 7.0, true)
	draw_polyline(pipe, cue, 1.8, true)
	for index: int in range(1, pipe.size() - 1):
		draw_circle(pipe[index], 3.0, cue, true, -1.0, true)

	draw_circle(Vector2.ZERO, 20.0, Color(cue, 0.13 if _near_valve or latched else 0.065), true, -1.0, true)
	if _near_valve and not latched:
		draw_arc(Vector2.ZERO, 23.0 + sin(_clock * 6.0) * 2.5, 0.0, TAU, 28, Color(SIGNAL_HIGH, 0.55), 1.6, true)
	draw_circle(Vector2.ZERO, 13.5, STEEL, true, -1.0, true)
	draw_arc(Vector2.ZERO, 11.1, 0.0, TAU, 24, cue, 2.2, true)
	for spoke: int in range(3):
		var direction: Vector2 = Vector2.from_angle(spoke * TAU / 3.0 + progress * PI * 0.76)
		draw_line(direction * 2.5, direction * 10.5, cue, 1.9, true)
	draw_circle(Vector2.ZERO, 3.6, cue, true, -1.0, true)

	draw_polyline(PackedVector2Array([
		Vector2(-11, -5), Vector2(-35, -23), Vector2(-56, -23),
		Vector2(-85, -54), REAR_TOP + Vector2(0, -6),
	]), cue, 2.4, true)
	var rear_top: Vector2 = REAR_TOP + Vector2.UP * (REAR_TRAVEL - _rear_drop)
	for index: int in range(3):
		var x: float = (index - 1) * 6.0
		draw_line(rear_top + Vector2(x, 0), rear_top + Vector2(x, 135), STEEL.lightened(0.18), 3.6, true)
	for y: float in [4.0, 50.0, 93.0, 132.0]:
		draw_line(rear_top + Vector2(-9, y), rear_top + Vector2(9, y), cue.darkened(0.30), 3.4, true)

	var top: Vector2 = GRATE_TOP + Vector2.UP * _lift
	for index: int in range(3):
		var x: float = (index - 1) * 8.0
		draw_line(top + Vector2(x, 0.0), top + Vector2(x, GRATE_SIZE.y), STEEL.lightened(0.15), 5.2, true)
	for y: float in [5.0, 76.0, 146.0, 197.0]:
		draw_line(top + Vector2(-12.0, y), top + Vector2(12.0, y), STEEL.lightened(0.26), 5.0, true)
	draw_circle(top + Vector2(0.0, 73.0), 3.1, cue, true, -1.0, true)
