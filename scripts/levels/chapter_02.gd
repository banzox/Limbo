extends Node2D

## Chapter 2: Iron Sanctuary — 5-act escape across snowfields, foundry stealth, crumbling conduit, flooded vault, and sanctuary ascent.

const CHAPTER_ID: int = 2
const TOTAL_EMBERS: int = 5
const SPAWN: Vector2 = Vector2(110.0, 400.0)
const BEACON_POS: Vector2 = Vector2(7040.0, 400.0)
const FOUNDRY_BG: Texture2D = preload("res://assets/campaigns/foundry_bg.png")
const CONCRETE_TEX: Texture2D = preload("res://assets/campaigns/concrete_tex.png")
const STEEL_TEX: Texture2D = preload("res://assets/campaigns/rusted_steel_tex.png")

@onready var backdrop: AtmosphericBackdrop = $AtmosphericBackdrop
@onready var post_process: PostProcessLayer = get_node_or_null("PostProcessLayer") as PostProcessLayer
@onready var ambient_tint: CanvasModulate = $WorldAmbientTint
@onready var world_geometry: Node2D = $WorldGeometry
@onready var mechanics: Node2D = $Mechanics
@onready var boy: Boy = $Boy
@onready var camera: CinematicCamera = $CinematicCamera
@onready var vault_water: WaterVolume = get_node_or_null("Mechanics/VaultWater") as WaterVolume

var _safe_graphics: bool = false
var _menu: JourneyMenu = null
var _beacon_finished: bool = false
var _beacon_glow: Node2D = null
var _beacon_runes: Array[Polygon2D] = []
var _stalkers: Array[ArcStalker] = []
var _underwater: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	_safe_graphics = GameManager.uses_safe_graphics()
	GameManager.current_level_id = CHAPTER_ID
	GameManager.active_chapter_id = CHAPTER_ID

	if backdrop != null:
		backdrop.level_width = 7400.0
		backdrop.custom_landscape = FOUNDRY_BG
		backdrop.biome_tint = Color(0.92, 0.96, 1.0, 1.0)
		backdrop.weather_kind = 2
		backdrop.safe_graphics = _safe_graphics
		backdrop.recovery = GameManager.recovery_active
		backdrop.refresh_biome()

	ProceduralArt.apply_textured_terrain(world_geometry, CONCRETE_TEX, STEEL_TEX, Color(0.58, 0.70, 0.80, 0.65))

	var decor: SilhouetteDecor = SilhouetteDecor.new()
	decor.name = "SilhouetteDecor"
	decor.theme_kind = 0
	decor.level_length = 7400.0
	add_child(decor)

	if _safe_graphics:
		if post_process != null:
			post_process.queue_free()
			post_process = null
		for light_node: Node in _find_by_class(self, "PointLight2D"):
			light_node.queue_free()
		for occ_node: Node in _find_by_class(self, "LightOccluder2D"):
			occ_node.queue_free()
	elif post_process != null:
		post_process.set_accent_tint(Color(0.55, 0.80, 0.94, 1.0))

	if boy != null:
		boy.rig_lighting = not _safe_graphics

	if vault_water != null:
		vault_water.safe_graphics = _safe_graphics

	if camera != null and boy != null:
		camera.set_level_limits(-60, -220, 7340, 820)
		camera.set_target(boy)

	_tag_surfaces()
	_configure_checkpoints_and_embers()
	_wire_stalkers_and_vault()
	_build_sanctuary_beacon(mechanics, BEACON_POS)

	var beacon_area: Area2D = mechanics.get_node_or_null("BeaconArrival") as Area2D
	if beacon_area != null:
		beacon_area.body_entered.connect(_on_beacon_reached)

	_menu = JourneyMenu.new()
	_menu.name = "JourneyMenu"
	add_child(_menu)

	GameManager.begin_startup_check(self)
	_restore_progress()
	if camera != null:
		camera.snap_to_target()
	AudioManager.set_reverb_preset(AudioManager.ReverbPreset.OPEN_AIR)
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	if _beacon_glow != null:
		var pulse: float = 1.0 + sin(_time * 2.2) * 0.08
		_beacon_glow.scale = Vector2(pulse, pulse)
	if boy != null:
		var bx: float = boy.global_position.x
		if backdrop != null:
			backdrop.journey_x = bx
		var wet: float = 1.0 if boy.state == Boy.State.SWIM_DIVE else 0.0
		_underwater = lerpf(_underwater, wet, 1.0 - exp(-4.5 * delta))
		AudioManager.set_underwater_mix(_underwater)
		if post_process != null:
			post_process.set_underwater(_underwater)
		if backdrop != null:
			backdrop.underwater = _underwater

		var arc_tension: float = clampf(1.0 - absf(bx - 1420.0) / 200.0, 0.0, 1.0) * 0.42
		var pulse_tension: float = clampf(1.0 - absf(bx - 2150.0) / 180.0, 0.0, 1.0) * 0.48
		var stalker_tension: float = 0.0
		for st: ArcStalker in _stalkers:
			if is_instance_valid(st):
				stalker_tension = maxf(stalker_tension, st.threat())
		AudioManager.set_tension(maxf(maxf(arc_tension, pulse_tension), stalker_tension))
		AudioManager.set_emotional_swell(1.0 if _beacon_finished else clampf((bx - 6780.0) / 260.0, 0.0, 1.0))
		if ambient_tint != null:
			var warm: float = smoothstep(6700.0, 7040.0, bx)
			var deep_vault: float = smoothstep(4380.0, 4720.0, bx) * (1.0 - smoothstep(5240.0, 5480.0, bx))
			ambient_tint.color = Color("#b3c9d6").lerp(Color("#88aec7"), deep_vault).lerp(Color("#e8c8a0"), warm)


