class_name Boy
extends CharacterBody2D

## Player controller: full fluid movement state machine, physics interactions, and ragdoll death.

signal state_changed(old_state: State, new_state: State)
signal oxygen_changed(ratio: float)
signal possession_changed(host: Node2D)

enum State {
	IDLE,
	WALK,
	RUN,
	JUMP,
	FALL,
	LAND,
	CROUCH,
	CRAWL,
	LEDGE_HANG,
	LEDGE_CLIMB,
	LADDER_CLIMB,
	ROPE_SWING,
	PUSH_PULL,
	WADE,
	SWIM_SURFACE,
	SWIM_DIVE,
	DEAD,
	SHADOW_DASH,
	POSSESSING,
}

const POSSESS_RANGE: float = 380.0
const DASH_DURATION: float = 0.24
const DASH_COOLDOWN: float = 0.40

var rig_lighting: bool = true

const MAX_RUN_SPEED: float = 250.0
const WALK_SPEED: float = 115.0
const CRAWL_SPEED: float = 95.0
const WADE_SPEED: float = 175.0
const SWIM_SPEED: float = 160.0
const LADDER_SPEED: float = 135.0
const ROPE_CLIMB_SPEED: float = 110.0

const GROUND_ACCEL: float = 1575.0
const GROUND_DECEL: float = 1850.0
const AIR_ACCEL: float = 920.0
const AIR_DECEL: float = 260.0
const AIR_TURN_ACCEL: float = 1220.0

const JUMP_VELOCITY: float = -505.0
const GRAVITY: float = 1400.0
const MAX_FALL_SPEED: float = 840.0
const LETHAL_FALL_SPEED: float = 790.0
const LETHAL_FALL_DROP: float = 520.0

const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.14
const MAX_OXYGEN: float = 18.0
const SWIM_ENTRY_DEPTH: float = 50.0
const SWIM_ESCAPE_GRACE: float = 0.40

const RAGDOLL_SCENE: PackedScene = preload("res://scenes/player/boy_ragdoll.tscn")

var state: State = State.IDLE
var facing_dir: float = 1.0
var oxygen: float = MAX_OXYGEN
var active_ragdoll: BoyRagdoll = null

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _buffered_jump_released: bool = false
var _land_timer: float = 0.0
var _ledge_cooldown: float = 0.0
var _rope_cooldown: float = 0.0
var _ladder_cooldown: float = 0.0
var _bubble_timer: float = 0.0
var _swim_escape_timer: float = 0.0

var _was_crouching_input: bool = false
var _slide_timer: float = 0.0
var _slide_cooldown: float = 0.0
var _slide_dir: float = 1.0
var _turn_puff_cooldown: float = 0.0
var _is_crouching_shape: bool = false
var _fall_peak_y: float = 0.0
var _last_air_vy: float = 0.0
var _was_grounded: bool = false

# Ledge hang / climb
var _ledge_corner: Vector2 = Vector2.ZERO
var _ledge_climb_timer: float = 0.0
var _ledge_climb_start: Vector2 = Vector2.ZERO
var _ledge_climb_end: Vector2 = Vector2.ZERO

# Ladder
var _active_ladder: ClimbableLadder = null
var _ladder_climb_phase: float = 0.0

# Rope
var _grabbed_rope: PhysicsRope = null
var _rope_seg_idx: int = 0
var _rope_seg_t: float = 0.5

# Push / Pull
var _push_box: PushableBox = null
var _push_effort: float = 1.0

# Water
var _active_water: WaterVolume = null

# Shadow Possession
var possessed_host: Node2D = null
var _dash_timer: float = 0.0
var _dash_cooldown: float = 0.0
var _dash_start: Vector2 = Vector2.ZERO
var _dash_target: Node2D = null
var _dash_trail: Array[Vector2] = []
var _eject_invuln: float = 0.0
var _pulse_ring_timer: float = 0.0
var _nearby_host: Node2D = null

# Pooled dust/splash puffs
var _puff_pool: ObjectPool = null

@onready var rig: BoyRig = $RigRoot
@onready var _stand_col: CollisionShape2D = $StandingCollider
@onready var _crouch_col: CollisionShape2D = $CrouchCollider
@onready var _ceil_ray_l: RayCast2D = $CeilingRayL
@onready var _ceil_ray_r: RayCast2D = $CeilingRayR
@onready var _ledge_above_ray: RayCast2D = $LedgeAboveRay
@onready var _ledge_chest_ray: RayCast2D = $LedgeChestRay
@onready var _ledge_top_ray: RayCast2D = $LedgeTopRay
@onready var _push_ray_r: RayCast2D = $PushRayR
@onready var _push_ray_l: RayCast2D = $PushRayL
@onready var _detector_area: Area2D = $DetectorArea


func _enter_tree() -> void:
	var body_rig: BoyRig = get_node("RigRoot") as BoyRig
	body_rig.use_eye_light = rig_lighting


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 4
	collision_mask = 1 | 2 | 8
	floor_snap_length = 8.0
	floor_max_angle = deg_to_rad(46.0)
	floor_constant_speed = true
	_fall_peak_y = global_position.y

	if rig != null and not rig.foot_planted.is_connected(_on_foot_planted):
		rig.foot_planted.connect(_on_foot_planted)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"register_player", self, global_position)

	call_deferred(&"_setup_puff_pool")


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	_tick_timers(delta)
	_update_water_overlap()

	var im: Node = get_node_or_null("/root/InputManager")
	var input_vec: Vector2 = im.call(&"get_move_vector") as Vector2 if im != null else Vector2.ZERO
	var jump_just_pressed: bool = bool(im.call(&"is_jump_just_pressed")) if im != null else false
	var jump_just_released: bool = bool(im.call(&"is_jump_just_released")) if im != null else false
	var grab_pressed: bool = bool(im.call(&"is_grab_pressed")) if im != null else false
	var crouch_pressed: bool = bool(im.call(&"is_crouch_pressed")) if im != null else false
	var possess_just_pressed: bool = bool(im.call(&"is_possess_just_pressed")) if im != null else false

	if state == State.SHADOW_DASH:
		_process_shadow_dash(delta)
		return
	if state == State.POSSESSING:
		if possess_just_pressed:
			var chain_next: Node2D = _find_best_possess_target()
			if chain_next != null:
				eject_from_host(false, chain_next)
			else:
				eject_from_host(false)
			return
		_process_possessing(delta)
		return

	_nearby_host = _find_best_possess_target()
	if possess_just_pressed and _try_start_shadow_dash():
		return

	if jump_just_pressed:
		_jump_buffer_timer = JUMP_BUFFER_TIME
		_buffered_jump_released = false
	elif jump_just_released and _jump_buffer_timer > 0.0:
		_buffered_jump_released = true

	match state:
		State.IDLE, State.WALK, State.RUN, State.LAND, State.CROUCH, State.CRAWL, State.WADE:
			_process_grounded_or_air(delta, input_vec, jump_just_released, grab_pressed, crouch_pressed)
		State.JUMP, State.FALL:
			_process_grounded_or_air(delta, input_vec, jump_just_released, grab_pressed, crouch_pressed)
		State.LEDGE_HANG:
			_process_ledge_hang(input_vec, jump_just_pressed, crouch_pressed)
		State.LEDGE_CLIMB:
			_process_ledge_climb(delta)
		State.LADDER_CLIMB:
			_process_ladder_climb(delta, input_vec, jump_just_pressed)
		State.ROPE_SWING:
			_process_rope_swing(delta, input_vec, jump_just_pressed, crouch_pressed)
		State.PUSH_PULL:
			_process_push_pull(delta, input_vec, jump_just_pressed, grab_pressed)
		State.SWIM_SURFACE:
			_process_swim_surface(delta, input_vec, jump_just_pressed)
		State.SWIM_DIVE:
			_process_swim_dive(delta, input_vec)

	_was_crouching_input = crouch_pressed
	_update_rig(delta)
	if _nearby_host != null or _pulse_ring_timer > 0.0 or not _dash_trail.is_empty():
		queue_redraw()


