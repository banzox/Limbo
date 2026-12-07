extends Node2D

## Chapter 1: Containment Sector — Shadow Possession flagship campaign with crane breaches, Brute Hulks, chain-possession EMP vaults, and saw gauntlets.

const CHAPTER_ID: int = 1
const TOTAL_EMBERS: int = 5
const SPAWN: Vector2 = Vector2(120.0, 400.0)
const BEACON_POS: Vector2 = Vector2(7420.0, 400.0)

const CONTAINMENT_BG: Texture2D = preload("res://assets/campaigns/containment_bg.png")
const CONCRETE_TEX: Texture2D = preload("res://assets/campaigns/concrete_tex.png")
const STEEL_TEX: Texture2D = preload("res://assets/campaigns/rusted_steel_tex.png")

@onready var backdrop: AtmosphericBackdrop = $AtmosphericBackdrop
@onready var post_process: PostProcessLayer = get_node_or_null("PostProcessLayer") as PostProcessLayer
@onready var ambient_tint: CanvasModulate = $WorldAmbientTint
@onready var world_geometry: Node2D = $WorldGeometry
@onready var mechanics: Node2D = $Mechanics
@onready var boy: Boy = $Boy
@onready var camera: CinematicCamera = $CinematicCamera
@onready var sump_water: WaterVolume = get_node_or_null("Mechanics/SumpWater") as WaterVolume

var _safe_graphics: bool = false
var _menu: JourneyMenu = null
var _beacon_finished: bool = false
var _beacon_glow: Node2D = null
var _beacon_runes: Array[Polygon2D] = []
var _pursuers: Array[Node] = []
var _underwater: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	_safe_graphics = GameManager.uses_safe_graphics()
	GameManager.current_level_id = CHAPTER_ID
	GameManager.active_chapter_id = CHAPTER_ID

	if backdrop != null:
		backdrop.level_width = 7680.0
		backdrop.custom_landscape = CONTAINMENT_BG
		backdrop.biome_tint = Color(0.92, 0.96, 1.0, 1.0)
		backdrop.weather_kind = 1
		backdrop.accent_color = Color(0.92, 0.68, 0.42, 1.0)
		backdrop.safe_graphics = _safe_graphics
		backdrop.recovery = GameManager.recovery_active
		backdrop.refresh_biome()

	ProceduralArt.apply_textured_terrain(world_geometry, CONCRETE_TEX, STEEL_TEX, Color(0.56, 0.68, 0.76, 0.68))

	if _safe_graphics:
		if post_process != null:
			post_process.queue_free()
			post_process = null
		for light_node: Node in _find_by_class(self, "PointLight2D"):
			light_node.queue_free()
		for occ_node: Node in _find_by_class(self, "LightOccluder2D"):
			occ_node.queue_free()
	elif post_process != null:
		post_process.set_accent_tint(Color(0.52, 0.80, 0.92, 1.0))

	if boy != null:
		boy.rig_lighting = not _safe_graphics

	if sump_water != null:
		sump_water.safe_graphics = _safe_graphics

	if camera != null and boy != null:
		camera.set_level_limits(-60, -240, 7620, 820)
		camera.set_target(boy)

	_tag_surfaces()
	_configure_checkpoints_and_embers()
	_wire_creatures()
	_build_industrial_glows()
	_build_extraction_beacon(mechanics, BEACON_POS)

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
	AudioManager.set_reverb_preset(AudioManager.ReverbPreset.HALL)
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

		var max_threat: float = clampf(1.0 - absf(bx - 3770.0) / 260.0, 0.0, 1.0) * 0.45
		for foe: Node in _pursuers:
			if is_instance_valid(foe) and foe.has_method(&"threat"):
				max_threat = maxf(max_threat, float(foe.call(&"threat")))
		AudioManager.set_tension(max_threat)
		AudioManager.set_emotional_swell(1.0 if _beacon_finished else clampf((bx - 7080.0) / 300.0, 0.0, 1.0))

		if ambient_tint != null:
			var warm: float = smoothstep(7020.0, 7420.0, bx)
			var deep: float = smoothstep(3360.0, 3800.0, bx) * (1.0 - smoothstep(4520.0, 4800.0, bx))
			ambient_tint.color = Color("#bcccd6").lerp(Color("#9bb3c2"), deep).lerp(Color("#eed2aa"), warm)


func _tag_surfaces() -> void:
	var surface_map: Dictionary = {
		"LeftWall": SurfaceTag.SurfaceType.STONE,
		"Zone1_IntakeFloor": SurfaceTag.SurfaceType.STONE,
		"Zone2_BruteDeck": SurfaceTag.SurfaceType.STONE,
		"Zone2_BypassSteelCatwalk": SurfaceTag.SurfaceType.METAL,
		"Zone3_ApproachLedge": SurfaceTag.SurfaceType.STONE,
		"Zone3_ElectricPitFloor": SurfaceTag.SurfaceType.STONE,
		"Zone3_PitIslandSteel": SurfaceTag.SurfaceType.METAL,
		"Zone3_SecuritySteelDeck": SurfaceTag.SurfaceType.METAL,
		"Zone4_FoundrySteelFloor": SurfaceTag.SurfaceType.METAL,
		"Zone4_SumpBasin": SurfaceTag.SurfaceType.STONE,
		"Zone5_FinaleArena": SurfaceTag.SurfaceType.STONE,
		"Zone5_ArenaSteelBalcony": SurfaceTag.SurfaceType.METAL,
		"RightWall": SurfaceTag.SurfaceType.STONE,
	}
	for node_name: String in surface_map.keys():
		var body: Node = world_geometry.get_node_or_null(node_name)
		if body != null:
			SurfaceTag.set_node_surface(body, int(surface_map[node_name]) as SurfaceTag.SurfaceType)