func _tag_surfaces() -> void:
	var surface_map: Dictionary = {
		"LeftWall": SurfaceTag.SurfaceType.STONE,
		"Section1_SnowApproach": SurfaceTag.SurfaceType.SNOW,
		"Section2_IronDeck": SurfaceTag.SurfaceType.METAL,
		"ElevatedCatwalk": SurfaceTag.SurfaceType.METAL,
		"Section3_ArcCorridor": SurfaceTag.SurfaceType.STONE,
		"Section4_ConduitRun": SurfaceTag.SurfaceType.METAL,
		"Section4_VaultBasin": SurfaceTag.SurfaceType.STONE,
		"Section5_IronAscent": SurfaceTag.SurfaceType.METAL,
		"Section5_SnowSummit": SurfaceTag.SurfaceType.SNOW,
		"RightWall": SurfaceTag.SurfaceType.STONE,
	}
	for node_name: String in surface_map.keys():
		var body: Node = world_geometry.get_node_or_null(node_name)
		if body != null:
			SurfaceTag.set_node_surface(body, int(surface_map[node_name]) as SurfaceTag.SurfaceType)


func _configure_checkpoints_and_embers() -> void:
	var no_light_cps: Array[String] = ["Checkpoint_Catwalk", "Checkpoint_Conduit", "Checkpoint_Vault", "Checkpoint_Sanctuary"]
	for cp_name: String in no_light_cps:
		var cp: Checkpoint = mechanics.get_node_or_null(cp_name) as Checkpoint
		if cp != null:
			cp.use_light = false

	var collected: Array = SaveManager.get_collectibles(CHAPTER_ID)
	for child: Node in mechanics.get_children():
		if child is WayfindingEmber:
			var ember: WayfindingEmber = child as WayfindingEmber
			if ember.ember_id in collected:
				ember.queue_free()
			else:
				ember.recovered.connect(_on_ember_recovered)


func _wire_stalkers_and_vault() -> void:
	_stalkers.clear()
	for child: Node in mechanics.get_children():
		if child is ArcStalker:
			var st: ArcStalker = child as ArcStalker
			st.target = boy
			_stalkers.append(st)

	# Submerged air vent pocket inside flooded vault
	var air_pocket: Area2D = Area2D.new()
	air_pocket.name = "VaultAirPocket"
	air_pocket.position = Vector2(4920.0, 560.0)
	air_pocket.collision_layer = 0
	air_pocket.collision_mask = 4
	air_pocket.add_to_group(&"air_pockets")
	var ap_col: CollisionShape2D = CollisionShape2D.new()
	var ap_circ: CircleShape2D = CircleShape2D.new()
	ap_circ.radius = 30.0
	ap_col.shape = ap_circ
	air_pocket.add_child(ap_col)
	air_pocket.add_child(ProceduralArt.build_additive_glow_sprite(46.0, Color("#a5e4f5", 0.45), 64, 2.0))
	mechanics.add_child(air_pocket)


