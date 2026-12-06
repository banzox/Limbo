extends SceneTree

## Automated end-to-end verification suite for Phase 1.

const TEST_ROOM_PATH: String = "res://scenes/test/movement_test_room.tscn"
const TEMP_SAVE_PATH: String = "user://verify_phase1_save.json"

var _failures: Array[String] = []
var _room: Node2D = null
var _boy: Boy = null


func _init() -> void:
	call_deferred(&"_run_all")


func _run_all() -> void:
	print("=== PHASE 1 VERIFICATION START ===")
	await process_frame

	_test_autoloads_and_buses()
	_test_save_manager_roundtrip()

	var err: Error = change_scene_to_file(TEST_ROOM_PATH)
	_assert(err == OK, "Load movement_test_room.tscn succeeds")
	await process_frame
	await process_frame

	_room = current_scene as Node2D
	_assert(_room != null, "Current scene is MovementTestRoom")
	if _room == null:
		_finish()
		return

	_boy = _room.get_node_or_null("Boy") as Boy
	_assert(_boy != null, "Boy node exists in test room")
	if _boy == null:
		_finish()
		return

	await _step_physics(4)

	await _test_skeleton_ik_and_head_look()
	await _test_planted_boots()
	await _test_run_walk_jump_coyote_buffer()
	await _test_crouch_crawl_and_ceiling_lock()
	await _test_ledge_grab_and_mantle()
	await _test_push_and_pull_crate()
	await _test_ladder_climb()
	await _test_rope_swing_climb_launch()
	await _test_water_wade_swim_dive()
	await _test_checkpoint_ragdoll_respawn()
	await _test_touch_controls_and_camera()

	_finish()


func _test_autoloads_and_buses() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var audio_mgr: Node = root.get_node_or_null("AudioManager")
	var input_mgr: Node = root.get_node_or_null("InputManager")
	var game_mgr: Node = root.get_node_or_null("GameManager")

	_assert(save_mgr != null, "Autoload SaveManager present")
	_assert(audio_mgr != null, "Autoload AudioManager present")
	_assert(input_mgr != null, "Autoload InputManager present")
	_assert(game_mgr != null, "Autoload GameManager present")

	for bus in ["Master", "Ambience", "SFX", "Music"]:
		_assert(AudioServer.get_bus_index(bus) >= 0, "Audio bus exists: %s" % bus)

	if audio_mgr != null:
		for sfx in [&"step_dirt", &"step_stone", &"step_metal", &"step_wood", &"step_water", &"step_snow", &"jump", &"land_soft", &"land_heavy", &"grab", &"splash", &"bubble", &"checkpoint", &"death"]:
			_assert(bool(audio_mgr.call(&"has_sfx", sfx)), "Procedural SFX synthesized: %s" % String(sfx))


func _test_save_manager_roundtrip() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	if save_mgr == null:
		return
	save_mgr.call(&"set_save_path_for_testing", TEMP_SAVE_PATH)
	save_mgr.call(&"load_data")
	save_mgr.call(&"set_setting", "quality", 2, true)
	save_mgr.call(&"save_checkpoint", 1, "cp_test", Vector2(123.0, 456.0))
	save_mgr.call(&"load_data")
	_assert(int(save_mgr.call(&"get_setting", "quality", 0)) == 2, "SaveManager quality setting round-trip")
	var cp: Dictionary = save_mgr.call(&"get_checkpoint", 1) as Dictionary
	_assert(cp.get("id", "") == "cp_test" and is_equal_approx(float(cp.get("x", 0.0)), 123.0), "SaveManager checkpoint round-trip")
	if FileAccess.file_exists(TEMP_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SAVE_PATH))


