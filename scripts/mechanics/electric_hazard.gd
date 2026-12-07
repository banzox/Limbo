class_name ElectricHazard
extends Area2D

## Animated silhouette arc hazard that activates BoyRagdoll's electric death physics and supports switches/cycles.

@export var hazard_length: float = 96.0
@export var vertical: bool = false
@export var active: bool = true
@export var pulse_period: float = 0.0
@export var duty_cycle: float = 0.55
@export var death_cause: StringName = &"electric"
@export var safe_graphics: bool = false

var _initial_active: bool = true
var _clock: float = 0.0
var _live_arc: bool = true
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _glow_light: PointLight2D = null
var _collision: CollisionShape2D = null


func _ready() -> void:
	add_to_group(&"resettable")
	add_to_group(&"electric_hazards")
	_initial_active = active
	_rng.seed = hash(name) + 193
	collision_layer = 128
	collision_mask = 4
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_rebuild_hazard()
	_sync_live_state()


func reset_state() -> void:
	active = _initial_active
	_clock = 0.0
	_sync_live_state()
	queue_redraw()


func set_active(enabled: bool) -> void:
	active = enabled
	_sync_live_state()
	queue_redraw()


func is_live() -> bool:
	return _live_arc


func _physics_process(delta: float) -> void:
	var was_live: bool = _live_arc
	_clock += delta
	_sync_live_state()
	if _live_arc and not was_live:
		for body: Node2D in get_overlapping_bodies():
			_on_body_entered(body)
	if _glow_light != null:
		_glow_light.enabled = _live_arc
		if _live_arc:
			_glow_light.energy = 0.85 + sin(_clock * 28.0) * 0.22
	queue_redraw()


func _sync_live_state() -> void:
	if not active:
		_live_arc = false
		return
	if pulse_period <= 0.05:
		_live_arc = true
		return
	var phase: float = fposmod(_clock, pulse_period) / pulse_period
	_live_arc = phase < clampf(duty_cycle, 0.1, 0.9)


func _on_body_entered(body: Node2D) -> void:
	if not _live_arc or not (body is Boy):
		return
	var boy: Boy = body as Boy
	if boy.state == Boy.State.DEAD:
		return
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"electric_zap", global_position, -2.0, 1.0)
	var push_x: float = signf(boy.global_position.x - global_position.x)
	if is_zero_approx(push_x):
		push_x = -1.0
	boy.die(death_cause, Vector2(push_x * 95.0, -195.0))


func _rebuild_hazard() -> void:
	_collision = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _collision == null:
		_collision = CollisionShape2D.new()
		_collision.name = "CollisionShape2D"
		add_child(_collision)
	var rect: RectangleShape2D = RectangleShape2D.new()
	var span: float = maxf(24.0, hazard_length - 10.0)
	rect.size = Vector2(18.0, span) if vertical else Vector2(span, 18.0)
	_collision.shape = rect
	_collision.position = Vector2(0.0, -hazard_length * 0.5) if vertical else Vector2(0.0, -9.0)

	var use_safe: bool = safe_graphics
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and bool(gm.call(&"uses_safe_graphics")):
		use_safe = true
	if not use_safe and _glow_light == null:
		_glow_light = PointLight2D.new()
		_glow_light.name = "ArcLight"
		_glow_light.position = _collision.position
		_glow_light.texture = ProceduralArt.make_radial_light_texture(160, 2.0)
		_glow_light.texture_scale = 2.0
		_glow_light.color = Color("#7edcff")
		_glow_light.energy = 0.9
		_glow_light.shadow_enabled = false
		_glow_light.range_z_min = -64
		_glow_light.range_z_max = 64
		add_child(_glow_light)


func _draw() -> void:
	var half: float = hazard_length * 0.5
	var p_a: Vector2 = Vector2(0.0, 0.0) if vertical else Vector2(-half, -9.0)
	var p_b: Vector2 = Vector2(0.0, -hazard_length) if vertical else Vector2(half, -9.0)
	var base_col: Color = Color("#1e292e")
	var arc_col: Color = Color("#8be9ff")
	var warn_col: Color = Color("#f0be73")

	for end_pt: Vector2 in [p_a, p_b]:
		draw_circle(end_pt, 7.5, base_col, true, -1.0, true)
		draw_arc(end_pt, 6.0, 0.0, TAU, 16, arc_col if _live_arc else base_col.lightened(0.28), 1.8, true)

	if not active:
		return

	if not _live_arc:
		# Subtle warning telegraph right before pulse turns back on
		var phase: float = fposmod(_clock, maxf(0.1, pulse_period)) / maxf(0.1, pulse_period)
		if phase > 0.85:
			var warn_alpha: float = 0.35 + 0.35 * sin(_clock * 32.0)
			draw_line(p_a, p_b, Color(warn_col, warn_alpha), 1.6, true)
		return

	var segs: int = maxi(5, int(hazard_length / 16.0))
	var tangent: Vector2 = (p_b - p_a).normalized()
	var normal: Vector2 = Vector2(-tangent.y, tangent.x)
	var step_seed: int = int(floorf(_clock * 22.0))
	_rng.seed = hash(name) + step_seed * 73

	for layer_idx: int in range(2):
		var pts: PackedVector2Array = PackedVector2Array([p_a])
		var jitter_amp: float = 7.5 if layer_idx == 0 else 4.2
		for i: int in range(1, segs):
			var t: float = float(i) / float(segs)
			var env: float = sin(PI * t)
			var jitter: float = _rng.randf_range(-jitter_amp, jitter_amp) * env
			pts.append(p_a.lerp(p_b, t) + normal * jitter)
		pts.append(p_b)
		if layer_idx == 0:
			draw_polyline(pts, Color(arc_col, 0.28), 7.5, true)
			draw_polyline(pts, Color(arc_col, 0.88), 2.4, true)
		else:
			draw_polyline(pts, Color(0.92, 0.98, 1.0, 0.95), 1.3, true)
