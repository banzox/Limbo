extends SceneTree

const REPORT_PATH: String = "user://journey-startup.txt"
var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_verify")


func _verify() -> void:
	var game: Node = root.get_node("GameManager")
	var save: Node = root.get_node("SaveManager")
	var input: Node = root.get_node("InputManager")
	save.call(&"set_save_path_for_testing", "user://verify_mobile_startup.json")
	save.call(&"load_data")
	save.call(&"reset_progress")
	_assert(bool(game.call(&"uses_safe_graphics")), "Compatibility is the default Android profile")
	if OS.get_cmdline_user_args().has("--expect-report"):
		_assert(not String(game.get(&"startup_report")).is_empty(), "Previous interrupted startup was detected")

	var error: Error = change_scene_to_file("res://scenes/ui/title.tscn")
	_assert(error == OK, "Title opens with the mobile profile")
	await process_frame
	await process_frame
	var begin: Button = current_scene.find_child("BeginJourney", true, false) as Button
	if begin == null:
		_assert(false, "Begin Journey is present")
		await _finish()
		return
	if OS.get_cmdline_user_args().has("--expect-report"):
		_assert(current_scene.find_child("CopyStartupReport", true, false) != null, "Recovery report is available from the title")
	input.call(&"set_touch_enabled", true)
	var button_center: Vector2 = begin.get_global_rect().get_center()
	for down: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = button_center
		click.global_position = button_center
		root.push_input(click, true)
		await process_frame
	for frame: int in range(4):
		await process_frame

	var room: Node = current_scene
	var boy: Boy = room.get_node_or_null("Boy") as Boy
	if boy == null:
		_assert(false, "Begin Journey opens the world via the actual menu control")
		await _finish()
		return
	_assert(room.get_node_or_null("PostProcessLayer") == null, "Mobile compatibility skips the screen-copy effect")
	_assert(_count_nodes(room, "PointLight2D") == 0 and _count_nodes(room, "LightOccluder2D") == 0,
		"Mobile compatibility skips dynamic lights and shadows")
	_assert(_count_shader_materials(room) == 0, "The room renders without custom shader materials in compatibility mode")
	_assert(FileAccess.file_exists(REPORT_PATH), "Startup diagnostic is present while the room settles")
	var starting_x: float = boy.position.x
	input.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
	for frame: int in range(16):
		await physics_frame
	_assert(boy.position.x > starting_x + 20.0 and not bool(input.get(&"input_blocked")),
		"Game movement responds as soon as the mobile room opens")
	input.call(&"clear_simulated_input")
	await create_timer(4.2).timeout
	_assert(not FileAccess.file_exists(REPORT_PATH), "Successful gameplay clears the startup diagnostic")
	game.call(&"open_title")
	await process_frame
	await process_frame
	_assert(current_scene.scene_file_path.ends_with("/title.tscn"), "The mobile room returns to the title")
	await _finish()


func _count_nodes(node: Node, type: String) -> int:
	var total: int = int(node.is_class(type))
	for child: Node in node.get_children():
		total += _count_nodes(child, type)
	return total


func _count_shader_materials(node: Node) -> int:
	var item: CanvasItem = node as CanvasItem
	var total: int = int(item != null and item.material is ShaderMaterial)
	for child: Node in node.get_children():
		total += _count_shader_materials(child)
	return total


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
	await create_timer(0.25).timeout
	print("Mobile startup: %d failures" % _failures)
	quit(int(_failures > 0))