func is_sliding() -> bool:
	return _slide_timer > 0.0


func get_state_name() -> String:
	return State.keys()[int(state)]


func get_surface_under_feet() -> SurfaceTag.SurfaceType:
	if state == State.WADE or state == State.SWIM_SURFACE or state == State.SWIM_DIVE:
		return SurfaceTag.SurfaceType.WATER
	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var col: KinematicCollision2D = get_slide_collision(i)
			if col != null and col.get_normal().y < -0.5:
				return SurfaceTag.get_surface_from_collider(col.get_collider(), SurfaceTag.SurfaceType.STONE)
	return SurfaceTag.SurfaceType.STONE


func is_crouching() -> bool:
	return _is_crouching_shape


func is_invulnerable() -> bool:
	return state == State.SHADOW_DASH or state == State.POSSESSING or _eject_invuln > 0.0


func is_possessing() -> bool:
	return state == State.POSSESSING and is_instance_valid(possessed_host)


func die(cause: StringName = &"spike", impulse: Vector2 = Vector2.ZERO) -> void:
	if state == State.DEAD or state == State.SHADOW_DASH or state == State.POSSESSING or _eject_invuln > 0.0:
		return
	_release_push_box()
	_grabbed_rope = null
	_active_ladder = null
	var death_vel: Vector2 = Vector2(velocity.x, _last_air_vy)
	_set_state(State.DEAD)
	velocity = Vector2.ZERO

	_stand_col.set_deferred(&"disabled", true)
	_crouch_col.set_deferred(&"disabled", true)
	if rig != null:
		rig.visible = false

	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"death", 0.08, -2.0)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.55, 0.35)

	var poses: Dictionary = rig.get_bone_world_poses() if rig != null else {}
	var pose_facing: float = rig.facing_dir if rig != null else facing_dir
	call_deferred(&"_spawn_ragdoll", poses, death_vel, pose_facing, cause, impulse)

	if gm != null:
		gm.call(&"on_player_died", cause, global_position)


func _spawn_ragdoll(poses: Dictionary, death_vel: Vector2, dir: float, cause: StringName, impulse: Vector2) -> void:
	if state != State.DEAD or RAGDOLL_SCENE == null or get_parent() == null:
		return
	if is_instance_valid(active_ragdoll):
		active_ragdoll.queue_free()
	var rag: BoyRagdoll = RAGDOLL_SCENE.instantiate() as BoyRagdoll
	if rag != null:
		rag.global_position = global_position
		get_parent().add_child(rag)
		rag.spawn_from_poses(poses, death_vel, dir, cause, impulse)
		active_ragdoll = rag


func respawn_at(pos: Vector2) -> void:
	if is_instance_valid(possessed_host):
		if possessed_host.has_method(&"on_ejected"):
			possessed_host.call(&"on_ejected", false)
		possessed_host = null
	_dash_target = null
	_dash_timer = 0.0
	_dash_cooldown = 0.0
	_dash_trail.clear()
	_eject_invuln = 0.0
	_pulse_ring_timer = 0.0
	_nearby_host = null

	if is_instance_valid(active_ragdoll):
		active_ragdoll.queue_free()
		active_ragdoll = null
	_release_push_box()
	_grabbed_rope = null
	_active_ladder = null
	_active_water = null

	var gm_cam: Node = get_node_or_null("/root/GameManager")
	if gm_cam != null:
		var cam: Variant = gm_cam.get(&"active_camera")
		if cam is Node2D and (cam as Node).has_method(&"set_follow_target_smooth"):
			(cam as Node).call(&"set_follow_target_smooth", self)

	global_position = pos
	velocity = Vector2.ZERO
	oxygen = MAX_OXYGEN
	oxygen_changed.emit(1.0)
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_buffered_jump_released = false
	_ledge_cooldown = 0.1
	_rope_cooldown = 0.15
	_ladder_cooldown = 0.15
	_fall_peak_y = pos.y
	_last_air_vy = 0.0
	_was_grounded = false
	_land_timer = 0.0
	_bubble_timer = 0.0
	_swim_escape_timer = 0.0
	_push_effort = 0.0
	_slide_timer = 0.0
	_slide_cooldown = 0.0
	_was_crouching_input = false
	_turn_puff_cooldown = 0.0

	_set_crouch_collider(false)
	if rig != null:
		rig.visible = true
		rig.reset_rig(pos)
	_set_state(State.IDLE)
	queue_redraw()


func _tick_timers(delta: float) -> void:
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_land_timer = maxf(0.0, _land_timer - delta)
	_ledge_cooldown = maxf(0.0, _ledge_cooldown - delta)
	_rope_cooldown = maxf(0.0, _rope_cooldown - delta)
	_ladder_cooldown = maxf(0.0, _ladder_cooldown - delta)
	_swim_escape_timer = maxf(0.0, _swim_escape_timer - delta)
	_slide_timer = maxf(0.0, _slide_timer - delta)
	_slide_cooldown = maxf(0.0, _slide_cooldown - delta)
	_turn_puff_cooldown = maxf(0.0, _turn_puff_cooldown - delta)
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_eject_invuln = maxf(0.0, _eject_invuln - delta)
	_pulse_ring_timer = maxf(0.0, _pulse_ring_timer - delta)