func _test_skeleton_ik_and_head_look() -> void:
	print("[Test] Skeleton2D, IK, Head-Look")
	_assert(_boy.rig != null and _boy.rig.skeleton != null, "Boy Skeleton2D created")
	var poses: Dictionary = _boy.rig.get_bone_world_poses()
	_assert(poses.size() == 11, "BoyRig exports all 11 ragdoll bone poses (got %d)" % poses.size())

	# Place Boy on Zone 1 uphill slope to verify ground Foot IK raycasts
	await _teleport_boy(Vector2(320.0, 376.0))
	await _step_physics(8)
	_assert(_boy.is_on_floor(), "Boy grounded on Zone 1 slope")
	var feet: Dictionary = _boy.rig.get_foot_ik_targets()
	var left_foot: Vector2 = feet.get("left", Vector2.ZERO) as Vector2
	var right_foot: Vector2 = feet.get("right", Vector2.ZERO) as Vector2
	_assert(absf(left_foot.y - _boy.global_position.y) < 20.0 and absf(right_foot.y - _boy.global_position.y) < 20.0, "Foot IK targets track ground slope")

	# Place Boy near TunnelExitPOI (1105, 345) and verify head-look angle responds
	await _teleport_boy(Vector2(1070.0, 399.0))
	await _step_physics(20)
	var angle_near_poi: float = _boy.rig.get_head_look_angle_rad()
	_assert(angle_near_poi < -0.08, "Head-look tilts upward toward nearby POIMarker (angle=%.3f)" % angle_near_poi)


func _test_planted_boots() -> void:
	var input_mgr: Node = root.get_node("InputManager")
	await _teleport_boy(Vector2(82.0, 399.0))
	input_mgr.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
	var stationary_ticks: int = 0
	var previous_l: float = INF
	var previous_r: float = INF
	for index: int in range(39):
		await _step_physics(1)
		var left_x: float = _boy.rig.bone_foot_l.global_position.x
		var right_x: float = _boy.rig.bone_foot_r.global_position.x
		if _boy.velocity.x > 100.0 and (absf(left_x - previous_l) < 0.65 or absf(right_x - previous_r) < 0.65):
			stationary_ticks += 1
		previous_l = left_x
		previous_r = right_x
	input_mgr.call(&"clear_simulated_input")
	_assert(stationary_ticks >= 6, "Running boots hold ground contact between strides (found %d frames)" % stationary_ticks)


func _test_run_walk_jump_coyote_buffer() -> void:
	print("[Test] Walk, Run, Variable Jump, Coyote Time, Jump Buffer")
	var input_mgr: Node = root.get_node_or_null("InputManager")

	# Analog walk
	await _teleport_boy(Vector2(80.0, 399.0))
	await _step_physics(4)
	input_mgr.call(&"set_simulated_input", Vector2(0.35, 0.0), {}, true)
	await _step_physics(16)
	_assert(_boy.state == Boy.State.WALK, "Analog 0.35 enters WALK state (got %s)" % _boy.get_state_name())
	_assert(_boy.velocity.x > 40.0 and _boy.velocity.x < 130.0, "Walk velocity in expected range (%.1f)" % _boy.velocity.x)

	# Full run + decel
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {}, true)
	await _step_physics(22)
	_assert(_boy.state == Boy.State.RUN and _boy.velocity.x > 210.0, "Full stick enters RUN speed > 210 (state=%s vx=%.1f)" % [_boy.get_state_name(), _boy.velocity.x])
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, true)
	await _step_physics(22)
	_assert(_boy.state == Boy.State.IDLE and absf(_boy.velocity.x) < 5.0, "Decelerates back to IDLE")

	# Variable jump height: short tap vs full hold
	await _teleport_boy(Vector2(120.0, 399.0))
	await _step_physics(4)
	var start_y: float = _boy.global_position.y
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"jump": true}, true)
	await _step_physics(3)
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"jump": false}, true)
	var short_min_y: float = start_y
	for _i in range(45):
		await _step_physics(1)
		short_min_y = minf(short_min_y, _boy.global_position.y)
		if _boy.is_on_floor() and _i > 6:
			break
	var short_height: float = start_y - short_min_y

	await _teleport_boy(Vector2(120.0, 399.0))
	await _step_physics(4)
	start_y = _boy.global_position.y
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"jump": true}, true)
	var full_min_y: float = start_y
	for _i in range(48):
		await _step_physics(1)
		full_min_y = minf(full_min_y, _boy.global_position.y)
		if _boy.velocity.y > 0.0:
			input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"jump": false}, true)
	var full_height: float = start_y - full_min_y
	_assert(full_height > short_height + 22.0, "Variable jump height: full (%.1f) > short tap (%.1f)" % [full_height, short_height])

	# Coyote time: step off Platform A right edge (x = 1385, y = 292) then jump mid-air within 0.10s
	await _teleport_boy(Vector2(1380.0, 291.0))
	await _step_physics(4)
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {}, true)
	var left_floor: bool = false
	for _i in range(18):
		await _step_physics(1)
		if not _boy.is_on_floor():
			left_floor = true
			break
	_assert(left_floor, "Boy stepped off ledge for coyote test")
	await _step_physics(3) # ~0.05s in air (< 0.12s coyote)
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {"jump": true}, true)
	await _step_physics(2)
	_assert(_boy.state == Boy.State.JUMP and _boy.velocity.y < -300.0, "Coyote time jump triggers in air (state=%s vy=%.1f)" % [_boy.get_state_name(), _boy.velocity.y])
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, true)

	# Jump buffer: press jump ~0.06s before landing on flat floor
	await _teleport_boy(Vector2(120.0, 355.0))
	_boy.velocity = Vector2(0.0, 260.0)
	await _step_physics(2)
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"jump": true}, true)
	var buffered_jumped: bool = false
	for _i in range(15):
		await _step_physics(1)
		if _boy.velocity.y < -350.0:
			buffered_jumped = true
			break
	_assert(buffered_jumped, "Jump buffer triggers jump immediately upon landing")
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)

	await _teleport_boy(Vector2(120.0, 355.0))
	_boy.velocity.y = 260.0
	await _step_physics(2)
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"jump": true}, true)
	await _step_physics(2)
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, true)
	var launch_speed: float = 0.0
	for frame: int in range(13):
		await physics_frame
		launch_speed = minf(launch_speed, _boy.velocity.y)
	_assert(launch_speed < -240.0 and launch_speed > -350.0, "A buffered tap stays a short jump after landing")
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)


