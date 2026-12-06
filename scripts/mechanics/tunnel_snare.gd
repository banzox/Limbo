class_name TunnelSnare
extends Node2D

const REFUGE: Rect2 = Rect2(902.0, 368.0, 150.0, 46.0)
const STONE: Color = Color("#34453e")
const AMBER: Color = Color("#f0c88b")
const FALL_TIME: float = 0.26

var player: Boy

var _shape: CollisionShape2D
var _elapsed: float = 0.0
var _falling: bool = false
var _closed: bool = false
var _marked: bool = false


func _ready() -> void:
	add_to_group(&"resettable")
	var barrier: StaticBody2D = StaticBody2D.new()
	barrier.collision_mask = 0
	_shape = CollisionShape2D.new()
	var slab: RectangleShape2D = RectangleShape2D.new()
	slab.size = Vector2(26.0, 48.0)
	_shape.shape = slab
	_shape.position = Vector2(-13.0, -24.0)
	_shape.disabled = true
	barrier.add_child(_shape)
	add_child(barrier)


func reset_state() -> void:
	_closed = GameManager.active_checkpoint_pos.x > 1052.0
	_falling = false
	_marked = false
	_elapsed = FALL_TIME if _closed else 0.0
	_shape.set_deferred(&"disabled", not _closed)
	queue_redraw()


func spring_at_contact() -> bool:
	if _closed:
		return true
	if _marked and not _falling and player.global_position.x > 893.0:
		_falling = true
		AudioManager.play_spatial_sfx(&"tunnel_crack", global_position, -1.0)
	return false


func _physics_process(delta: float) -> void:
	if GameManager.state != GameManager.GameState.PLAYING or not is_instance_valid(player):
		return
	if not _marked and REFUGE.has_point(player.global_position) and player.is_crouching():
		_marked = true
		queue_redraw()
	if _falling:
		_elapsed = minf(_elapsed + delta, FALL_TIME)
		if _elapsed >= FALL_TIME:
			_falling = false
			_closed = true
			_shape.set_deferred(&"disabled", false)
		queue_redraw()


func _draw() -> void:
	var fall: float = ease(clampf(_elapsed / FALL_TIME, 0.0, 1.0), 2.2)
	var slab: Vector2 = Vector2(-14.0, lerpf(-53.0, -18.0, fall))
	draw_colored_polygon(PackedVector2Array([
		slab + Vector2(-17, -24), slab + Vector2(9, -27), slab + Vector2(16, -13),
		slab + Vector2(13, 13), slab + Vector2(2, 19), slab + Vector2(-13, 14),
	]), STONE)
	draw_line(slab + Vector2(-15, -13), slab + Vector2(1, 2), Color("#82917d"), 2.1, true)
	draw_line(slab + Vector2(-10, 9), slab + Vector2(3, 7), STONE.darkened(0.26), 2.0, true)
	for index: int in range(4):
		var point: Vector2 = Vector2(26.0 + 16.0 * index, -7.0)
		draw_line(point, point + Vector2(8.0, -1.5), Color(AMBER, 0.62), 2.5, true)
	if _falling:
		for index: int in range(7):
			var grain: Vector2 = slab + Vector2(-21.0 - float(index) * fall * 7.0, 16.0 - sin(float(index)) * 15.0 * fall)
			draw_circle(grain, 1.5 + float(index % 3), Color(AMBER, 0.50 * (1.0 - fall)), true, -1.0, true)
