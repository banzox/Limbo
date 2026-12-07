extends SceneTree

var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_verify")


func _verify() -> void:
	var save: Node = root.get_node("SaveManager")
	var game: Node = root.get_node("GameManager")
	var input: Node = root.get_node("InputManager")
	save.call(&"set_save_path_for_testing", "user://verify_chapter2.json")
	save.call(&"load_data")
	save.call(&"reset_progress")

	var err: Error = change_scene_to_file("res://scenes/ui/title.tscn")
	_assert(err == OK, "Title scene opens for Chapter 2 launch")
	await process_frame
	await process_frame

	var chapters_btn: Button = current_scene.find_child("Chapters", true, false) as Button
	_assert(chapters_btn != null, "Chapters button exists on Title")
	if chapters_btn == null:
		await _finish()
		return
	chapters_btn.pressed.emit()
	await process_frame

	var ch2_btn: Button = current_scene.find_child("Chapter2", true, false) as Button
	_assert(ch2_btn != null, "Chapter2 button exists in Chapters dialog")
	if ch2_btn == null:
		await _finish()
		return
	ch2_btn.pressed.emit()
	for _i: int in range(6):
		await process_frame

	var room: Node = current_scene
	_assert(room != null and room.name == "Chapter02", "Chapter 2 scene loads cleanly")
	var boy: Boy = room.get_node_or_null("Boy") as Boy
	_assert(boy != null, "Boy exists in Chapter 2")
	if boy == null:
		await _finish()
		return

	var snow_floor: Node = room.get_node_or_null("WorldGeometry/Section1_SnowApproach")
	var metal_floor: Node = room.get_node_or_null("WorldGeometry/Section2_IronDeck")
	_assert(snow_floor != null and SurfaceTag.get_surface_from_collider(snow_floor) == SurfaceTag.SurfaceType.SNOW,
		"Chapter 2 entrance ground uses SNOW surface")
	_assert(metal_floor != null and SurfaceTag.get_surface_from_collider(metal_floor) == SurfaceTag.SurfaceType.METAL,
		"Chapter 2 deck uses METAL surface")

	var switch_01: ToggleSwitch = room.get_node_or_null("Mechanics/ToggleSwitch_01") as ToggleSwitch
	var arc_01: ElectricHazard = room.get_node_or_null("Mechanics/ArcBarrier_01") as ElectricHazard
	_assert(switch_01 != null and arc_01 != null, "ToggleSwitch_01 and ArcBarrier_01 exist")
	if switch_01 != null and arc_01 != null:
		_assert(arc_01.is_live(), "ArcBarrier_01 starts live")
		boy.respawn_at(Vector2(1240.0, 265.0))
		await _physics_frames(3)
		input.call(&"set_simulated_input", Vector2.ZERO, {"grab": true}, true)
		await _physics_frames(3)
		input.call(&"clear_simulated_input")
		_assert(switch_01.is_on and not arc_01.is_live(), "Flipping ToggleSwitch_01 cuts power to ArcBarrier_01")

		var cp_catwalk: Checkpoint = room.get_node_or_null("Mechanics/Checkpoint_Catwalk") as Checkpoint
		if cp_catwalk != null:
			cp_catwalk.activate(true)
			game.call(&"set_checkpoint", cp_catwalk.global_position, cp_catwalk.checkpoint_id, true)
		arc_01.set_active(true)
		await _physics_frames(2)
		boy.respawn_at(Vector2(1420.0, 392.0))
		for _f: int in range(10):
			await physics_frame
			if boy.state == Boy.State.DEAD:
				break
		_assert(boy.state == Boy.State.DEAD, "Live ElectricHazard triggers Boy DEAD state")
		await process_frame
		_assert(boy.active_ragdoll != null, "ElectricHazard spawns BoyRagdoll")
		for _f: int in range(180):
			await physics_frame
			if boy.state != Boy.State.DEAD and absf(boy.global_position.x - 960.0) < 25.0:
				break
		_assert(boy.state != Boy.State.DEAD and absf(boy.global_position.x - 960.0) < 25.0,
			"Boy respawns at Checkpoint_Catwalk after electric death")
		await _physics_frames(45)

	boy.respawn_at(Vector2(610.0, 305.0))
	await _physics_frames(8)
	var embers: Array = save.call(&"get_collectibles", 2) as Array
	_assert(embers.has("ch2_snow"), "Ember_Snow is collected and saved for Chapter 2")

	var crumple: Node = room.get_node_or_null("Mechanics/CrumblingPlatform_1")
	var blast_door: Node = room.get_node_or_null("Mechanics/BlastDoor_Conduit")
	var alcove: Node = room.get_node_or_null("Mechanics/StealthAlcove_Foundry")
	_assert(crumple != null and blast_door != null and alcove != null,
		"Chapter 2 expanded acts include CrumblingPlatform, BlastDoor, and StealthAlcove")

	var beacon: Node2D = room.get_node_or_null("Mechanics/BeaconArrival") as Node2D
	if beacon != null:
		boy.respawn_at(beacon.global_position)
		await _physics_frames(5)
	_assert(bool(save.call(&"is_level_completed", 2)), "Reaching SanctuaryBeacon completes Chapter 2")
	var menu: Node = room.get_node_or_null("JourneyMenu")
	_assert(menu != null and int(menu.get(&"page")) == 5, "JourneyMenu opens completion screen")

	await _finish()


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
	print("Chapter 2: %d failures" % _failures)
	quit(int(_failures > 0))
