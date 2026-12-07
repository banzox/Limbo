class_name CounterweightGate
extends Node2D

const GATE_OFFSET: Vector2 = Vector2(152.0, -158.0)
const LEVER_OFFSET: Vector2 = Vector2(90.0, -188.0)
const STONE_BANK_START: float = 54.0
const GATE_TRAVEL: float = 113.0
const PLATE_TOLERANCE: float = 30.0
const PRESS_TIME: float = 0.33
const REST_SPEED: float = 20.0
const IRON: Color = Color("#263134")
const EMBER: Color = Color("#d7ab6d")

var crate: PushableBox
var deck: StaticBody2D
var intact_floor: CollisionPolygon2D
var split_floor: Array[CollisionPolygon2D] = []
var player: Boy
var latched: bool = false
var release_requested: bool = false
var collapsed: bool = false

var _fall: float = 0.0
var _clock: float = 0.0
var _lever_near: bool = false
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
	shape.size = Vector2(18.0, 222.0)
	collider.shape = shape
	collider.position = Vector2(0.0, -111.0)
	_gate.add_child(collider)
	add_child(_gate)


func reset_state() -> void:
	latched = GameManager.active_checkpoint_pos.x > global_position.x + GATE_OFFSET.x
	release_requested = false
	collapsed = latched
	_press = PRESS_TIME if latched else 0.0
	_lift = GATE_TRAVEL if collapsed else 0.0
	_fall = 1.0 if collapsed else 0.0
	_clock = 0.0
	_lever_near = false
	_gate.position = GATE_OFFSET + Vector2.UP * _lift
	_update_deck()
	queue_redraw()


func spring_at_contact() -> bool:
	if not release_requested or not _on_stone_bank():
		return false
	if not collapsed:
		collapsed = true
		_update_deck()
		AudioManager.play_spatial_sfx(&"bridge_break", deck.global_position + Vector2(0.0, -4.0), 0.0)
	return true


func _on_stone_bank() -> bool:
	var offset: Vector2 = player.global_position - global_position
	return offset.x >= STONE_BANK_START and offset.y <= GATE_OFFSET.y + 2.0


func _physics_process(delta: float) -> void:
	if GameManager.state != GameManager.GameState.PLAYING:
		return
	if not latched and is_instance_valid(crate):
		var offset: Vector2 = crate.global_position - global_position
		var resting: bool = absf(offset.x) < PLATE_TOLERANCE and absf(offset.y + crate.get_half_size().y) < 9.0
		resting = resting and crate.linear_velocity.length_squared() <= REST_SPEED * REST_SPEED
		var previous_press: float = _press
		_press = minf(_press + delta, PRESS_TIME) if resting else 0.0
		if _press >= PRESS_TIME:
			latched = true
			collapsed = deck == null
			AudioManager.play_spatial_sfx(&"gate_latch", global_position, -4.0, 1.22)
		if not is_equal_approx(previous_press, _press):
			queue_redraw()

	if deck != null and latched and not collapsed and is_instance_valid(player):
		var can_reach: bool = _on_stone_bank() and player.is_on_floor() and (
			(player.global_position + Vector2.UP * 28.0).distance_to(global_position + LEVER_OFFSET) <= 34.0
		)
		if can_reach and not release_requested and InputManager.is_grab_just_pressed():
			release_requested = true
			AudioManager.play_spatial_sfx(&"gate_latch", global_position + LEVER_OFFSET, -4.0)
		if can_reach or _lever_near:
			_clock += delta
			_lever_near = can_reach
			queue_redraw()

	if collapsed and _lift < GATE_TRAVEL:
		_lift = move_toward(_lift, GATE_TRAVEL, delta * 240.0)
		_gate.position = GATE_OFFSET + Vector2.UP * _lift
		queue_redraw()
	if collapsed and _fall < 1.0:
		_fall = minf(_fall + delta * 1.85, 1.0)
		_update_deck()
		queue_redraw()


func _update_deck() -> void:
	if deck == null:
		return
	intact_floor.set_deferred(&"disabled", collapsed)
	for shape: CollisionPolygon2D in split_floor:
		shape.set_deferred(&"disabled", not collapsed)
	deck.rotation = _fall * 0.34
	deck.position.y = 400.0 + _fall * _fall * 172.0
	deck.modulate.a = 1.0 - smoothstep(0.50, 1.0, _fall)
	deck.visible = _fall < 1.0


