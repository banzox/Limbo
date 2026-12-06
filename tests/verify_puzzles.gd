extends SceneTree

const SAVE_FIXTURE: String = "user://verify_puzzles.json"
const JUMP: Dictionary = {"jump": true}
const CROUCH: Dictionary = {"crouch": true}

var _input: Node
var _game: Node
var _save: Node
var _boy: Boy
var _bridge: Node
var _sluice: Node
var _failures: int = 0


func _initialize() -> void:
	call_deferred(&"_verify")


func _verify() -> void:
	_input = root.get_node("InputManager")
	_game = root.get_node("GameManager")
	_save = root.get_node("SaveManager")
	await _resume_legacy_save("cp_bridge", Vector2(1650.0, 400.0))
	_expect_gates(false, false, "An old bridge save opens before both puzzles")
	await _test_plate()
	_game.call(&"respawn_immediately")
	await _frames(3)
	_expect_gates(false, false, "Retry before the bridge clears its latch")
	var crate: PushableBox = current_scene.get(&"push_box") as PushableBox
	crate.global_position = Vector2(1976.0, 369.0)
	crate.sleeping = false
	crate.linear_velocity = Vector2.ZERO
	await _frames(43)
	_assert(bool(_bridge.get(&"latched")), "The bridge can be solved again after retry")
	_boy.die(&"fall")
	await _frames(36)
	_expect_gates(false, false, "Dying before the bridge clears its latch")

	await _resume_legacy_save("cp_bank", Vector2(3280.0, 410.0))
	_expect_gates(true, false, "An old bank save keeps the earlier bridge open")
	await _test_basin()
	_boy.die(&"drown")
	await _frames(36)
	_expect_gates(true, false, "Death before the grate resets the valve only")
	_boy.respawn_at(Vector2(3788.0, 580.0))
	await _hold(Vector2.ZERO, CROUCH, 14)
	await _hold(Vector2.ZERO, {"crouch": true, "grab": true}, 2)
	_assert(bool(_sluice.get(&"latched")), "The valve can be turned again after a death")
	_game.call(&"respawn_immediately")
	await _frames(3)
	_expect_gates(true, false, "Retry before the grate resets an opening gate immediately")

	await _resume_legacy_save("cp_spikes", Vector2(4085.0, 400.0))
	_expect_gates(true, true, "An old plaza save preserves access through both puzzles")
	_game.call(&"respawn_immediately")
	await _frames(3)
	_expect_gates(true, true, "Retry from the plaza keeps both passages open")
	_boy.die(&"spike")
	await _frames(36)
	_expect_gates(true, true, "Dying after the grate keeps both passages open")

	await _test_pursuit()
	_input.call(&"clear_simulated_input")
	root.get_node("AudioManager").call(&"stop_level_ambience")
	root.get_node("AudioManager").call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.22).timeout
	print("Puzzles and encounters: %d failures" % _failures)
	quit(int(_failures > 0))


func _resume_legacy_save(id: String, pos: Vector2) -> void:
	var old_progress: Dictionary = {
		"version": 1,
		"progress": {
			"unlocked_level": 1,
			"current_level": 1,
			"checkpoints": {"1": {"id": id, "x": pos.x, "y": pos.y}},
			"collectibles": {"1": ["tunnel", "basin"]},
			"completed_levels": [],
		},
	}
	var fixture: FileAccess = FileAccess.open(SAVE_FIXTURE, FileAccess.WRITE)
	fixture.store_string(JSON.stringify(old_progress))
	fixture.close()
	_save.call(&"set_save_path_for_testing", SAVE_FIXTURE)
	_save.call(&"load_data")
	_input.call(&"clear_simulated_input")
	_game.call(&"open_journey", true)
	for frame: int in range(4):
		await process_frame
	_boy = current_scene.get_node("Boy") as Boy
	_bridge = current_scene.get(&"counterweight") as Node
	_sluice = current_scene.get(&"basin_sluice") as Node
	_assert(_boy.position.distance_to(pos) < 5.0, "Resume a 0.2.4 save at " + id)
	var embers: Array = _save.call(&"get_collectibles", 1)
	_assert(embers == ["tunnel", "basin"], "Previously recovered ember IDs are carried forward")


func _test_plate() -> void:
	var crate: PushableBox = current_scene.get(&"push_box") as PushableBox
	_boy.respawn_at(Vector2(1976.0, 399.0))
	await _frames(25)
	_expect_gates(false, false, "Niran standing on the plate does not release the shutter")
	_boy.respawn_at(Vector2(1880.0, 399.0))
	crate.global_position = Vector2(1953.0, 369.0)
	crate.sleeping = false
	crate.linear_velocity = Vector2(210.0, 0.0)
	await _frames(4)
	_assert(crate.linear_velocity.x > 20.0 and not bool(_bridge.get(&"latched")), "Sliding crate cannot charge the plate")
	crate.global_position = Vector2(1976.0, 369.0)
	crate.sleeping = false
	crate.linear_velocity = Vector2.ZERO
	await _frames(14)
	_assert(not bool(_bridge.get(&"latched")), "Plate requires sustained weight")
	await _frames(36)
	_expect_gates(true, false, "A stationary crate charges the counterweight")
	_assert(not bool(_bridge.get(&"collapsed")), "Weight alone keeps the span solid and the exit shut")
	_boy.respawn_at(Vector2(2061.0, 241.0))
	await _hold(Vector2.ZERO, {}, 6)
	var giant: Node2D = current_scene.get_node("GiantPursuer") as Node2D
	_assert(giant.call(&"get_phase_name") == &"WARNING", "The giant emerges after Niran reaches the charged span's exit")
	await _hold(Vector2.ZERO, {"grab": true}, 1)
	await _hold(Vector2.ZERO, {}, 2)
	_assert(bool(_bridge.get(&"release_requested")) and not bool(_bridge.get(&"collapsed")),
		"One early Grab queues the release while the span remains solid")
	var held: Vector2 = giant.position
	paused = true
	await create_timer(0.23).timeout
	_assert(giant.position.is_equal_approx(held) and giant.call(&"get_phase_name") == &"WARNING",
		"Pausing holds the warning and the pending bridge release")
	paused = false
	await _frames(188)
	_assert(bool(_bridge.get(&"collapsed")) and int(giant.get(&"resolved_count")) == 1, "The queued release fires when the giant steps on the span")


