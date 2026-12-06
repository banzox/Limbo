extends SceneTree

## Drives every obstruction in the playable room with the same actions a player can use.

var _boy: Boy
var _input: Node
var _game: Node
var _room: Node
var _failures: int = 0
var _deaths: int = 0
var _touch: CanvasLayer
var _touch_buttons: Dictionary[StringName, bool] = {}
var _stick_center: Vector2


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	_input = root.get_node("InputManager")
	_game = root.get_node("GameManager")
	_game.connect(&"player_died", _on_player_died)
	var save: Node = root.get_node("SaveManager")
	save.call(&"set_save_path_for_testing", "user://verify_continuous_route.json")
	save.call(&"load_data")
	save.call(&"reset_progress")
	save.call(&"set_setting", "quality", 0)
	save.call(&"set_setting", "camera_shake", false)
	save.call(&"set_volume", "master", 0.0)
	change_scene_to_file("res://scenes/ui/title.tscn")
	await process_frame
	await process_frame
	var begin: Button = current_scene.find_child("BeginJourney", true, false) as Button
	if begin == null:
		_assert(false, "The title offers Begin Journey")
		await _finish()
		return
	begin.pressed.emit()
	for frame: int in range(8):
		await process_frame
	_room = current_scene
	_boy = _room.get_node_or_null("Boy") as Boy
	if _boy == null:
		_assert(false, "The room spawns the player")
		await _finish()
		return

	if OS.get_cmdline_user_args().has("--touch"):
		_input.call(&"set_touch_enabled", true)
		_touch = _input.get(&"touch_controls") as CanvasLayer
		await process_frame
		var safe: Rect2 = ScreenLayout.safe_rect(root)
		_stick_center = safe.position + safe.size * Vector2(0.22, 0.68)
		_send_touch(6, _stick_center, true)

	var giant: Node = _room.get_node("GiantPursuer")
	var triggered: Array[int] = []
	giant.connect(&"trap_triggered", func(trap: int) -> void: triggered.append(trap))

	# Use the root to practice crouching while the giant is dormant.
	await _move_to(155.0)
	await _move_to(271.0, {"crouch": true}, 140)
	_assert(_boy.position.x >= 271.0 and not giant.visible, "Practice crouching safely before the first warning")
	await _move_to(585.0)
	_assert(giant.call(&"get_phase_name") == &"WARNING", "The forest trail gives a warning before the giant can attack")
	await _jump(14)
	await _move_to(672.0)
	await _jump(34)
	await _move_to(810.0)
	await _move_to(1058.0, {"crouch": true}, 220)
	_assert(triggered.size() == 1, "The tunnel slab drops only after the giant reaches the refuge")
	_assert(_boy.position.x >= 1058.0, "Crawl from the forest into the ruins")

	var gate: Node = _room.get(&"counterweight") as Node
	_assert(not bool(gate.get(&"latched")), "The counterweight starts locked")
	# Two ledges, then use the heavy crate as a step.
	await _move_to(1221.0)
	await _jump(45)
	await _move_to(1360.0)
	await _jump(48)
	await _move_to(1728.0)
	await _move_to(1930.0, {"grab": true}, 220)
	_assert(_boy.state == Boy.State.PUSH_PULL, "Reach and push the crate from the entrance route")
	await _hold(Vector2.ZERO, {"grab": true}, 34)
	_assert(bool(gate.get(&"latched")), "Let the crate settle on the bridge pressure plate")
	await _jump(22)
	await _hold(Vector2.ZERO, {}, 25)
	await _jump(39)
	_assert(_boy.position.x > 2025.0 and _boy.position.y < 245.0, "Climb the bridge wall using the crate")
	await _move_to(2058.0)
	await _hold(Vector2.ZERO, {"grab": true}, 3)
	_assert(bool(gate.get(&"release_requested")), "Arm the breakaway span from the stone bank")
	await _hold(Vector2.ZERO, {}, 175)
	_assert(bool(gate.get(&"collapsed")) and triggered.size() == 2, "The span fails under the giant and releases the exit")

	# Come off the ladder onto the solid decking.
	await _move_to(2214.0)
	await _jump(46)
	await _move_to(2364.0)
	await _hold(Vector2.UP, {}, 123)
	_assert(_boy.position.x > 2385.0 and _boy.is_on_floor(), "Top of the ladder transfers onto the viaduct")
	await _move_to(2650.0)
	await _hold(Vector2.RIGHT, {"jump": true}, 48)
	await _hold(Vector2.RIGHT, {}, 10)
	await _jump(35)
	await _move_to(3390.0)
	_assert(_boy.position.x >= 3390.0, "Cross the chasm without leaving the playable route")

	# Dive below the barrier and walk out along the shallow bank.
	await _move_to(3611.0)
	await _hold(Vector2.DOWN, {"crouch": true}, 48)
	await _move_to(3791.0)
	_assert(_boy.position.x > 3735.0 and _boy.state == Boy.State.SWIM_DIVE, "Dive below the submerged arch")
	var sluice: Node = _room.get(&"basin_sluice") as Node
	_assert(not bool(sluice.get(&"latched")), "Approach the closed grate")
	await _hold(Vector2.ZERO, {"grab": true}, 3)
	_assert(bool(sluice.get(&"latched")), "Use Grab to turn the submerged valve after releasing Dive")
	await _hold(Vector2.ZERO, {}, 41)
	_assert(bool(sluice.call(&"spring_at_contact")), "The rear grate closes ahead of the front gate opening")
	await _hold(Vector2.UP, {}, 57)
	await _move_to(4170.0, {}, 220)
	_assert(_boy.position.x > 4160.0 and _boy.is_on_floor(), "Leave the pool and reach the final approach on foot")

	_assert(int(giant.get(&"resolved_count")) == 3 and triggered.size() == 3, "Escape all three pursuits using their distinct traps")
	# Read a full spike cycle from the safe side and cross on a retraction.
	var spikes: Node = _room.get(&"spike_trap") as Node
	await _hold(Vector2.ZERO, {}, 276)
	for frame: int in range(300):
		await physics_frame
		if bool(spikes.call(&"is_extended")):
			break
	for frame: int in range(300):
		await physics_frame
		if not bool(spikes.call(&"is_extended")):
			break
	_assert(not bool(spikes.call(&"is_extended")), "Waterwheel opens a readable safe window")
	await _move_to(4350.0)
	await _jump(49)
	await _move_to(4481.0)
	await create_timer(0.68).timeout
	_assert(bool(save.call(&"is_level_completed", 1)) and paused, "Restore the beacon through normal movement")
	_assert(_deaths == 0, "Complete the full room without respawning")
	_assert((_room.get(&"_embers") as Array).is_empty(), "The main route works without collecting an ember")
	await _finish()