func _draw() -> void:
	var progress: float = _press / PRESS_TIME
	var depression: float = 4.0 * progress
	var charge: Color = EMBER.darkened(0.44).lerp(EMBER.lightened(0.18), progress)
	draw_rect(Rect2(-31.0, -5.0, 62.0, 9.0), IRON)
	draw_line(Vector2(-26, -7 + depression), Vector2(26, -7 + depression), EMBER, 2.2, true)
	for x: float in [-40.0, 40.0]:
		var marker: Vector2 = Vector2(x, -14.0)
		draw_circle(marker, 13.0, Color(charge, 0.18 * progress), true, -1.0, true)
		_draw_symbol(marker, charge)

	# The exposed chain gives the player a visual connection from the plate to the shutter.
	draw_polyline(PackedVector2Array([
		Vector2(-34, -12), Vector2(-44, -26), Vector2(-44, -244),
		Vector2(132, -244), Vector2(152, -261), Vector2(152, -268 - _lift),
	]), Color("#5c6156").lerp(charge, progress * 0.64), 1.8, true)
	draw_circle(Vector2(-44, -244), 8.0, IRON, true, -1.0, true)
	draw_circle(Vector2(152, -261), 9.0, IRON, true, -1.0, true)
	var weight: Vector2 = Vector2(-44.0, -217.0 + _lift * 0.78)
	draw_colored_polygon(PackedVector2Array([
		weight + Vector2(-8.0, -9.0), weight + Vector2(8.0, -9.0),
		weight + Vector2(12.0, -2.0), weight + Vector2(12.0, 9.0),
		weight + Vector2(-12.0, 9.0), weight + Vector2(-12.0, -2.0),
	]), IRON.lightened(0.12))
	draw_line(weight + Vector2(-10.0, 6.0), weight + Vector2(10.0, 6.0), charge, 1.5, true)
	if deck != null:
		_draw_lever(charge)
	var bottom: Vector2 = GATE_OFFSET + Vector2.UP * _lift
	draw_rect(Rect2(bottom - Vector2(14, 222), Vector2(28, 222)), Color("#101c21"))
	for index: int in range(3):
		var x: float = bottom.x - 8.5 + index * 8.5
		draw_line(Vector2(x, bottom.y - 209), Vector2(x, bottom.y - 7), IRON.lightened(0.17), 4.2, true)
	draw_line(bottom + Vector2(-13, -6), bottom + Vector2(13, -6), IRON.lightened(0.32), 3.0, true)
	_draw_symbol(bottom + Vector2(0, -47), EMBER if collapsed else EMBER.darkened(0.45))


func _draw_lever(charge: Color) -> void:
	var panel: Vector2 = Vector2(-77.0, -14.0)
	var tension: float = 1.0 if release_requested else 0.64 if latched else 0.16
	var cable: PackedVector2Array = PackedVector2Array([
		panel, Vector2(-49.0, -55.0), Vector2(-44.0, -244.0),
		Vector2(68.0, -244.0), LEVER_OFFSET + Vector2(0.0, 10.0),
	])
	draw_polyline(cable, Color("#131b1c"), 5.5, true)
	draw_polyline(cable, Color(charge, tension), 1.7, true)
	var support: Vector2 = LEVER_OFFSET + Vector2(0.0, 27.0)
	draw_line(support, LEVER_OFFSET, IRON.darkened(0.30), 9.0, true)
	draw_line(support - Vector2(8.0, 0), support + Vector2(8.0, 0), IRON.lightened(0.20), 3.0, true)
	var glow: float = 0.24 + sin(_clock * 5.4) * 0.08 if _lever_near else 0.10
	draw_circle(LEVER_OFFSET, 18.0, Color(charge, glow), true, -1.0, true)
	if _lever_near and latched and not release_requested:
		draw_arc(LEVER_OFFSET, 21.0 + sin(_clock * 6.0) * 2.5, 0.0, TAU, 24, Color(EMBER.lightened(0.25), 0.62), 1.6, true)
	draw_circle(LEVER_OFFSET, 9.0, IRON.lightened(0.25), true, -1.0, true)
	var grip: Vector2 = LEVER_OFFSET + Vector2(13.0, 6.0) if release_requested else LEVER_OFFSET + Vector2(-12.0, -13.0)
	draw_line(LEVER_OFFSET, grip, charge, 4.0, true)
	draw_circle(grip, 4.5, charge.lightened(0.22), true, -1.0, true)


func _draw_symbol(center: Vector2, color: Color) -> void:
	draw_polyline(PackedVector2Array([
		center + Vector2(0, -5), center + Vector2(5, 0), center + Vector2(0, 5),
		center + Vector2(-5, 0), center + Vector2(0, -5),
	]), color, 1.5, true)
