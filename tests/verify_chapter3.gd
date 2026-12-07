extends SceneTree

var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_verify")


func _verify() -> void:
	var save: Node = root.get_node("SaveManager")
	var input: Node = root.get_node("InputManager")
	save.call(&"set_save_path_for_testing", "user://verify_chapter3.json")
	save.call(&"load_data")
	save.call(&"reset_progress")

	var err: Error = change_scene_to_file("res://scenes/ui/title.tscn")
	_assert(err == OK, "Title opens for Chapter 3 launch")
	await process_frame
	await process_frame

	var chapters_btn: Button = current_scene.find_child("Chapters", true, false) as Button
	_assert(chapters_btn != null, "Chapters button exists on Title")
	if chapters_btn == null:
		await _finish()
		return
	chapters_btn.pressed.emit()
	await process_frame

	var ch3_btn: Button = current_scene.find_child("Chapter3", true, false) as Button
	_assert(ch3_btn != null, "Chapter3 button exists in Chapters dialog")
	if ch3_btn == null:
		await _finish()
		return
	ch3_btn.pressed.emit()
	for _i: int in range(6):
		await process_frame

	var room: Node = current_scene
	_assert(room != null and room.name == "Chapter03", "Chapter 3 scene loads cleanly")
	var boy: Node2D = room.get_node_or_null("Boy") as Node2D
	var stalker: Node2D = room.get_node_or_null("Mechanics/HiveStalker_1") as Node2D
	var sw: Node2D = room.get_node_or_null("Mechanics/ToggleSwitch_Hive1") as Node2D
	var door: Node2D = room.get_node_or_null("Mechanics/BlastDoor_Hive") as Node2D
	var bridge: Node2D = room.get_node_or_null("Mechanics/HiveBridge_1") as Node2D
	var alcove: Node2D = room.get_node_or_null("Mechanics/StealthAlcove_Hive1") as Node2D
	_assert(boy != null and stalker != null and sw != null and door != null and bridge != null and alcove != null,
		"Chapter 3 key nodes (Boy, HiveStalker_1, BlastDoor_Hive, HiveBridge_1, StealthAlcove) exist")
	if boy == null or stalker == null or sw == null:
		await _finish()
		return

	boy.call(&"respawn_at", Vector2(640.0, 270.0))
	await _physics_frames(8)
	var embers: Array = save.call(&"get_collectibles", 3) as Array
	_assert(embers.has("ch3_entry"), "Ember_Entry is collected and saved for Chapter 3")

	boy.call(&"respawn_at", Vector2(2760.0, 265.0))
	await _physics_frames(3)
	input.call(&"set_simulated_input", Vector2.ZERO, {"grab": true}, true)
	await _physics_frames(3)
	input.call(&"clear_simulated_input")
	_assert(bool(sw.get(&"is_on")) and bool(stalker.call(&"is_stunned")),
		"ToggleSwitch_Hive1 stuns HiveStalker_1")

	var beacon: Node2D = room.get_node_or_null("Mechanics/BeaconArrival") as Node2D
	if beacon != null:
		boy.call(&"respawn_at", beacon.global_position)
		await _physics_frames(6)
	_assert(bool(save.call(&"is_level_completed", 3)), "Reaching DawnBeacon completes Chapter 3")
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
	print("Chapter 3: %d failures" % _failures)
	quit(int(_failures > 0))
