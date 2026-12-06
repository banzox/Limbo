extends SceneTree

## Automated verification suite for Phase 2: shaders, 6-layer parallax, lighting budgets,
## sculpted Boy silhouette, and layered adaptive audio + reverb zones.

const TEST_ROOM_PATH: String = "res://scenes/test/movement_test_room.tscn"

var _failures: Array[String] = []
var _room: Node2D = null
var _boy: Boy = null


func _init() -> void:
	call_deferred(&"_run_all")


func _run_all() -> void:
	print("=== PHASE 2 VERIFICATION START ===")
	await process_frame

	_test_shaders_compile()
	_test_audio_phase2_features()

	var err: Error = change_scene_to_file(TEST_ROOM_PATH)
	_assert(err == OK, "Load MovementTestRoom succeeds")
	await process_frame
	await process_frame

	_room = current_scene as Node2D
	_assert(_room != null, "MovementTestRoom root node valid")
	if _room == null:
		_finish()
		return

	_boy = _room.get_node_or_null("Boy") as Boy
	_assert(_boy != null, "Boy exists in MovementTestRoom")
	if _boy == null:
		_finish()
		return

	await _step_physics(4)

	_test_parallax_and_post_process()
	_test_lighting_and_water_shaders()
	_test_painted_courier()
	await _test_reverb_zones_and_adaptive_audio()

	_finish()


func _test_shaders_compile() -> void:
	var shader_paths: Array[String] = [
		"res://shaders/wind_sway.gdshader",
		"res://shaders/water.gdshader",
		"res://shaders/volumetric_fog.gdshader",
		"res://shaders/god_rays.gdshader",
		"res://shaders/post_process.gdshader",
	]
	for sp in shader_paths:
		var sh: Shader = load(sp) as Shader
		_assert(sh != null and not sh.code.is_empty(), "Shader loads cleanly: %s" % sp.get_file())


