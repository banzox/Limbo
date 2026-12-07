class_name ToggleSwitch
extends Area2D

## Interactable floor lever switch that toggles connected hazards or gates on Grab press.

signal toggled(is_on: bool)

@export var initial_state: bool = false
@export var one_shot: bool = false
@export var invert_targets: bool = true
@export var interact_radius: float = 44.0
@export var target_paths: Array[NodePath] = []

var is_on: bool = false
var _near_player: bool = false
var _clock: float = 0.0
var _anim_pos: float = 0.0


func _ready() -> void:
	add_to_group(&"resettable")
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	monitorable = false
	_rebuild_detector()
	reset_state()


func reset_state() -> void:
	is_on = initial_state
	_anim_pos = 1.0 if is_on else 0.0
	_near_player = false
	_apply_to_targets()
	queue_redraw()


func _physics_process(delta: float) -> void:
	_clock += delta
	_anim_pos = move_toward(_anim_pos, 1.0 if is_on else 0.0, delta * 5.5)

	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and int(gm.get(&"state")) != 1:
		return

	var player: Node2D = gm.get(&"active_player") as Node2D if gm != null else null
	var can_reach: bool = false
	if is_instance_valid(player):
		var boy_center: Vector2 = player.global_position + Vector2.UP * 26.0
		can_reach = boy_center.distance_to(global_position + Vector2.UP * 14.0) <= interact_radius
	if can_reach and not (one_shot and is_on):
		var im: Node = get_node_or_null("/root/InputManager")
		if im != null and bool(im.call(&"is_grab_just_pressed")):
			is_on = not is_on
			_apply_to_targets()
			toggled.emit(is_on)
			var am: Node = get_node_or_null("/root/AudioManager")
			if am != null:
				am.call(&"play_spatial_sfx", &"switch_click", global_position, -3.0, 1.15 if is_on else 0.92)
			queue_redraw()
			return
	if can_reach or _near_player or not is_equal_approx(_anim_pos, 1.0 if is_on else 0.0):
		_near_player = can_reach
		queue_redraw()


func _apply_to_targets() -> void:
	var target_state: bool = (not is_on) if invert_targets else is_on
	for path: NodePath in target_paths:
		var target: Node = get_node_or_null(path)
		if target != null and target.has_method(&"set_active"):
			target.call(&"set_active", target_state)


func _rebuild_detector() -> void:
	if get_node_or_null("CollisionShape2D") != null:
		return
	var col: CollisionShape2D = CollisionShape2D.new()
	col.name = "CollisionShape2D"
	var circ: CircleShape2D = CircleShape2D.new()
	circ.radius = interact_radius
	col.shape = circ
	col.position = Vector2(0.0, -14.0)
	add_child(col)


func _draw() -> void:
	var iron: Color = Color("#243033")
	var off_col: Color = Color("#7edcff")
	var on_col: Color = Color("#e8c37e")
	var cue: Color = off_col.lerp(on_col, _anim_pos)
	var glow_alpha: float = 0.24 + sin(_clock * 5.0) * 0.08 if _near_player else 0.09
	draw_circle(Vector2(0.0, -18.0), 20.0, Color(cue, glow_alpha), true, -1.0, true)
	draw_rect(Rect2(-12.0, -6.0, 24.0, 6.0), iron)
	var pivot: Vector2 = Vector2(0.0, -6.0)
	var angle: float = lerpf(-0.55, 0.55, _anim_pos)
	var tip: Vector2 = pivot + Vector2(sin(angle), -cos(angle)) * 22.0
	draw_line(pivot, tip, iron.lightened(0.24), 4.0, true)
	draw_circle(tip, 4.2, cue, true, -1.0, true)
	draw_circle(pivot, 4.5, iron.lightened(0.18), true, -1.0, true)