func _process_grounded_or_air(delta: float, input_vec: Vector2, jump_just_released: bool, grab_pressed: bool, crouch_pressed: bool) -> void:
	var grounded: bool = is_on_floor()
	if grounded:
		_coyote_timer = COYOTE_TIME
		_fall_peak_y = global_position.y
	else:
		_fall_peak_y = minf(_fall_peak_y, global_position.y)

	# Check water entry (deep water transitions directly into swim; shallow stays WADE when grounded).
	if _active_water != null and _swim_escape_timer <= 0.0:
		var submersion: float = _active_water.get_submersion_depth(global_position)
		var entry_depth: float = SWIM_ENTRY_DEPTH if grounded else 38.0
		if submersion >= entry_depth:
			_enter_swim_surface()
			return

	# Check Push/Pull entry when grounded and holding Grab near a PushableBox
	if grounded and grab_pressed and not _is_crouching_shape:
		var near_box: PushableBox = _detect_adjacent_box()
		if near_box != null:
			_enter_push_pull(near_box)
			return

	# Check Ladder entry
	if _ladder_cooldown <= 0.0 and (absf(input_vec.y) > 0.45 or (not grounded and grab_pressed)):
		var lad: ClimbableLadder = _find_overlapping_ladder()
		if lad != null:
			var wants_down_at_top: bool = input_vec.y > 0.45 and global_position.y <= lad.get_top_y() + 18.0
			var inside_span: bool = global_position.y > lad.get_top_y() + 6.0 and global_position.y <= lad.get_bottom_y() + 14.0
			if inside_span or wants_down_at_top:
				_enter_ladder(lad)
				return

	# Check Rope entry (auto when airborne near rope, or on Grab press)
	if _rope_cooldown <= 0.0 and (not grounded or grab_pressed):
		var rope_hit: Dictionary = _find_nearby_rope()
		if not rope_hit.is_empty():
			_enter_rope(rope_hit["rope"] as PhysicsRope, int(rope_hit["index"]), float(rope_hit["t"]))
			return

	# Crouch / Quick Slide / Crawl handling
	var crouch_just_pressed: bool = crouch_pressed and not _was_crouching_input
	if grounded and crouch_just_pressed and not _is_crouching_shape and _slide_cooldown <= 0.0 and absf(velocity.x) >= 185.0:
		_slide_timer = 0.24
		_slide_cooldown = 0.50
		_slide_dir = signf(velocity.x)
		_spawn_puff(global_position, Vector2(-_slide_dir * 38.0, -14.0), 6.2)
		var am_s: Node = get_node_or_null("/root/AudioManager")
		if am_s != null:
			am_s.call(&"play_sfx", &"near_miss", 0.06, -9.0, 1.35)

	var must_crouch: bool = _has_ceiling_above()
	var wants_crouch: bool = (grounded and (crouch_pressed or input_vec.y > 0.6)) or must_crouch or (_slide_timer > 0.0 and grounded)
	if _is_crouching_shape != wants_crouch:
		_set_crouch_collider(wants_crouch)

	# Horizontal acceleration & facing
	var target_speed: float = 0.0
	var mag_x: float = absf(input_vec.x)
	if _slide_timer > 0.0 and grounded:
		target_speed = _slide_dir * lerpf(CRAWL_SPEED * 1.1, 315.0, _slide_timer / 0.24)
		facing_dir = _slide_dir
	elif mag_x > 0.05:
		if _is_crouching_shape:
			target_speed = input_vec.x * CRAWL_SPEED
		elif _active_water != null and _active_water.get_submersion_depth(global_position) >= 6.0 and grounded:
			target_speed = signf(input_vec.x) * WADE_SPEED * clampf(mag_x, 0.35, 1.0)
		elif mag_x < 0.55:
			target_speed = signf(input_vec.x) * WALK_SPEED * (mag_x / 0.55)
		else:
			var run_blend: float = inverse_lerp(0.55, 1.0, mag_x)
			target_speed = signf(input_vec.x) * lerpf(WALK_SPEED, MAX_RUN_SPEED, run_blend)
		if not _is_crouching_shape or absf(input_vec.x) > 0.15:
			facing_dir = signf(input_vec.x)

	var braking: bool = absf(target_speed) <= 1.0 or target_speed * velocity.x < 0.0
	var reversing_fast: bool = grounded and target_speed * velocity.x < -10.0 and absf(velocity.x) > 165.0
	if reversing_fast and _turn_puff_cooldown <= 0.0:
		_turn_puff_cooldown = 0.18
		_spawn_puff(global_position, Vector2(signf(velocity.x) * 28.0, -12.0), 4.8)
	var accel: float = AIR_DECEL if absf(target_speed) <= 1.0 else AIR_ACCEL
	if grounded:
		accel = GROUND_DECEL * (1.28 if reversing_fast else 1.0) if braking else GROUND_ACCEL
	elif braking and absf(target_speed) > 1.0:
		accel = AIR_TURN_ACCEL
	velocity.x = move_toward(velocity.x, target_speed, accel * delta)

	# Jump with coyote time, including short taps buffered before landing.
	var cleared_to_jump: bool = _jump_buffer_timer > 0.0 and _coyote_timer > 0.0 and not must_crouch
	if cleared_to_jump:
		if _slide_timer > 0.0:
			velocity.x = _slide_dir * maxf(absf(velocity.x), 295.0)
		_slide_timer = 0.0
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_set_crouch_collider(false)
		velocity.y = JUMP_VELOCITY * 0.65 if _buffered_jump_released else JUMP_VELOCITY
		if rig != null:
			rig.trigger_jump_stretch()
		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null:
			am.call(&"play_sfx", &"jump", 0.08, -6.0)
		_spawn_puff(global_position, Vector2(0.0, -18.0), 5.5)
		_set_state(State.JUMP)

	# Variable jump height cut on early release
	if jump_just_released and velocity.y < -150.0 and not (cleared_to_jump and _buffered_jump_released):
		velocity.y *= 0.52

	# Gravity with subtle apex hang & crisper descent
	if not grounded:
		var g_mult: float = 1.0
		if absf(velocity.y) < 75.0:
			g_mult = 0.78
		elif velocity.y > 0.0:
			g_mult = 1.25
		velocity.y = minf(MAX_FALL_SPEED, velocity.y + GRAVITY * g_mult * delta)
	elif velocity.y > 0.0:
		velocity.y = 0.0

	_last_air_vy = velocity.y if not grounded else 0.0
	_was_grounded = grounded

	move_and_slide()

	var now_grounded: bool = is_on_floor()
	if not _was_grounded and now_grounded:
		_on_landed(_last_air_vy)
		if state == State.DEAD:
			return

	# Check Ledge Grab while airborne
	if not now_grounded and _ledge_cooldown <= 0.0 and velocity.y > -120.0:
		if _try_ledge_grab(input_vec):
			return

	# Resolve state for animation & audio
	if not now_grounded:
		_set_state(State.JUMP if velocity.y < 0.0 else State.FALL)
	elif _is_crouching_shape:
		_set_state(State.CRAWL if absf(velocity.x) > 15.0 else State.CROUCH)
	elif _active_water != null and _active_water.get_submersion_depth(global_position) >= 6.0:
		_set_state(State.WADE)
	elif _land_timer > 0.0 and absf(velocity.x) < 40.0:
		_set_state(State.LAND)
	elif absf(velocity.x) > 165.0:
		_set_state(State.RUN)
	elif absf(velocity.x) > 12.0:
		_set_state(State.WALK)
	else:
		_set_state(State.IDLE)