func _configure_checkpoints_and_embers() -> void:
	for child: Node in mechanics.get_children():
		if child is Checkpoint:
			(child as Checkpoint).use_light = false
		elif child is ElectricHazard:
			(child as ElectricHazard).safe_graphics = true

	var collected: Array = SaveManager.get_collectibles(CHAPTER_ID)
	for child: Node in mechanics.get_children():
		if child is WayfindingEmber:
			var ember: WayfindingEmber = child as WayfindingEmber
			if ember.ember_id in collected:
				ember.queue_free()
			else:
				ember.recovered.connect(_on_ember_recovered)


func _wire_creatures() -> void:
	_pursuers.clear()
	for child: Node in mechanics.get_children():
		if child is BruteHulk:
			var b: BruteHulk = child as BruteHulk
			b.target = boy
			_pursuers.append(b)
		elif child is ArcStalker:
			var st: ArcStalker = child as ArcStalker
			st.target = boy
			_pursuers.append(st)


func _build_industrial_glows() -> void:
	if _safe_graphics:
		return
	var lamp_specs: Array = [
		[Vector2(280.0, 145.0), Color("#ffd296", 0.36), 190.0],
		[Vector2(980.0, 130.0), Color("#8de2ff", 0.34), 210.0],
		[Vector2(2160.0, 145.0), Color("#ffb86c", 0.36), 210.0],
		[Vector2(3770.0, 165.0), Color("#7ee8ff", 0.38), 220.0],
		[Vector2(5520.0, 135.0), Color("#ffbf70", 0.36), 210.0],
		[Vector2(6850.0, 145.0), Color("#86ebff", 0.36), 220.0],
	]
	for spec: Array in lamp_specs:
		var glow: Sprite2D = ProceduralArt.build_additive_glow_sprite(float(spec[2]), spec[1] as Color, 128, 2.1)
		glow.position = spec[0] as Vector2
		glow.z_index = 2
		mechanics.add_child(glow)


func _restore_progress() -> void:
	var spawn_pos: Vector2 = SPAWN
	var spawn_id: String = "cp1_start"
	if GameManager.resume_journey:
		var saved: Dictionary = SaveManager.get_checkpoint(CHAPTER_ID)
		if not saved.is_empty():
			var saved_id: String = String(saved.get("id", ""))
			if saved_id.begins_with("cp1_"):
				spawn_pos = Vector2(float(saved.get("x", SPAWN.x)), float(saved.get("y", SPAWN.y)))
				spawn_id = saved_id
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


func _build_extraction_beacon(parent_node: Node2D, base_pos: Vector2) -> void:
	var monolith: Polygon2D = Polygon2D.new()
	monolith.name = "ExtractionBeacon"
	monolith.position = base_pos
	monolith.z_index = 3
	monolith.color = Color(0.025, 0.028, 0.036, 1.0)
	monolith.polygon = PackedVector2Array([
		Vector2(-32.0, 0.0), Vector2(-24.0, -28.0), Vector2(-18.0, -152.0),
		Vector2(0.0, -178.0), Vector2(18.0, -152.0), Vector2(24.0, -28.0), Vector2(32.0, 0.0),
	])
	parent_node.add_child(monolith)

	for ry: float in [-48.0, -78.0, -104.0]:
		var rune: Polygon2D = Polygon2D.new()
		rune.color = Color("#665d54")
		rune.polygon = PackedVector2Array([
			Vector2(-2.2, ry - 6.0), Vector2(2.2, ry - 6.0),
			Vector2(1.5, ry + 6.0), Vector2(-1.5, ry + 6.0),
		])
		monolith.add_child(rune)
		_beacon_runes.append(rune)

	_beacon_glow = Node2D.new()
	_beacon_glow.position = base_pos + Vector2(0.0, -130.0)
	_beacon_glow.z_index = 4
	_beacon_glow.modulate.a = 0.72
	_beacon_glow.add_child(ProceduralArt.build_additive_glow_sprite(178.0, Color(1.0, 0.88, 0.62, 0.45), 256, 2.2))
	_beacon_glow.add_child(ProceduralArt.build_additive_glow_sprite(76.0, Color(1.0, 0.96, 0.80, 0.68), 192, 2.0))
	parent_node.add_child(_beacon_glow)


func _find_by_class(node: Node, type_name: String) -> Array[Node]:
	var found: Array[Node] = []
	if node.is_class(type_name):
		found.append(node)
	for child: Node in node.get_children():
		found.append_array(_find_by_class(child, type_name))
	return found
