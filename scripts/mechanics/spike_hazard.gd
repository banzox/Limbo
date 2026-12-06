class_name SpikeHazard
extends Area2D

## Silhouette thorn/spike hazard triggering non-gory ragdoll death on contact.

@export var hazard_width: float = 96.0
@export var spike_height: float = 24.0
@export var death_cause: StringName = &"spike"

const WHEEL_CYCLE: float = 4.5
const WHEEL: Vector2 = Vector2(-115.0, -90.0)
const BRONZE: Color = Color("#bd9b6e")

var sluice: BasinSluice
var player: Boy

var _clock: float = 0.0
var _deadly: bool = true
var _visual: Node2D


func _ready() -> void:
	collision_layer = 128
	collision_mask = 4
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_rebuild_spikes()
	if sluice != null:
		add_to_group(&"resettable")


func reset_state() -> void:
	_clock = 0.0
	_deadly = true
	_visual.position.y = 0.0
	queue_redraw()


func is_extended() -> bool:
	return _deadly


func _physics_process(delta: float) -> void:
	if sluice == null or not sluice.latched or GameManager.state != GameManager.GameState.PLAYING:
		return
	if not is_instance_valid(player) or absf(player.global_position.x - global_position.x) > 380.0:
		return
	var previous_phase: float = fposmod(_clock, WHEEL_CYCLE)
	_clock = fposmod(_clock + delta, WHEEL_CYCLE)
	var extension: float = 1.0 - smoothstep(0.82, 1.20, _clock) + smoothstep(3.77, 4.14, _clock)
	_visual.position.y = 27.0 * (1.0 - extension)
	var was_deadly: bool = _deadly
	_deadly = extension > 0.21
	if _deadly and not was_deadly:
		for body: Node2D in get_overlapping_bodies():
			_on_body_entered(body)
	if _clock < previous_phase or (_clock >= 3.50 and previous_phase < 3.50):
		AudioManager.play_spatial_sfx(&"wheel_tick", global_position + WHEEL, -4.0)
	queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if _deadly and body is Boy:
		(body as Boy).die(death_cause, Vector2(-55.0, -230.0))


func _draw() -> void:
	if sluice == null:
		return
	var wheel_color: Color = BRONZE if sluice.latched else BRONZE.darkened(0.52)
	for foot: Vector2 in [Vector2(-145.0, -3.0), Vector2(-79.0, -3.0)]:
		draw_line(WHEEL + Vector2(0.0, 9.0), foot, Color("#1d2c2e"), 8.0, true)
		draw_line(foot - Vector2(8.0, 0.0), foot + Vector2(8.0, 0.0), wheel_color.darkened(0.29), 3.0, true)
	draw_polyline(PackedVector2Array([
		Vector2(-216, -104), WHEEL + Vector2(-42, -14), WHEEL + Vector2(-32, 29),
	]), Color("#394c46"), 7.0, true)
	if sluice.latched:
		for index: int in range(4):
			var drop: float = fposmod(_clock * 1.8 + float(index) * 0.25, 1.0)
			var point: Vector2 = WHEEL + Vector2(-63.0 + drop * 40.0, -19.0 + drop * drop * 36.0)
			draw_line(point, point + Vector2(3.0, 5.0), Color("#a2d6ca"), 2.3, true)
	draw_circle(WHEEL, 33.0, Color("#1c2b2d"), true, -1.0, true)
	draw_arc(WHEEL, 30.0, 0.0, TAU, 32, wheel_color, 4.0, true)
	for index: int in range(8):
		var spoke: Vector2 = Vector2.from_angle(TAU * (float(index) / 8.0 + _clock / WHEEL_CYCLE))
		draw_line(WHEEL + spoke * 7.0, WHEEL + spoke * 34.0, wheel_color.darkened(0.17), 3.7, true)
	draw_circle(WHEEL, 7.0, wheel_color, true, -1.0, true)
	draw_polyline(PackedVector2Array([
		WHEEL, WHEEL + Vector2(30, 67), Vector2(-hazard_width / 2.0, -10.0), Vector2(hazard_width / 2.0, -10.0),
	]), wheel_color.darkened(0.40), 2.6, true)
	var hint: Color = wheel_color if _deadly or _clock > 3.50 else Color("#98bdb3")
	for side: float in [-1.0, 1.0]:
		var mark: Vector2 = Vector2(side * (hazard_width / 2.0 + 7.0), -7.0)
		draw_circle(mark, 4.5, hint, true, -1.0, true)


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
	_visual = vis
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
