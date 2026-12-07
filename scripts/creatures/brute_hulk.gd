class_name BruteHulk
extends CharacterBody2D

## Heavy armored biromechanical Brute that patrols facilities, crushes intruders, and is possessable to Ram-Charge ReinforcedWalls.

signal ram_impacted

enum State { IDLE, PATROL, ALERT, CHARGE, STUNNED, POSSESSED, BERSERK }

const GRAVITY: float = 1420.0

@export var patrol_min_x: float = 2100.0
@export var patrol_max_x: float = 2580.0
@export var roam_min_x: float = -120.0
@export var roam_max_x: float = 10000.0
@export var patrol_speed: float = 68.0
@export var chase_speed: float = 190.0
@export var possessed_speed: float = 178.0
@export var ram_speed: float = 465.0
@export var vision_range: float = 360.0
@export var max_stability: float = 8.5

var target: Node2D = null
var state: State = State.PATROL

var _spawn_pos: Vector2 = Vector2.ZERO
var _facing: float = -1.0
var _patrol_dir: float = -1.0
var _gait_phase: float = 0.0
var _stun_timer: float = 0.0
var _berserk_timer: float = 0.0
var _ram_timer: float = 0.0
var _ram_cooldown: float = 0.0
var _stability: float = 8.5
var _possessor: Node2D = null
var _glow: Sprite2D = null


func _ready() -> void:
	_spawn_pos = position
	collision_layer = 256
	collision_mask = 1
	floor_max_angle = deg_to_rad(48.0)
	add_to_group(&"resettable")
	add_to_group(&"possessable_hosts")
	add_to_group(&"pursuers")
	add_to_group(&"sound_listeners")
	z_index = 4

	var col: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(48.0, 86.0)
		col.shape = rect
		col.position = Vector2(0.0, -43.0)
		add_child(col)

	_glow = ProceduralArt.build_additive_glow_sprite(44.0, Color("#f2a649", 0.55), 64, 2.0)
	_glow.position = Vector2(_facing * 18.0, -68.0)
	add_child(_glow)
	reset_state()


func reset_state() -> void:
	position = _spawn_pos
	velocity = Vector2.ZERO
	state = State.PATROL
	_facing = -1.0
	_patrol_dir = -1.0
	_gait_phase = 0.0
	_stun_timer = 0.0
	_berserk_timer = 0.0
	_ram_timer = 0.0
	_ram_cooldown = 0.0
	_stability = max_stability
	_possessor = null
	_sync_glow()
	queue_redraw()


func can_be_possessed() -> bool:
	return state != State.POSSESSED and state != State.BERSERK


func get_possess_anchor() -> Vector2:
	return global_position + Vector2(0.0, -56.0)


func on_possessed(boy_node: Node2D) -> void:
	state = State.POSSESSED
	_possessor = boy_node
	_stability = max_stability
	_ram_timer = 0.0
	_ram_cooldown = 0.0
	_stun_timer = 0.0
	_sync_glow()
	queue_redraw()


func on_ejected(forced_berserk: bool) -> void:
	_possessor = null
	_ram_timer = 0.0
	if forced_berserk:
		state = State.BERSERK
		_berserk_timer = 3.5
	else:
		stun(1.2)
	_sync_glow()
	queue_redraw()


func trigger_ram() -> void:
	if _ram_timer > 0.0 or _ram_cooldown > 0.0:
		return
	_ram_timer = 0.44
	_ram_cooldown = 0.65
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"giant_sweep", global_position, -2.0, 0.88)


func stun(duration: float = 3.6) -> void:
	if state == State.POSSESSED:
		return
	state = State.STUNNED
	_stun_timer = duration
	_ram_timer = 0.0
	velocity.x = 0.0
	_sync_glow()
	queue_redraw()


func on_sound_heard(world_pos: Vector2, loudness: float) -> void:
	if state in [State.POSSESSED, State.STUNNED, State.BERSERK] or loudness < 0.45:
		return
	if global_position.distance_to(world_pos) <= vision_range + 80.0:
		_facing = 1.0 if world_pos.x >= global_position.x else -1.0
		state = State.ALERT


func threat() -> float:
	if state in [State.CHARGE, State.BERSERK]:
		return 0.92
	if state == State.ALERT:
		return 0.48
	return 0.0