func _test_crouch_crawl_and_ceiling_lock() -> void:
	print("[Test] Crouch, Crawl Tunnel & Ceiling Check")
	var input_mgr: Node = root.get_node_or_null("InputManager")

	await _teleport_boy(Vector2(820.0, 399.0))
	await _step_physics(4)
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"crouch": true}, true)
	await _step_physics(4)
	_assert(_boy.state == Boy.State.CROUCH and _boy.is_crouching(), "Crouch shrinks collider cleanly")

	# Crawl into tunnel x = 850..1045
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {"crouch": true}, true)
	await _step_physics(65)
	_assert(_boy.state == Boy.State.CRAWL and _boy.global_position.x > 880.0 and _boy.global_position.x < 1035.0, "Crawling inside tunnel (x=%.1f state=%s)" % [_boy.global_position.x, _boy.get_state_name()])

	# Release crouch under ceiling -> stays crouched!
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {"crouch": false}, true)
	await _step_physics(12)
	_assert(_boy.is_crouching(), "Ceiling ray keeps Boy crouched under low overhang")

	# Continue out past x = 1045 -> stands up automatically
	await _step_physics(95)
	_assert(_boy.global_position.x > 1055.0 and not _boy.is_crouching(), "Boy exits tunnel and stands up automatically (x=%.1f crouch=%s)" % [_boy.global_position.x, str(_boy.is_crouching())])
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)


func _test_ledge_grab_and_mantle() -> void:
	print("[Test] Ledge Grab & Mantle Climb")
	var input_mgr: Node = root.get_node_or_null("InputManager")

	# Stand right before Platform A (x = 1240, top_y = 292) and jump toward ledge corner
	await _teleport_boy(Vector2(1216.0, 399.0))
	await _step_physics(4)
	input_mgr.call(&"set_simulated_input", Vector2(0.8, 0.0), {"jump": true}, true)
	var grabbed_ledge: bool = false
	for _i in range(45):
		await _step_physics(1)
		if _boy.state == Boy.State.LEDGE_HANG:
			grabbed_ledge = true
			break
	_assert(grabbed_ledge, "Boy catches LEDGE_HANG on Platform A edge (state=%s)" % _boy.get_state_name())

	# Climb up onto ledge
	input_mgr.call(&"set_simulated_input", Vector2(0.0, -1.0), {}, true)
	var climbed_onto_top: bool = false
	for _i in range(36):
		await _step_physics(1)
		if _boy.state == Boy.State.IDLE and _boy.global_position.y < 296.0 and _boy.global_position.x > 1238.0:
			climbed_onto_top = true
			break
	_assert(climbed_onto_top, "Boy mantles cleanly onto Platform A top (pos=(%.1f, %.1f))" % [_boy.global_position.x, _boy.global_position.y])
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)


