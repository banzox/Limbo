extends SceneTree

var _failures: int = 0
var _mobile_profile: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_mobile_profile = "--mobile-profile" in args
	call_deferred(&"_verify")


func _verify() -> void:
	var save: Node = root.get_node("SaveManager")
	var game: Node = root.get_node("GameManager")
	var input: Node = root.get_node("InputManager")
	save.call(&"set_save_path_for_testing", "user://verify_shadow_possession.json")
	save.call(&"load_data")
	save.call(&"reset_progress")
	if _mobile_profile:
		game.set(&"safe_graphics_override", 1)

	# 1. Main "BeginJourney" launches the new Sector 01 Possession Campaign
	var err: Error = change_scene_to_file("res://scenes/ui/title.tscn")
	_assert(err == OK, "Title scene opens cleanly")
	await _frames(2)

	var begin_btn: Button = current_scene.find_child("BeginJourney", true, false) as Button
	_assert(begin_btn != null, "BeginJourney button exists on Title")
	if begin_btn == null:
		await _finish()
		return
	begin_btn.pressed.emit()
	await _frames(6)

	var room: Node = current_scene
	_assert(room != null and room.name == "Campaign01Facility", "BeginJourney loads new Campaign01Facility scene")
	var boy: Boy = room.get_node_or_null("Boy") as Boy
	_assert(boy != null, "Boy exists in Campaign01Facility")
	if boy == null:
		await _finish()
		return

	# 2. Multi-biome painted backdrop, weather, textured terrain, and mobile safe graphics
	var backdrop: AtmosphericBackdrop = room.get_node_or_null("AtmosphericBackdrop") as AtmosphericBackdrop
	_assert(backdrop != null and backdrop.get_layer_count() == 6, "AtmosphericBackdrop keeps 6 depth layers")
	_assert(backdrop != null and backdrop.custom_landscape != null and backdrop.weather_kind == 1,
		"Sector 01 uses custom painted containment landscape & rain weather")
	var floor_poly: Polygon2D = room.get_node_or_null("WorldGeometry/Zone1_IntakeFloor/Polygon2D") as Polygon2D
	var catwalk_poly: Polygon2D = room.get_node_or_null("WorldGeometry/Zone2_BypassSteelCatwalk/Polygon2D") as Polygon2D
	_assert(floor_poly != null and floor_poly.texture != null, "Sector 01 concrete ground has tiled texture")
	_assert(catwalk_poly != null and catwalk_poly.texture != null, "Sector 01 steel catwalk has tiled texture")

	if _mobile_profile:
		var pp: Node = room.get_node_or_null("PostProcessLayer")
		var lights: Array[Node] = _find_by_class(room, "PointLight2D")
		_assert(pp == null and lights.is_empty(), "Mobile profile strips PostProcessLayer and PointLight2D in Sector 01")

	# 3. Set-piece 1: Possess Crane_Intake -> Move over Wall_Intake -> Slam Drop smash -> Eject
	var crane: PossessableCrane = room.get_node_or_null("Mechanics/Crane_Intake") as PossessableCrane
	var wall_intake: ReinforcedWall = room.get_node_or_null("Mechanics/Wall_Intake") as ReinforcedWall
	_assert(crane != null and wall_intake != null and wall_intake.is_intact, "Crane_Intake and intact Wall_Intake exist")
	if crane != null and wall_intake != null:
		boy.respawn_at(Vector2(740.0, 400.0))
		await _physics_frames(3)
		input.call(&"set_simulated_input", Vector2.ZERO, {"possess": true}, true)
		await _physics_frames(2)
		input.call(&"clear_simulated_input")
		await _physics_frames(22)
		_assert(boy.is_possessing() and boy.possessed_host == crane, "Shadow Dash possesses Crane_Intake")

		input.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
		await _physics_frames(68)
		input.call(&"set_simulated_input", Vector2.ZERO, {"grab": true}, true)
		await _physics_frames(2)
		input.call(&"clear_simulated_input")
		await _physics_frames(24)
		_assert(not wall_intake.is_intact, "Crane Slam Drop shatters ReinforcedWall Wall_Intake")

		input.call(&"set_simulated_input", Vector2.ZERO, {"possess": true}, true)
		await _physics_frames(2)
		input.call(&"clear_simulated_input")
		await _physics_frames(6)
		_assert(not boy.is_possessing() and boy.state != Boy.State.DEAD, "Boy ejects safely from Crane_Intake")

	# 4. Set-piece 2: Possess Brute_Sector2 -> Ram Charge Wall_BruteA -> Stability Forced Eject Berserk
	var brute_2: BruteHulk = room.get_node_or_null("Mechanics/Brute_Sector2") as BruteHulk
	var wall_a: ReinforcedWall = room.get_node_or_null("Mechanics/Wall_BruteA") as ReinforcedWall
	_assert(brute_2 != null and wall_a != null and wall_a.is_intact, "Brute_Sector2 and Wall_BruteA exist")
	if brute_2 != null and wall_a != null:
		boy.respawn_at(Vector2(2100.0, 400.0))
		await _physics_frames(3)
		input.call(&"set_simulated_input", Vector2.ZERO, {"possess": true}, true)
		await _physics_frames(2)
		input.call(&"clear_simulated_input")
		await _physics_frames(22)
		_assert(boy.is_possessing() and boy.possessed_host == brute_2, "Shadow Dash possesses Brute_Sector2")

		# Move brute close to Wall_BruteA and Ram Charge through it
		input.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
		await _physics_frames(62)
		input.call(&"set_simulated_input", Vector2.RIGHT, {"grab": true}, true)
		await _physics_frames(2)
		input.call(&"set_simulated_input", Vector2.RIGHT, {}, true)
		await _physics_frames(26)
		input.call(&"clear_simulated_input")
		_assert(not wall_a.is_intact, "BruteHulk Ram Charge shatters ReinforcedWall Wall_BruteA")

		# Stability depletion triggers forced eject & BERSERK state
		brute_2.set(&"_stability", 0.05)
		await _physics_frames(12)
		_assert(not boy.is_possessing() and brute_2.state == BruteHulk.State.BERSERK,
			"Stability 0% forcefully ejects Boy and triggers BruteHulk BERSERK")
		brute_2.reset_state()

	# 5. Set-piece 3: Possess Stalker_Vault -> EMP Pulse unlocks PowerConduitLock & BlastDoor & stuns Brute_Security
	var stalker_3: ArcStalker = room.get_node_or_null("Mechanics/Stalker_Vault") as ArcStalker
	var brute_3: BruteHulk = room.get_node_or_null("Mechanics/Brute_Security") as BruteHulk
	var lock_3: PowerConduitLock = room.get_node_or_null("Mechanics/Lock_Sector3") as PowerConduitLock
	var door_3: BlastDoor = room.get_node_or_null("Mechanics/BlastDoor_Security") as BlastDoor
	var pit_arc: ElectricHazard = room.get_node_or_null("Mechanics/Arc_VaultPitA") as ElectricHazard
	_assert(stalker_3 != null and lock_3 != null and door_3 != null, "Sector 03 EMP puzzle nodes exist")
	if stalker_3 != null and lock_3 != null and door_3 != null:
		_assert(lock_3.locked and door_3.closed, "Lock_Sector3 and BlastDoor_Security start locked & shut")
		boy.respawn_at(Vector2(3380.0, 400.0))
		await _physics_frames(3)
		input.call(&"set_simulated_input", Vector2.ZERO, {"possess": true}, true)
		await _physics_frames(2)
		input.call(&"clear_simulated_input")
		await _physics_frames(22)
		_assert(boy.is_possessing() and boy.possessed_host == stalker_3, "Shadow Dash possesses ArcStalker Stalker_Vault")

		# Position possessed stalker beside Lock_Sector3 & Brute_Security and trigger EMP Pulse via Grab input
		stalker_3.global_position = Vector2(4240.0, 400.0)
		await _physics_frames(2)
		input.call(&"set_simulated_input", Vector2.ZERO, {"grab": true}, true)
		await _physics_frames(2)
		input.call(&"clear_simulated_input")
		await _physics_frames(68)
		_assert(not lock_3.locked, "ArcStalker EMP Pulse unlocks PowerConduitLock Lock_Sector3")
		_assert(not door_3.closed, "Unlocked PowerConduitLock opens BlastDoor_Security")
		_assert(pit_arc != null and not pit_arc.is_live(), "Unlocked PowerConduitLock disables vault electric hazards")
		_assert(brute_3 != null and brute_3.state == BruteHulk.State.STUNNED, "ArcStalker EMP Pulse stuns nearby Brute_Security")

	# 6. Chapters 2 and 3 upgraded bespoke landscapes & textured geometry checks
	err = change_scene_to_file("res://scenes/levels/chapter_02.tscn")
	_assert(err == OK, "Chapter 2 loads with upgraded art")
	await _frames(4)
	var ch2: Node = current_scene
	var ch2_bg: AtmosphericBackdrop = ch2.get_node_or_null("AtmosphericBackdrop") as AtmosphericBackdrop
	var ch2_poly: Polygon2D = ch2.get_node_or_null("WorldGeometry/Section1_SnowApproach/Polygon2D") as Polygon2D
	_assert(ch2_bg != null and ch2_bg.custom_landscape != null and ch2_bg.weather_kind == 2,
		"Chapter 2 uses painted Foundry landscape & snow weather")
	_assert(ch2_poly != null and ch2_poly.texture != null, "Chapter 2 terrain polygon is textured")

	err = change_scene_to_file("res://scenes/levels/chapter_03.tscn")
	_assert(err == OK, "Chapter 3 loads with upgraded art")
	await _frames(4)
	var ch3: Node = current_scene
	var ch3_bg: AtmosphericBackdrop = ch3.get_node_or_null("AtmosphericBackdrop") as AtmosphericBackdrop
	var ch3_poly: Polygon2D = ch3.get_node_or_null("WorldGeometry/Zone1_Threshold/Polygon2D") as Polygon2D
	_assert(ch3_bg != null and ch3_bg.custom_landscape != null and ch3_bg.weather_kind == 3,
		"Chapter 3 uses painted Hive landscape & spore weather")
	_assert(ch3_poly != null and ch3_poly.texture != null, "Chapter 3 terrain polygon is textured")

	await _finish()


func _frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _physics_frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _find_by_class(node: Node, type_name: String) -> Array[Node]:
	var found: Array[Node] = []
	if node.is_class(type_name):
		found.append(node)
	for child: Node in node.get_children():
		found.append_array(_find_by_class(child, type_name))
	return found


func _assert(cond: bool, label: String) -> void:
	if cond:
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)


func _finish() -> void:
	if _failures == 0:
		print("=== VERIFY SHADOW POSSESSION PASSED (%s) ===" % ("MOBILE" if _mobile_profile else "DESKTOP"))
		quit(0)
	else:
		printerr("=== VERIFY SHADOW POSSESSION FAILED (%d failures) ===" % _failures)
		quit(1)