func get_chase_focus() -> Dictionary:
	if state in [State.CHARGE, State.BERSERK] and is_instance_valid(target):
		return {"active": true, "world_pos": global_position + Vector2(0.0, -52.0), "threat": threat()}
	return {"active": false}


func _physics_process(delta: float) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null or int(gm.get(&"state")) != 1:
		return
	_ram_cooldown = maxf(0.0, _ram_cooldown - delta)

	match state:
		State.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 500.0 * delta)
		State.PATROL:
			if global_position.x <= patrol_min_x + 8.0:
				_patrol_dir = 1.0
			elif global_position.x >= patrol_max_x - 8.0:
				_patrol_dir = -1.0
			_facing = _patrol_dir
			velocity.x = move_toward(velocity.x, _patrol_dir * patrol_speed, 440.0 * delta)
			if _can_see_boy():
				state = State.CHARGE
		State.ALERT:
			velocity.x = move_toward(velocity.x, _facing * patrol_speed * 1.3, 440.0 * delta)
			if _can_see_boy():
				state = State.CHARGE
		State.CHARGE, State.BERSERK:
			if state == State.BERSERK:
				_berserk_timer -= delta
				if _berserk_timer <= 0.0:
					state = State.PATROL
					_sync_glow()
			if is_instance_valid(target):
				_facing = 1.0 if target.global_position.x >= global_position.x else -1.0
				var spd: float = chase_speed * (1.35 if state == State.BERSERK else 1.0)
				velocity.x = move_toward(velocity.x, _facing * spd, 680.0 * delta)
				_check_catch_boy()
				if state == State.CHARGE and not _can_see_boy() and absf(target.global_position.x - global_position.x) > vision_range + 90.0:
					state = State.PATROL
			else:
				state = State.PATROL
		State.STUNNED:
			_stun_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 720.0 * delta)
			if _stun_timer <= 0.0:
				state = State.PATROL
				_sync_glow()
		State.POSSESSED:
			_process_possessed(delta)

	if not is_on_floor():
		velocity.y = minf(840.0, velocity.y + GRAVITY * delta)
	elif velocity.y > 0.0:
		velocity.y = 0.0

	move_and_slide()
	var min_b: float = roam_min_x if state == State.POSSESSED else patrol_min_x
	var max_b: float = roam_max_x if state == State.POSSESSED else patrol_max_x
	if global_position.x < min_b:
		global_position.x = min_b
		velocity.x = maxf(0.0, velocity.x)
	elif global_position.x > max_b:
		global_position.x = max_b
		velocity.x = minf(0.0, velocity.x)

	if _ram_timer > 0.0:
		_check_ram_impacts()

	_gait_phase += absf(velocity.x) * delta * 0.045
	_sync_glow()
	queue_redraw()


func _process_possessed(delta: float) -> void:
	_stability -= delta
	if _stability <= 0.0 and is_instance_valid(_possessor):
		_possessor.call(&"eject_from_host", true)
		return

	var im: Node = get_node_or_null("/root/InputManager")
	var move_v: Vector2 = im.call(&"get_move_vector") as Vector2 if im != null else Vector2.ZERO
	var ram_pressed: bool = im != null and (bool(im.call(&"is_grab_just_pressed")) or bool(im.call(&"is_jump_just_pressed")))
	if ram_pressed:
		trigger_ram()

	if _ram_timer > 0.0:
		_ram_timer -= delta
		velocity.x = _facing * ram_speed
	elif absf(move_v.x) > 0.12:
		_facing = signf(move_v.x)
		velocity.x = move_toward(velocity.x, _facing * possessed_speed, 880.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 960.0 * delta)


func _check_ram_impacts() -> void:
	if get_tree() == null:
		return
	for node: Node in get_tree().get_nodes_in_group(&"reinforced_walls"):
		if is_instance_valid(node) and node is Node2D and bool(node.get(&"is_intact")):
			var wall: Node2D = node as Node2D
			if absf(wall.global_position.x - global_position.x) <= 76.0 and absf(wall.global_position.y - global_position.y) <= 130.0:
				if wall.has_method(&"shatter"):
					wall.call(&"shatter", _facing)
					ram_impacted.emit()
	for node: Node in get_tree().get_nodes_in_group(&"pursuers"):
		if is_instance_valid(node) and node != self and node is Node2D:
			var foe: Node2D = node as Node2D
			if absf(foe.global_position.x - global_position.x) <= 72.0 and absf(foe.global_position.y - global_position.y) <= 78.0:
				if foe.has_method(&"stun"):
					foe.call(&"stun", 4.5)
					ram_impacted.emit()


