class_name SwingingPendulum
extends Node2D

## Rhythmic swinging serrated industrial saw pendulum; lethal to Boy unless shadow-dashing/invulnerable, stuns monsters.

@export var arm_length: float = 210.0
@export var max_angle_deg: float = 52.0
@export var frequency: float = 0.46
@export var phase_offset: float = 0.0
@export var blade_radius: float = 34.0

var _clock: float = 0.0
var _spin: float = 0.0
var _blade_pos: Vector2 = Vector2.ZERO
var _blade_area: Area2D = null


func _ready() -> void:
	add_to_group(&"resettable")
	z_index = 4
	_blade_area = Area2D.new()
	_blade_area.collision_layer = 128
	_blade_area.collision_mask = 4 | 256
	_blade_area.monitoring = true
	_blade_area.monitorable = false
	var col: CollisionShape2D = CollisionShape2D.new()
	var circ: CircleShape2D = CircleShape2D.new()
	circ.radius = blade_radius * 0.88
	col.shape = circ
	_blade_area.add_child(col)
	add_child(_blade_area)
	reset_state()


func reset_state() -> void:
	_clock = 0.0
	_update_blade(0.0)


func _physics_process(delta: float) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null or int(gm.get(&"state")) != 1:
		return
	_update_blade(delta)

	if _blade_area != null:
		for body: Node2D in _blade_area.get_overlapping_bodies():
			if body.has_method(&"is_invulnerable") and bool(body.call(&"is_invulnerable")):
				continue
			if body.has_method(&"die"):
				var knock: Vector2 = (_blade_pos - Vector2.ZERO).normalized() * 190.0 + Vector2(0.0, -140.0)
				body.call(&"die", &"spike", knock)
			elif body.has_method(&"stun") and body.get(&"state") != null:
				body.call(&"stun", 3.2)


func _update_blade(delta: float) -> void:
	_clock += delta
	_spin += delta * 11.0
	var angle: float = deg_to_rad(max_angle_deg) * sin(TAU * frequency * _clock + phase_offset)
	_blade_pos = Vector2(sin(angle), cos(angle)) * arm_length
	if _blade_area != null:
		_blade_area.position = _blade_pos
	queue_redraw()


func _draw() -> void:
	# Pivot housing + chain rod + spinning serrated blade
	draw_circle(Vector2.ZERO, 9.0, Color("#182028"), true, -1.0, true)
	draw_line(Vector2.ZERO, _blade_pos, Color("#12171e"), 5.5, true)
	draw_line(Vector2.ZERO, _blade_pos, Color("#3a4854"), 1.6, true)

	for t_i: int in range(10):
		var a0: float = _spin + float(t_i) * (TAU / 10.0)
		var a1: float = a0 + 0.24
		var p_in: Vector2 = _blade_pos + Vector2.from_angle(a0) * (blade_radius * 0.78)
		var p_tip: Vector2 = _blade_pos + Vector2.from_angle(a1) * blade_radius
		var p_next: Vector2 = _blade_pos + Vector2.from_angle(a0 + TAU / 10.0) * (blade_radius * 0.78)
		draw_colored_polygon(PackedVector2Array([p_in, p_tip, p_next]), Color("#161d24"))

	draw_circle(_blade_pos, blade_radius * 0.80, Color("#0f141a"), true, -1.0, true)
	draw_arc(_blade_pos, blade_radius * 0.78, 0.0, TAU, 24, Color("#607688"), 1.8, true)
	draw_circle(_blade_pos, 6.0, Color("#d4864b"), true, -1.0, true)