func _on_landed(impact_vy: float) -> void:
	var drop_dist: float = global_position.y - _fall_peak_y
	if _active_water == null and impact_vy >= LETHAL_FALL_SPEED and drop_dist >= LETHAL_FALL_DROP:
		die(&"fall", Vector2(0.0, 20.0))
		return

	if impact_vy > 210.0:
		var strength: float = clampf((impact_vy - 180.0) / 520.0, 0.15, 1.0)
		_land_timer = 0.12 if strength < 0.6 else 0.20
		if rig != null:
			rig.trigger_land_squash(strength)
		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null:
			am.call(&"play_sfx", &"land_heavy" if strength > 0.55 else &"land_soft", 0.08, -3.0 + strength * 3.0)
		var gm: Node = get_node_or_null("/root/GameManager")
		if strength > 0.65 and gm != null:
			gm.call(&"request_camera_shake", 0.24 * strength, 0.18)
		if strength > 0.35:
			_emit_noise(global_position, clampf(strength * 1.15, 0.4, 1.2))
		_spawn_puff(global_position, Vector2(-30.0, -14.0), 6.0)
		_spawn_puff(global_position, Vector2(30.0, -14.0), 6.0)


func _try_ledge_grab(input_vec: Vector2) -> bool:
	if _ledge_above_ray == null or _ledge_chest_ray == null or _ledge_top_ray == null:
		return false
	if input_vec.x * facing_dir < -0.25:
		return false

	_ledge_above_ray.position = Vector2(0.0, -64.0)
	_ledge_above_ray.target_position = Vector2(facing_dir * 20.0, 0.0)
	_ledge_chest_ray.position = Vector2(0.0, -44.0)
	_ledge_chest_ray.target_position = Vector2(facing_dir * 18.0, 0.0)
	_ledge_top_ray.position = Vector2(facing_dir * 16.0, -70.0)
	_ledge_top_ray.target_position = Vector2(0.0, 34.0)

	_ledge_above_ray.force_raycast_update()
	_ledge_chest_ray.force_raycast_update()
	_ledge_top_ray.force_raycast_update()

	if _ledge_above_ray.is_colliding():
		return false
	if not _ledge_chest_ray.is_colliding() or not _ledge_top_ray.is_colliding():
		return false
	if _ledge_top_ray.get_collision_normal().y > -0.7:
		return false

	var wall_x: float = _ledge_chest_ray.get_collision_point().x
	var top_y: float = _ledge_top_ray.get_collision_point().y
	if top_y < global_position.y - 68.0 or top_y > global_position.y - 26.0:
		return false

	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		Vector2(wall_x + facing_dir * 13.0, top_y - 4.0),
		Vector2(wall_x + facing_dir * 13.0, top_y - 54.0),
		1 | 8
	)
	if not space_state.intersect_ray(q).is_empty():
		return false

	_ledge_corner = Vector2(wall_x, top_y)
	global_position = _ledge_corner + Vector2(-facing_dir * 11.0, 50.0)
	velocity = Vector2.ZERO
	_set_crouch_collider(false)
	_set_state(State.LEDGE_HANG)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"grab", 0.08, -5.0)
	return true


func _process_ledge_hang(input_vec: Vector2, jump_just_pressed: bool, crouch_pressed: bool) -> void:
	velocity = Vector2.ZERO
	global_position = _ledge_corner + Vector2(-facing_dir * 11.0, 50.0)

	var drop: bool = crouch_pressed or input_vec.y > 0.55 or input_vec.x * facing_dir < -0.5
	if drop and not jump_just_pressed:
		_ledge_cooldown = 0.30
		_fall_peak_y = global_position.y
		_set_state(State.FALL)
	elif jump_just_pressed or input_vec.y < -0.45 or input_vec.x * facing_dir > 0.45:
		_jump_buffer_timer = 0.0
		_begin_mantle(_ledge_corner + Vector2(facing_dir * 14.0, -1.0))


func _begin_mantle(landing: Vector2) -> void:
	_ledge_climb_timer = 0.0
	_ledge_climb_start = global_position
	_ledge_climb_end = landing
	velocity = Vector2.ZERO
	_set_state(State.LEDGE_CLIMB)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"grab", 0.06, -4.0)


func _process_ledge_climb(delta: float) -> void:
	var duration: float = 0.30
	_ledge_climb_timer += delta
	var t: float = clampf(_ledge_climb_timer / duration, 0.0, 1.0)
	if t < 0.5:
		var up_t: float = t / 0.5
		var mid_pos: Vector2 = Vector2(_ledge_climb_start.x, lerpf(_ledge_climb_start.y, _ledge_climb_end.y, ease(up_t, -1.6)))
		global_position = mid_pos
	else:
		var fwd_t: float = (t - 0.5) / 0.5
		var top_y: float = _ledge_climb_end.y
		global_position = Vector2(lerpf(_ledge_climb_start.x, _ledge_climb_end.x, ease(fwd_t, -1.4)), top_y)

	if t >= 1.0:
		global_position = _ledge_climb_end
		velocity = Vector2.ZERO
		_fall_peak_y = global_position.y
		_set_state(State.IDLE)


func _enter_ladder(lad: ClimbableLadder) -> void:
	_active_ladder = lad
	velocity = Vector2.ZERO
	_set_crouch_collider(false)
	_fall_peak_y = global_position.y
	_set_state(State.LADDER_CLIMB)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"grab", 0.08, -5.0)


