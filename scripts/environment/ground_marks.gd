class_name GroundMarks
extends Node2D

var edge: PackedVector2Array
var fissures: Array[PackedVector2Array] = []
var stroke: Color
var wood: bool = false


func _draw() -> void:
	for index: int in range(edge.size() - 1):
		var a: Vector2 = edge[index] + Vector2.DOWN
		var b: Vector2 = edge[index + 1] + Vector2.DOWN
		var depth_a: float = 11.0 + sin(a.x * 0.31 + a.y) * 4.0
		var depth_b: float = 11.0 + sin(b.x * 0.31 + b.y) * 4.0
		var points: PackedVector2Array = PackedVector2Array([a, b, b + Vector2(0, depth_b), a + Vector2(0, depth_a)])
		var edge_tint: Color = Color(stroke, 0.34 if wood else 0.29)
		var shadow: Color = Color(stroke, 0.025)
		draw_polygon(points, PackedColorArray([edge_tint, edge_tint, shadow, shadow]))
	for line: PackedVector2Array in fissures:
		draw_polyline(line, Color(stroke, 0.44 if wood else 0.36), 0.85, true)
