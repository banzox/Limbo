extends SceneTree

var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_verify")


func _verify() -> void:
	var save: Node = root.get_node("SaveManager")
	var game: Node = root.get_node("GameManager")
	var input: Node = root.get_node("InputManager")
	save.call(&"set_save_path_for_testing", "user://verify_chase_overhaul.json")
	save.call(&"load_data")
	save.call(&"reset_progress")

	# Part 1: Chapter 1 Quick Slide, GiantPursuer 2-bone IK, Chase Camera & DestructibleBarrier
	game.set(&"journey_active", true)
	game.set(&"resume_journey", false)
	var err: Error = change_scene_to_file("res://scenes/test/movement_test_room.tscn")
	_assert(err == OK, "Chapter 1 loads for chase overhaul check")
	await _frames(4)

	var room1: Node = current_scene
	var boy: Node2D = room1.get_node_or_null("Boy") as Node2D
	var pursuer: Node2D = room1.get_node_or_null("GiantPursuer") as Node2D
	var arch: Node2D = room1.get_node_or_null("Mechanics/ForestRottenArch") as Node2D
	var vent: Node2D = room1.get_node_or_null("Mechanics/TunnelDustVent") as Node2D
	var cam: Camera2D = room1.get_node_or_null("CinematicCamera") as Camera2D
	_assert(boy != null and pursuer != null and arch != null and vent != null and cam != null,
		"Chapter 1 chase nodes, barriers, and reactive props exist")
	if boy == null or pursuer == null or arch == null or cam == null:
		await _finish()
		return

	# Quick Slide check from sprint on open stone floor (Zone 5: x = 2250..2600)
	boy.call(&"respawn_at", Vector2(2255.0, 399.0))
	await _physics_frames(4)
	input.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
	await _physics_frames(26)
	input.call(&"set_simulated_input", Vector2.RIGHT, {"crouch": true}, true)
	await _physics_frames(2)
	var vel: Vector2 = boy.get(&"velocity") as Vector2
	_assert(bool(boy.call(&"is_sliding")) and bool(boy.call(&"is_crouching")) and absf(vel.x) > 220.0,
		"Sprinting crouch triggers Quick Slide burst")
	input.call(&"clear_simulated_input")
	await _physics_frames(18)

	# Trigger GiantPursuer chase through step (605), ForestRottenArch (680), pit (690..765), into Tunnel
	boy.call(&"respawn_at", Vector2(585.0, 400.0))
	await _physics_frames(3)
	var saw_warning: bool = false
	var saw_pursuit: bool = false
	var saw_cam_zoom: bool = false
	var jumped_step: bool = false
	var jumped_pit: bool = false
	for _i: int in range(320):
		await physics_frame
		var bx: float = boy.global_position.x
		var on_floor: bool = bool(boy.call(&"is_on_floor"))
		var jump_now: bool = false
		if not jumped_step and bx >= 585.0 and on_floor:
			jump_now = true
			jumped_step = true
		elif not jumped_pit and bx >= 666.0 and on_floor:
			jump_now = true
			jumped_pit = true
		var crouch_now: bool = bx >= 805.0
		var move_dir: Vector2 = Vector2.ZERO if bx >= 955.0 else Vector2.RIGHT
		input.call(&"set_simulated_input", move_dir, {"jump": jump_now, "crouch": crouch_now}, true)
		var ph: int = int(pursuer.get(&"phase"))
		if ph == 1:
			saw_warning = true
		if ph == 2:
			saw_pursuit = true
			if cam.zoom.x < 1.13:
				saw_cam_zoom = true
		if bool(arch.get(&"broken")) and saw_pursuit:
			break
	input.call(&"clear_simulated_input")
	_assert(saw_warning and saw_pursuit, "GiantPursuer enters WARNING and PURSUIT smoothly")
	_assert(saw_cam_zoom, "CinematicCamera widens framing dynamically during active chase")
	_assert(bool(arch.get(&"broken")), "GiantPursuer shatters ForestRottenArch during chase")
	_assert((pursuer.call(&"get_chase_focus") as Dictionary).has("active"),
		"Pursuer exposes unified get_chase_focus interface")

	# Part 2: Chapter 2 ArcStalker 4-Leg IK & Overload Switch Trap
	game.set(&"journey_active", true)
	game.set(&"active_chapter_id", 2)
	err = change_scene_to_file("res://scenes/levels/chapter_02.tscn")
	_assert(err == OK, "Chapter 2 loads for ArcStalker check")
	await _frames(4)

	var room2: Node = current_scene
	var boy2: Node2D = room2.get_node_or_null("Boy") as Node2D
	var stalker: Node2D = room2.get_node_or_null("Mechanics/ArcStalker") as Node2D
	var overload: Node2D = room2.get_node_or_null("Mechanics/ToggleSwitch_Overload") as Node2D
	var bulkhead: Node2D = room2.get_node_or_null("Mechanics/RustedBulkhead") as Node2D
	var alcove: Node2D = room2.get_node_or_null("Mechanics/StealthAlcove_Foundry") as Node2D
	var crumple: Node2D = room2.get_node_or_null("Mechanics/CrumblingPlatform_1") as Node2D
	var blast_door: Node2D = room2.get_node_or_null("Mechanics/BlastDoor_Conduit") as Node2D
	_assert(boy2 != null and stalker != null and overload != null and bulkhead != null and alcove != null and crumple != null and blast_door != null,
		"Chapter 2 ArcStalker, overload switch, RustedBulkhead, StealthAlcove, CrumblingPlatform, and BlastDoor exist")
	if boy2 != null and stalker != null and overload != null:
		boy2.call(&"respawn_at", Vector2(1525.0, 400.0))
		input.call(&"set_simulated_input", Vector2.ZERO, {"crouch": true}, true)
		await _physics_frames(4)
		_assert(bool(boy2.call(&"is_hidden_in_cover")), "Crouching inside StealthAlcove conceals Boy")
		input.call(&"clear_simulated_input")

		boy2.call(&"respawn_at", Vector2(1510.0, 400.0))
		await _physics_frames(10)
		var focus2: Dictionary = stalker.call(&"get_chase_focus") as Dictionary
		_assert(bool(stalker.call(&"is_stalking")) and bool(focus2.get("active", false)),
			"ArcStalker detects player on Iron Deck and begins STALK")
		boy2.call(&"respawn_at", Vector2(1760.0, 400.0))
		await _physics_frames(3)
		input.call(&"set_simulated_input", Vector2.ZERO, {"grab": true}, true)
		await _physics_frames(3)
		input.call(&"clear_simulated_input")
		_assert(bool(overload.get(&"is_on")) and bool(stalker.call(&"is_stunned")),
			"Flipping ToggleSwitch_Overload shocks and stuns ArcStalker")

	if boy2 != null and crumple != null and blast_door != null:
		boy2.call(&"respawn_at", Vector2(3340.0, 396.0))
		for _k: int in range(55):
			await physics_frame
			if bool(crumple.get(&"collapsed")):
				break
		_assert(bool(crumple.get(&"collapsed")), "Stepping on CrumblingPlatform triggers collapse")

		boy2.call(&"respawn_at", Vector2(3900.0, 400.0))
		await _physics_frames(2)
		blast_door.call(&"trigger_close")
		for _k: int in range(95):
			await physics_frame
			if bool(blast_door.get(&"closed")):
				break
		_assert(bool(blast_door.get(&"closed")), "BlastDoor lowers and seals shut cleanly")

	await _finish()


func _frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _physics_frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _assert(result: bool, label: String) -> void:
	if result:
		print("PASS: ", label)
	else:
		_failures += 1
		print("FAIL: ", label)


func _finish() -> void:
	var audio: Node = root.get_node("AudioManager")
	audio.call(&"stop_level_ambience")
	audio.call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.2).timeout
	print("Chase overhaul: %d failures" % _failures)
	quit(int(_failures > 0))
