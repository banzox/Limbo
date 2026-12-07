class_name ReinforcedWall
extends StaticBody2D

## Heavy concrete-rebar barricade shattered by BruteHulk Ram Charge or PossessableCrane Slam Drop.

signal shattered

@export var wall_size: Vector2 = Vector2(42.0, 156.0)
@export var crack_accent: Color = Color("#e39f54")

var is_intact: bool = true

var _collision: CollisionShape2D = null
var _chunks: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"resettable")
	add_to_group(&"reinforced_walls")
	collision_layer = 1
	collision_mask = 0
	z_index = 4
	_rng.seed = hash(name) + 313

	_collision = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = wall_size
	_collision.shape = rect
	_collision.position = Vector2(0.0, -wall_size.y * 0.5)
	add_child(_collision)
	reset_state()


func reset_state() -> void:
	is_intact = true
	_chunks.clear()
	if _collision != null:
		_collision.set_deferred(&"disabled", false)
	queue_redraw()


func shatter(impact_dir: float = 1.0) -> void:
	if not is_intact:
		return
	is_intact = false
	if _collision != null:
		_collision.set_deferred(&"disabled", true)

	_chunks.clear()
	var dir_s: float = 1.0 if impact_dir >= 0.0 else -1.0
	for i: int in range(14):
		var cy: float = lerpf(-wall_size.y * 0.85, -14.0, float(i) / 13.0)
		_chunks.append({
			"pos": Vector2(_rng.randf_range(-wall_size.x * 0.3, wall_size.x * 0.3), cy),
			"vel": Vector2(dir_s * _rng.randf_range(90.0, 290.0), _rng.randf_range(-240.0, -45.0)),
			"sz": _rng.randf_range(5.0, 11.0),
			"life": 1.15,
		})

	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"wall_smash", global_position + Vector2(0.0, -wall_size.y * 0.5), 0.0, _rng.randf_range(0.92, 1.08))
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.42, 0.32)
	shattered.emit()
	queue_redraw()


func _process(delta: float) -> void:
	if _chunks.is_empty():
		return
	for i: int in range(_chunks.size() - 1, -1, -1):
		var ch: Dictionary = _chunks[i]
		ch["life"] = float(ch["life"]) - delta
		if float(ch["life"]) <= 0.0:
			_chunks.remove_at(i)
		else:
			ch["vel"] = (ch["vel"] as Vector2) + Vector2(0.0, 780.0) * delta
			ch["pos"] = (ch["pos"] as Vector2) + (ch["vel"] as Vector2) * delta
	queue_redraw()


func _draw() -> void:
	var hw: float = wall_size.x * 0.5
	var h: float = wall_size.y
	if is_intact:
		draw_rect(Rect2(-hw, -h, wall_size.x, h), Color("#151b22"))
		draw_rect(Rect2(-hw, -h, wall_size.x, h), Color("#3b4a58"), false, 2.0)
		# Exposed amber-lit stress cracks hinting weak structural joints
		var crack_pts: PackedVector2Array = PackedVector2Array([
			Vector2(-hw * 0.5, -h * 0.82), Vector2(4.0, -h * 0.58),
			Vector2(-6.0, -h * 0.34), Vector2(hw * 0.55, -h * 0.14),
		])
		draw_polyline(crack_pts, Color(crack_accent, 0.72), 2.4, true)
		for ry: float in [-h * 0.75, -h * 0.50, -h * 0.25]:
			draw_line(Vector2(-hw + 3.0, ry), Vector2(hw - 3.0, ry + 5.0), Color("#2c3844"), 3.0, true)
	else:
		# Broken rubble threshold base + overhead stub
		draw_rect(Rect2(-hw, -12.0, wall_size.x, 12.0), Color("#10151b"))
		draw_rect(Rect2(-hw, -h, wall_size.x, 14.0), Color("#10151b"))

	for ch: Dictionary in _chunks:
		var a: float = clampf(float(ch["life"]) / 1.15, 0.0, 1.0)
		var sz: float = float(ch["sz"])
		var p: Vector2 = ch["pos"] as Vector2
		draw_rect(Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(0.16, 0.21, 0.27, a))
