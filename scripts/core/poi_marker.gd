class_name POIMarker
extends Marker2D

## Marks a world point of interest that draws the Boy's procedural head-look and gaze.

@export var radius: float = 420.0
@export var priority: float = 1.0
@export var active: bool = true


func _ready() -> void:
	add_to_group(&"poi_markers")
