class_name Checkpoint
extends Area2D

## Diegetic lantern checkpoint that ignites silently on contact and persists spawn point.

@export var checkpoint_id: String = "cp_0"

var activated: bool = false
var use_light: bool = true
var _flame_core: Polygon2D = null
var _flame_halo: Node2D = null
var _point_light: PointLight2D = null
var _time: float = 0.0


func _ready() -> void:
	add_to_group(&"checkpoints")
	collision_layer = 512
	collision_mask = 4
	monitoring = true
	monitorable = true
	body_entered.connect(_on_body_entered)
	_build_visuals()


func _process(delta: float) -> void:
	if not activated:
		return
	_time += delta
	var pulse: float = 1.0 + sin(_time * 5.5) * 0.12 + sin(_time * 13.0) * 0.05
	if _flame_core != null:
		_flame_core.scale = Vector2(pulse, pulse * 1.15)
	if _flame_halo != null:
		_flame_halo.scale = Vector2(pulse * 1.1, pulse * 1.1)
	if _point_light != null:
		_point_light.texture_scale = 2.35 + (pulse - 1.0) * 0.85


func activate(silent: bool = false) -> void:
	if activated:
		return
	activated = true
	if _flame_core != null:
		_flame_core.visible = true
		if silent:
			_flame_core.modulate = Color.WHITE
		else:
			_flame_core.modulate = Color(1, 1, 1, 0)
			var t1: Tween = create_tween()
			t1.tween_property(_flame_core, "modulate:a", 1.0, 0.35)
	if _flame_halo != null:
		_flame_halo.visible = true
		if silent:
			_flame_halo.modulate = Color.WHITE
		else:
			_flame_halo.modulate = Color(1, 1, 1, 0)
			var t2: Tween = create_tween()
			t2.tween_property(_flame_halo, "modulate:a", 1.0, 0.45)
	if _point_light != null:
		if silent:
			_point_light.energy = 1.15
		else:
			var t3: Tween = create_tween()
			t3.tween_property(_point_light, "energy", 1.15, 0.48)

	var am: Node = get_node_or_null("/root/AudioManager")
	if not silent and am != null:
		am.call(&"play_sfx", &"checkpoint", 0.04, -4.0)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"set_checkpoint", global_position, checkpoint_id, not silent)


func _on_body_entered(body: Node2D) -> void:
	if not body is Boy or (body as Boy).state == Boy.State.DEAD:
		return
	if not activated:
		activate(false)
	else:
		var gm: Node = get_node_or_null("/root/GameManager")
		if gm != null and String(gm.get(&"active_checkpoint_id")) != checkpoint_id:
			gm.call(&"set_checkpoint", global_position, checkpoint_id)


func _build_visuals() -> void:
	var col: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(44.0, 84.0)
		col.shape = rect
		col.position = Vector2(0.0, -42.0)
		add_child(col)

	var vis: Node2D = get_node_or_null("Visual") as Node2D
	if vis == null:
		vis = Node2D.new()
		vis.name = "Visual"
		add_child(vis)
	for c in vis.get_children():
		c.queue_free()

	# Tiered weathered stone plinth
	var plinth: Polygon2D = Polygon2D.new()
	plinth.color = Color(0.032, 0.036, 0.045, 1.0)
	plinth.polygon = PackedVector2Array([
		Vector2(-12.0, 0.0), Vector2(-9.5, -6.5), Vector2(-6.5, -12.0),
		Vector2(6.5, -12.0), Vector2(9.5, -6.5), Vector2(12.0, 0.0),
	])
	vis.add_child(plinth)

	# Forged tapered post + curved bracket
	var pole: Polygon2D = Polygon2D.new()
	pole.color = Color(0.032, 0.036, 0.045, 1.0)
	pole.polygon = PackedVector2Array([
		Vector2(-3.0, -12.0), Vector2(-2.2, -68.0), Vector2(15.0, -70.0),
		Vector2(15.5, -65.0), Vector2(2.0, -63.0), Vector2(3.0, -12.0),
	])
	vis.add_child(pole)

	var brace: Line2D = Line2D.new()
	brace.width = 2.4
	brace.default_color = Color(0.038, 0.042, 0.052, 1.0)
	brace.points = PackedVector2Array([
		Vector2(1.0, -52.0), Vector2(5.0, -61.0), Vector2(10.0, -65.5),
	])
	vis.add_child(brace)

	# Hanging chain link down to lantern cage
	var chain: Line2D = Line2D.new()
	chain.width = 1.8
	chain.default_color = Color(0.04, 0.045, 0.055, 1.0)
	chain.points = PackedVector2Array([Vector2(13.0, -66.0), Vector2(13.0, -55.0)])
	vis.add_child(chain)

	# Iron lantern cap & base
	var cap: Polygon2D = Polygon2D.new()
	cap.color = Color(0.035, 0.04, 0.05, 1.0)
	cap.polygon = PackedVector2Array([
		Vector2(6.0, -53.0), Vector2(13.0, -58.0), Vector2(20.0, -53.0),
		Vector2(18.5, -39.0), Vector2(7.5, -39.0),
	])
	vis.add_child(cap)

	var window_bg: Polygon2D = Polygon2D.new()
	window_bg.color = Color(0.11, 0.13, 0.17, 0.72)
	window_bg.polygon = PackedVector2Array([
		Vector2(9.0, -51.5), Vector2(17.0, -51.5), Vector2(16.5, -41.5), Vector2(9.5, -41.5),
	])
	vis.add_child(window_bg)

	_flame_halo = Node2D.new()
	_flame_halo.position = Vector2(13.0, -46.5)
	_flame_halo.visible = activated
	_flame_halo.add_child(ProceduralArt.build_additive_glow_sprite(46.0, Color(1.0, 0.76, 0.38, 0.72), 160, 2.2))
	vis.add_child(_flame_halo)

	_flame_core = Polygon2D.new()
	_flame_core.position = Vector2(13.0, -46.5)
	_flame_core.color = Color(1.0, 0.90, 0.66, 0.95)
	_flame_core.polygon = PackedVector2Array([
		Vector2(0.0, -6.5),
		Vector2(4.0, 0.0),
		Vector2(0.0, 4.5),
		Vector2(-4.0, 0.0),
	])
	_flame_core.visible = activated
	vis.add_child(_flame_core)

	if not use_light:
		return

	_point_light = PointLight2D.new()
	_point_light.name = "LanternLight"
	_point_light.position = Vector2(13.0, -46.5)
	_point_light.texture = ProceduralArt.make_radial_light_texture(192, 2.0)
	_point_light.texture_scale = 2.35
	_point_light.color = Color(1.0, 0.78, 0.44, 1.0)
	_point_light.energy = 1.15 if activated else 0.0
	_point_light.range_z_min = -64
	_point_light.range_z_max = 64
	_point_light.add_to_group(&"quality_shadow_lights")
	_point_light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	vis.add_child(_point_light)
