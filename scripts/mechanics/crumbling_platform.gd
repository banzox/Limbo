class_name CrumblingPlatform
extends StaticBody2D

## Hazard bridge span that shudders and collapses briefly after Boy or a pursuer steps onto it.

signal collapsed_down

@export var platform_size: Vector2 = Vector2(128.0, 22.0)
@export var collapse_delay: float = 0.52
@export var surface_type: SurfaceTag.SurfaceType = SurfaceTag.SurfaceType.METAL
@export var tint_color: Color = Color("#1b2328")

var collapsed: bool = false

var _collapsing: bool = false
var _timer: float = 0.0
var _shake_x: float = 0.0
var _col: CollisionShape2D = null
var _sensor: Area2D = null
var _chunks: Array[Dictionary] = []


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group(&"resettable")
	SurfaceTag.set_node_surface(self, surface_type)

	_col = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = platform_size
	_col.shape = rect
	_col.position = Vector2(0.0, platform_size.y * 0.5)
	add_child(_col)

	_sensor = Area2D.new()
	_sensor.collision_layer = 0
	_sensor.collision_mask = 4 | 256
	_sensor.monitoring = true
	_sensor.monitorable = false
	var s_col: CollisionShape2D = CollisionShape2D.new()
	var s_rect: RectangleShape2D = RectangleShape2D.new()
	s_rect.size = Vector2(maxf(24.0, platform_size.x - 10.0), 14.0)
	s_col.shape = s_rect
	s_col.position = Vector2(0.0, -5.0)
	_sensor.add_child(s_col)
	_sensor.body_entered.connect(_on_body_stepped)
	add_child(_sensor)
	reset_state()


func reset_state() -> void:
	collapsed = false
	_collapsing = false
	_timer = 0.0
	_shake_x = 0.0
	_chunks.clear()
	if _col != null:
		_col.set_deferred(&"disabled", false)
	if _sensor != null:
		_sensor.set_deferred(&"monitoring", true)
	queue_redraw()


func _on_body_stepped(body: Node2D) -> void:
	if collapsed or _collapsing:
		return
	if not (body is Boy or body.is_in_group(&"pursuers")):
		return
	_collapsing = true
	_timer = collapse_delay
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"bridge_creak", global_position, -3.5, 1.15)


func _physics_process(delta: float) -> void:
	if _collapsing and not collapsed:
		_timer -= delta
		_shake_x = sin(Time.get_ticks_msec() * 0.06) * 3.2
		queue_redraw()
		if _timer <= 0.0:
			_shatter_platform()
	elif collapsed and not _chunks.is_empty():
		var active: bool = false
		for c: Dictionary in _chunks:
			if float(c["life"]) > 0.0:
				c["life"] = float(c["life"]) - delta
				c["vel"] = (c["vel"] as Vector2) + Vector2(0.0, 960.0) * delta
				c["pos"] = (c["pos"] as Vector2) + (c["vel"] as Vector2) * delta
				c["rot"] = float(c["rot"]) + float(c["spin"]) * delta
				active = true
		if active:
			queue_redraw()


func _shatter_platform() -> void:
	collapsed = true
	_collapsing = false
	_shake_x = 0.0
	if _col != null:
		_col.set_deferred(&"disabled", true)
	if _sensor != null:
		_sensor.set_deferred(&"monitoring", false)
	_chunks.clear()
	for i: int in range(6):
		var frac: float = (float(i) / 5.0) - 0.5
		_chunks.append({
			"pos": Vector2(frac * platform_size.x * 0.85, platform_size.y * 0.5),
			"vel": Vector2(frac * 95.0, 35.0 + float(i % 3) * 28.0),
			"rot": 0.0,
			"spin": frac * 6.5,
			"w": platform_size.x / 6.0,
			"life": 1.1,
		})
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"wood_break", global_position, -2.0, 0.86)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.14, 0.18)
	collapsed_down.emit()
	queue_redraw()


func _draw() -> void:
	var half_w: float = platform_size.x * 0.5
	var rim: Color = tint_color.lightened(0.28)
	if not collapsed:
		var ox: float = _shake_x
		draw_rect(Rect2(-half_w + ox, 0.0, platform_size.x, platform_size.y), tint_color)
		draw_line(Vector2(-half_w + ox, 1.0), Vector2(half_w + ox, 1.0), rim, 2.2, true)
		if _collapsing:
			draw_line(Vector2(-half_w * 0.35 + ox, 0.0), Vector2(-half_w * 0.15 + ox, platform_size.y), Color("#d79c5b", 0.72), 1.6, true)
			draw_line(Vector2(half_w * 0.25 + ox, 0.0), Vector2(half_w * 0.10 + ox, platform_size.y), Color("#d79c5b", 0.72), 1.6, true)
		return

	# Stub anchor brackets left at edges + falling chunks
	draw_rect(Rect2(-half_w, 0.0, 10.0, platform_size.y * 0.75), tint_color.darkened(0.2))
	draw_rect(Rect2(half_w - 10.0, 0.0, 10.0, platform_size.y * 0.75), tint_color.darkened(0.2))
	for c: Dictionary in _chunks:
		var a: float = clampf(float(c["life"]) / 1.1, 0.0, 1.0)
		var p: Vector2 = c["pos"] as Vector2
		var hw: float = float(c["w"]) * 0.48
		var dir: Vector2 = Vector2.from_angle(float(c["rot"])) * hw
		draw_line(p - dir, p + dir, Color(tint_color, a), platform_size.y * 0.7, true)
