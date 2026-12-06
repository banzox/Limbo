extends SceneTree

const TITLE: String = "res://scenes/ui/title.tscn"
const ROOM: String = "res://scenes/test/movement_test_room.tscn"
const JOURNEY_ID: int = 1

var _checks: int = 0
var _failures: int = 0
var _save: Node
var _input: Node
var _game: Node
var _capture: bool = false


func _initialize() -> void:
	call_deferred(&"_verify")


func _verify() -> void:
	_save = root.get_node("SaveManager")
	_input = root.get_node("InputManager")
	_game = root.get_node("GameManager")
	_save.call(&"set_save_path_for_testing", "user://verify_journey.json")
	_save.call(&"load_data")
	_save.call(&"reset_progress")
	_capture = OS.get_cmdline_user_args().has("--capture")
	_assert(ProjectSettings.get_setting("application/run/main_scene") == TITLE, "Normal startup is the title scene")
	change_scene_to_file(TITLE)
	await _frames(2)
	_assert(_get_button("BeginJourney") != null, "A fresh save offers Begin Journey")
	_assert(bool(_input.get(&"input_blocked")), "Gameplay input is blocked on the title")
	await _screenshot("title")

	await _press("Settings")
	await _frames(2)
	var quality: OptionButton = current_scene.find_child("Graphics", true, false) as OptionButton
	_assert(quality != null and quality.item_count == 3, "Settings expose three graphics profiles")
	if quality != null:
		quality.select(2)
		quality.item_selected.emit(2)
	var master: HSlider = current_scene.find_child("Master", true, false) as HSlider
	if master != null:
		master.value = 0.55
	var shake: CheckButton = current_scene.find_child("CameraShake", true, false) as CheckButton
	if shake != null:
		shake.button_pressed = false
	await _screenshot("settings")
	await _press("Back")
	_save.call(&"load_data")
	_assert(int(_save.call(&"get_setting", "quality", -1)) == 2, "Graphics setting survives save reload")
	_assert(is_equal_approx(float(_save.call(&"get_volume", "master")), 0.55), "Volume is saved when leaving Settings")
	_assert(not bool(_save.call(&"get_setting", "camera_shake", true)), "Camera shake preference is persisted")

	await _press("BeginJourney")
	await _frames(3)
	if not _assert(current_scene.scene_file_path == ROOM, "Begin Journey loads the existing room"):
		await _finish()
		return
	var boy: Boy = current_scene.get_node("Boy") as Boy
	_assert(boy.position.x < 130.0, "New journey starts at the entrance")
	_input.call(&"set_touch_enabled", true)
	_input.call(&"set_touch_axis", Vector2.RIGHT)
	_input.call(&"set_touch_button", &"jump", true)
	await _press("Pause")
	_assert(paused and bool(_input.get(&"input_blocked")), "Pause freezes gameplay and blocks input")
	await _press("Resume")
	_assert(not paused and not bool(_input.get(&"input_blocked")), "Resume restores the game")
	_assert(_input.call(&"get_move_vector") == Vector2.ZERO and not bool(_input.call(&"is_jump_pressed")),
		"Standing touch inputs are cleared when reopening the game")
	_input.call(&"set_touch_enabled", false)

	boy.respawn_at(Vector2(974.0, 395.0))
	await _physics(7)
	_assert((_save.call(&"get_collectibles", JOURNEY_ID) as Array).has("tunnel"), "A room ember is collected and stored")
	boy.respawn_at(Vector2(2610.0, 179.0))
	await _physics(7)
	_assert(_game.get(&"active_checkpoint_id") == "cp_chasm", "Lantern changes the active checkpoint")
	_assert((_save.call(&"get_checkpoint", JOURNEY_ID) as Dictionary).get("id") == "cp_chasm",
		"Lantern stores the checkpoint in a real journey")

	boy.respawn_at(Vector2(2574.0, 179.0))
	await _physics(2)
	await _press("Pause")
	await _press("RetryCheckpoint")
	await _physics(2)
	_assert(absf(boy.position.x - 2610.0) < 4.0 and not paused, "Retry Checkpoint returns to the lantern")
	_assert((_save.call(&"get_collectibles", JOURNEY_ID) as Array).has("tunnel"), "Retry keeps recovered embers")

	await _press("Pause")
	await _press("ReturntoTitle")
	await _frames(3)
	_assert(_get_button("Continue") != null, "Checkpoint unlocks Continue on the title")
	await _press("NewJourney")
	await _press("Back")
	_assert(_get_button("Continue") != null, "Canceling the restart keeps the previous journey")
	await _press("Continue")
	await _frames(3)
	boy = current_scene.get_node_or_null("Boy") as Boy
	if not _assert(boy != null, "Continue reopens the room"):
		await _finish()
		return
	_assert(absf(boy.position.x - 2610.0) < 4.0, "Continue restores saved lantern position")
	_assert((current_scene.get(&"_embers") as Array).size() == 1, "Continue retains recovered embers")

	var stalker: Node2D = current_scene.get_node("ViaductStalker") as Node2D
	var encounter_position: Vector2 = stalker.position
	boy.respawn_at(encounter_position + Vector2(-53.0, -1.0))
	await _physics(5)
	_assert(int(stalker.get(&"behaviour")) == 1, "Stalker telegraphs before attacking")
	await _screenshot("stalker")
	var died: bool = false
	for frame: int in range(70):
		await physics_frame
		if boy.state == Boy.State.DEAD:
			died = true
			break
	_assert(died, "A committed lunge can defeat the player")
	await _physics(36)
	_assert(boy.state != Boy.State.DEAD and absf(boy.position.x - 2610.0) < 4.0,
		"Defeat restores the last lit lantern")
	_assert(int(stalker.get(&"behaviour")) == 0, "Respawn resets the stalker patrol")

	# Crouching outside the sanctuary guardian’s near range stays quiet.
	var guardian: Node2D = current_scene.get_node("BeaconStalker") as Node2D
	guardian.call(&"reset_state")
	_input.call(&"set_simulated_input", Vector2.ZERO, {"crouch": true}, true)
	boy.respawn_at(guardian.position + Vector2(-85.0, -1.0))
	await _physics(15)
	_assert(boy.is_crouching() and int(guardian.get(&"behaviour")) == 0, "Crouching avoids detection at a distance")
	_input.call(&"clear_simulated_input")

	boy.respawn_at(Vector2(4514.0, 396.0))
	await create_timer(0.78).timeout
	_assert(paused and _get_button("ReturntoTitle") != null, "Reaching the beacon plays its ending and opens results")
	_assert(bool(_save.call(&"is_level_completed", JOURNEY_ID)), "The ending is recorded in the save")
	_assert(int((_save.get(&"data") as Dictionary)["progress"]["unlocked_level"]) == 1, "Completion stays in the current room")
	await _screenshot("beacon")
	await _press("ReturntoTitle")
	await _frames(3)
	_assert(not paused and _get_button("NewJourney") != null, "Results can return to the title")
	await _press("NewJourney")
	await _press("StartOver")
	await _frames(3)
	_assert(not bool(_save.call(&"is_level_completed", JOURNEY_ID)), "Confirmed replay starts fresh")
	await _finish()


func _get_button(button_name: String) -> Button:
	return current_scene.find_child(button_name, true, false) as Button


func _press(button_name: String) -> void:
	var button: Button = _get_button(button_name)
	if _assert(button != null, "%s button is available" % button_name):
		button.pressed.emit()
		await process_frame


func _frames(count: int) -> void:
	for frame: int in range(count):
		await process_frame


func _physics(count: int) -> void:
	for frame: int in range(count):
		await physics_frame


func _screenshot(label: String) -> void:
	if not _capture:
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var result: Error = image.save_png("user://umbra_" + label + ".png")
	_assert(result == OK and not image.is_empty(), "Rendered %s capture" % label)


func _assert(ok: bool, description: String) -> bool:
	_checks += 1
	if ok:
		print("PASS: ", description)
	else:
		print("FAIL: ", description)
		_failures += 1
	return ok


func _finish() -> void:
	paused = false
	root.get_node("AudioManager").call(&"stop_level_ambience")
	root.get_node("AudioManager").call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.22).timeout
	print("Journey: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))
