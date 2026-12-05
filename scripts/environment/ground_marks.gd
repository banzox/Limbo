class_name GroundMarks
extends Node2D

var marks: PackedVector2Array
var stroke: Color


func _draw() -> void:
	if not marks.is_empty():
		draw_multiline(marks, stroke, 1.0, true)
