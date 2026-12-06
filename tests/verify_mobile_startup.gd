extends SceneTree

const REPORT_PATH: String = "user://journey-startup.txt"
const ARCHIVE_PATH: String = "user://journey-interrupted.txt"
var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_verify")


func _verify() -> void:
	var game: Node = root.get_node("GameManager")
	var save: Node = root.get_node("SaveManager")
	var input: Node = root.get_node("InputManager")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var menu_size: Vector2i = root.content_scale_size
	var menu_aspect: Window.ContentScaleAspect = root.content_scale_aspect
	var prefers_recovery: bool = OS.get_cmdline_user_args().has("--expect-report")
	save.call(&"set_save_path_for_testing", "user://verify_mobile_startup.json")
	save.call(&"load_data")
	save.call(&"reset_progress")
	_assert(bool(game.call(&"uses_safe_graphics")), "Compatibility is the default Android profile")
	if prefers_recovery:
		_assert(not String(game.get(&"startup_report")).is_empty(), "Previous interrupted startup was detected")
		_assert(FileAccess.file_exists(ARCHIVE_PATH), "Interrupted startup survives future title launches")
	_assert(bool(game.call(&"should_use_recovery")) == prefers_recovery,
		"Interrupted startup automatically selects Startup Recovery")

	var error: Error = change_scene_to_file("res://scenes/ui/title.tscn")
	_assert(error == OK, "Title opens with the mobile profile")
	await process_frame
	await process_frame
	var begin: Button = current_scene.find_child("BeginJourney", true, false) as Button
	if begin == null:
		_assert(false, "Begin Journey is present")
		await _finish()
		return
	_assert(current_scene.find_child("CopyStartupReport", true, false) != null,
		"Startup report is available even without a previous marker")
	input.call(&"set_touch_enabled", true)
	Input.emulate_mouse_from_touch = true
	await _tap(begin)
	for frame: int in range(8):
		await process_frame

	var room: Node = current_scene
	var boy: Boy = room.get_node_or_null("Boy") as Boy
	if boy == null:
		_assert(false, "Begin Journey opens the world via the actual menu control")
		await _finish()
		return
	_assert(bool(game.get(&"recovery_active")) == prefers_recovery, "The journey uses the chosen startup profile")
	if prefers_recovery:
		_assert(Engine.max_fps == 30 and root.content_scale_size.y == 648 and root.content_scale_size.x <= 1152
			and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP, "Recovery caps draw size and frame rate")
		var trace: String = FileAccess.get_file_as_string(REPORT_PATH)
		_assert(trace.contains("Recovery frame rendered after audio started"),
			"Recovery draws a frame between audio startup and enabling touch")
	_assert(room.get_node_or_null("PostProcessLayer") == null, "Mobile compatibility skips the screen-copy effect")
	_assert(_count_nodes(room, "PointLight2D") == 0 and _count_nodes(room, "LightOccluder2D") == 0,
		"Mobile compatibility skips dynamic lights and shadows")
	_assert(_count_shader_materials(room) == 0, "The room renders without custom shader materials in compatibility mode")
	var landscape: Sprite2D = room.get_node_or_null("AtmosphericBackdrop/Layer1_PaintedLandscapes/Landscape") as Sprite2D
	_assert(landscape != null and landscape.texture is AtlasTexture,
		"Mobile compatibility uses the painted parallax")
	var water: WaterVolume = room.get(&"water_pool") as WaterVolume
	var surface: Line2D = water.get_node("WaterSurface") as Line2D
	var initial_surface: PackedVector2Array = surface.points
	_assert(FileAccess.file_exists(REPORT_PATH), "Startup diagnostic is present while the room settles")
	var starting_x: float = boy.position.x
	input.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
	for frame: int in range(16):
		await physics_frame
	_assert(boy.position.x > starting_x + 20.0 and not bool(input.get(&"input_blocked")),
		"Game movement responds as soon as the mobile room opens")
	_assert(surface.points == initial_surface, "Offscreen water skips visual mesh updates")
	input.call(&"clear_simulated_input")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_assert(paused and bool(input.get(&"input_blocked")), "Android Back pauses gameplay")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_assert(not paused and not bool(input.get(&"input_blocked")), "Android Back resumes from pause")
	await create_timer(0.7).timeout
	var progress: String = FileAccess.get_file_as_string(REPORT_PATH)
	_assert(progress.contains("Gameplay running") and progress.contains("Android Back request"),
		"Startup report marks frame progress and Android Back requests")
	await create_timer(4.2).timeout
	_assert(not FileAccess.file_exists(REPORT_PATH), "Successful gameplay clears the startup diagnostic")
	if DisplayServer.get_name() != "headless":
		boy.respawn_at(Vector2(3810.0, 580.0))
		var camera: CinematicCamera = room.get_node("CinematicCamera") as CinematicCamera
		camera.snap_to_target()
		for frame: int in range(12):
			await physics_frame
		_assert(surface.points != initial_surface, "Visible basin updates its wave silhouette")
	game.call(&"open_title")
	await process_frame
	await process_frame
	_assert(current_scene.scene_file_path.ends_with("/title.tscn"), "The mobile room returns to the title")
	_assert(root.content_scale_size == menu_size and root.content_scale_aspect == menu_aspect,
		"Returning to the title restores its viewport")

	save.call(&"save_checkpoint", 1, "cp_chasm", Vector2(2610.0, 180.0))
	save.call(&"mark_collectible", 1, "tunnel")
	game.call(&"open_title")
	await process_frame
	await process_frame
	var new_journey: Button = current_scene.find_child("NewJourney", true, false) as Button
	if new_journey == null:
		_assert(false, "A saved game offers New Journey")
		await _finish()
		return
	await _tap(new_journey)
	var start_over: Button = current_scene.find_child("StartOver", true, false) as Button
	if start_over == null:
		_assert(false, "A touch on New Journey opens the confirmation")
		await _finish()
		return
	await _tap(start_over, false)
	_assert(not (save.call(&"get_checkpoint", 1) as Dictionary).is_empty(),
		"Start Over keeps the previous save during touch dispatch")
	for frame: int in range(8):
		await process_frame
	boy = current_scene.get_node_or_null("Boy") as Boy
	_assert(boy != null and absf(boy.position.x - 80.0) < 10.0,
		"Start Over loads the entrance via the actual touch controls")
	_assert((save.call(&"get_checkpoint", 1) as Dictionary).is_empty()
		and (save.call(&"get_collectibles", 1) as Array).is_empty(),
		"The fresh save commits once gameplay initializes")
	var trace: String = FileAccess.get_file_as_string(REPORT_PATH)
	_assert(trace.contains("Requested: New Journey") and trace.contains("First frame")
		and trace.contains("Enabling gameplay and touch controls"),
		"Restart diagnostics retain the requested route and completed startup steps")
	game.call(&"open_title")
	await process_frame
	await process_frame
	_assert(not FileAccess.file_exists(REPORT_PATH), "Leaving the world normally clears the pending marker")
	await _finish()


func _tap(button: Button, wait_after_release: bool = true) -> void:
	var button_center: Vector2 = button.get_global_rect().get_center()
	for down: bool in [true, false]:
		if DisplayServer.get_name() == "headless":
			# The dummy display has no OS input dispatch. Inject the mouse event a touch produces.
			var click: InputEventMouseButton = InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.position = button_center
			click.global_position = button_center
			root.push_input(click, true)
		else:
			var touch: InputEventScreenTouch = InputEventScreenTouch.new()
			touch.window_id = root.get_window_id()
			touch.index = 0
			touch.pressed = down
			touch.position = root.get_final_transform() * button_center
			Input.parse_input_event(touch)
			Input.flush_buffered_events()
		if down or wait_after_release:
			await process_frame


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