func _restore_progress() -> void:
	var spawn_pos: Vector2 = SPAWN
	var spawn_id: String = "cp2_start"
	if GameManager.resume_journey:
		var saved: Dictionary = SaveManager.get_checkpoint(CHAPTER_ID)
		if not saved.is_empty():
			spawn_pos = Vector2(float(saved.get("x", SPAWN.x)), float(saved.get("y", SPAWN.y)))
			spawn_id = String(saved.get("id", "cp2_start"))
	GameManager.set_checkpoint(spawn_pos, spawn_id, false)
	if boy != null:
		boy.respawn_at(spawn_pos)
	for child: Node in mechanics.get_children():
		if child is Checkpoint:
			var cp: Checkpoint = child as Checkpoint
			if cp.checkpoint_id == spawn_id or cp.global_position.x <= spawn_pos.x + 8.0:
				cp.activate(true)


func _on_ember_recovered(id: String) -> void:
	SaveManager.mark_collectible(CHAPTER_ID, id)


func _on_beacon_reached(body: Node2D) -> void:
	if _beacon_finished or not (body is Boy):
		return
	if (body as Boy).state == Boy.State.DEAD:
		return
	_beacon_finished = true
	AudioManager.play_sfx(&"checkpoint", 0.02, -3.0, 1.35)
	for rune: Polygon2D in _beacon_runes:
		rune.color = Color("#ffdfb0")
	SaveManager.mark_level_completed(CHAPTER_ID, true)
	var found: int = SaveManager.get_collectibles(CHAPTER_ID).size()
	if _menu != null:
		_menu.show_completion(found, TOTAL_EMBERS)


func _build_sanctuary_beacon(parent_node: Node2D, base_pos: Vector2) -> void:
	var monolith: Polygon2D = Polygon2D.new()
	monolith.name = "SanctuaryBeacon"
	monolith.position = base_pos
	monolith.z_index = 3
	monolith.color = Color(0.025, 0.028, 0.036, 1.0)
	monolith.polygon = PackedVector2Array([
		Vector2(-30.0, 0.0), Vector2(-24.0, -28.0), Vector2(-17.0, -148.0),
		Vector2(0.0, -172.0), Vector2(17.0, -148.0), Vector2(24.0, -28.0), Vector2(30.0, 0.0),
	])
	parent_node.add_child(monolith)

	for ry: float in [-48.0, -76.0, -100.0]:
		var rune: Polygon2D = Polygon2D.new()
		rune.color = Color("#665d54")
		rune.polygon = PackedVector2Array([
			Vector2(-2.2, ry - 6.0), Vector2(2.2, ry - 6.0),
			Vector2(1.5, ry + 6.0), Vector2(-1.5, ry + 6.0),
		])
		monolith.add_child(rune)
		_beacon_runes.append(rune)

	_beacon_glow = Node2D.new()
	_beacon_glow.position = base_pos + Vector2(0.0, -128.0)
	_beacon_glow.z_index = 4
	_beacon_glow.modulate.a = 0.68
	_beacon_glow.add_child(ProceduralArt.build_additive_glow_sprite(170.0, Color(1.0, 0.88, 0.62, 0.45), 256, 2.2))
	_beacon_glow.add_child(ProceduralArt.build_additive_glow_sprite(72.0, Color(1.0, 0.96, 0.80, 0.65), 192, 2.0))
	parent_node.add_child(_beacon_glow)


func _find_by_class(node: Node, type_name: String) -> Array[Node]:
	var found: Array[Node] = []
	if node.is_class(type_name):
		found.append(node)
	for child: Node in node.get_children():
		found.append_array(_find_by_class(child, type_name))
	return found