func _test_basin() -> void:
	_boy.respawn_at(Vector2(3883.0, 454.0))
	await _hold(Vector2.RIGHT, {"grab": true}, 38)
	_assert(_boy.position.x < 3910.0 and not bool(_sluice.get(&"latched")), "A closed grate blocks the surface and ignores distant Grab")
	_boy.respawn_at(Vector2(3786.0, 580.0))
	await _hold(Vector2.ZERO, {"crouch": true, "grab": true}, 14)
	_assert(_boy.state == Boy.State.SWIM_DIVE and not bool(_sluice.get(&"latched")), "Hold Grab before reaching the valve cannot trigger it")
	await _hold(Vector2.ZERO, CROUCH, 1)
	await _hold(Vector2.ZERO, {"grab": true}, 3)
	_expect_gates(true, true, "A fresh Grab press beside the valve operates it without holding Dive")
	var grate: CollisionShape2D = _sluice.get_node("Grate/CollisionShape2D") as CollisionShape2D
	_assert(not bool(_sluice.call(&"spring_at_contact")) and not grate.disabled, "The valve starts to close the rear grate ahead of opening the front")
	await _frames(26)
	_assert(bool(_sluice.call(&"spring_at_contact")) and not grate.disabled, "The giant side seals while the front grate still blocks passage")
	await _frames(46)
	_assert(grate.disabled, "The lifted front grate clears collision")


func _test_pursuit() -> void:
	_game.call(&"open_journey", false)
	await _frames(12)
	_boy = current_scene.get_node("Boy") as Boy
	var giant: Node2D = current_scene.get_node("GiantPursuer") as Node2D
	_assert(not giant.visible, "The giant waits out of sight before the encounter")
	_boy.respawn_at(Vector2(575.0, 398.0))
	await _hold(Vector2.ZERO, {}, 8)
	var start_x: float = giant.global_position.x
	_assert(giant.call(&"get_phase_name") == &"WARNING", "Entering the forest gives a visual warning")
	for frame: int in range(230):
		if giant.call(&"get_phase_name") == &"WINDUP":
			break
		await physics_frame
	_assert(giant.call(&"get_phase_name") == &"WINDUP" and giant.global_position.x > start_x + 38.0,
		"The giant closes the gap and winds up before making contact")
	await _frames(29)
	var swung: bool = false
	_input.call(&"set_simulated_input", Vector2.ZERO, JUMP, true)
	for frame: int in range(38):
		await physics_frame
		swung = swung or giant.call(&"get_phase_name") == &"SWING"
	_assert(swung and _boy.state != Boy.State.DEAD, "A timed jump clears the visible sweep")

	_game.call(&"respawn_immediately")
	_boy.respawn_at(Vector2(575.0, 398.0))
	_input.call(&"clear_simulated_input")
	var caught: bool = false
	for frame: int in range(420):
		if _boy.state == Boy.State.DEAD:
			caught = true
			break
		await physics_frame
	_assert(caught, "Standing in the moving arm's path causes defeat")
	await _frames(36)
	_assert(giant.call(&"get_phase_name") == &"DORMANT" and absf(_boy.position.x - 80.0) < 4.0,
		"Respawn restarts the pursuit from the last checkpoint")

	_boy.respawn_at(Vector2(575.0, 398.0))
	await _frames(8)
	_boy.respawn_at(Vector2(885.0, 398.0))
	await _hold(Vector2.ZERO, CROUCH, 265)
	_assert(_boy.state != Boy.State.DEAD and int(giant.get(&"resolved_count")) == 0,
		"Tunnel cover blocks the swipe and the slab waits for the refuge to be reached")
	_boy.respawn_at(Vector2(930.0, 398.0))
	await _hold(Vector2.ZERO, CROUCH, 25)
	_assert(giant.call(&"get_phase_name") == &"PINNED" and absf(giant.global_position.x - 812.0) < 2.0,
		"The slab pins the giant at the mouth after Niran crawls to safety")
	await _frames(155)
	_assert(not giant.visible and int(giant.get(&"resolved_count")) == 1, "The trapped giant retreats and can return later")


func _expect_gates(bridge_open: bool, sluice_open: bool, description: String) -> void:
	_assert(bool(_bridge.get(&"latched")) == bridge_open and bool(_sluice.get(&"latched")) == sluice_open, description)


func _hold(axis: Vector2, actions: Dictionary, frames: int) -> void:
	_input.call(&"set_simulated_input", axis, actions, true)
	await _frames(frames)


func _frames(count: int) -> void:
	for frame: int in range(count):
		await physics_frame


func _assert(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		_failures += 1
		print("FAIL: ", description, " at ", _boy.position)
