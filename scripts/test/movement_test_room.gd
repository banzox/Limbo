extends Node2D

## Phase 2 atmospheric playground showcasing dynamic lighting, 6-layer parallax, shaders, and adaptive audio.

const BOY_SCENE: PackedScene = preload("res://scenes/player/boy.tscn")
const CAMERA_SCENE: PackedScene = preload("res://scenes/camera/cinematic_camera.tscn")
const BOX_SCENE: PackedScene = preload("res://scenes/mechanics/pushable_box.tscn")
const ROPE_SCENE: PackedScene = preload("res://scenes/mechanics/rope.tscn")
const LADDER_SCENE: PackedScene = preload("res://scenes/mechanics/ladder.tscn")
const WATER_SCENE: PackedScene = preload("res://scenes/mechanics/water_volume.tscn")
const CHECKPOINT_SCENE: PackedScene = preload("res://scenes/mechanics/checkpoint.tscn")
const SPIKE_SCENE: PackedScene = preload("res://scenes/mechanics/spike_hazard.tscn")
const BACKDROP_SCENE: PackedScene = preload("res://scenes/environment/parallax_backdrop.tscn")
const POST_PROCESS_SCENE: PackedScene = preload("res://scenes/environment/post_process_layer.tscn")
const WIND_SWAY_SHADER: Shader = preload("res://shaders/wind_sway.gdshader")
const GOD_RAYS_SHADER: Shader = preload("res://shaders/god_rays.gdshader")
const LIMESTONE: Texture2D = preload("res://assets/terrain/limestone.webp")
const FOREST_EARTH: Texture2D = preload("res://assets/terrain/forest_earth.webp")
const WET_STONE: Texture2D = preload("res://assets/terrain/wet_stone.webp")
const OLD_OAK: Texture2D = preload("res://assets/terrain/old_oak.webp")

var boy: Boy = null
var camera: CinematicCamera = null
var push_box: PushableBox = null
var swing_rope: PhysicsRope = null
var climb_ladder: ClimbableLadder = null
var water_pool: WaterVolume = null
var counterweight: CounterweightGate
var basin_sluice: BasinSluice
var checkpoint_1: Checkpoint = null
var checkpoint_2: Checkpoint = null
var spike_trap: SpikeHazard = null
var backdrop: AtmosphericBackdrop = null
var post_process: PostProcessLayer = null

const SPAWN: Vector2 = Vector2(80.0, 398.0)
const EMBERS: Dictionary = {
	"tunnel": Vector2(1101.0, 302.0),
	"viaduct": Vector2(2520.0, 72.0),
	"basin": Vector2(3753.0, 460.0),
}

var _checkpoints: Array[Checkpoint] = []
var _menu: JourneyMenu
var _ambient: CanvasModulate
var _pursuer: GiantPursuer
var _tunnel_snare: TunnelSnare
var _bridge_span: StaticBody2D
var _bridge_intact_floor: CollisionPolygon2D
var _bridge_split_floor: Array[CollisionPolygon2D] = []
var _air_pocket: BasinAirPocket
var _embers: Array = []
var _underwater: float = 0.0
var _beacon_finished: bool = false
var _hud: CanvasLayer = null
var _debug_panel: PanelContainer = null
var _debug_label: Label = null
var _oxygen_bar_bg: ColorRect = null
var _oxygen_bar_fill: ColorRect = null
var _beacon_glow: Node2D = null
var _beacon_light: PointLight2D = null
var _beacon_runes: Array[Polygon2D] = []
var _sway_grass_mat: ShaderMaterial = null
var _sway_vine_mat: ShaderMaterial = null
var _time: float = 0.0
var _safe_graphics: bool = false


func _ready() -> void:
	_safe_graphics = GameManager.uses_safe_graphics()
	GameManager.record_startup_step("Building environment")
	if not _safe_graphics:
		_sway_grass_mat = ShaderMaterial.new()
		_sway_grass_mat.shader = WIND_SWAY_SHADER
		_sway_grass_mat.set_shader_parameter("hang_down", 0.0)
		_sway_grass_mat.set_shader_parameter("max_height", 36.0)
		_sway_grass_mat.set_shader_parameter("sway_strength", 4.8)

		_sway_vine_mat = ShaderMaterial.new()
		_sway_vine_mat.shader = WIND_SWAY_SHADER
		_sway_vine_mat.set_shader_parameter("hang_down", 1.0)
		_sway_vine_mat.set_shader_parameter("max_height", 110.0)
		_sway_vine_mat.set_shader_parameter("sway_strength", 4.2)

	_ambient = CanvasModulate.new()
	_ambient.name = "WorldAmbientTint"
	_ambient.color = Color("#b9d0cc")
	add_child(_ambient)

	_build_backdrop_parallax()
	_build_world_geometry()
	_build_environment_props()
	_build_ruin_landmarks()
	GameManager.record_startup_step("Building gameplay")
	_build_mechanics()
	GameManager.record_startup_step("Spawning courier and camera")
	_spawn_player_and_camera()
	basin_sluice.player = boy
	counterweight.player = boy
	spike_trap.player = boy
	_air_pocket.player = boy
	if _tunnel_snare != null:
		_tunnel_snare.player = boy
	_build_hud()
	_restore_journey()
	backdrop.journey_x = boy.global_position.x
	_build_encounters()

	_menu = JourneyMenu.new()
	_menu.name = "JourneyMenu"
	add_child(_menu)

	GameManager.begin_startup_check(self)


func _restore_journey() -> void:
	GameManager.current_level_id = GameManager.JOURNEY_ID if GameManager.journey_active else 0
	GameManager.set_checkpoint(SPAWN, "spawn", false)
	if not GameManager.journey_active or not GameManager.resume_journey:
		return
	_embers = SaveManager.get_collectibles(GameManager.JOURNEY_ID)
	_update_beacon_runes()
	var saved: Dictionary = SaveManager.get_checkpoint(GameManager.JOURNEY_ID)
	for marker: Checkpoint in _checkpoints:
		if marker.checkpoint_id == String(saved.get("id", "")):
			marker.activate(true)
			counterweight.reset_state()
			basin_sluice.reset_state()
			if _tunnel_snare != null:
				_tunnel_snare.reset_state()
			boy.respawn_at(marker.global_position)
			camera.snap_to_target()
			return


func _build_encounters() -> void:
	if not GameManager.journey_active:
		return
	_build_pursuits()
	for id: String in EMBERS:
		if _embers.has(id):
			continue
		var ember: WayfindingEmber = WayfindingEmber.new()
		ember.ember_id = id
		ember.position = EMBERS[id]
		ember.recovered.connect(_on_ember_recovered)
		add_child(ember)

	var arrival: Area2D = Area2D.new()
	arrival.name = "BeaconArrival"
	arrival.position = Vector2(4514.0, 358.0)
	arrival.collision_layer = 0
	arrival.collision_mask = 4
	arrival.monitorable = false
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(52.0, 120.0)
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = shape
	arrival.add_child(collision)
	arrival.body_entered.connect(_on_beacon_arrival)
	add_child(arrival)