func _move_to(x: float, buttons: Dictionary = {}, frames: int = 180) -> void:
	var direction: float = signf(x - _boy.position.x)
	_set_controls(Vector2(direction, 0.0), buttons)
	for frame: int in range(frames):
		if (_boy.position.x - x) * direction >= 0.0 or paused:
			return
		await physics_frame


func _jump(frames: int) -> void:
	await _hold(Vector2.RIGHT, {"jump": true}, frames)


func _hold(direction: Vector2, buttons: Dictionary, frames: int) -> void:
	_set_controls(direction, buttons)
	for frame: int in range(frames):
		await physics_frame


func _set_controls(direction: Vector2, buttons: Dictionary) -> void:
	if _touch == null:
		_input.call(&"set_simulated_input", direction, buttons, true)
		return
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 6
	drag.position = _stick_center + direction * 110.0
	root.push_input(drag, true)
	var index: int = 7
	for action: StringName in [&"jump", &"grab", &"crouch"]:
		var pressed: bool = bool(buttons.get(String(action), false))
		if pressed != _touch_buttons.get(action, false):
			_send_touch(index, _touch.call(&"_get_button_center", action), pressed)
			_touch_buttons[action] = pressed
		index += 1


func _send_touch(index: int, point: Vector2, pressed: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _on_player_died(_cause: StringName, _position: Vector2) -> void:
	_deaths += 1


func _assert(result: bool, label: String) -> void:
	if result:
		print("PASS: ", label)
	else:
		_failures += 1
		print("FAIL: ", label, " at ", _boy.position if _boy != null else Vector2.ZERO)


func _finish() -> void:
	paused = false
	_input.call(&"clear_simulated_input")
	root.get_node("AudioManager").call(&"stop_level_ambience")
	root.get_node("AudioManager").call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.22).timeout
	print("Continuous route: %d failures" % _failures)
	quit(int(_failures > 0))
