class_name SpikeHazard
extends Area2D

## Silhouette thorn/spike hazard triggering non-gory ragdoll death on contact.

@export var hazard_width: float = 96.0
@export var spike_height: float = 24.0
@export var death_cause: StringName = &"spike"


func _ready() -> void:
	collision_layer = 128
	collision_mask = 4
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_rebuild_spikes()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group(&"player") and body.has_method(&"die"):
		body.call(&"die", death_cause, Vector2(-55.0, -230.0))


func _rebuild_spikes() -> void:
	var col: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		add_child(col)
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(maxf(12.0, hazard_width - 8.0), maxf(8.0, spike_height * 0.72))
	col.shape = rect
	col.position = Vector2(0.0, -rect.size.y * 0.5)

	var vis: Node2D = get_node_or_null("Visual") as Node2D
	if vis == null:
		vis = Node2D.new()
		vis.name = "Visual"
		add_child(vis)
	for c in vis.get_children():
		c.queue_free()

	var hw: float = hazard_width * 0.5
	var root_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	root_rng.seed = int(hazard_width * 13.0) + 71

	# Back gnarled bramble vine silhouettes
	var vine: Line2D = Line2D.new()
	vine.width = 4.5
	vine.default_color = Color(0.06, 0.068, 0.085, 0.90)
	vine.begin_cap_mode = Line2D.LINE_CAP_ROUND
	vine.end_cap_mode = Line2D.LINE_CAP_ROUND
	var vine_pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 8
	for s in range(steps + 1):
		var ft: float = float(s) / float(steps)
		var vx: float = lerpf(-hw, hw, ft)
		var vy: float = -3.0 - sin(ft * PI * 3.0) * 6.5 - root_rng.randf_range(0.0, 4.5)
		vine_pts.append(Vector2(vx, vy))
	vine.points = vine_pts
	vis.add_child(vine)

	# Foreground obsidian thorns with organic curved shafts & rim highlight
	var thorn_count: int = maxi(5, int(roundf(hazard_width / 10.5)))
	for i in range(thorn_count):
		var t: float = (float(i) + 0.5) / float(thorn_count)
		var bx: float = lerpf(-hw + 3.0, hw - 3.0, t) + root_rng.randf_range(-2.2, 2.2)
		var th: float = spike_height * root_rng.randf_range(0.75, 1.18)
		var lean: float = root_rng.randf_range(-7.5, 7.5)
		var w_base: float = root_rng.randf_range(4.2, 6.2)

		var thorn: Polygon2D = Polygon2D.new()
		thorn.color = Color(0.028, 0.032, 0.04, 1.0)
		thorn.polygon = PackedVector2Array([
			Vector2(bx - w_base, 1.0),
			Vector2(bx - w_base * 0.55 + lean * 0.25, -th * 0.45),
			Vector2(bx + lean, -th),
			Vector2(bx + w_base * 0.45 + lean * 0.42, -th * 0.48),
			Vector2(bx + w_base, 1.0),
		])
		vis.add_child(thorn)

		if i % 2 == 0:
			var edge: Line2D = Line2D.new()
			edge.width = 1.1
			edge.default_color = Color(0.45, 0.52, 0.62, 0.34)
			edge.points = PackedVector2Array([
				Vector2(bx - w_base * 0.45 + lean * 0.25, -th * 0.45),
				Vector2(bx + lean, -th),
			])
			vis.add_child(edge)
