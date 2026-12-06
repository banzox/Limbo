extends SceneTree

## Drives every obstruction in the playable room with the same actions a player can use.

var _boy: Boy
var _input: Node
var _game: Node
var _room: Node
var _failures: int = 0
var _deaths: int = 0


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
	_game.call(&"open_journey", false)
	for frame: int in range(4):
		await process_frame
	_room = current_scene
	_boy = _room.get_node_or_null("Boy") as Boy
	if _boy == null:
		_assert(false, "The room spawns the player")
		await _finish()
		return

	# Forest steps and the crawl opening.
	await _move_to(585.0)
	await _jump(14)
	await _move_to(665.0)
	await _hold(Vector2.ZERO, {}, 40)
	await _jump(43)
	await _move_to(807.0)
	await _move_to(1058.0, {"crouch": true}, 220)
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
	await _jump(45)
	_assert(_boy.position.x > 2025.0 and _boy.position.y < 245.0, "Climb the bridge wall using the crate")

	# Come off the ladder onto the solid decking.
	await _move_to(2214.0)
	await _jump(46)
	await _move_to(2364.0)
	await _hold(Vector2.UP, {}, 123)
	_assert(_boy.position.x > 2385.0 and _boy.is_on_floor(), "Top of the ladder transfers onto the viaduct")
	await _move_to(2650.0)
	await _hold(Vector2.RIGHT, {"jump": true, "grab": true}, 48)
	await _hold(Vector2.RIGHT, {"grab": true}, 10)
	await _jump(35)
	await _move_to(3390.0)
	_assert(_boy.position.x >= 3390.0, "Cross the chasm without leaving the playable route")

	# Dive below the barrier and walk out along the shallow bank.
	await _move_to(3611.0)
	await _hold(Vector2.DOWN, {"crouch": true}, 48)
	await _move_to(3785.0, {"crouch": true})
	_assert(_boy.position.x > 3735.0 and _boy.state == Boy.State.SWIM_DIVE, "Dive below the submerged arch")
	var sluice: Node = _room.get(&"basin_sluice") as Node
	_assert(not bool(sluice.get(&"latched")), "Approach the closed grate")
	await _hold(Vector2.ZERO, {"crouch": true, "grab": true}, 3)
	_assert(bool(sluice.get(&"latched")), "Use Grab to turn the submerged valve")
	await _hold(Vector2.UP, {}, 85)
	await _move_to(4170.0, {}, 220)
	_assert(_boy.position.x > 4160.0 and _boy.is_on_floor(), "Leave the pool and reach the final approach on foot")

	var giant: Node = _room.get_node("GiantPursuer")
	_assert(int(giant.get(&"resolved_count")) == 3, "Escape all three pursuits using the tunnel, counterweight and valve")
	# Jump the spikes before reaching the beacon.
	await _jump(49)
	await _move_to(4350.0)
	await _jump(49)
	await _move_to(4481.0)
	await create_timer(0.68).timeout
	_assert(bool(save.call(&"is_level_completed", 1)) and paused, "Restore the beacon through normal movement")
	_assert(_deaths == 0, "Complete the full room without respawning")
	await _finish()


func _move_to(x: float, buttons: Dictionary = {}, frames: int = 180) -> void:
	var direction: float = signf(x - _boy.position.x)
	_input.call(&"set_simulated_input", Vector2(direction, 0.0), buttons, true)
	for frame: int in range(frames):
		if (_boy.position.x - x) * direction >= 0.0 or paused:
			return
		await physics_frame


func _jump(frames: int) -> void:
	await _hold(Vector2.RIGHT, {"jump": true}, frames)


func _hold(direction: Vector2, buttons: Dictionary, frames: int) -> void:
	_input.call(&"set_simulated_input", direction, buttons, true)
	for frame: int in range(frames):
		await physics_frame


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