func _test_push_and_pull_crate() -> void:
	print("[Test] Push & Pull Heavy Crate")
	var input_mgr: Node = root.get_node_or_null("InputManager")
	var crate: PushableBox = _room.get("push_box") as PushableBox
	_assert(crate != null, "Zone 4 PushableBox exists")
	if crate == null:
		return

	crate.reset_state()
	var start_crate_x: float = crate.global_position.x
	await _teleport_boy(Vector2(start_crate_x - 45.0, 399.0))
	await _step_physics(4)

	# Hold Grab + push right
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {"grab": true}, true)
	await _step_physics(45)
	_assert(_boy.state == Boy.State.PUSH_PULL, "Boy enters PUSH_PULL when gripping crate (state=%s pos=%s floor=%s crate=%s)" % [_boy.get_state_name(), str(_boy.global_position), str(_boy.is_on_floor()), str(crate.global_position)])
	_assert(crate.global_position.x > start_crate_x + 35.0, "Crate pushed right (dx=%.1f)" % (crate.global_position.x - start_crate_x))

	var pushed_x: float = crate.global_position.x
	# Hold Grab + pull left
	input_mgr.call(&"set_simulated_input", Vector2(-1.0, 0.0), {"grab": true}, true)
	await _step_physics(35)
	_assert(crate.global_position.x < pushed_x - 20.0, "Crate pulled back left (dx=%.1f)" % (crate.global_position.x - pushed_x))
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)


func _test_ladder_climb() -> void:
	print("[Test] Ladder Climb")
	var input_mgr: Node = root.get_node_or_null("InputManager")

	await _teleport_boy(Vector2(2364.0, 399.0))
	await _step_physics(4)
	input_mgr.call(&"set_simulated_input", Vector2(0.0, -1.0), {}, true)
	var entered_ladder: bool = false
	var reached_top: bool = false
	for _i in range(130):
		await _step_physics(1)
		if _boy.state == Boy.State.LADDER_CLIMB:
			entered_ladder = true
		if entered_ladder and _boy.global_position.y <= 186.0:
			reached_top = true
			break
	_assert(entered_ladder and reached_top, "Boy climbs Zone 5 ladder to viaduct top (y=%.1f)" % _boy.global_position.y)
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)


func _test_rope_swing_climb_launch() -> void:
	print("[Test] Rope Grab, Climb, Swing Pump & Launch")
	var input_mgr: Node = root.get_node_or_null("InputManager")
	var rope: PhysicsRope = _room.get("swing_rope") as PhysicsRope
	_assert(rope != null, "Zone 6 PhysicsRope exists")
	if rope == null:
		return

	rope.reset_state()
	await _teleport_boy(Vector2(2550.0, 179.0))
	input_mgr.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
	for _i in range(40):
		await _step_physics(1)
		if _boy.global_position.x >= 2650.0:
			break
	_assert(_boy.is_on_floor(), "Boy reaches the viaduct takeoff on foot")
	input_mgr.call(&"set_simulated_input", Vector2.RIGHT, {"jump": true, "grab": true}, true)
	var grabbed_rope: bool = false
	for _i in range(60):
		await _step_physics(1)
		if _boy.state == Boy.State.ROPE_SWING:
			grabbed_rope = true
			break
	_assert(grabbed_rope, "Boy grabs PhysicsRope cleanly (state=%s)" % _boy.get_state_name())

	var init_y: float = _boy.global_position.y
	# Climb down rope slightly
	input_mgr.call(&"set_simulated_input", Vector2(0.0, 1.0), {}, true)
	await _step_physics(18)
	_assert(_boy.global_position.y > init_y + 10.0, "Boy climbs down rope (dy=%.1f)" % (_boy.global_position.y - init_y))

	# Pump swing right then jump launch
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {}, true)
	await _step_physics(35)
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {"jump": true}, true)
	await _step_physics(3)
	_assert(_boy.state == Boy.State.JUMP and _boy.velocity.y < -200.0, "Rope jump launches Boy with upward velocity (state=%s vel=%s)" % [_boy.get_state_name(), str(_boy.velocity)])
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)


