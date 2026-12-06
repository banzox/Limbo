extends SceneTree

const DISPLAY_CASES: Dictionary[Vector2i, Vector2i] = {
	Vector2i(640, 360): Vector2i(1280, 720),
	Vector2i(1600, 720): Vector2i(1600, 720),
	Vector2i(1024, 768): Vector2i(960, 720),
	Vector2i(768, 768): Vector2i(864, 720),
	Vector2i(540, 780): Vector2i(864, 720),
	Vector2i(1800, 600): Vector2i(1728, 720),
}

var _failures: int = 0
var _input: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var logical: Rect2 = Rect2(0.0, 0.0, 1000.0, 500.0)
	var transform: Transform2D = Transform2D(Vector2(1.5, 0.0), Vector2(0.0, 1.5), Vector2(50.0, 30.0))
	var cutout: Rect2 = Rect2(110.0, 60.0, 1440.0, 690.0)
	_check(ScreenLayout.map_safe_rect(logical, transform, cutout).is_equal_approx(Rect2(40.0, 20.0, 960.0, 460.0)),
		"Cutout coordinates map to the letterboxed viewport")
	_check(ScreenLayout.map_safe_rect(logical, transform, Rect2()) == logical,
		"Missing Android insets fall back to the viewport")

	_input = root.get_node("InputManager")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_check(change_scene_to_file("res://scenes/ui/title.tscn") == OK, "Title scene loads")
	for physical: Vector2i in DISPLAY_CASES:
		await _resize(physical)
		_check(root.content_scale_size == DISPLAY_CASES[physical], "Render budget at %s" % physical)
		for name: String in ["BeginJourney", "Settings", "CopyStartupReport"]:
			_check(_button_fits(name), "%s stays visible at %s" % [name, physical])
		var settings: Button = current_scene.find_child("Settings", true, false) as Button
		settings.pressed.emit()
		await _frames(3)
		_check(_button_fits("Back"), "Settings Back stays visible at %s" % physical)
		var back: Button = current_scene.find_child("Back", true, false) as Button
		back.pressed.emit()
		await _frames(3)

	var game: Node = root.get_node("GameManager")
	game.call(&"open_journey", false)
	_input.call(&"set_touch_enabled", true)
	await _frames(8)
	var controls: CanvasLayer = _input.get(&"touch_controls") as CanvasLayer
	for physical: Vector2i in DISPLAY_CASES:
		await _resize(physical)
		_check(_button_fits("Pause"), "Pause stays visible at %s" % physical)
		for action: StringName in [&"jump", &"grab", &"crouch"]:
			var center: Vector2 = controls.call(&"_get_button_center", action)
			_check(root.get_visible_rect().has_point(center), "%s stays visible at %s" % [action, physical])
			_touch(1, center, true)
			_check(bool(_input.call(&"is_%s_pressed" % action)), "%s responds at %s" % [action, physical])
			_touch(1, center, false)

	var grab: Vector2 = controls.call(&"_get_button_center", &"grab")
	_touch(2, grab, true)
	await _resize(Vector2i(1024, 768))
	_check(not bool(_input.call(&"is_grab_pressed")), "Resizing releases the previous touch")
	var audio: Node = root.get_node("AudioManager")
	audio.call(&"stop_level_ambience")
	audio.call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.25).timeout
	print("Screen layout: %d failures" % _failures)
	quit(int(_failures > 0))


func _resize(physical: Vector2i) -> void:
	root.size = physical
	await create_timer(0.18).timeout
	await _frames(2)


func _frames(count: int) -> void:
	for frame: int in range(count):
		await process_frame


func _button_fits(name: String) -> bool:
	var button: Button = current_scene.find_child(name, true, false) as Button
	return button != null and button.is_visible_in_tree() and root.get_visible_rect().encloses(button.get_global_rect())


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	root.push_input(event, true)


func _check(result: bool, label: String) -> void:
	print("PASS: " if result else "FAIL: ", label)
	if not result:
		_failures += 1