func _can_see_boy() -> bool:
	if not is_instance_valid(target):
		return false
	if target.has_method(&"is_invulnerable") and bool(target.call(&"is_invulnerable")):
		return false
	if target.has_method(&"is_hidden_in_cover") and bool(target.call(&"is_hidden_in_cover")):
		return false
	var dx: float = target.global_position.x - global_position.x
	var dy: float = absf(target.global_position.y - global_position.y)
	if absf(dx) > vision_range or dy > 110.0:
		return false
	return true


func _check_catch_boy() -> void:
	if not is_instance_valid(target):
		return
	if target.has_method(&"is_invulnerable") and bool(target.call(&"is_invulnerable")):
		return
	if absf(target.global_position.x - global_position.x) <= 38.0 and absf(target.global_position.y - global_position.y) <= 58.0:
		if target.has_method(&"die"):
			target.call(&"die", &"crushed", Vector2(_facing * 260.0, -165.0))


func _sync_glow() -> void:
	if _glow == null:
		return
	_glow.position = Vector2(_facing * 18.0, -68.0)
	if state == State.POSSESSED:
		_glow.modulate = Color("#5ceeff")
		_glow.visible = true
	elif state == State.BERSERK:
		_glow.modulate = Color("#ff4646")
		_glow.visible = true
	elif state == State.STUNNED:
		_glow.visible = false
	else:
		_glow.modulate = Color("#f2a649")
		_glow.visible = true


func _draw() -> void:
	var armor: Color = Color("#12171d")
	var sub_armor: Color = Color("#0b0f13")
	var rim: Color = Color("#506373")
	var eye_col: Color = Color("#5ceeff") if state == State.POSSESSED else (Color("#ff4646") if state == State.BERSERK else Color("#f2a649"))
	var bob: float = sin(_gait_phase * 2.0) * 3.5 * clampf(absf(velocity.x) / chase_speed, 0.0, 1.0)
	if state == State.STUNNED:
		bob = 8.0

	# Articulated hydraulic legs
	var stride: float = sin(_gait_phase) * 14.0 * clampf(absf(velocity.x) / chase_speed, 0.0, 1.0)
	for side: int in [-1, 1]:
		var s_col: Color = sub_armor if side < 0 else armor
		var hip: Vector2 = Vector2(side * -4.0 * _facing, -36.0 + bob)
		var foot: Vector2 = Vector2((stride if side > 0 else -stride), 0.0)
		var knee: Vector2 = (hip + foot) * 0.5 + Vector2(_facing * 8.0, -4.0)
		draw_line(hip, knee, s_col, 10.0, true)
		draw_line(knee, foot, s_col, 8.0, true)

	# Hunched monolithic torso polygon (strictly convex around facing axis)
	var torso: PackedVector2Array = PackedVector2Array([
		Vector2(-22.0 * _facing, -32.0 + bob),
		Vector2(-24.0 * _facing, -74.0 + bob),
		Vector2(6.0 * _facing, -86.0 + bob),
		Vector2(24.0 * _facing, -70.0 + bob),
		Vector2(18.0 * _facing, -30.0 + bob),
	])
	draw_colored_polygon(torso, armor)
	draw_polyline(PackedVector2Array([torso[1], torso[2], torso[3]]), rim, 2.0, true)

	# Heavy piston ramming arm
	var arm_reach: float = 16.0 if _ram_timer > 0.0 else 4.0
	var shoulder: Vector2 = Vector2(6.0 * _facing, -64.0 + bob)
	var fist: Vector2 = Vector2(_facing * (24.0 + arm_reach), -40.0 + bob)
	draw_line(shoulder, fist, Color("#1a222b"), 11.0, true)
	draw_circle(fist, 8.0, Color("#24303c"), true, -1.0, true)

	# Visor Eye Slit
	if state != State.STUNNED:
		draw_rect(Rect2(_facing * 12.0 - 4.0, -72.0 + bob, 10.0, 4.0), eye_col)

	# Diegetic Possession Stability Arc
	if state == State.POSSESSED:
		var ratio: float = clampf(_stability / max_stability, 0.0, 1.0)
		draw_arc(Vector2(0.0, -98.0), 15.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color("#62f2ff", 0.92), 2.8, true)
