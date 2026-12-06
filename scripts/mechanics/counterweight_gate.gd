class_name CounterweightGate
extends Node2D

const GATE_OFFSET: Vector2 = Vector2(152.0, -158.0)
const GATE_TRAVEL: float = 113.0
const PLATE_TOLERANCE: float = 30.0
const PRESS_TIME: float = 0.16
const IRON: Color = Color("#263134")
const EMBER: Color = Color("#d7ab6d")

var crate: PushableBox
var latched: bool = false
var _press: float = 0.0
var _lift: float = 0.0
var _gate: AnimatableBody2D


func _ready() -> void:
	add_to_group(&"resettable")
	_gate = AnimatableBody2D.new()
	_gate.collision_layer = 1
	_gate.collision_mask = 0
	_gate.position = GATE_OFFSET
	var collider: CollisionShape2D = CollisionShape2D.new()
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(18.0, 110.0)
	collider.shape = shape
	collider.position = Vector2(0.0, -55.0)
	_gate.add_child(collider)
	add_child(_gate)


func reset_state() -> void:
	latched = GameManager.active_checkpoint_pos.x > global_position.x + GATE_OFFSET.x
	_press = PRESS_TIME if latched else 0.0
	_lift = GATE_TRAVEL if latched else 0.0
	_gate.position = GATE_OFFSET + Vector2.UP * _lift
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not latched and is_instance_valid(crate):
		var offset: Vector2 = crate.global_position - global_position
		if absf(offset.x) < PLATE_TOLERANCE and absf(offset.y + crate.get_half_size().y) < 9.0:
			_press = minf(_press + delta, PRESS_TIME)
		else:
			_press = maxf(0.0, _press - delta * 2.0)
		if _press >= PRESS_TIME:
			latched = true
			AudioManager.play_sfx(&"grab", 0.03, -3.0, 0.60)
			GameManager.request_camera_shake(0.16, 0.28)
		queue_redraw()

	if latched and _lift < GATE_TRAVEL:
		_lift = move_toward(_lift, GATE_TRAVEL, delta * 240.0)
		_gate.position = GATE_OFFSET + Vector2.UP * _lift
		queue_redraw()


func _draw() -> void:
	var depression: float = 4.0 * _press / PRESS_TIME
	draw_rect(Rect2(-31.0, -5.0, 62.0, 9.0), IRON)
	draw_line(Vector2(-26, -7 + depression), Vector2(26, -7 + depression), EMBER, 2.2, true)
	_draw_symbol(Vector2(-40, -14), EMBER)
	_draw_symbol(Vector2(40, -14), EMBER)

	# The exposed chain gives the player a visual connection from the plate to the shutter.
	draw_polyline(PackedVector2Array([
		Vector2(-34, -12), Vector2(-44, -26), Vector2(-44, -244),
		Vector2(132, -244), Vector2(152, -261), Vector2(152, -268 - _lift),
	]), Color("#5c6156"), 1.8, true)
	draw_circle(Vector2(-44, -244), 8.0, IRON, true, -1.0, true)
	draw_circle(Vector2(152, -261), 9.0, IRON, true, -1.0, true)
	var bottom: Vector2 = GATE_OFFSET + Vector2.UP * _lift
	draw_rect(Rect2(bottom - Vector2(14, 145), Vector2(28, 143)), Color("#101c21"))
	for index: int in range(3):
		var x: float = bottom.x - 8.5 + index * 8.5
		draw_line(Vector2(x, bottom.y - 133), Vector2(x, bottom.y - 7), IRON.lightened(0.17), 4.2, true)
	draw_line(bottom + Vector2(-13, -6), bottom + Vector2(13, -6), IRON.lightened(0.32), 3.0, true)
	_draw_symbol(bottom + Vector2(0, -47), EMBER if latched else EMBER.darkened(0.45))


func _draw_symbol(center: Vector2, color: Color) -> void:
	draw_polyline(PackedVector2Array([
		center + Vector2(0, -5), center + Vector2(5, 0), center + Vector2(0, 5),
		center + Vector2(-5, 0), center + Vector2(0, -5),
	]), color, 1.5, true)
