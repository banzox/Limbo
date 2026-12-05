class_name SurfaceTag
extends RefCounted

## Surface type enumeration and lookup helper for surface-aware footsteps and acoustics.

enum SurfaceType {
	DIRT,
	STONE,
	METAL,
	WOOD,
	WATER,
	SNOW,
}

const META_KEY: StringName = &"surface_type"


static func get_surface_from_collider(collider: Object, fallback: SurfaceType = SurfaceType.STONE) -> SurfaceType:
	if collider == null or not is_instance_valid(collider):
		return fallback
	if collider.has_method(&"get_surface_type"):
		var method_val: Variant = collider.call(&"get_surface_type")
		if typeof(method_val) == TYPE_INT:
			return clampi(int(method_val), 0, SurfaceType.SNOW) as SurfaceType
	if collider.has_meta(META_KEY):
		var meta_val: Variant = collider.get_meta(META_KEY)
		if typeof(meta_val) == TYPE_INT:
			return clampi(int(meta_val), 0, SurfaceType.SNOW) as SurfaceType
	if collider is Node:
		var node: Node = collider as Node
		var prop_val: Variant = node.get(&"surface_type")
		if typeof(prop_val) == TYPE_INT:
			return clampi(int(prop_val), 0, SurfaceType.SNOW) as SurfaceType
	return fallback


static func set_node_surface(node: Node, surface: SurfaceType) -> void:
	if node != null:
		node.set_meta(META_KEY, int(surface))


static func surface_name(surface: SurfaceType) -> String:
	match surface:
		SurfaceType.DIRT:
			return "dirt"
		SurfaceType.STONE:
			return "stone"
		SurfaceType.METAL:
			return "metal"
		SurfaceType.WOOD:
			return "wood"
		SurfaceType.WATER:
			return "water"
		SurfaceType.SNOW:
			return "snow"
	return "stone"
