class_name CameraZone
extends Area2D

## Defines a framing / zoom / point-of-interest override region for CinematicCamera.

@export var zone_id: StringName = &"zone"
@export var target_zoom: Vector2 = Vector2(0.92, 0.92)
@export var offset_override: Vector2 = Vector2.ZERO
@export var poi_target: NodePath
@export_range(0.0, 0.85, 0.05) var poi_blend: float = 0.0
@export var zone_priority: int = 1


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group(&"player"):
		return
	var data: Dictionary = {
		"zone_id": zone_id,
		"target_zoom": target_zoom,
		"offset_override": offset_override,
		"poi_blend": poi_blend,
		"priority": zone_priority,
	}
	if not poi_target.is_empty():
		var target_node: Node2D = get_node_or_null(poi_target) as Node2D
		if target_node != null:
			data["poi_world_pos"] = target_node.global_position
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"notify_camera_zone_entered", data)


func _on_body_exited(body: Node2D) -> void:
	if not body.is_in_group(&"player"):
		return
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"notify_camera_zone_exited", zone_id)