func _process_ladder_climb(delta: float, input_vec: Vector2, jump_just_pressed: bool) -> void:
	if _active_ladder == null or not is_instance_valid(_active_ladder):
		_set_state(State.FALL)
		return

	global_position.x = lerpf(global_position.x, _active_ladder.global_position.x, 1.0 - exp(-12.0 * delta))
	var climb_vy: float = input_vec.y * LADDER_SPEED
	global_position.y += climb_vy * delta
	if absf(climb_vy) > 5.0:
		var prev_phase: float = _ladder_climb_phase
		_ladder_climb_phase += delta * 9.5 * signf(climb_vy)
		if floorf(prev_phase / PI) != floorf(_ladder_climb_phase / PI):
			var am: Node = get_node_or_null("/root/AudioManager")
			if am != null:
				am.call(&"play_footstep", _active_ladder.get_surface_type(), 0.55)

	var top_y: float = _active_ladder.get_top_y()
	var bottom_y: float = _active_ladder.get_bottom_y()

	if jump_just_pressed:
		_jump_buffer_timer = 0.0
		_ladder_cooldown = 0.28
		velocity = Vector2(input_vec.x * 210.0, JUMP_VELOCITY * 0.82)
		if absf(input_vec.x) > 0.1:
			facing_dir = signf(input_vec.x)
		_active_ladder = null
		_set_state(State.JUMP)
		return

	if global_position.y <= top_y + 2.0 and input_vec.y < -0.1:
		var exit_offset: float = _active_ladder.top_exit_offset
		_ladder_cooldown = 0.32
		_active_ladder = null
		if not is_zero_approx(exit_offset):
			facing_dir = signf(exit_offset)
			_ledge_corner = Vector2(global_position.x + exit_offset * 0.55, top_y)
			_begin_mantle(Vector2(global_position.x + exit_offset, top_y - 2.0))
		else:
			global_position.y = top_y - 1.0
			velocity = Vector2.ZERO
			_set_state(State.IDLE)
		return

	if global_position.y >= bottom_y and input_vec.y > 0.1:
		global_position.y = bottom_y
		velocity = Vector2.ZERO
		_ladder_cooldown = 0.25
		_active_ladder = null
		_set_state(State.IDLE)
		return

	if absf(input_vec.x) > 0.65 and absf(input_vec.y) < 0.25 and is_on_floor():
		_ladder_cooldown = 0.25
		_active_ladder = null
		_set_state(State.WALK)


func _enter_rope(rope: PhysicsRope, seg_idx: int, seg_t: float) -> void:
	_grabbed_rope = rope
	_rope_seg_idx = clampi(seg_idx, 1, maxi(1, rope.get_segment_count() - 1))
	_rope_seg_t = clampf(seg_t, 0.0, 1.0)
	_set_crouch_collider(false)
	rope.apply_grab_impulse(_rope_seg_idx, velocity * 0.55)
	velocity = Vector2.ZERO
	_fall_peak_y = global_position.y
	_set_state(State.ROPE_SWING)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"grab", 0.08, -4.0)


func _process_rope_swing(delta: float, input_vec: Vector2, jump_just_pressed: bool, crouch_pressed: bool) -> void:
	if _grabbed_rope == null or not is_instance_valid(_grabbed_rope):
		_set_state(State.FALL)
		return

	if absf(input_vec.x) > 0.1:
		facing_dir = signf(input_vec.x)
		_grabbed_rope.apply_swing_force(_rope_seg_idx, Vector2(input_vec.x * 520.0, 0.0))

	if absf(input_vec.y) > 0.15:
		var seg_len: float = maxf(8.0, _grabbed_rope.get_segment_length())
		_rope_seg_t += (input_vec.y * ROPE_CLIMB_SPEED / seg_len) * delta
		while _rope_seg_t > 1.0 and _rope_seg_idx < _grabbed_rope.get_segment_count() - 1:
			_rope_seg_t -= 1.0
			_rope_seg_idx += 1
		while _rope_seg_t < 0.0 and _rope_seg_idx > 1:
			_rope_seg_t += 1.0
			_rope_seg_idx -= 1
		_rope_seg_t = clampf(_rope_seg_t, 0.0, 1.0)

	var grab_pt: Vector2 = _grabbed_rope.get_segment_world_point(_rope_seg_idx, _rope_seg_t)
	global_position = grab_pt + Vector2(0.0, 44.0)
	_fall_peak_y = global_position.y

	if jump_just_pressed:
		_jump_buffer_timer = 0.0
		var seg_vel: Vector2 = _grabbed_rope.get_segment_velocity(_rope_seg_idx)
		velocity = Vector2(seg_vel.x * 1.15 + input_vec.x * 107.0, minf(seg_vel.y * 0.5, 0.0) - 390.0)
		_grabbed_rope = null
		_rope_cooldown = 0.36
		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null:
			am.call(&"play_sfx", &"jump", 0.08, -5.0)
		_set_state(State.JUMP)
		return

	if crouch_pressed:
		velocity = _grabbed_rope.get_segment_velocity(_rope_seg_idx) * 0.7
		_grabbed_rope = null
		_rope_cooldown = 0.36
		_set_state(State.FALL)


func _enter_push_pull(box: PushableBox) -> void:
	_push_box = box
	add_collision_exception_with(box)
	facing_dir = signf(box.global_position.x - global_position.x)
	if absf(facing_dir) < 0.1:
		facing_dir = 1.0
	_set_state(State.PUSH_PULL)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"grab", 0.07, -6.0)


func _release_push_box() -> void:
	if is_instance_valid(_push_box):
		remove_collision_exception_with(_push_box)
		_push_box.apply_push_velocity(0.0)
	_push_box = null


func _process_push_pull(delta: float, input_vec: Vector2, jump_just_pressed: bool, grab_pressed: bool) -> void:
	if not grab_pressed or not is_instance_valid(_push_box) or not is_on_floor():
		_release_push_box()
		_set_state(State.IDLE)
		return

	var half_w: float = _push_box.get_half_size().x
	var dist_x: float = absf(_push_box.global_position.x - global_position.x)
	var dist_y: float = absf((_push_box.global_position.y + _push_box.get_half_size().y) - global_position.y)
	if dist_x > half_w + 38.0 or dist_y > 32.0:
		_release_push_box()
		_set_state(State.IDLE)
		return

	if jump_just_pressed:
		_jump_buffer_timer = 0.0
		_release_push_box()
		velocity.y = JUMP_VELOCITY
		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null:
			am.call(&"play_sfx", &"jump", 0.08, -6.0)
		_set_state(State.JUMP)
		return

	var move_x: float = input_vec.x
	var push_speed: float = clampf(134.0 - _push_box.box_mass * 4.0, 56.0, 118.0)
	var desired_vx: float = move_x * push_speed
	_push_effort = 1.0 if move_x * facing_dir >= 0.0 else -0.85

	if absf(move_x) > 0.08:
		_push_box.apply_push_velocity(desired_vx)
	else:
		_push_box.apply_push_velocity(0.0)

	var desired_boy_x: float = _push_box.global_position.x - facing_dir * (half_w + 11.5)
	velocity.x = clampf((desired_boy_x - global_position.x) / maxf(0.008, delta), -push_speed * 1.35, push_speed * 1.35)
	velocity.y = minf(MAX_FALL_SPEED, velocity.y + GRAVITY * delta)
	move_and_slide()


func _enter_swim_surface() -> void:
	_release_push_box()
	_set_crouch_collider(false)
	if state != State.SWIM_SURFACE and state != State.SWIM_DIVE:
		if _active_water != null and absf(velocity.y) > 45.0:
			_active_water.splash_at(global_position.x, clampf(velocity.y * 0.35, -140.0, 160.0))
			var am: Node = get_node_or_null("/root/AudioManager")
			if am != null:
				am.call(&"play_sfx", &"splash", 0.1, -4.0)
	_fall_peak_y = global_position.y
	_set_state(State.SWIM_SURFACE)


