class_name StealthAlcove
extends Area2D

## Shadowed architectural recess that conceals crouching Boy from ArcStalker vision cones.

@export var alcove_size: Vector2 = Vector2(92.0, 74.0)

var _concealing: bool = false


func _ready() -> void:
	add_to_group(&"stealth_alcoves")
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	monitorable = true
	z_index = 2

	var col: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = alcove_size
	col.shape = rect
	col.position = Vector2(0.0, -alcove_size.y * 0.5)
	add_child(col)


func contains_point(world_pt: Vector2) -> bool:
	return absf(world_pt.x - global_position.x) <= alcove_size.x * 0.52 and world_pt.y >= global_position.y - alcove_size.y and world_pt.y <= global_position.y + 8.0


func _process(_delta: float) -> void:
	var hidden_now: bool = false
	for body: Node2D in get_overlapping_bodies():
		if body is Boy and (body as Boy).is_crouching():
			hidden_now = true
			break
	if hidden_now != _concealing:
		_concealing = hidden_now
		queue_redraw()


func _draw() -> void:
	var half_w: float = alcove_size.x * 0.5
	var h: float = alcove_size.y
	# Recessed dark shadow frame
	draw_colored_polygon(PackedVector2Array([
		Vector2(-half_w, 0.0), Vector2(-half_w + 8.0, -h), Vector2(half_w - 8.0, -h), Vector2(half_w, 0.0),
	]), Color(0.015, 0.02, 0.025, 0.72))
	draw_line(Vector2(-half_w, 0.0), Vector2(-half_w + 8.0, -h), Color("#3d4f57", 0.55), 2.5, true)
	draw_line(Vector2(-half_w + 8.0, -h), Vector2(half_w - 8.0, -h), Color("#3d4f57", 0.65), 3.0, true)
	draw_line(Vector2(half_w - 8.0, -h), Vector2(half_w, 0.0), Color("#3d4f57", 0.55), 2.5, true)
	if _concealing:
		draw_arc(Vector2(0.0, -h * 0.55), 9.0, 0.0, TAU, 16, Color("#8be9ff", 0.45), 1.6, true)