func _build_pursuits() -> void:
	_pursuer = GiantPursuer.new()
	_pursuer.name = "GiantPursuer"
	_pursuer.target = boy
	_pursuer.z_index = 2
	_pursuer.add_encounter(GiantPursuer.Trap.TUNNEL, Rect2(557.0, 254.0, 275.0, 219.0), 191.0, PackedVector2Array([
		Vector2(390, 353), Vector2(441, 353), Vector2(550, 399),
		Vector2(605, 395), Vector2(616, 376), Vector2(647, 376),
		Vector2(662, 398), Vector2(692, 410), Vector2(726, 420), Vector2(766, 397), Vector2(812, 397),
	]), func() -> bool: return true, _tunnel_snare.spring_at_contact)
	_pursuer.add_encounter(GiantPursuer.Trap.COUNTERWEIGHT, Rect2(1946.0, 131.0, 175.0, 215.0), 177.0, PackedVector2Array([
		Vector2(1598, 399), Vector2(1710, 399), Vector2(1817, 399), Vector2(1894, 399),
	]), func() -> bool: return counterweight.latched, counterweight.spring_at_contact)
	_pursuer.add_encounter(GiantPursuer.Trap.SLUICE, Rect2(3430.0, 320.0, 214.0, 286.0), 153.0, PackedVector2Array([
		Vector2(3170, 257), Vector2(3244, 372), Vector2(3335, 437),
		Vector2(3441, 438), Vector2(3532, 475), Vector2(3617, 531), Vector2(3624, 552),
	]), func() -> bool: return true, basin_sluice.spring_at_contact)
	_pursuer.trap_triggered.connect(_on_trap_triggered)
	_pursuer.step_shockwave.connect(_on_pursuer_shockwave)
	add_child(_pursuer)


func _on_pursuer_shockwave(at_pos: Vector2, strength: float) -> void:
	if water_pool != null and at_pos.x >= 3180.0 and at_pos.x <= 3980.0:
		water_pool.splash_at(at_pos.x, -clampf(strength * 34.0, 12.0, 42.0))


func _on_trap_triggered(trap: GiantPursuer.Trap) -> void:
	if trap == GiantPursuer.Trap.SLUICE:
		water_pool.splash_at(3638.0, -86.0)
		AudioManager.play_spatial_sfx(&"giant_sweep", Vector2(3666, 531), -6.0, 0.66)


func _on_ember_recovered(id: String) -> void:
	if not _embers.has(id):
		_embers.append(id)
		SaveManager.mark_collectible(GameManager.JOURNEY_ID, id)
		GameManager.collectible_found.emit(GameManager.JOURNEY_ID, id)
		_update_beacon_runes()


func _update_beacon_runes() -> void:
	for index: int in range(_beacon_runes.size()):
		var recovered: bool = _embers.has(EMBERS.keys()[index])
		_beacon_runes[index].color = Color("#f8d499") if recovered else Color("#665d54")


func _on_beacon_arrival(body: Node2D) -> void:
	if body != boy or _beacon_finished or GameManager.state != GameManager.GameState.PLAYING:
		return
	_beacon_finished = true
	SaveManager.mark_level_completed(GameManager.JOURNEY_ID, false)
	GameManager.set_state(GameManager.GameState.CUTSCENE)
	InputManager.set_input_blocked(true)
	boy.set_physics_process(false)
	AudioManager.play_sfx(&"checkpoint", 0.0, -2.0, 0.8)
	var ignition: Tween = create_tween().set_parallel(true)
	if _beacon_light != null:
		ignition.tween_property(_beacon_light, "energy", 2.3, 0.55)
	ignition.tween_property(_beacon_glow, "modulate", Color(1.0, 0.91, 0.73, 1.0), 0.55)
	ignition.finished.connect(func() -> void: _menu.show_completion(_embers.size(), EMBERS.size()))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_toggle") and _debug_panel != null:
		_debug_panel.visible = not _debug_panel.visible


func _process(delta: float) -> void:
	_time += delta
	if _beacon_glow != null:
		var pulse: float = (1.6 if _beacon_finished else 1.0) + sin(_time * 2.2) * 0.06
		_beacon_glow.scale = Vector2(pulse, pulse)
		if _beacon_light != null:
			_beacon_light.texture_scale = 4.2 + sin(_time * 2.2) * 0.25

	if boy != null:
		var diving: bool = boy.state == Boy.State.SWIM_DIVE or boy.oxygen < Boy.MAX_OXYGEN - 0.5
		if _oxygen_bar_bg != null and _oxygen_bar_fill != null:
			_oxygen_bar_bg.visible = diving
			_oxygen_bar_fill.size.x = 116.0 * clampf(boy.oxygen / Boy.MAX_OXYGEN, 0.0, 1.0)

		# Adaptive tension near hazards/chasm + emotional swell approaching distant beacon
		var bx: float = boy.global_position.x
		var chasm_tension: float = clampf(1.0 - absf(bx - 2890.0) / 260.0, 0.0, 1.0) * 0.28
		var spike_tension: float = clampf(1.0 - absf(bx - 4235.0) / 135.0, 0.0, 1.0) * (0.42 if spike_trap.is_extended() else 0.14)
		if not GameManager.journey_active:
			spike_tension = clampf(1.0 - absf(bx - 4235.0) / 210.0, 0.0, 1.0) * 0.90
		var swell: float = clampf((bx - 4280.0) / 220.0, 0.0, 1.0)
		var enemy_tension: float = _pursuer.threat() if _pursuer != null else 0.0
		AudioManager.set_tension(maxf(maxf(chasm_tension, spike_tension), enemy_tension))
		AudioManager.set_emotional_swell(1.0 if _beacon_finished else swell)

		var wet: float = 1.0 if boy.state == Boy.State.SWIM_DIVE else 0.0
		_underwater = lerpf(_underwater, wet, 1.0 - exp(-4.5 * delta))
		AudioManager.set_underwater_mix(_underwater)
		if post_process != null:
			post_process.set_underwater(_underwater)
		backdrop.underwater = _underwater
		backdrop.journey_x = bx
		var warm: float = smoothstep(4100.0, 4496.0, bx)
		var pool: float = smoothstep(3160.0, 3450.0, bx) * (1.0 - smoothstep(3970.0, 4130.0, bx))
		var tunnel: float = smoothstep(785.0, 896.0, bx) * (1.0 - smoothstep(1015.0, 1115.0, bx))
		var arcade: float = smoothstep(2110.0, 2290.0, bx) * (1.0 - smoothstep(2570.0, 2760.0, bx))
		AudioManager.set_wind_shelter(maxf(maxf(tunnel, arcade * 0.65), maxf(pool * 0.82, warm * 0.5)))
		_ambient.color = Color("#b9d0cc").lerp(Color("#96b7ce"), pool).lerp(Color("#e9c49a"), warm)


	if _debug_panel != null and _debug_panel.visible and _debug_label != null and boy != null:
		var im: Node = get_node_or_null("/root/InputManager")
		var touch_str: String = "ON" if (im != null and bool(im.get(&"touch_enabled"))) else "OFF"
		_debug_label.text = (
			"FPS: %d\nState: %s\nPos: (%.0f, %.0f)\nVel: (%.0f, %.0f)\nGrounded: %s | Crouch: %s\nOxygen: %.1fs | Touch: %s"
			% [
				Engine.get_frames_per_second(),
				boy.get_state_name(),
				boy.global_position.x,
				boy.global_position.y,
				boy.velocity.x,
				boy.velocity.y,
				str(boy.is_on_floor()),
				str(boy.is_crouching()),
				boy.oxygen,
				touch_str,
			]
		)


func _build_backdrop_parallax() -> void:
	backdrop = BACKDROP_SCENE.instantiate() as AtmosphericBackdrop
	if backdrop != null:
		backdrop.name = "AtmosphericBackdrop"
		backdrop.level_width = 4800.0
		backdrop.safe_graphics = _safe_graphics
		backdrop.recovery = GameManager.recovery_active
		add_child(backdrop)

	if not _safe_graphics:
		post_process = POST_PROCESS_SCENE.instantiate() as PostProcessLayer
		post_process.name = "PostProcessLayer"
		add_child(post_process)