func _process_swim_surface(delta: float, input_vec: Vector2, jump_just_pressed: bool) -> void:
	if _active_water == null:
		_set_state(State.FALL)
		return

	var surf_y: float = _active_water.get_surface_y_at(global_position.x)
	var submersion: float = global_position.y - surf_y
	var input_manager: Node = get_node_or_null("/root/InputManager")
	var wants_dive: bool = input_manager != null and bool(input_manager.call(&"is_dive_pressed"))
	if submersion < SWIM_ENTRY_DEPTH and is_on_floor() and not wants_dive and not jump_just_pressed:
		_swim_escape_timer = 0.16
		_set_state(State.WADE)
		return

	if absf(input_vec.x) > 0.1:
		facing_dir = signf(input_vec.x)

	var target_vx: float = input_vec.x * SWIM_SPEED + _active_water.current_velocity.x * 0.45
	velocity.x = lerpf(velocity.x, target_vx, 1.0 - exp(-6.5 * delta))

	var target_y: float = surf_y + 44.0
	var vy_spring: float = clampf((target_y - global_position.y) * 9.5, -220.0, 220.0)
	velocity.y = lerpf(velocity.y, vy_spring, 1.0 - exp(-10.0 * delta))

	oxygen = minf(MAX_OXYGEN, oxygen + delta * 12.0)
	oxygen_changed.emit(oxygen / MAX_OXYGEN)

	if jump_just_pressed:
		_jump_buffer_timer = 0.0
		_swim_escape_timer = SWIM_ESCAPE_GRACE
		velocity.y = -440.0
		_active_water.splash_at(global_position.x, -125.0)
		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null:
			am.call(&"play_sfx", &"splash", 0.08, -4.0)
		_set_state(State.JUMP)
		return

	if wants_dive:
		velocity.y = 175.0
		_set_state(State.SWIM_DIVE)
		return

	move_and_slide()
	_fall_peak_y = global_position.y


func _process_swim_dive(delta: float, input_vec: Vector2) -> void:
	if _active_water == null:
		_set_state(State.FALL)
		return

	if absf(input_vec.x) > 0.1:
		facing_dir = signf(input_vec.x)

	var desired_vel: Vector2 = input_vec * (SWIM_SPEED * 0.92) + _active_water.current_velocity * 0.45
	if absf(input_vec.y) < 0.15:
		desired_vel.y -= 16.0
	velocity = velocity.lerp(desired_vel, 1.0 - exp(-6.0 * delta))

	var in_air_pocket: bool = _is_in_air_pocket()
	if in_air_pocket:
		oxygen = minf(MAX_OXYGEN, oxygen + delta * 12.0)
	else:
		oxygen = maxf(0.0, oxygen - delta)
		_bubble_timer -= delta
		if _bubble_timer <= 0.0:
			_bubble_timer = randf_range(0.65, 1.35)
			_spawn_puff(global_position + Vector2(facing_dir * 6.0, -54.0), Vector2(0.0, -45.0), 3.6)
			var am: Node = get_node_or_null("/root/AudioManager")
			if am != null:
				am.call(&"play_sfx", &"bubble", 0.12, -10.0)
		if oxygen <= 0.0:
			oxygen_changed.emit(0.0)
			die(&"drown", Vector2.ZERO)
			return
	oxygen_changed.emit(oxygen / MAX_OXYGEN)

	move_and_slide()
	_fall_peak_y = global_position.y

	var surf_y: float = _active_water.get_surface_y_at(global_position.x)
	var im: Node = get_node_or_null("/root/InputManager")
	var dive_held: bool = im != null and bool(im.call(&"is_dive_pressed"))
	if global_position.y <= surf_y + 42.0 and not dive_held:
		_set_state(State.SWIM_SURFACE)


func _update_rig(delta: float) -> void:
	if rig == null:
		return

	if state == State.PUSH_PULL and is_instance_valid(_push_box):
		var edge_x: float = _push_box.global_position.x - facing_dir * _push_box.get_half_size().x
		var hand_l: Vector2 = Vector2(edge_x, _push_box.global_position.y - 6.0)
		var hand_r: Vector2 = Vector2(edge_x, _push_box.global_position.y + 5.0)
		rig.set_hand_ik_targets(hand_l, hand_r, true)
	elif state == State.LEDGE_HANG:
		rig.set_hand_ik_targets(_ledge_corner, _ledge_corner + Vector2(facing_dir * 3.0, 2.0), true)
	elif state == State.LEDGE_CLIMB:
		rig.set_hand_ik_targets(_ledge_corner + Vector2(facing_dir * 4.0, 0.0), _ledge_corner + Vector2(facing_dir * 4.0, 0.0), _ledge_climb_timer < 0.18)
	elif state == State.LADDER_CLIMB and is_instance_valid(_active_ladder):
		var lx: float = _active_ladder.global_position.x
		var off_l: float = sin(_ladder_climb_phase) * 9.0
		var off_r: float = -sin(_ladder_climb_phase) * 9.0
		rig.set_hand_ik_targets(
			Vector2(lx + 4.0, global_position.y - 44.0 + off_l),
			Vector2(lx - 4.0, global_position.y - 44.0 + off_r),
			true
		)
	elif state == State.ROPE_SWING and is_instance_valid(_grabbed_rope):
		var grab_pt: Vector2 = _grabbed_rope.get_segment_world_point(_rope_seg_idx, _rope_seg_t)
		var rdir: Vector2 = _grabbed_rope.get_segment_direction(_rope_seg_idx)
		rig.set_hand_ik_targets(grab_pt, grab_pt - rdir * 7.0, true)
	else:
		rig.set_hand_ik_targets(Vector2.ZERO, Vector2.ZERO, false)

	var poi_override: Variant = null
	if state == State.PUSH_PULL and is_instance_valid(_push_box):
		poi_override = _push_box.global_position
	elif state == State.LEDGE_HANG:
		poi_override = _ledge_corner + Vector2(facing_dir * 20.0, -18.0)

	var pursuer_info: Dictionary = _query_nearest_pursuer()
	rig.update_pose(delta, {
		"state": int(state),
		"velocity": velocity,
		"is_grounded": is_on_floor(),
		"crouching": _is_crouching_shape,
		"sliding": _slide_timer > 0.0,
		"facing": facing_dir,
		"push_effort": _push_effort,
		"climb_phase": _ladder_climb_phase,
		"mantle_progress": clampf(_ledge_climb_timer / 0.30, 0.0, 1.0) if state == State.LEDGE_CLIMB else 0.0,
		"poi_world_override": poi_override,
		"pursuer_world": pursuer_info.get("world_pos", Vector2.ZERO),
		"chase_threat": float(pursuer_info.get("threat", 0.0)),
	})