func _test_water_wade_swim_dive() -> void:
	print("[Test] Water Wade, Swim Surface & Dive Oxygen")
	var input_mgr: Node = root.get_node_or_null("InputManager")

	# Wading shelf at x = 3380, y = 440 (water surface y = 410 -> depth = 30px)
	await _teleport_boy(Vector2(3380.0, 439.0))
	await _step_physics(10)
	_assert(_boy.state == Boy.State.WADE, "Shallow water shelf triggers WADE (state=%s)" % _boy.get_state_name())

	# Deep pool surface
	await _teleport_boy(Vector2(3560.0, 460.0))
	await _step_physics(12)
	_assert(_boy.state == Boy.State.SWIM_SURFACE, "Deep water enters SWIM_SURFACE (state=%s)" % _boy.get_state_name())

	# Dive underwater & verify oxygen depletes
	var start_o2: float = _boy.oxygen
	input_mgr.call(&"set_simulated_input", Vector2(0.4, 1.0), {"crouch": true}, true)
	await _step_physics(90) # 1.5 seconds underwater
	_assert(_boy.state == Boy.State.SWIM_DIVE, "Holding dive enters SWIM_DIVE (state=%s)" % _boy.get_state_name())
	_assert(_boy.global_position.y > 490.0 and _boy.oxygen < start_o2 - 0.8, "Oxygen depletes during underwater dive (y=%.1f o2=%.2f)" % [_boy.global_position.y, _boy.oxygen])

	# Surface back up & verify oxygen refills
	input_mgr.call(&"set_simulated_input", Vector2(0.0, -1.0), {"crouch": false}, true)
	await _step_physics(90)
	_assert(_boy.state == Boy.State.SWIM_SURFACE and _boy.oxygen > start_o2 - 0.5, "Surfacing refills oxygen (state=%s o2=%.2f)" % [_boy.get_state_name(), _boy.oxygen])

	var surface_y: float = _boy.global_position.y
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {"jump": true}, true)
	await _step_physics(11)
	_assert(_boy.state == Boy.State.JUMP and _boy.global_position.y < surface_y - 42.0,
		"Water jump breaks the surface without re-entering swim")
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)


func _test_checkpoint_ragdoll_respawn() -> void:
	print("[Test] Checkpoint, Ragdoll Death & Automatic Respawn")
	var input_mgr: Node = root.get_node_or_null("InputManager")
	var cp2: Checkpoint = _room.get("checkpoint_2") as Checkpoint
	_assert(cp2 != null, "Checkpoint_Spikes exists")

	# Touch Checkpoint 2
	await _teleport_boy(Vector2(4085.0, 399.0))
	await _step_physics(8)
	_assert(cp2.activated, "Checkpoint_Spikes ignited on player entry")

	# Walk into SpikeHazard at x = 4235
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {}, true)
	var died: bool = false
	for _i in range(55):
		await _step_physics(1)
		if _boy.state == Boy.State.DEAD:
			died = true
			break
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)
	await _step_physics(2)
	_assert(died, "SpikeHazard triggers Boy DEAD state")
	_assert(is_instance_valid(_boy.active_ragdoll) and _boy.active_ragdoll.get_part_count() == 11, "BoyRagdoll spawns with 11 articulated silhouette parts")
	_assert(is_instance_valid(_boy.active_ragdoll) and _boy.active_ragdoll.get_pelvis_world_position().distance_to(_boy.global_position) < 90.0, "BoyRagdoll spawns at exact death site (rag=%s boy=%s)" % [str(_boy.active_ragdoll.get_pelvis_world_position()), str(_boy.global_position)])

	# Allow half a second for the ragdoll beat and checkpoint reset.
	var respawned: bool = false
	for _i in range(30):
		await _step_physics(1)
		if _boy.state != Boy.State.DEAD and not is_instance_valid(_boy.active_ragdoll):
			respawned = true
			break
	await _step_physics(25)
	_assert(respawned, "Boy automatically respawns alive after death transition")
	_assert(_boy.global_position.distance_to(cp2.global_position) < 25.0, "Boy respawns at active Checkpoint_Spikes (pos=%s)" % str(_boy.global_position))


