class_name ClimbableLadder
extends Area2D

## Climbable silhouette ladder with bottom-center origin extending upward by ladder_height.

@export var ladder_height: float = 220.0
@export var top_exit_offset: float = 0.0
@export var ladder_width: float = 34.0
@export var rung_spacing: float = 22.0
@export var surface_type: SurfaceTag.SurfaceType = SurfaceTag.SurfaceType.WOOD

var _visual_root: Node2D = null
var _collision: CollisionShape2D = null


func _ready() -> void:
	add_to_group(&"ladders")
	collision_layer = 16
	collision_mask = 4
	monitoring = false
	monitorable = true
	SurfaceTag.set_node_surface(self, surface_type)
	_rebuild_ladder()


func get_surface_type() -> int:
	return int(surface_type)


func get_top_y() -> float:
	return global_position.y - ladder_height


func get_bottom_y() -> float:
	return global_position.y


func get_nearest_rung_y(world_y: float) -> float:
	var local_y: float = clampf(world_y - global_position.y, -ladder_height, 0.0)
	var step_idx: float = roundf(local_y / maxf(8.0, rung_spacing))
	return clampf(global_position.y + step_idx * rung_spacing, get_top_y(), get_bottom_y())


func _rebuild_ladder() -> void:
	_collision = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _collision == null:
		_collision = CollisionShape2D.new()
		_collision.name = "CollisionShape2D"
		add_child(_collision)

	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(ladder_width + 8.0, ladder_height + 16.0)
	_collision.shape = rect
	_collision.position = Vector2(0.0, -ladder_height * 0.5 - 4.0)

	_visual_root = get_node_or_null("Visual") as Node2D
	if _visual_root == null:
		_visual_root = Node2D.new()
		_visual_root.name = "Visual"
		add_child(_visual_root)
	for child in _visual_root.get_children():
		child.queue_free()

	var hw: float = ladder_width * 0.5
	var rail_col: Color = Color(0.045, 0.05, 0.062, 1.0)
	var rim_col: Color = Color(0.32, 0.37, 0.45, 0.40)

	for sx in [-hw, hw]:
		var rail: Line2D = Line2D.new()
		rail.width = 5.0
		rail.default_color = rail_col
		rail.points = PackedVector2Array([Vector2(sx, 0.0), Vector2(sx, -ladder_height)])
		_visual_root.add_child(rail)

		var highlight: Line2D = Line2D.new()
		highlight.width = 1.2
		highlight.default_color = rim_col
		highlight.points = PackedVector2Array([Vector2(sx - 1.5, 0.0), Vector2(sx - 1.5, -ladder_height)])
		_visual_root.add_child(highlight)

	var y: float = -rung_spacing * 0.7
	while y > -ladder_height + 6.0:
		var rung: Line2D = Line2D.new()
		rung.width = 4.0
		rung.default_color = rail_col
		rung.points = PackedVector2Array([Vector2(-hw, y), Vector2(hw, y)])
		_visual_root.add_child(rung)

		var rung_rim: Line2D = Line2D.new()
		rung_rim.width = 1.2
		rung_rim.default_color = rim_col
		rung_rim.points = PackedVector2Array([Vector2(-hw + 2.0, y - 1.5), Vector2(hw - 2.0, y - 1.5)])
		_visual_root.add_child(rung_rim)
		y -= rung_spacing