func _query_nearest_pursuer() -> Dictionary:
	if get_tree() == null:
		return {}
	var best_threat: float = 0.0
	var best_pos: Vector2 = Vector2.ZERO
	for node: Node in get_tree().get_nodes_in_group(&"pursuers"):
		if is_instance_valid(node) and node.has_method(&"get_chase_focus"):
			var focus: Dictionary = node.call(&"get_chase_focus") as Dictionary
			var threat: float = float(focus.get("threat", 0.0))
			if bool(focus.get("active", false)) and threat > best_threat:
				best_threat = threat
				best_pos = focus.get("world_pos", Vector2.ZERO) as Vector2
	return {"threat": best_threat, "world_pos": best_pos}


func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	var prev: State = state
	state = new_state
	state_changed.emit(prev, new_state)


func _set_crouch_collider(crouch: bool) -> void:
	_is_crouching_shape = crouch
	if _stand_col != null:
		_stand_col.set_deferred(&"disabled", crouch)
	if _crouch_col != null:
		_crouch_col.set_deferred(&"disabled", not crouch)


func _has_ceiling_above() -> bool:
	if not _is_crouching_shape:
		return false
	for ray in [_ceil_ray_l, _ceil_ray_r]:
		if ray != null:
			ray.force_raycast_update()
			if ray.is_colliding():
				return true
	return false


func _detect_adjacent_box() -> PushableBox:
	var ray: RayCast2D = _push_ray_r if facing_dir >= 0.0 else _push_ray_l
	var alt: RayCast2D = _push_ray_l if facing_dir >= 0.0 else _push_ray_r
	for r in [ray, alt]:
		if r == null:
			continue
		r.force_raycast_update()
		if r.is_colliding() and r.get_collider() is PushableBox:
			return r.get_collider() as PushableBox
	return null


func _find_overlapping_ladder() -> ClimbableLadder:
	if _detector_area == null:
		return null
	for area in _detector_area.get_overlapping_areas():
		if area is ClimbableLadder:
			return area as ClimbableLadder
	return null


func _find_nearby_rope() -> Dictionary:
	var chest_pos: Vector2 = global_position + Vector2(0.0, -40.0)
	if _detector_area != null:
		for body in _detector_area.get_overlapping_bodies():
			if body.has_meta(&"rope_owner"):
				var owner_node: Variant = body.get_meta(&"rope_owner")
				if owner_node is PhysicsRope:
					var rope: PhysicsRope = owner_node as PhysicsRope
					var hit: Dictionary = rope.find_closest_segment(chest_pos)
					if float(hit.get("distance", INF)) <= 49.0:
						hit["rope"] = rope
						return hit
	return {}


func _update_water_overlap() -> void:
	_active_water = null
	if _detector_area != null:
		for area in _detector_area.get_overlapping_areas():
			if area is WaterVolume:
				_active_water = area as WaterVolume
				return
	if get_tree() != null:
		var chest_probe: Vector2 = global_position + Vector2(0.0, -8.0)
		for node in get_tree().get_nodes_in_group(&"water_volumes"):
			if node is WaterVolume:
				var w: WaterVolume = node as WaterVolume
				if w.contains_point(chest_probe) or w.contains_point(global_position):
					_active_water = w
					return


func _is_in_air_pocket() -> bool:
	if _detector_area != null:
		for area in _detector_area.get_overlapping_areas():
			if area.is_in_group(&"air_pockets"):
				return true
	if get_tree() != null:
		var head_pos: Vector2 = global_position + Vector2(0.0, -48.0)
		for node in get_tree().get_nodes_in_group(&"air_pockets"):
			if node is Node2D and (node as Node2D).global_position.distance_to(head_pos) <= 34.0:
				return true
	return false


func is_hidden_in_cover() -> bool:
	if not _is_crouching_shape or get_tree() == null:
		return false
	if _detector_area != null:
		for area: Area2D in _detector_area.get_overlapping_areas():
			if area.is_in_group(&"stealth_alcoves"):
				return true
	var center: Vector2 = global_position + Vector2(0.0, -18.0)
	for node: Node in get_tree().get_nodes_in_group(&"stealth_alcoves"):
		if is_instance_valid(node) and node.has_method(&"contains_point") and bool(node.call(&"contains_point", center)):
			return true
	return false


func _emit_noise(world_pos: Vector2, loudness: float) -> void:
	if get_tree() == null or loudness <= 0.05:
		return
	for node: Node in get_tree().get_nodes_in_group(&"sound_listeners"):
		if is_instance_valid(node) and node.has_method(&"on_sound_heard"):
			node.call(&"on_sound_heard", world_pos, loudness)


func _on_foot_planted(side: int) -> void:
	if state == State.DEAD or state == State.LADDER_CLIMB:
		return
	var surf: SurfaceTag.SurfaceType = get_surface_under_feet()
	var intensity: float = 0.85 if state == State.RUN else (0.45 if state == State.CRAWL else 0.62)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_footstep", int(surf), intensity)
	var feet: Dictionary = rig.get_foot_ik_targets()
	var foot_point: Vector2 = feet["left" if side == 0 else "right"]
	if surf == SurfaceTag.SurfaceType.WATER and _active_water != null:
		_active_water.splash_at(foot_point.x, 34.0)
	if absf(velocity.x) > 150.0 or surf == SurfaceTag.SurfaceType.WATER:
		_spawn_puff(foot_point + Vector2(0.0, 2.0), Vector2(-facing_dir * 22.0, -14.0), 4.2)
	var loudness: float = 0.15
	if not _is_crouching_shape and state == State.RUN:
		loudness = 1.0 if surf == SurfaceTag.SurfaceType.METAL else (0.15 if surf == SurfaceTag.SurfaceType.SNOW else 0.65)
	_emit_noise(foot_point, loudness)


func _setup_puff_pool() -> void:
	if get_parent() == null:
		return
	_puff_pool = ObjectPool.new()
	_puff_pool.name = "BoyPuffPool"
	add_child(_puff_pool)
	_puff_pool.setup(Callable(self, &"_create_puff_node"), get_parent(), 12, 24)


func _create_puff_node() -> Node:
	var p: PuffParticle = PuffParticle.new()
	return p


func _spawn_puff(world_pos: Vector2, vel: Vector2, radius: float) -> void:
	if _puff_pool == null:
		return
	var node: Node = _puff_pool.acquire()
	if node != null and node.has_method(&"trigger"):
		node.call(&"trigger", world_pos, vel, radius, _puff_pool)


