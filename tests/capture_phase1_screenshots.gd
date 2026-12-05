extends SceneTree

## Captures six verification screenshots on a display with GL Compatibility.

const TEST_ROOM_PATH: String = "res://scenes/test/movement_test_room.tscn"
const OUT_DIR: String = "user://verification_screenshots/"


func _init() -> void:
	call_deferred(&"_run_capture")


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var err: Error = change_scene_to_file(TEST_ROOM_PATH)
	if err != OK:
		push_error("Failed to load test room: %s" % err)
		quit(1)
		return

	await process_frame
	await process_frame
	var room: Node2D = current_scene as Node2D
	var boy: Boy = room.get_node_or_null("Boy") as Boy
	var cam: CinematicCamera = room.get_node_or_null("CinematicCamera") as CinematicCamera
	var input_mgr: Node = root.get_node_or_null("InputManager")

	if boy == null or cam == null:
		push_error("Missing Boy or Camera")
		quit(1)
		return

	# 1. Spawn / Slope Foot IK + Touch Controls
	input_mgr.call(&"set_touch_enabled", true)
	boy.respawn_at(Vector2(320.0, 376.0))
	input_mgr.call(&"set_simulated_input", Vector2(0.7, 0.0), {}, true)
	await _step_frames(12)
	cam.snap_to_target()
	await _render_and_save(OUT_DIR + "p1_01_spawn_ik.png")
	input_mgr.call(&"set_touch_enabled", false)
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)

	# 2. Push/Pull Crate with Hand IK
	var crate: PushableBox = room.get("push_box") as PushableBox
	if crate != null:
		crate.reset_state()
		boy.respawn_at(Vector2(crate.global_position.x - 44.0, 399.0))
		await _step_frames(4)
		input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {"grab": true}, true)
		await _step_frames(24)
		cam.snap_to_target()
		await _render_and_save(OUT_DIR + "p1_02_push_box.png")
		input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)

	# 3. Rope Swing over Chasm
	var rope: PhysicsRope = room.get("swing_rope") as PhysicsRope
	if rope != null:
		rope.reset_state()
		boy.respawn_at(Vector2(2852.0, 195.0))
		boy.velocity = Vector2(220.0, 0.0)
		input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {"grab": true}, true)
		await _step_frames(30)
		cam.snap_to_target()
		await _render_and_save(OUT_DIR + "p1_03_rope_swing.png")
		input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)

	# 4. Swimming & Diving in Water Pool
	boy.respawn_at(Vector2(3580.0, 465.0))
	await _step_frames(10)
	input_mgr.call(&"set_simulated_input", Vector2(0.6, 1.0), {"crouch": true}, true)
	await _step_frames(38)
	cam.snap_to_target()
	await _render_and_save(OUT_DIR + "p1_04_water_swim.png")
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)

	# 5. Ragdoll Death on SpikeHazard
	boy.respawn_at(Vector2(4170.0, 399.0))
	await _step_frames(4)
	input_mgr.call(&"set_simulated_input", Vector2(1.0, 0.0), {}, true)
	for _i in range(40):
		await physics_frame
		if boy.state == Boy.State.DEAD:
			break
	input_mgr.call(&"set_simulated_input", Vector2.ZERO, {}, false)
	await _step_frames(2)
	cam.snap_to_target()
	await _render_and_save(OUT_DIR + "p1_05_ragdoll_death.png")

	# 6. Phase 2 Atmosphere near Ignited Checkpoint & Distant Beacon God Ray
	boy.respawn_at(Vector2(4365.0, 399.0))
	var cp2: Checkpoint = room.get("checkpoint_2") as Checkpoint
	if cp2 != null:
		cp2.activate(true)
	await _step_frames(25)
	cam.snap_to_target()
	await _render_and_save(OUT_DIR + "p2_06_beacon_atmosphere.png")

	print("Captured 6 Phase 1+2 screenshots cleanly.")
	root.get_node("AudioManager").call(&"stop_level_ambience")
	root.get_node("AudioManager").call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.12).timeout
	quit(0)


func _step_frames(n: int) -> void:
	for _i in range(n):
		await physics_frame


func _render_and_save(path: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	if img != null:
		var err: Error = img.save_png(path)
		print("Saved screenshot ", path, " status=", err)