func _test_audio_phase2_features() -> void:
	var am: Node = root.get_node_or_null("AudioManager")
	_assert(am != null, "AudioManager autoload available")
	if am == null:
		return

	for key: StringName in [&"amb_wind", &"amb_aqueduct", &"amb_water", &"amb_cavern_drip", &"amb_score_light"]:
		var loop: AudioStreamOggVorbis = am.call(&"get_stream", key) as AudioStreamOggVorbis
		_assert(loop != null and loop.loop and loop.get_length() >= 10.0, "Extended ambience loop is ready: %s" % key)
	var tension: AudioStreamWAV = am.call(&"get_stream", &"amb_tension_low") as AudioStreamWAV
	_assert(tension != null and tension.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Tension stem loops")
	for cue: StringName in [&"gate_latch", &"sluice_release", &"stalker_warning"]:
		var sound: AudioStreamOggVorbis = am.call(&"get_stream", cue) as AudioStreamOggVorbis
		_assert(sound != null and not sound.loop, "Spatial cue plays once: %s" % cue)

	# Verify AudioEffectReverb attached on SFX & Ambience buses and preset switching works
	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")
	var amb_idx: int = AudioServer.get_bus_index(&"Ambience")
	_assert(sfx_idx >= 0 and AudioServer.get_bus_effect_count(sfx_idx) >= 1, "SFX bus has AudioEffectReverb")
	_assert(amb_idx >= 0 and AudioServer.get_bus_effect_count(amb_idx) >= 1, "Ambience bus has AudioEffectReverb")

	am.call(&"set_reverb_preset", 1) # CAVE
	_assert(int(am.call(&"get_reverb_preset")) == 1, "Reverb preset switches to CAVE (1)")
	_assert(AudioServer.is_bus_effect_enabled(sfx_idx, 0), "CAVE enables SFX reverb effect")
	am.call(&"set_reverb_preset", 0) # OPEN_AIR
	_assert(int(am.call(&"get_reverb_preset")) == 0, "Reverb preset resets to OPEN_AIR (0)")
	_assert(not AudioServer.is_bus_effect_enabled(sfx_idx, 0), "OPEN_AIR bypasses SFX reverb cleanly")
	var filter: AudioEffectLowPassFilter = AudioServer.get_bus_effect(sfx_idx, 1) as AudioEffectLowPassFilter
	_assert(filter != null, "The world mix includes an underwater filter")
	if filter != null:
		am.call(&"set_underwater_mix", 1.0)
		_assert(filter.cutoff_hz < 950.0 and AudioServer.is_bus_effect_enabled(sfx_idx, 1),
			"Submersion muffles the world mix")
		am.call(&"set_underwater_mix", 0.0)
		_assert(not AudioServer.is_bus_effect_enabled(sfx_idx, 1), "Surfacing restores the dry mix")


func _test_parallax_and_post_process() -> void:
	var backdrop: AtmosphericBackdrop = _room.get_node_or_null("AtmosphericBackdrop") as AtmosphericBackdrop
	_assert(backdrop != null, "AtmosphericBackdrop mounted in MovementTestRoom")
	if backdrop != null:
		_assert(backdrop.get_layer_count() == 6, "AtmosphericBackdrop has 6 parallax/depth layers (got %d)" % backdrop.get_layer_count())

	var pp: PostProcessLayer = _room.get_node_or_null("PostProcessLayer") as PostProcessLayer
	_assert(pp != null, "PostProcessLayer mounted in MovementTestRoom")
	if pp != null:
		var mat: ShaderMaterial = pp.get_shader_material()
		_assert(mat != null, "PostProcessLayer exposes ShaderMaterial")
		if mat != null:
			pp.apply_quality(0) # LOW
			var b_low: float = float(mat.get_shader_parameter("bloom_strength"))
			var g_low: float = float(mat.get_shader_parameter("grain_strength"))
			_assert(is_zero_approx(b_low) and is_zero_approx(g_low), "Quality LOW disables bloom and grain")

			pp.apply_quality(2) # HIGH
			var b_high: float = float(mat.get_shader_parameter("bloom_strength"))
			var ca_high: float = float(mat.get_shader_parameter("chromatic_strength"))
			_assert(b_high > 0.25 and ca_high > 0.0005, "Quality HIGH enables bloom & edge chromatic aberration")
			pp.apply_quality(1)


func _test_lighting_and_water_shaders() -> void:
	var lights: Array[Node] = _find_all_of_type(_room, "PointLight2D")
	var occluders: Array[Node] = _find_all_of_type(_room, "LightOccluder2D")
	_assert(lights.size() >= 5 and lights.size() <= 8, "PointLight2D mobile budget obeyed (count=%d, target 5..8)" % lights.size())
	_assert(occluders.size() >= 7, "LightOccluder2D shadow casters present (count=%d)" % occluders.size())

	var water: WaterVolume = _room.get_node_or_null("Mechanics/Zone7_WaterPool") as WaterVolume
	_assert(water != null, "Zone7_WaterPool exists")
	if water != null:
		var fill_poly: Polygon2D = water.get_node_or_null("WaterFill") as Polygon2D
		_assert(fill_poly != null and fill_poly.material is ShaderMaterial, "WaterVolume has ShaderMaterial assigned")
		_assert(fill_poly != null and fill_poly.uv.size() == fill_poly.polygon.size() and fill_poly.uv.size() > 4, "WaterVolume Polygon2D UVs match polygon vertices")

	var beacon_ray: Node = _room.get_node_or_null("Mechanics/BeaconGodRay")
	_assert(beacon_ray != null, "Distant Beacon has volumetric god ray rect")


func _test_painted_courier() -> void:
	_assert(_boy.rig != null, "BoyRig attached")
	if _boy.rig == null:
		return
	var cloak: Polygon2D = _boy.rig.get("_cloak_poly") as Polygon2D
	var eye_light: PointLight2D = _boy.rig.get("_eye_light") as PointLight2D
	var wisps: Array = _boy.rig.get("_hair_wisps") as Array
	var coat: Sprite2D = _boy.rig.bone_chest.get_node_or_null("Coat") as Sprite2D
	var head: Sprite2D = _boy.rig.bone_head.get_node_or_null("Head") as Sprite2D
	var boot: Sprite2D = _boy.rig.bone_foot_l.get_node_or_null("Boot") as Sprite2D
	_assert(coat != null and coat.texture is AtlasTexture, "Painted coat is attached to the chest")
	_assert(head != null and head.texture is AtlasTexture, "Painted face is attached to the head")
	_assert(boot != null and boot.texture is AtlasTexture, "Painted boots follow animated feet")
	_assert(cloak != null and cloak.texture != null and cloak.polygon.size() >= 8,
		"Painted coat hem follows the animated cloth mesh")
	_assert(eye_light != null and not eye_light.shadow_enabled, "BoyRig has soft shadow-free eye PointLight2D")
	_assert(wisps.size() == 4, "BoyRig has 4 windswept dynamic hair wisps (got %d)" % wisps.size())


func _test_reverb_zones_and_adaptive_audio() -> void:
	var am: Node = root.get_node_or_null("AudioManager")
	if am == null:
		return

	# Enter Zone 2 Cave ReverbZone
	_boy.respawn_at(Vector2(950.0, 385.0))
	await _step_physics(8)
	_assert(int(am.call(&"get_reverb_preset")) == 1, "Zone 2 Crawl Tunnel triggers CAVE reverb preset (1)")

	# Enter Zone 7 Underwater ReverbZone
	_boy.respawn_at(Vector2(3680.0, 520.0))
	await _step_physics(8)
	_assert(int(am.call(&"get_reverb_preset")) == 3, "Zone 7 Submerged Basin triggers UNDERWATER reverb preset (3)")

	# Near Zone 8 Spikes triggers Tension Stem
	_boy.respawn_at(Vector2(4190.0, 399.0))
	await _step_physics(8)
	_assert(float(am.call(&"get_tension")) > 0.5, "Approaching Zone 8 hazards raises adaptive tension stem")
	_assert(int(am.call(&"get_reverb_preset")) == 0, "Open air plaza restores OPEN_AIR reverb (0)")

	# Near Distant Beacon raises Emotional Score Swell
	_boy.respawn_at(Vector2(4470.0, 399.0))
	await _step_physics(8)
	_assert(float(am.call(&"get_emotional_swell")) > 0.7, "Approaching Distant Light raises emotional score swell")


func _find_all_of_type(node: Node, type_name: String) -> Array[Node]:
	var found: Array[Node] = []
	if node.get_class() == type_name:
		found.append(node)
	for c in node.get_children():
		found.append_array(_find_all_of_type(c, type_name))
	return found


func _step_physics(frames: int) -> void:
	for _i in range(frames):
		await physics_frame


func _assert(cond: bool, label: String) -> void:
	if cond:
		print("  PASS: " + label)
	else:
		print("  FAIL: " + label)
		_failures.append(label)


func _finish() -> void:
	print("=== PHASE 2 VERIFICATION SUMMARY ===")
	root.get_node("AudioManager").call(&"stop_level_ambience")
	root.get_node("AudioManager").call(&"stop_sfx")
	unload_current_scene()
	ProceduralArt.clear_caches()
	await create_timer(0.12).timeout
	if _failures.is_empty():
		print("ALL PHASE 2 CHECKS PASSED (0 failures)")
		quit(0)
	else:
		print("FAILURES (%d):" % _failures.size())
		for f in _failures:
			print("  - " + f)
		quit(1)
