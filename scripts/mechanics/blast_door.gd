class_name BlastDoor
extends Node2D

## Heavy mechanical blast shutter that lowers when triggered so sliding Boy escapes while pursuers slam shut behind.

signal closed_shut
signal opened_up

@export var door_height: float = 128.0
@export var slide_gap: float = 44.0
@export var close_speed: float = 145.0
@export var start_open: bool = true
@export var auto_close_trigger_x: float = 0.0

var closed: bool = false

var _closing: bool = false
var _opening: bool = false
var _drop: float = 0.0
var _door_body: StaticBody2D = null
var _door_col: CollisionShape2D = null


func _ready() -> void:
	add_to_group(&"resettable")
	_door_body = StaticBody2D.new()
	_door_body.collision_layer = 1
	_door_body.collision_mask = 0
	_door_col = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(26.0, door_height)
	_door_col.shape = rect
	_door_body.add_child(_door_col)
	add_child(_door_body)
	reset_state()


func reset_state() -> void:
	closed = not start_open
	_closing = false
	_opening = false
	_drop = door_height if closed else 0.0
	_sync_collider()
	queue_redraw()


func set_active(enabled: bool) -> void:
	if enabled:
		open()
	else:
		trigger_close()


func open() -> void:
	if not closed and not _closing:
		return
	_closing = false
	_opening = true


func trigger_close() -> void:
	if closed or _closing:
		return
	_opening = false
	_closing = true


func _physics_process(delta: float) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and int(gm.get(&"state")) == 1 and auto_close_trigger_x > 0.0 and not closed and not _closing:
		var player: Node2D = gm.get(&"active_player") as Node2D
		if is_instance_valid(player) and player.global_position.x >= auto_close_trigger_x and absf(player.global_position.y - global_position.y) <= 130.0:
			trigger_close()

	if _opening:
		_drop = maxf(0.0, _drop - close_speed * 1.35 * delta)
		_sync_collider()
		queue_redraw()
		if _drop <= 0.5:
			_drop = 0.0
			_opening = false
			closed = false
			opened_up.emit()
		return

	if not _closing:
		return

	_drop = minf(door_height, _drop + close_speed * delta)
	_sync_collider()
	queue_redraw()
	if _drop >= door_height:
		_closing = false
		closed = true
		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null:
			am.call(&"play_spatial_sfx", &"door_slam", global_position, -1.5, 0.92)
		if gm != null:
			gm.call(&"request_camera_shake", 0.24, 0.25)
		closed_shut.emit()


func _sync_collider() -> void:
	if _door_col == null:
		return
	# When _drop == 0 (open), bottom edge stays above head height; at _drop == door_height, bottom reaches floor (y=0).
	var clearance: float = maxf(0.0, door_height - 14.0 - _drop)
	if not _closing and not closed:
		clearance = 76.0
	var bottom_y: float = -clearance
	_door_col.position = Vector2(0.0, bottom_y - door_height * 0.5)


func _draw() -> void:
	var steel: Color = Color("#151c20")
	var edge: Color = Color("#546873")
	var hazard: Color = Color("#d99c52")
	var clearance: float = maxf(0.0, door_height - 14.0 - _drop)
	if not _closing and not closed:
		clearance = 76.0
	var bottom_y: float = -clearance
	var top_y: float = bottom_y - door_height

	# Frame guide tracks
	draw_line(Vector2(-15.0, -door_height - 32.0), Vector2(-15.0, 0.0), steel.darkened(0.25), 4.0, true)
	draw_line(Vector2(15.0, -door_height - 32.0), Vector2(15.0, 0.0), steel.darkened(0.25), 4.0, true)

	# Door slab
	draw_rect(Rect2(-13.0, top_y, 26.0, door_height), steel)
	draw_rect(Rect2(-13.0, bottom_y - 7.0, 26.0, 7.0), hazard if _closing else edge)
	draw_line(Vector2(-12.0, top_y), Vector2(-12.0, bottom_y), edge, 1.8, true)