func _test_touch_controls_and_camera() -> void:
	print("[Test] Virtual Touch Controls & CameraZone")
	var input_mgr: Node = root.get_node_or_null("InputManager")
	var cam: CinematicCamera = _room.get("camera") as CinematicCamera
	_assert(cam != null, "CinematicCamera exists")

	await _teleport_boy(Vector2(4085.0, 399.0))
	await _step_physics(4)
	input_mgr.call(&"set_touch_enabled", true)
	_assert(bool(input_mgr.get(&"touch_enabled")), "InputManager enables virtual touch controls")
	var controls: CanvasLayer = input_mgr.get(&"touch_controls") as CanvasLayer
	var canvas: Control = controls.get_node("TouchCanvas") as Control
	var origin: Vector2 = canvas.size * Vector2(0.2, 0.7)
	_send_touch(0, origin, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = origin + Vector2(95.0, 0.0)
	controls.call(&"_input", drag)
	var jump: Vector2 = controls.call(&"_get_button_center", &"jump")
	var grab: Vector2 = controls.call(&"_get_button_center", &"grab")
	var crouch: Vector2 = controls.call(&"_get_button_center", &"crouch")
	_send_touch(1, jump, true)
	_send_touch(2, grab, true)
	_send_touch(3, crouch, true)
	for action: StringName in [&"jump", &"grab", &"crouch"]:
		_assert(bool(input_mgr.call(&"_is_action_pressed", action)), "Touch holds " + String(action))
	_send_touch(2, grab, false)
	_send_touch(3, crouch, false)
	await _step_physics(4)
	_assert(_boy.velocity.x > 5.0 and _boy.state == Boy.State.JUMP, "Floating joystick and jump work together")
	_send_touch(1, jump, false)
	_send_touch(0, drag.position, false)
	for action: StringName in [&"jump", &"grab", &"crouch"]:
		_assert(not bool(input_mgr.call(&"_is_action_pressed", action)), "Touch releases " + String(action))
	input_mgr.call(&"set_touch_enabled", false)

	# Verify CameraZone triggers near distant beacon (x = 4450)
	await _teleport_boy(Vector2(4575.0, 399.0))
	await _step_physics(35)
	_assert(cam.zoom.x < 1.0, "Beacon CameraZone smoothly zooms camera out (zoom=%.3f)" % cam.zoom.x)


func _send_touch(index: int, position: Vector2, pressed: bool) -> void:
	var input_mgr: Node = root.get_node("InputManager")
	var controls: CanvasLayer = input_mgr.get(&"touch_controls") as CanvasLayer
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	controls.call(&"_input", event)


func _teleport_boy(pos: Vector2) -> void:
	_boy.respawn_at(pos)
	var cam: CinematicCamera = _room.get("camera") as CinematicCamera
	if cam != null:
		cam.snap_to_target()
	await _step_physics(2)


func _step_physics(frames: int) -> void:
	for _i in range(frames):
		await physics_frame


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS: ", msg)
	else:
		print("  FAIL: ", msg)
		_failures.append(msg)


func _finish() -> void:
	print("=== PHASE 1 VERIFICATION SUMMARY ===")
	root.get_node("AudioManager").call(&"stop_level_ambience")
	root.get_node("AudioManager").call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.12).timeout
	if _failures.is_empty():
		print("ALL CHECKS PASSED (0 failures)")
		quit(0)
	else:
		print("FAILURES (%d):" % _failures.size())
		for f in _failures:
			print("  - ", f)
		quit(1)