func _build_world_geometry() -> void:
	var geo_root: Node2D = Node2D.new()
	geo_root.name = "WorldGeometry"
	geo_root.z_index = 3
	add_child(geo_root)

	# Left boundary wall
	_add_solid_poly(geo_root, "LeftBoundary", PackedVector2Array([
		Vector2(-140.0, 0.0), Vector2(-60.0, 0.0), Vector2(-60.0, 780.0), Vector2(-140.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Zone 1: Spawn flat + uphill/downhill slopes + stepped stones + small gap pit (x = -60 .. 770)
	_add_solid_poly(geo_root, "Zone1_Terrain", PackedVector2Array([
		Vector2(-60.0, 400.0),
		Vector2(260.0, 400.0),
		Vector2(380.0, 355.0),
		Vector2(440.0, 355.0),
		Vector2(550.0, 400.0),
		Vector2(605.0, 400.0),
		Vector2(605.0, 378.0),
		Vector2(655.0, 378.0),
		Vector2(655.0, 400.0),
		Vector2(690.0, 400.0),
		Vector2(690.0, 460.0),
		Vector2(765.0, 460.0),
		Vector2(765.0, 400.0),
		Vector2(770.0, 400.0),
		Vector2(770.0, 780.0),
		Vector2(-60.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	if GameManager.journey_active:
		_add_solid_poly(geo_root, "FallenPracticeRoot", PackedVector2Array([
			Vector2(178, 324), Vector2(224, 302), Vector2(255, 325),
			Vector2(262, 347), Vector2(241, 356), Vector2(182, 356), Vector2(170, 347),
		]), SurfaceTag.SurfaceType.WOOD)

	# Zone 2: Crouch & crawl tunnel (x = 770 .. 1150)
	_add_solid_poly(geo_root, "Zone2_Floor", PackedVector2Array([
		Vector2(770.0, 400.0), Vector2(1150.0, 400.0), Vector2(1150.0, 780.0), Vector2(770.0, 780.0),
	]), SurfaceTag.SurfaceType.DIRT)

	# Overhanging crawl tunnel block: clearance = 400 - 356 = 44px (standing=64px, crouch=34px)
	var tunnel: StaticBody2D = _add_solid_poly(geo_root, "Zone2_TunnelCeiling", PackedVector2Array([
		Vector2(850, 286), Vector2(868, 260), Vector2(904, 244), Vector2(939, 251),
		Vector2(966, 243), Vector2(1001, 254), Vector2(1036, 271), Vector2(1045, 291),
		Vector2(1045, 356), Vector2(850, 356),
	]), SurfaceTag.SurfaceType.STONE)
	var seam: Line2D = Line2D.new()
	seam.default_color = Color("#718174")
	seam.width = 2.3
	seam.antialiased = true
	seam.points = PackedVector2Array([
		Vector2(875, 264), Vector2(888, 283), Vector2(868, 308), Vector2(887, 325), Vector2(878, 352),
	])
	tunnel.add_child(seam)

	# Zone 3: Ledge grab & mantle platforms (x = 1150 .. 1600)
	_add_solid_poly(geo_root, "Zone3_Floor", PackedVector2Array([
		Vector2(1150.0, 400.0), Vector2(1240.0, 400.0), Vector2(1240.0, 780.0), Vector2(1150.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Platform A (top at y = 292, 108px above floor -> forces ledge grab & climb!)
	_add_solid_poly(geo_root, "Zone3_LedgeA", PackedVector2Array([
		Vector2(1240.0, 292.0), Vector2(1385.0, 292.0), Vector2(1385.0, 780.0), Vector2(1240.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Platform B (top at y = 205, 87px above Platform A)
	_add_solid_poly(geo_root, "Zone3_LedgeB", PackedVector2Array([
		Vector2(1430.0, 205.0), Vector2(1590.0, 205.0), Vector2(1590.0, 780.0), Vector2(1430.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Gap fill below LedgeA..B so falling lands safely at y = 400
	_add_solid_poly(geo_root, "Zone3_SubFloor", PackedVector2Array([
		Vector2(1385.0, 400.0), Vector2(1430.0, 400.0), Vector2(1430.0, 780.0), Vector2(1385.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Zone 4: Push/Pull wooden bridge & high wall (x = 1590 .. 2160)
	if GameManager.journey_active:
		var approach: StaticBody2D = _add_solid_poly(geo_root, "BridgeApproach", PackedVector2Array([
			Vector2(1590, 400), Vector2(1752, 400), Vector2(1752, 780), Vector2(1590, 780),
		]), SurfaceTag.SurfaceType.WOOD)
		_bridge_span = _add_solid_poly(geo_root, "BreakawaySpan", PackedVector2Array([
			Vector2(-85, 0), Vector2(85, 0), Vector2(85, 22), Vector2(-85, 22),
		]), SurfaceTag.SurfaceType.WOOD)
		_bridge_span.position = Vector2(1837.0, 400.0)
		var bank: StaticBody2D = _add_solid_poly(geo_root, "Zone4_WoodBridge", PackedVector2Array([
			Vector2(1922, 400), Vector2(2015, 400), Vector2(2015, 780), Vector2(1922, 780),
		]), SurfaceTag.SurfaceType.WOOD)
		# The crate rolls over continuous collision. Swap to the two solid sides
		# when the middle falls, so the board seams never catch the moving crate.
		for bank_body: StaticBody2D in [approach, bank]:
			var edge: CollisionPolygon2D = bank_body.get_child(0) as CollisionPolygon2D
			edge.disabled = true
			_bridge_split_floor.append(edge)
		(_bridge_span.get_child(0) as CollisionPolygon2D).disabled = true
		_bridge_intact_floor = CollisionPolygon2D.new()
		_bridge_intact_floor.polygon = PackedVector2Array([
			Vector2(1590, 400), Vector2(2015, 400), Vector2(2015, 780), Vector2(1590, 780),
		])
		approach.add_child(_bridge_intact_floor)
		_add_solid_poly(geo_root, "BridgeGully", PackedVector2Array([
			Vector2(1752, 512), Vector2(1802, 544), Vector2(1895, 544), Vector2(1922, 520),
			Vector2(1922, 780), Vector2(1752, 780),
		]), SurfaceTag.SurfaceType.STONE)
		var gully_exit: ClimbableLadder = LADDER_SCENE.instantiate() as ClimbableLadder
		gully_exit.name = "BridgeGullyLadder"
		gully_exit.ladder_height = 142.0
		gully_exit.top_exit_offset = 30.0
		gully_exit.position = Vector2(1903, 542)
		geo_root.add_child(gully_exit)
	else:
		_add_solid_poly(geo_root, "Zone4_WoodBridge", PackedVector2Array([
			Vector2(1590.0, 400.0), Vector2(2015.0, 400.0), Vector2(2015.0, 780.0), Vector2(1590.0, 780.0),
		]), SurfaceTag.SurfaceType.WOOD)

	# High wall top at y = 242 (158px tall -> unreachable directly from 400, reachable by pushing 62x62 crate!)
	_add_solid_poly(geo_root, "Zone4_HighWall", PackedVector2Array([
		Vector2(2015.0, 242.0), Vector2(2160.0, 242.0), Vector2(2160.0, 780.0), Vector2(2015.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Zone 5: Descent + Ladder up to Viaduct (x = 2160 .. 2660)
	_add_solid_poly(geo_root, "Zone5_StepAndFloor", PackedVector2Array([
		Vector2(2160.0, 325.0),
		Vector2(2235.0, 325.0),
		Vector2(2235.0, 400.0),
		Vector2(2660.0, 400.0),
		Vector2(2660.0, 780.0),
		Vector2(2160.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Upper viaduct deck (x = 2385 .. 2660 at top y = 180)
	_add_solid_poly(geo_root, "Zone5_ViaductDeck", PackedVector2Array([
		Vector2(2385.0, 180.0), Vector2(2660.0, 180.0), Vector2(2660.0, 212.0), Vector2(2385.0, 212.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Zone 6: Chasm floor with safety escape + far landing platform (x = 2660 .. 3260)
	_add_solid_poly(geo_root, "Zone6_ChasmSafetyFloor", PackedVector2Array([
		Vector2(2660.0, 460.0), Vector2(3070.0, 460.0), Vector2(3070.0, 780.0), Vector2(2660.0, 780.0),
	]), SurfaceTag.SurfaceType.DIRT)

	_add_solid_poly(geo_root, "Zone6_FarPlatform", PackedVector2Array([
		Vector2(3050.0, 260.0),
		Vector2(3170.0, 260.0),
		Vector2(3260.0, 400.0),
		Vector2(3260.0, 780.0),
		Vector2(3050.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# Zone 7: Water pool basin with wading shelf & sloped exit (x = 3260 .. 4040)
	_add_solid_poly(geo_root, "Zone7_PoolBasin", PackedVector2Array([
		Vector2(3260.0, 400.0),
		Vector2(3335.0, 440.0),
		Vector2(3440.0, 440.0),
		Vector2(3510.0, 610.0),
		Vector2(3805.0, 610.0),
		Vector2(4025.0, 400.0),
		Vector2(4040.0, 400.0),
		Vector2(4040.0, 780.0),
		Vector2(3260.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)

	# A flooded buttress continues down from the cave ceiling. Its broken tip leaves a swim passage.
	var buttress: StaticBody2D = _add_solid_poly(geo_root, "Zone7_UnderwaterArch", PackedVector2Array([
		Vector2(3628.0, 96.0), Vector2(3750.0, 98.0), Vector2(3756.0, 201.0),
		Vector2(3743.0, 288.0), Vector2(3735.0, 384.0), Vector2(3735.0, 473.0),
		Vector2(3722.0, 493.0), Vector2(3670.0, 495.0), Vector2(3652.0, 473.0),
		Vector2(3650.0, 375.0), Vector2(3657.0, 298.0), Vector2(3642.0, 203.0),
	]), SurfaceTag.SurfaceType.STONE)
	_add_buttress_facets(buttress)

	# Zone 8: Final plaza, spikes, distant beacon monolith, and right boundary wall (x = 4040 .. 4680)
	_add_solid_poly(geo_root, "Zone8_Plaza", PackedVector2Array([
		Vector2(4040.0, 400.0), Vector2(4680.0, 400.0), Vector2(4680.0, 780.0), Vector2(4040.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)
	_add_solid_poly(geo_root, "RightBoundary", PackedVector2Array([
		Vector2(4600.0, 0.0), Vector2(4680.0, 0.0), Vector2(4680.0, 780.0), Vector2(4600.0, 780.0),
	]), SurfaceTag.SurfaceType.STONE)


func _add_buttress_facets(parent: Node2D) -> void:
	var bevel: Polygon2D = Polygon2D.new()
	bevel.color = Color("#182831")
	bevel.polygon = PackedVector2Array([
		Vector2(3663.0, 128.0), Vector2(3693.0, 201.0), Vector2(3683.0, 302.0),
		Vector2(3671.0, 392.0), Vector2(3678.0, 477.0), Vector2(3665.0, 461.0),
		Vector2(3661.0, 375.0), Vector2(3669.0, 298.0), Vector2(3656.0, 203.0),
	])
	parent.add_child(bevel)
	var vein: Line2D = Line2D.new()
	vein.width = 1.7
	vein.antialiased = true
	vein.default_color = Color(0.32, 0.62, 0.65, 0.46)
	vein.points = PackedVector2Array([
		Vector2(3712.0, 226.0), Vector2(3703.0, 271.0), Vector2(3694.0, 292.0),
		Vector2(3700.0, 326.0), Vector2(3686.0, 395.0), Vector2(3694.0, 434.0),
		Vector2(3682.0, 466.0),
	])
	parent.add_child(vein)


func _build_environment_props() -> void:
	var props_root: Node2D = Node2D.new()
	props_root.name = "EnvProps"
	props_root.z_index = 0
	add_child(props_root)

	var grass_col: Color = Color(0.025, 0.028, 0.036, 1.0)
	var tree_col: Color = Color(0.068, 0.080, 0.105, 0.90)
	var rock_col: Color = Color(0.034, 0.040, 0.050, 1.0)
	var structure_col: Color = Color(0.052, 0.060, 0.078, 0.95)

	# Zone 1 Whispering Forest framing trees, mossy rocks & wind-swayed grass tufts
	for spec in [[16.0, 290.0, 12.0, 11], [192.0, 250.0, 10.0, 23], [568.0, 310.0, 13.0, 37], [1182.0, 275.0, 11.0, 51]]:
		var tree: Node2D = ProceduralArt.build_gnarled_tree(float(spec[1]), float(spec[2]), tree_col, int(spec[3]))
		tree.position = Vector2(float(spec[0]), 402.0)
		tree.z_index = -3
		props_root.add_child(tree)

	for gx in [45.0, 115.0, 215.0, 398.0, 578.0, 628.0, 795.0, 1175.0, 4120.0, 4345.0, 4440.0]:
		var gy: float = 355.0 if (gx >= 380.0 and gx <= 440.0) else (378.0 if (gx >= 605.0 and gx <= 655.0) else 400.0)
		var grass: Node2D = ProceduralArt.build_swaying_foliage(46.0, 7, 26.0, grass_col, _sway_grass_mat, int(gx))
		grass.position = Vector2(gx, gy)
		grass.z_index = 4
		props_root.add_child(grass)

	for rspec in [[145.0, 400.0, 42.0, 18.0, 1], [670.0, 400.0, 30.0, 14.0, 2], [2820.0, 460.0, 54.0, 22.0, 3], [2960.0, 460.0, 46.0, 19.0, 4], [4385.0, 400.0, 48.0, 20.0, 5]]:
		var rock: Polygon2D = ProceduralArt.build_rock_outcrop(float(rspec[2]), float(rspec[3]), rock_col, int(rspec[4]))
		rock.position = Vector2(float(rspec[0]), float(rspec[1]))
		rock.z_index = 2
		props_root.add_child(rock)

	# Zone 2 Ruined stone archway piers + hanging cave vines around crawl tunnel
	var arch_l: Node2D = ProceduralArt.build_ruin_arch(78.0, 145.0, structure_col)
	arch_l.position = Vector2(855.0, 402.0)
	arch_l.z_index = -2
	props_root.add_child(arch_l)
	var arch_r: Node2D = ProceduralArt.build_ruin_arch(78.0, 145.0, structure_col)
	arch_r.position = Vector2(1040.0, 402.0)
	arch_r.z_index = -2
	props_root.add_child(arch_r)
	for vx in [865.0, 910.0, 985.0, 1030.0, 2440.0, 2555.0, 3495.0, 3580.0, 3825.0]:
		var vy: float = 356.0 if vx < 1100.0 else (212.0 if vx < 2700.0 else 10.0)
		var vlen: float = 42.0 if vx < 1100.0 else (95.0 if vx < 2700.0 else 130.0)
		var vine: Node2D = ProceduralArt.build_hanging_vine(vlen, grass_col, _sway_vine_mat, int(vx))
		vine.position = Vector2(vx, vy)
		vine.z_index = 4
		props_root.add_child(vine)

	# Zone 4 Wooden bridge trestle pilings & weathered rail posts
	for bx in [1630.0, 1735.0, 1840.0, 1945.0]:
		var post: Polygon2D = Polygon2D.new()
		post.position = Vector2(bx, 400.0)
		post.color = Color(0.036, 0.038, 0.048, 1.0)
		post.polygon = PackedVector2Array([
			Vector2(-4.0, 0.0), Vector2(-3.0, -32.0), Vector2(3.0, -32.0), Vector2(4.0, 0.0),
		])
		props_root.add_child(post)

	# Zone 7 Bioluminescent cavern crystals around submerged arch
	for cx in [3560.0, 3630.0, 3765.0, 3845.0]:
		var crystal: Polygon2D = Polygon2D.new()
		crystal.position = Vector2(cx, 610.0)
		crystal.color = Color(0.28, 0.65, 0.82, 0.45)
		crystal.polygon = PackedVector2Array([
			Vector2(-5.0, 0.0), Vector2(-2.0, -18.0), Vector2(1.0, -24.0), Vector2(5.0, -12.0), Vector2(6.0, 0.0),
		])
		crystal.z_index = 4
		props_root.add_child(crystal)


func _build_ruin_landmarks() -> void:
	var ruins: Node2D = Node2D.new()
	ruins.name = "RuinLandmarks"
	ruins.z_index = -6
	add_child(ruins)

	for index: int in range(5):
		var arch: Node2D = ProceduralArt.build_ruin_arch(155.0, 252.0 + index * 10.0, Color("#1e3136"))
		arch.position = Vector2(2295.0 + index * 172.0, 444.0)
		ruins.add_child(arch)

	var cavern: Polygon2D = Polygon2D.new()
	cavern.color = Color("#6a8594")
	cavern.texture = WET_STONE
	cavern.texture_repeat = CanvasItem.TEXTURE_REPEAT_MIRROR
	cavern.polygon = PackedVector2Array([
		Vector2(3240, 88), Vector2(3405, -112), Vector2(3970, -110), Vector2(4150, 102),
		Vector2(4045, 188), Vector2(3990, 134), Vector2(3948, 203), Vector2(3860, 127),
		Vector2(3808, 208), Vector2(3738, 98), Vector2(3655, 166), Vector2(3576, 83),
		Vector2(3492, 211), Vector2(3408, 139), Vector2(3330, 226),
	])
	ruins.add_child(cavern)

	for index: int in range(3):
		var pillar: Node2D = Node2D.new()
		pillar.position = Vector2(4325.0 + index * 103.0, 402.0)
		ruins.add_child(pillar)
		var stone: Polygon2D = Polygon2D.new()
		stone.color = Color("#322c29")
		stone.polygon = PackedVector2Array([
			Vector2(-25, 0), Vector2(-19, -22), Vector2(-13, -181),
			Vector2(3, -204), Vector2(19, -181), Vector2(19, -24), Vector2(27, 0),
		])
		pillar.add_child(stone)
		var trim: Line2D = Line2D.new()
		trim.width = 2.0
		trim.default_color = Color("#665247")
		trim.points = PackedVector2Array([Vector2(15, -27), Vector2(14, -179), Vector2(3, -196)])
		pillar.add_child(trim)


func _build_mechanics() -> void:
	var mech_root: Node2D = Node2D.new()
	mech_root.name = "Mechanics"
	add_child(mech_root)

	# Zone 2 POI lantern past crawl tunnel (elevated above Boy eye height so head-look tilts up clearly)
	var tunnel_poi: POIMarker = POIMarker.new()
	tunnel_poi.name = "TunnelExitPOI"
	tunnel_poi.position = Vector2(1105.0, 310.0)
	tunnel_poi.radius = 320.0
	tunnel_poi.priority = 1.2
	mech_root.add_child(tunnel_poi)
	_add_lantern_prop(mech_root, Vector2(1105.0, 400.0))
	if GameManager.journey_active:
		_add_lantern_prop(mech_root, Vector2(940.0, 400.0))
		var approach: Checkpoint = _add_checkpoint(mech_root, "Checkpoint_Forest", "cp_forest", Vector2(467.0, 366.0), false)
		approach.z_index = 4
		var ruins_cp: Checkpoint = _add_checkpoint(mech_root, "Checkpoint_Ruins", "cp_ruins", Vector2(1155.0, 400.0), false)
		ruins_cp.z_index = 4
		_tunnel_snare = TunnelSnare.new()
		_tunnel_snare.name = "TunnelSnare"
		_tunnel_snare.position = Vector2(850.0, 400.0)
		_tunnel_snare.z_index = 4
		mech_root.add_child(_tunnel_snare)
		_add_diegetic_hints(mech_root)

	# Zone 2 Cave acoustic zone + dripping ambience
	var cave_rev: ReverbZone = ReverbZone.new()
	cave_rev.name = "Zone2_CaveReverb"
	cave_rev.reverb_preset = 1
	cave_rev.zone_priority = 1
	cave_rev.position = Vector2(950.0, 376.0)
	var cr_col: CollisionShape2D = CollisionShape2D.new()
	var cr_rect: RectangleShape2D = RectangleShape2D.new()
	cr_rect.size = Vector2(230.0, 60.0)
	cr_col.shape = cr_rect
	cave_rev.add_child(cr_col)
	mech_root.add_child(cave_rev)

	var drip_emit: AmbientSoundEmitter = AmbientSoundEmitter.new()
	drip_emit.name = "Zone2_DripEmitter"
	drip_emit.stream_key = &"amb_cavern_drip"
	drip_emit.target_volume_db = -8.0
	drip_emit.position = Vector2(950.0, 355.0)
	mech_root.add_child(drip_emit)

	# Zone 4 PushableBox (62x62)
	push_box = BOX_SCENE.instantiate() as PushableBox
	push_box.name = "Zone4_Crate"
	push_box.box_size = Vector2(62.0, 62.0)
	push_box.box_mass = 8.0
	push_box.position = Vector2(1785.0, 369.0)
	mech_root.add_child(push_box)

	counterweight = CounterweightGate.new()
	counterweight.name = "BridgeCounterweight"
	counterweight.crate = push_box
	counterweight.deck = _bridge_span
	counterweight.intact_floor = _bridge_intact_floor
	counterweight.split_floor = _bridge_split_floor
	counterweight.position = Vector2(1976.0, 400.0)
	mech_root.add_child(counterweight)

	# Zone 5 ClimbableLadder up to viaduct
	climb_ladder = LADDER_SCENE.instantiate() as ClimbableLadder
	climb_ladder.name = "Zone5_ViaductLadder"
	climb_ladder.ladder_height = 220.0
	climb_ladder.top_exit_offset = 35.0
	climb_ladder.position = Vector2(2364.0, 400.0)
	mech_root.add_child(climb_ladder)

	var arcade_wind: AmbientSoundEmitter = AmbientSoundEmitter.new()
	arcade_wind.name = "Zone5_AqueductWind"
	arcade_wind.stream_key = &"amb_aqueduct"
	arcade_wind.position = Vector2(2400.0, 269.0)
	arcade_wind.audible_distance = 575.0
	arcade_wind.target_volume_db = -10.0
	mech_root.add_child(arcade_wind)

	# Zone 6 Chasm safety escape ladder + checkpoint + PhysicsRope
	var escape_ladder: ClimbableLadder = LADDER_SCENE.instantiate() as ClimbableLadder
	escape_ladder.name = "Zone6_EscapeLadder"
	escape_ladder.ladder_height = 280.0
	escape_ladder.top_exit_offset = -42.0
	escape_ladder.position = Vector2(2686.0, 460.0)
	mech_root.add_child(escape_ladder)

	checkpoint_1 = _add_checkpoint(mech_root, "Checkpoint_Chasm", "cp_chasm", Vector2(2610.0, 180.0))

	swing_rope = ROPE_SCENE.instantiate() as PhysicsRope
	swing_rope.name = "Zone6_SwingRope"
	swing_rope.segment_count = 10
	swing_rope.segment_length = 22.0
	swing_rope.position = Vector2(2870.0, 35.0)
	mech_root.add_child(swing_rope)

	# Zone 7 WaterVolume + submerged AirPocket + Underwater acoustic & ambient water source
	water_pool = WATER_SCENE.instantiate() as WaterVolume
	water_pool.name = "Zone7_WaterPool"
	water_pool.safe_graphics = _safe_graphics
	water_pool.water_size = Vector2(730.0, 210.0)
	water_pool.position = Vector2(3680.0, 410.0)
	mech_root.add_child(water_pool)

	var water_rev: ReverbZone = ReverbZone.new()
	water_rev.name = "Zone7_UnderwaterReverb"
	water_rev.reverb_preset = 3
	water_rev.zone_priority = 2
	water_rev.position = Vector2(3680.0, 535.0)
	var wr_col: CollisionShape2D = CollisionShape2D.new()
	var wr_rect: RectangleShape2D = RectangleShape2D.new()
	wr_rect.size = Vector2(640.0, 170.0)
	wr_col.shape = wr_rect
	water_rev.add_child(wr_col)
	mech_root.add_child(water_rev)

	var water_emit: AmbientSoundEmitter = AmbientSoundEmitter.new()
	water_emit.name = "Zone7_WaterEmitter"
	water_emit.stream_key = &"amb_water"
	water_emit.target_volume_db = -7.0
	water_emit.audible_distance = 680.0
	water_emit.position = Vector2(3680.0, 415.0)
	mech_root.add_child(water_emit)

	var air_pocket: BasinAirPocket = BasinAirPocket.new()
	_air_pocket = air_pocket
	air_pocket.name = "Zone7_AirPocket"
	air_pocket.add_to_group(&"air_pockets")
	air_pocket.collision_layer = 64
	air_pocket.collision_mask = 4
	air_pocket.position = Vector2(3795.0, 551.0)
	air_pocket.z_index = 5
	var ap_col: CollisionShape2D = CollisionShape2D.new()
	var ap_circle: CircleShape2D = CircleShape2D.new()
	ap_circle.radius = 36.0
	ap_col.shape = ap_circle
	air_pocket.add_child(ap_col)
	if _safe_graphics:
		air_pocket.add_child(ProceduralArt.build_additive_glow_sprite(64.0, Color(0.38, 0.76, 0.88, 0.52)))
	else:
		var ap_light: PointLight2D = PointLight2D.new()
		ap_light.name = "AirPocketLight"
		ap_light.texture = ProceduralArt.make_radial_light_texture(160, 2.0)
		ap_light.texture_scale = 2.0
		ap_light.color = Color(0.54, 0.86, 1.0, 1.0)
		ap_light.energy = 0.88
		ap_light.shadow_enabled = false
		ap_light.range_z_min = -64
		ap_light.range_z_max = 64
		air_pocket.add_child(ap_light)
	mech_root.add_child(air_pocket)

	basin_sluice = BasinSluice.new()
	basin_sluice.name = "BasinSluice"
	basin_sluice.position = Vector2(3815.0, 548.0)
	basin_sluice.z_index = 5
	mech_root.add_child(basin_sluice)

	# Zone 8 Checkpoint, SpikeHazard, Distant Beacon POI & CameraZone
	checkpoint_2 = _add_checkpoint(mech_root, "Checkpoint_Spikes", "cp_spikes", Vector2(4085.0, 400.0))
	_add_checkpoint(mech_root, "Checkpoint_Bridge", "cp_bridge", Vector2(1650.0, 400.0))
	_add_checkpoint(mech_root, "Checkpoint_Bank", "cp_bank", Vector2(3280.0, 410.0))

	spike_trap = SPIKE_SCENE.instantiate() as SpikeHazard
	spike_trap.name = "Zone8_Spikes"
	spike_trap.hazard_width = 76.0
	spike_trap.spike_height = 24.0
	spike_trap.position = Vector2(4235.0, 400.0)
	if GameManager.journey_active:
		spike_trap.sluice = basin_sluice
	mech_root.add_child(spike_trap)

	_build_distant_beacon(mech_root, Vector2(4495.0, 400.0))

	var cam_zone: CameraZone = CameraZone.new()
	cam_zone.name = "BeaconCameraZone"
	cam_zone.zone_id = &"beacon_reveal"
	cam_zone.target_zoom = Vector2(0.93, 0.93)
	cam_zone.offset_override = Vector2(65.0, -35.0)
	cam_zone.position = Vector2(4450.0, 320.0)
	var cz_col: CollisionShape2D = CollisionShape2D.new()
	var cz_rect: RectangleShape2D = RectangleShape2D.new()
	cz_rect.size = Vector2(360.0, 340.0)
	cz_col.shape = cz_rect
	cam_zone.add_child(cz_col)
	mech_root.add_child(cam_zone)
	_build_reactive_world(mech_root)


func _build_reactive_world(parent_node: Node2D) -> void:
	var forest_arch: DestructibleBarrier = DestructibleBarrier.new()
	forest_arch.name = "ForestRottenArch"
	forest_arch.position = Vector2(680.0, 400.0)
	forest_arch.crawl_clearance = 62.0
	forest_arch.barrier_height = 118.0
	parent_node.add_child(forest_arch)

	var ruins_gate: DestructibleBarrier = DestructibleBarrier.new()
	ruins_gate.name = "RuinsTimberGate"
	ruins_gate.position = Vector2(1745.0, 400.0)
	ruins_gate.crawl_clearance = 62.0
	ruins_gate.barrier_height = 114.0
	parent_node.add_child(ruins_gate)

	var specs: Array[Dictionary] = [
		{"name": "TunnelDustVent", "kind": 1, "pos": Vector2(910.0, 326.0), "len": 0.0},
		{"name": "RuinsHangingLantern", "kind": 0, "pos": Vector2(1690.0, 210.0), "len": 56.0},
		{"name": "BasinHangingLantern", "kind": 0, "pos": Vector2(3420.0, 225.0), "len": 52.0},
	]
	for spec: Dictionary in specs:
		var prop: ReactiveEnvProp = ReactiveEnvProp.new()
		prop.name = String(spec["name"])
		prop.prop_kind = int(spec["kind"])
		prop.position = spec["pos"] as Vector2
		prop.chain_length = float(spec["len"])
		parent_node.add_child(prop)


func _add_checkpoint(parent: Node2D, marker_name: String, id: String, point: Vector2, casts_light: bool = true) -> Checkpoint:
	var marker: Checkpoint = CHECKPOINT_SCENE.instantiate() as Checkpoint
	marker.name = marker_name
	marker.checkpoint_id = id
	marker.use_light = casts_light and not _safe_graphics
	marker.position = point
	_checkpoints.append(marker)
	parent.add_child(marker)
	return marker


func _spawn_player_and_camera() -> void:
	boy = BOY_SCENE.instantiate() as Boy
	boy.name = "Boy"
	boy.position = SPAWN
	boy.rig_lighting = not _safe_graphics
	add_child(boy)

	camera = CAMERA_SCENE.instantiate() as CinematicCamera
	camera.name = "CinematicCamera"
	add_child(camera)
	camera.set_level_limits(-140, -160, 4680, 760)
	camera.set_target(boy)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "HUD"
	_hud.layer = 15
	add_child(_hud)

	# Subtle diegetic oxygen bar shown only while submerged/recovering
	_oxygen_bar_bg = ColorRect.new()
	_oxygen_bar_bg.size = Vector2(120.0, 6.0)
	_oxygen_bar_bg.color = Color(0.05, 0.06, 0.09, 0.55)
	_oxygen_bar_bg.visible = false
	_oxygen_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_oxygen_bar_bg)
	get_viewport().size_changed.connect(_position_oxygen_bar)
	GameManager.mobile_layout_changed.connect(_position_oxygen_bar)
	_position_oxygen_bar()

	_oxygen_bar_fill = ColorRect.new()
	_oxygen_bar_fill.position = Vector2(2.0, 1.5)
	_oxygen_bar_fill.size = Vector2(116.0, 3.0)
	_oxygen_bar_fill.color = Color(0.75, 0.88, 0.98, 0.85)
	_oxygen_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_oxygen_bar_bg.add_child(_oxygen_bar_fill)

	GameManager.quality_changed.connect(_apply_light_quality)
	_apply_light_quality(int(GameManager.quality_preset))

	if not OS.is_debug_build():
		return

	# Hidden debug telemetry panel toggled via F1 in debug builds.
	_debug_panel = PanelContainer.new()
	_debug_panel.position = Vector2(16.0, 40.0)
	_debug_panel.visible = false
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_debug_panel)

	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 13)
	_debug_panel.add_child(_debug_label)


func _position_oxygen_bar() -> void:
	_oxygen_bar_bg.position = ScreenLayout.safe_rect(get_viewport()).position + Vector2(24.0, 22.0)


func _apply_light_quality(preset: int) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"quality_shadow_lights"):
		var light: PointLight2D = node as PointLight2D
		light.shadow_enabled = preset >= GameManager.QualityPreset.MEDIUM


func _add_solid_poly(parent_node: Node2D, node_name: String, pts: PackedVector2Array, surf: SurfaceTag.SurfaceType) -> StaticBody2D:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	SurfaceTag.set_node_surface(body, surf)

	var col_poly: CollisionPolygon2D = CollisionPolygon2D.new()
	col_poly.polygon = pts
	body.add_child(col_poly)

	# Subdivide upper earth/stone spans visually while keeping exact physics collision
	var vis_pts: PackedVector2Array = PackedVector2Array()
	var n: int = pts.size()
	for i in range(n):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var is_top_ground: bool = (surf != SurfaceTag.SurfaceType.WOOD) and (b.x > a.x + 28.0) and (a.y < 520.0) and (b.y < 520.0) and (absf(b.y - a.y) < 100.0)
		if is_top_ground:
			var sub: PackedVector2Array = ProceduralArt.subdivide_organic_edge(a, b, 24.0, 2.2, hash(node_name) + i * 31)
			for j in range(sub.size() - 1):
				vis_pts.append(sub[j])
		else:
			vis_pts.append(a)

	var vis_poly: Polygon2D = Polygon2D.new()
	vis_poly.polygon = vis_pts
	vis_poly.texture = _terrain_texture(surf, node_name)
	vis_poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_MIRROR
	var top_y: float = INF
	for point: Vector2 in vis_pts:
		top_y = minf(top_y, point.y)
	var shading: PackedColorArray = PackedColorArray()
	for point: Vector2 in vis_pts:
		var light: float = lerpf(0.92, 0.35, smoothstep(30.0, 390.0, point.y - top_y))
		shading.append(Color(light, light, light))
	vis_poly.vertex_colors = shading
	body.add_child(vis_poly)

	var stone: Color = Color("#5c7075") if surf != SurfaceTag.SurfaceType.WOOD else Color("#8d7862")
	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if b.x - a.x < 8.0:
			continue
		var lip: Line2D = Line2D.new()
		lip.points = ProceduralArt.subdivide_organic_edge(a, b, 24.0, 2.2, hash(node_name) + i * 31)
		lip.width = 2.0
		lip.default_color = Color(stone, 0.70)
		body.add_child(lip)
		_add_surface_striations(body, lip.points, stone, surf == SurfaceTag.SurfaceType.WOOD, i)

	if not _safe_graphics and node_name in [
		"Zone2_TunnelCeiling", "Zone3_LedgeA", "Zone3_LedgeB",
		"Zone4_HighWall", "Zone5_ViaductDeck", "Zone6_FarPlatform",
		"Zone7_UnderwaterArch", "LeftBoundary", "RightBoundary",
	]:
		var occ: LightOccluder2D = LightOccluder2D.new()
		occ.name = "LightOccluder2D"
		var occ_poly: OccluderPolygon2D = OccluderPolygon2D.new()
		occ_poly.polygon = pts
		occ.occluder = occ_poly
		body.add_child(occ)

	parent_node.add_child(body)
	return body


func _terrain_texture(surface: int, body_name: String) -> Texture2D:
	if body_name.begins_with("Zone7_"):
		return WET_STONE
	if surface == SurfaceTag.SurfaceType.WOOD:
		return OLD_OAK
	if surface == SurfaceTag.SurfaceType.DIRT or body_name == "Zone1_Terrain":
		return FOREST_EARTH
	return LIMESTONE


func _add_surface_striations(body: Node2D, edge: PackedVector2Array, color: Color, wood: bool, span: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(str(body.name) + str(span))
	var a: Vector2 = edge[0]
	var b: Vector2 = edge[edge.size() - 1]
	var width: float = b.x - a.x
	var count: int = clampi(int(width / 15.0), 1, 30)
	var detail: GroundMarks = GroundMarks.new()
	detail.edge = edge
	detail.wood = wood
	detail.stroke = color
	for index: int in range(count):
		var t: float = (float(index) + rng.randf_range(0.16, 0.69)) / float(count)
		var start: Vector2 = a.lerp(b, t) + Vector2(0.0, rng.randf_range(5.5, 15.0))
		var across: float = minf(rng.randf_range(5.0, 24.0), b.x - start.x)
		var branch: PackedVector2Array
		if wood:
			branch = PackedVector2Array([start, start + Vector2(0.6, 5.0), start + Vector2(1.2, 9.0)])
		else:
			branch = PackedVector2Array([
				start, start + Vector2(across * 0.36, 2.4), start + Vector2(across * 0.62, 1.1),
				start + Vector2(across, rng.randf_range(2.8, 6.8)),
			])
		detail.fissures.append(branch)
	body.add_child(detail)


func _add_lantern_prop(parent_node: Node2D, base_pos: Vector2) -> void:
	var post: Polygon2D = Polygon2D.new()
	post.position = base_pos
	post.color = Color(0.032, 0.036, 0.045, 1.0)
	post.polygon = PackedVector2Array([
		Vector2(-4.0, 0.0), Vector2(-2.0, -60.0), Vector2(9.0, -62.0),
		Vector2(9.5, -57.0), Vector2(2.0, -56.0), Vector2(3.5, 0.0),
	])
	parent_node.add_child(post)

	var cage: Polygon2D = Polygon2D.new()
	cage.position = base_pos + Vector2(8.0, -50.0)
	cage.color = Color(0.035, 0.04, 0.05, 1.0)
	cage.polygon = PackedVector2Array([
		Vector2(-5.0, -6.0), Vector2(0.0, -10.0), Vector2(5.0, -6.0),
		Vector2(4.0, 6.0), Vector2(-4.0, 6.0),
	])
	parent_node.add_child(cage)

	var glow: Sprite2D = ProceduralArt.build_additive_glow_sprite(42.0, Color(1.0, 0.80, 0.46, 0.72), 160, 2.2)
	glow.position = base_pos + Vector2(8.0, -50.0)
	parent_node.add_child(glow)

	var flame_dot: Polygon2D = Polygon2D.new()
	flame_dot.position = base_pos + Vector2(8.0, -50.0)
	flame_dot.color = Color(1.0, 0.92, 0.72, 0.95)
	var dot_pts: PackedVector2Array = PackedVector2Array()
	for i in range(10):
		var a: float = TAU * float(i) / 10.0
		dot_pts.append(Vector2(cos(a) * 3.0, sin(a) * 4.2))
	flame_dot.polygon = dot_pts
	parent_node.add_child(flame_dot)

	if _safe_graphics:
		return

	var lantern_light: PointLight2D = PointLight2D.new()
	lantern_light.name = "LanternLight"
	lantern_light.position = base_pos + Vector2(8.0, -50.0)
	lantern_light.texture = ProceduralArt.make_radial_light_texture(192, 2.0)
	lantern_light.texture_scale = 2.6
	lantern_light.color = Color(1.0, 0.78, 0.46, 1.0)
	lantern_light.energy = 1.15
	lantern_light.range_z_min = -64
	lantern_light.range_z_max = 64
	lantern_light.add_to_group(&"quality_shadow_lights")
	lantern_light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	parent_node.add_child(lantern_light)


func _build_distant_beacon(parent_node: Node2D, base_pos: Vector2) -> void:
	# Volumetric diagonal god ray illuminating the distant sanctuary monolith
	if not _safe_graphics:
		var ray_mat: ShaderMaterial = ShaderMaterial.new()
		ray_mat.shader = GOD_RAYS_SHADER
		ray_mat.set_shader_parameter("ray_color", Color(1.0, 0.88, 0.64, 0.24))
		ray_mat.set_shader_parameter("tilt", -0.28)
		ray_mat.set_shader_parameter("ray_density", 7.0)
		ray_mat.set_shader_parameter("intensity", 1.25)
		var ray_rect: ColorRect = ColorRect.new()
		ray_rect.name = "BeaconGodRay"
		ray_rect.position = base_pos + Vector2(-210.0, -440.0)
		ray_rect.size = Vector2(380.0, 445.0)
		ray_rect.z_index = 2
		ray_rect.material = ray_mat
		ray_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent_node.add_child(ray_rect)

	var monolith: Polygon2D = Polygon2D.new()
	monolith.position = base_pos
	monolith.z_index = 3
	monolith.color = Color(0.025, 0.028, 0.036, 1.0)
	monolith.polygon = PackedVector2Array([
		Vector2(-30.0, 0.0),
		Vector2(-24.0, -28.0),
		Vector2(-17.0, -148.0),
		Vector2(0.0, -172.0),
		Vector2(17.0, -148.0),
		Vector2(24.0, -28.0),
		Vector2(30.0, 0.0),
	])
	parent_node.add_child(monolith)

	# Glowing carved rune slits along the monolith core
	for ry in [-48.0, -76.0, -100.0]:
		var rune: Polygon2D = Polygon2D.new()
		rune.color = Color("#665d54")
		var etching: CanvasItemMaterial = CanvasItemMaterial.new()
		etching.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		rune.material = etching
		_beacon_runes.append(rune)
		rune.polygon = PackedVector2Array([
			Vector2(-2.2, ry - 6.0), Vector2(2.2, ry - 6.0),
			Vector2(1.5, ry + 6.0), Vector2(-1.5, ry + 6.0),
		])
		monolith.add_child(rune)

	_beacon_glow = Node2D.new()
	_beacon_glow.position = base_pos + Vector2(0.0, -128.0)
	_beacon_glow.z_index = 4
	_beacon_glow.modulate.a = 0.62
	_beacon_glow.add_child(ProceduralArt.build_additive_glow_sprite(175.0, Color(1.0, 0.86, 0.58, 0.45), 256, 2.2))
	_beacon_glow.add_child(ProceduralArt.build_additive_glow_sprite(76.0, Color(1.0, 0.94, 0.78, 0.65), 192, 2.0))
	parent_node.add_child(_beacon_glow)

	var core: Polygon2D = Polygon2D.new()
	core.position = base_pos + Vector2(0.0, -128.0)
	core.z_index = 4
	core.color = Color(1.0, 0.97, 0.88, 0.98)
	var cpts: PackedVector2Array = PackedVector2Array()
	for i in range(20):
		var a: float = TAU * float(i) / 20.0
		cpts.append(Vector2(cos(a), sin(a)) * 11.5)
	core.polygon = cpts
	parent_node.add_child(core)

	if not _safe_graphics:
		_beacon_light = PointLight2D.new()
		_beacon_light.name = "BeaconPointLight"
		_beacon_light.position = base_pos + Vector2(0.0, -128.0)
		_beacon_light.texture = ProceduralArt.make_radial_light_texture(256, 1.9)
		_beacon_light.texture_scale = 4.2
		_beacon_light.color = Color(1.0, 0.90, 0.68, 1.0)
		_beacon_light.energy = 0.78
		_beacon_light.range_z_min = -64
		_beacon_light.range_z_max = 64
		_beacon_light.add_to_group(&"quality_shadow_lights")
		_beacon_light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
		parent_node.add_child(_beacon_light)

	var poi: POIMarker = POIMarker.new()
	poi.name = "DistantLightPOI"
	poi.position = base_pos + Vector2(0.0, -128.0)
	poi.radius = 520.0
	poi.priority = 2.5
	parent_node.add_child(poi)


func _add_diegetic_hints(parent_node: Node2D) -> void:
	var hints: Array[Dictionary] = [
		{"pos": Vector2(218.0, 330.0), "key": "C / Ctrl", "en": "Crouch", "ar": "انحناء", "t_en": "Hold Crouch", "t_ar": "اضغط الانحناء"},
		{"pos": Vector2(1785.0, 315.0), "key": "Shift / E", "en": "Grab Crate", "ar": "اسحب الصندوق", "t_en": "Hold Grab", "t_ar": "اضغط السحب"},
		{"pos": Vector2(2364.0, 345.0), "key": "W / Up", "en": "Climb", "ar": "تسلّق", "t_en": "Stick Up", "t_ar": "ارفع العصا"},
		{"pos": Vector2(2870.0, 175.0), "key": "E / Jump", "en": "Swing", "ar": "تأرجح", "t_en": "Grab & Jump", "t_ar": "امسك واقفز"},
		{"pos": Vector2(3615.0, 375.0), "key": "C / Down", "en": "Dive & Valve", "ar": "غوص وصمام", "t_en": "Hold Dive -> Grab", "t_ar": "غوص ثم اسحب"},
	]
	for spec: Dictionary in hints:
		var hint: DiegeticHint = DiegeticHint.new()
		hint.position = spec["pos"] as Vector2
		hint.key_hint = String(spec["key"])
		hint.label_en = String(spec["en"])
		hint.label_ar = String(spec["ar"])
		hint.touch_hint_en = String(spec["t_en"])
		hint.touch_hint_ar = String(spec["t_ar"])
		parent_node.add_child(hint)
