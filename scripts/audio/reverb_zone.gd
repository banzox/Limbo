class_name ReverbZone
extends Area2D

## Positional acoustic zone that switches AudioManager reverb preset on player entry/exit.

@export_enum("OPEN_AIR:0", "CAVE:1", "HALL:2", "UNDERWATER:3") var reverb_preset: int = 1
@export var zone_priority: int = 1


func _ready() -> void:
	add_to_group(&"reverb_zones")
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group(&"player"):
		return
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"set_reverb_preset", reverb_preset)


func _on_body_exited(body: Node2D) -> void:
	if not body.is_in_group(&"player"):
		return
	var best_preset: int = 0
	var best_prio: int = -1
	for z in get_tree().get_nodes_in_group(&"reverb_zones"):
		var rz: ReverbZone = z as ReverbZone
		if rz == null or rz == self or not is_instance_valid(rz):
			continue
		if rz.overlaps_body(body) and rz.zone_priority >= best_prio:
			best_prio = rz.zone_priority
			best_preset = rz.reverb_preset
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"set_reverb_preset", best_preset)