func _find_best_possess_target() -> Node2D:
	if get_tree() == null:
		return null
	var best: Node2D = null
	var best_score: float = INF
	var origin: Vector2 = possessed_host.global_position if is_instance_valid(possessed_host) else global_position
	for node: Node in get_tree().get_nodes_in_group(&"possessable_hosts"):
		if not is_instance_valid(node) or node == possessed_host or not (node is Node2D):
			continue
		if node.has_method(&"can_be_possessed") and not bool(node.call(&"can_be_possessed")):
			continue
		var host_2d: Node2D = node as Node2D
		var anchor: Vector2 = host_2d.call(&"get_possess_anchor") as Vector2 if host_2d.has_method(&"get_possess_anchor") else host_2d.global_position
		var dist: float = origin.distance_to(anchor)
		if dist > POSSESS_RANGE:
			continue
		var align_penalty: float = 0.0 if signf(anchor.x - origin.x) == signf(facing_dir) else 45.0
		if dist + align_penalty < best_score:
			best_score = dist + align_penalty
			best = host_2d
	return best


func _try_start_shadow_dash() -> bool:
	if _dash_cooldown > 0.0:
		return false
	var host: Node2D = _find_best_possess_target()
	if host == null:
		_pulse_ring_timer = 0.35
		queue_redraw()
		return false
	_release_push_box()
	_grabbed_rope = null
	_active_ladder = null
	_dash_target = host
	_dash_start = global_position + Vector2(0.0, -24.0)
	_dash_timer = 0.0
	_dash_trail.clear()
	_dash_trail.append(_dash_start)
	_stand_col.set_deferred(&"disabled", true)
	_crouch_col.set_deferred(&"disabled", true)
	if rig != null:
		rig.visible = false
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"possess_enter", 0.05, -2.0, 1.0)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.16, 0.20)
		var cam: Variant = gm.get(&"active_camera")
		if cam is Node and (cam as Node).has_method(&"set_follow_target_smooth"):
			(cam as Node).call(&"set_follow_target_smooth", host)
	_set_state(State.SHADOW_DASH)
	queue_redraw()
	return true


func _process_shadow_dash(delta: float) -> void:
	if not is_instance_valid(_dash_target):
		_dash_trail.clear()
		if rig != null:
			rig.visible = true
		_set_crouch_collider(false)
		_set_state(State.FALL)
		return
	_dash_timer += delta
	var t: float = clampf(_dash_timer / DASH_DURATION, 0.0, 1.0)
	var ease_t: float = t * t * (3.0 - 2.0 * t)
	var anchor: Vector2 = _dash_target.call(&"get_possess_anchor") as Vector2 if _dash_target.has_method(&"get_possess_anchor") else _dash_target.global_position
	var arc_y: float = -sin(t * PI) * 28.0
	var next_pos: Vector2 = _dash_start.lerp(anchor, ease_t) + Vector2(0.0, arc_y)
	global_position = next_pos
	_dash_trail.append(next_pos)
	if _dash_trail.size() > 12:
		_dash_trail.remove_at(0)
	queue_redraw()
	if _dash_timer >= DASH_DURATION:
		_enter_possession(_dash_target)


func _enter_possession(host: Node2D) -> void:
	_dash_target = null
	_dash_trail.clear()
	possessed_host = host
	_stand_col.set_deferred(&"disabled", true)
	_crouch_col.set_deferred(&"disabled", true)
	if rig != null:
		rig.visible = false
	_set_state(State.POSSESSING)
	if host.has_method(&"on_possessed"):
		host.call(&"on_possessed", self)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		var cam: Variant = gm.get(&"active_camera")
		if cam is Node and (cam as Node).has_method(&"set_follow_target_smooth"):
			(cam as Node).call(&"set_follow_target_smooth", host)
	possession_changed.emit(host)
	queue_redraw()


func _process_possessing(_delta: float) -> void:
	if not is_instance_valid(possessed_host):
		eject_from_host(false)
		return
	global_position = possessed_host.global_position
	_fall_peak_y = global_position.y


func eject_from_host(forced_berserk: bool = false, chain_next: Node2D = null) -> void:
	var old_host: Node2D = possessed_host
	possessed_host = null
	var origin: Vector2 = old_host.global_position if is_instance_valid(old_host) else global_position
	if is_instance_valid(old_host) and old_host.has_method(&"on_ejected"):
		old_host.call(&"on_ejected", forced_berserk)
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_sfx", &"possess_eject", 0.05, -2.0, 1.0)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.24 if forced_berserk else 0.14, 0.25)

	possession_changed.emit(null)
	_eject_invuln = 0.55
	_dash_cooldown = 0.0 if chain_next != null else 0.30

	if chain_next != null and is_instance_valid(chain_next):
		global_position = origin + Vector2(0.0, -20.0)
		if _try_start_shadow_dash():
			return

	var eject_dir: float = -facing_dir
	global_position = origin + Vector2(eject_dir * 46.0, -10.0)
	_fall_peak_y = global_position.y
	velocity = Vector2(eject_dir * 135.0, -210.0)
	_set_crouch_collider(false)
	if rig != null:
		rig.visible = true
		rig.reset_rig(global_position)
	_set_state(State.FALL)
	if gm != null:
		var cam: Variant = gm.get(&"active_camera")
		if cam is Node and (cam as Node).has_method(&"set_follow_target_smooth"):
			(cam as Node).call(&"set_follow_target_smooth", self)
	queue_redraw()


func _draw() -> void:
	if _pulse_ring_timer > 0.0:
		var t: float = 1.0 - (_pulse_ring_timer / 0.35)
		var r: float = lerpf(18.0, 165.0, t)
		draw_arc(Vector2(0.0, -26.0), r, 0.0, TAU, 36, Color(0.45, 0.90, 1.0, (1.0 - t) * 0.55), 2.0, true)

	if state == State.SHADOW_DASH and _dash_trail.size() >= 2:
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in _dash_trail:
			pts.append(to_local(p))
		draw_polyline(pts, Color(0.42, 0.90, 1.0, 0.72), 6.5, true)
		draw_circle(Vector2.ZERO, 9.5, Color(0.75, 0.97, 1.0, 0.90), true, -1.0, true)
		return

	if _nearby_host != null and is_instance_valid(_nearby_host) and state != State.POSSESSING and state != State.DEAD:
		var anchor: Vector2 = _nearby_host.call(&"get_possess_anchor") as Vector2 if _nearby_host.has_method(&"get_possess_anchor") else _nearby_host.global_position
		var local_anchor: Vector2 = to_local(anchor)
		var pulse: float = 0.55 + 0.30 * sin(Time.get_ticks_msec() * 0.008)
		draw_arc(local_anchor, 24.0, 0.0, TAU, 28, Color(0.45, 0.92, 1.0, pulse), 1.8, true)
		draw_line(Vector2(0.0, -26.0), local_anchor, Color(0.45, 0.92, 1.0, pulse * 0.25), 1.2, true)
