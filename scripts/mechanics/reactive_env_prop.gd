class_name ReactiveEnvProp
extends Node2D

## Hanging lantern / ceiling dust vent that swings and sheds debris in response to nearby monster footsteps.

@export_enum("HANGING_LANTERN:0", "DUST_VENT:1") var prop_kind: int = 0
@export var chain_length: float = 54.0
@export var react_radius: float = 480.0
@export var accent_color: Color = Color("#e8b878")

var _angle: float = 0.0
var _ang_vel: float = 0.0
var _motes: Array[Dictionary] = []
var _glow: Sprite2D = null


func _ready() -> void:
	add_to_group(&"world_reactors")
	add_to_group(&"resettable")
	z_index = 2
	if prop_kind == 0:
		_glow = ProceduralArt.build_additive_glow_sprite(42.0, Color(accent_color, 0.42), 64, 2.0)
		add_child(_glow)
	reset_state()


func reset_state() -> void:
	_angle = 0.0
	_ang_vel = 0.0
	_motes.clear()
	_sync_glow()
	queue_redraw()


func react_to_shockwave(at_pos: Vector2, strength: float) -> void:
	var dist: float = global_position.distance_to(at_pos)
	if dist > react_radius:
		return
	var falloff: float = (1.0 - dist / maxf(1.0, react_radius)) * clampf(strength, 0.2, 1.4)
	if prop_kind == 0:
		var push_dir: float = signf(global_position.x - at_pos.x)
		if is_zero_approx(push_dir):
			push_dir = 1.0
		_ang_vel += push_dir * (1.8 + 2.4 * falloff)
	else:
		for i: int in range(5):
			_motes.append({
				"pos": Vector2(lerpf(-28.0, 28.0, float(i) / 4.0), 0.0),
				"vel": Vector2(lerpf(-16.0, 16.0, float(i) / 4.0), 28.0 + float(i % 3) * 24.0 * falloff),
				"life": 1.15,
				"max": 1.15,
				"r": 2.4 + float(i % 2) * 1.4,
			})
		if _motes.size() > 18:
			_motes = _motes.slice(_motes.size() - 18)


func _physics_process(delta: float) -> void:
	if prop_kind == 0:
		# Damped pendulum equation
		var restore: float = -18.0 * sin(_angle)
		_ang_vel += restore * delta
		_ang_vel *= exp(-1.9 * delta)
		_angle = clampf(_angle + _ang_vel * delta, -0.78, 0.78)
		_sync_glow()
		if absf(_angle) > 0.002 or absf(_ang_vel) > 0.01:
			queue_redraw()
	elif not _motes.is_empty():
		for i: int in range(_motes.size() - 1, -1, -1):
			var m: Dictionary = _motes[i]
			m["life"] = float(m["life"]) - delta
			if float(m["life"]) <= 0.0:
				_motes.remove_at(i)
			else:
				m["vel"] = (m["vel"] as Vector2) + Vector2(0.0, 145.0) * delta
				m["pos"] = (m["pos"] as Vector2) + (m["vel"] as Vector2) * delta
		queue_redraw()


func _sync_glow() -> void:
	if _glow != null:
		_glow.position = Vector2(sin(_angle), cos(_angle)) * chain_length


func _draw() -> void:
	if prop_kind == 0:
		var bob: Vector2 = Vector2(sin(_angle), cos(_angle)) * chain_length
		draw_line(Vector2.ZERO, bob, Color("#1e2524"), 2.0, true)
		draw_circle(bob, 6.5, Color("#151b1a"), true, -1.0, true)
		draw_circle(bob, 3.2, Color(accent_color, 0.90), true, -1.0, true)
		return

	for m: Dictionary in _motes:
		var a: float = float(m["life"]) / float(m["max"])
		draw_circle(m["pos"] as Vector2, float(m["r"]), Color("#9fa89c", a * 0.45), true, -1.0, true)
