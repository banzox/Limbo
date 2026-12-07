class_name AtmosphericBackdrop
extends Node2D

## Reusable 6-layer atmospheric parallax backdrop with volumetric fog, god rays, drifting motes, and fake-DoF foreground.

const FOG_SHADER: Shader = preload("res://shaders/volumetric_fog.gdshader")
const RAY_SHADER: Shader = preload("res://shaders/god_rays.gdshader")
const SWAY_SHADER: Shader = preload("res://shaders/wind_sway.gdshader")
const LANDSCAPES: Array[Texture2D] = [
	preload("res://assets/landscapes/forest.tres"),
	preload("res://assets/landscapes/aqueduct.tres"),
	preload("res://assets/landscapes/grotto.tres"),
	preload("res://assets/landscapes/sanctuary.tres"),
]
const LANDSCAPE_CENTERS: Array[float] = [460.0, 2230.0, 3640.0, 4410.0]
const CROSSFADE_STARTS: Array[float] = [1180.0, 3020.0, 3950.0]
const CROSSFADE_ENDS: Array[float] = [1580.0, 3370.0, 4240.0]

@export var level_width: float = 4800.0
@export var accent_color: Color = Color(1.0, 0.82, 0.54, 1.0)
@export var custom_landscape: Texture2D = null
@export var biome_tint: Color = Color.WHITE
@export var weather_kind: int = 0 # 0=MIST, 1=RAIN, 2=SNOW, 3=SPORES
@export var far_col: Color = Color(0.145, 0.178, 0.240, 0.92)
@export var mid_far_col: Color = Color(0.098, 0.118, 0.160, 0.95)
@export var mid_near_col: Color = Color(0.068, 0.082, 0.112, 0.96)
@export var fog_col: Color = Color(0.54, 0.61, 0.72, 0.36)
@export var fg_col: Color = Color(0.015, 0.018, 0.025, 1.0)

var underwater: float = 0.0
var journey_x: float = 0.0
var safe_graphics: bool = false
var recovery: bool = false

var _scenery: Sprite2D
var _scenery_crossfade: Sprite2D
var _mid_far_layer: ParallaxLayer
var _mid_near_layer: ParallaxLayer
var _quality: int = 1
var _mote_phase: float = 0.0
var _layer_nodes: Array[Node] = []
var _shader_fx_nodes: Array[CanvasItem] = []
var _motes_canvas: Node2D = null
var _motes: Array[Dictionary] = []


func _ready() -> void:
	build_layers()
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		_apply_quality(int(gm.get(&"quality_preset")))
		if not gm.is_connected(&"quality_changed", _apply_quality):
			gm.connect(&"quality_changed", _apply_quality)


func _process(delta: float) -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	var center: Vector2 = camera.get_screen_center_position() if camera != null else Vector2.ZERO
	_update_scenery(center)
	var outdoor_depth: float = 1.0 if custom_landscape != null else (1.0 - 0.91 * smoothstep(2730.0, 3420.0, journey_x))
	_mid_far_layer.modulate.a = 0.23 * outdoor_depth
	_mid_near_layer.modulate.a = 0.39 * outdoor_depth
	if recovery or _quality == 0 or _motes_canvas == null or _motes.is_empty():
		return
	_mote_phase += delta
	for m in _motes:
		var pos: Vector2 = m["pos"] as Vector2
		var vel: Vector2 = m["vel"] as Vector2
		pos += delta * vel.lerp(Vector2(-2.5, -18.0), underwater)
		if pos.x < -200.0:
			pos.x = level_width + 100.0
		elif pos.x > level_width + 200.0:
			pos.x = -150.0
		if pos.y < 30.0:
			pos.y = 580.0
		elif pos.y > 590.0:
			pos.y = 40.0
		m["pos"] = pos
	_motes_canvas.queue_redraw()


func refresh_biome() -> void:
	build_layers()
	_apply_quality(_quality)


func get_layer_count() -> int:
	return _layer_nodes.size()


func build_layers() -> void:
	for c in get_children():
		c.queue_free()
	_layer_nodes.clear()
	_shader_fx_nodes.clear()

	var sway_mat: ShaderMaterial = null
	if not safe_graphics:
		sway_mat = ShaderMaterial.new()
		sway_mat.shader = SWAY_SHADER
		sway_mat.set_shader_parameter("hang_down", 1.0)
		sway_mat.set_shader_parameter("max_height", 95.0)
		sway_mat.set_shader_parameter("sway_strength", 4.5)

	# 1. Painted landscapes drift slowly with the camera behind the silhouette layers.
	var sky_layer: CanvasLayer = CanvasLayer.new()
	sky_layer.name = "Layer1_PaintedLandscapes"
	sky_layer.layer = -120
	add_child(sky_layer)
	_layer_nodes.append(sky_layer)

	_scenery = Sprite2D.new()
	_scenery.name = "Landscape"
	sky_layer.add_child(_scenery)
	_scenery_crossfade = Sprite2D.new()
	_scenery_crossfade.name = "LandscapeCrossfade"
	sky_layer.add_child(_scenery_crossfade)
	_update_scenery(Vector2.ZERO)

	# Background Parallax Container (Layers 2..5)
	var bg_parallax: ParallaxBackground = ParallaxBackground.new()
	bg_parallax.name = "ParallaxBackdrop"
	bg_parallax.layer = -90
	add_child(bg_parallax)

	# 2. Far Mountain & Distant Spires Layer
	var far_layer: ParallaxLayer = ParallaxLayer.new()
	far_layer.name = "Layer2_FarMountains"
	far_layer.motion_scale = Vector2(0.12, 0.05)
	far_layer.modulate.a = 0.18
	bg_parallax.add_child(far_layer)
	_layer_nodes.append(far_layer)

	var far_poly: Polygon2D = Polygon2D.new()
	far_poly.color = far_col
	var far_pts: PackedVector2Array = PackedVector2Array([Vector2(-600.0, 920.0)])
	for x in range(-600, 3200, 90):
		var fx: float = float(x)
		var peak: float = 225.0 + sin(fx * 0.0042) * 65.0 + cos(fx * 0.013) * 32.0 + sin(fx * 0.031) * 10.0
		far_pts.append(Vector2(fx, peak))
	far_pts.append(Vector2(3200.0, 920.0))
	far_poly.polygon = far_pts
	far_layer.add_child(far_poly)

	# Distant ruined monolith spires on ridge
	for sx in [180.0, 740.0, 1460.0, 2120.0]:
		var spire: Polygon2D = Polygon2D.new()
		spire.color = far_col
		spire.polygon = PackedVector2Array([
			Vector2(sx - 24.0, 500.0), Vector2(sx - 12.0, 140.0),
			Vector2(sx, 118.0), Vector2(sx + 10.0, 146.0), Vector2(sx + 26.0, 500.0),
		])
		far_layer.add_child(spire)

	# 3. Mid-Far Ruined Aqueducts, Pines & Volumetric Fog Sheet
	var mid_far_layer: ParallaxLayer = ParallaxLayer.new()
	mid_far_layer.name = "Layer3_MidFarRuins"
	mid_far_layer.motion_scale = Vector2(0.28, 0.12)
	mid_far_layer.modulate.a = 0.23
	bg_parallax.add_child(mid_far_layer)
	_layer_nodes.append(mid_far_layer)
	_mid_far_layer = mid_far_layer

	if custom_landscape != null:
		for px: float in [160.0, 660.0, 1180.0, 1740.0, 2320.0, 2880.0]:
			var pier: Polygon2D = Polygon2D.new()
			pier.color = mid_far_col
			pier.polygon = PackedVector2Array([
				Vector2(px - 22.0, -40.0), Vector2(px + 22.0, -40.0),
				Vector2(px + 34.0, 620.0), Vector2(px - 34.0, 620.0),
			])
			mid_far_layer.add_child(pier)
	else:
		for rx in [140.0, 620.0, 1180.0, 1740.0, 2340.0]:
			var arch: Node2D = ProceduralArt.build_ruin_arch(135.0, 220.0, mid_far_col)
			arch.position = Vector2(rx, 540.0)
			mid_far_layer.add_child(arch)

		var tree_step: int = 2 if recovery else 1
		for i in range(0, 16, tree_step):
			var tx: float = -180.0 + float(i) * 195.0 + float((i * 47) % 50)
			var tree: Node2D = ProceduralArt.build_gnarled_tree(260.0 + float((i * 61) % 90), 10.0, mid_far_col, 100 + i)
			tree.position = Vector2(tx, 540.0)
			mid_far_layer.add_child(tree)

	if not safe_graphics:
		var fog_mat: ShaderMaterial = ShaderMaterial.new()
		fog_mat.shader = FOG_SHADER
		fog_mat.set_shader_parameter("fog_color", fog_col)
		fog_mat.set_shader_parameter("density", 0.72)
		var fog_sheet: ColorRect = ColorRect.new()
		fog_sheet.name = "VolumetricFogSheet"
		fog_sheet.position = Vector2(-500.0, 130.0)
		fog_sheet.size = Vector2(3600.0, 420.0)
		fog_sheet.material = fog_mat
		fog_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid_far_layer.add_child(fog_sheet)
		_shader_fx_nodes.append(fog_sheet)

	# 4. Mid-Near Gnarled Trees, Vines & Diagonal Volumetric God Rays
	var mid_near_layer: ParallaxLayer = ParallaxLayer.new()
	mid_near_layer.name = "Layer4_MidNearForest"
	mid_near_layer.motion_scale = Vector2(0.52, 0.22)
	mid_near_layer.modulate.a = 0.39
	bg_parallax.add_child(mid_near_layer)
	_layer_nodes.append(mid_near_layer)
	_mid_near_layer = mid_near_layer

	if custom_landscape != null:
		for i: int in range(0, 14, 2 if recovery else 1):
			var px: float = -80.0 + float(i) * 280.0 + float((i * 41) % 40)
			var rib: Polygon2D = Polygon2D.new()
			rib.color = mid_near_col
			rib.polygon = PackedVector2Array([
				Vector2(px - 18.0, -30.0), Vector2(px + 20.0, -30.0),
				Vector2(px + 30.0, 640.0), Vector2(px - 28.0, 640.0),
			])
			mid_near_layer.add_child(rib)
			if i % 2 == 0 and not recovery:
				var wire: Line2D = Line2D.new()
				wire.width = 2.0
				wire.default_color = mid_near_col
				var cpts: PackedVector2Array = PackedVector2Array()
				for s: int in range(9):
					var t: float = float(s) / 8.0
					cpts.append(Vector2(px + t * 280.0, 82.0 + 4.0 * 44.0 * t * (1.0 - t)))
				wire.points = cpts
				mid_near_layer.add_child(wire)
	else:
		var tree_step_near: int = 2 if recovery else 1
		for i in range(0, 18, tree_step_near):
			var tx: float = -120.0 + float(i) * 178.0 + float((i * 37) % 45)
			var h: float = 310.0 + float((i * 73) % 120)
			var tree: Node2D = ProceduralArt.build_gnarled_tree(h, 14.0, mid_near_col, 300 + i)
			tree.position = Vector2(tx, 620.0)
			mid_near_layer.add_child(tree)

			if i % 2 == 0 and not recovery:
				var vine: Node2D = ProceduralArt.build_hanging_vine(95.0, mid_near_col, sway_mat, 500 + i)
				vine.position = Vector2(tx + 24.0, 620.0 - h * 0.74)
				mid_near_layer.add_child(vine)

	if not safe_graphics:
		for gx in [220.0, 960.0, 1680.0, 2320.0]:
			var ray_mat: ShaderMaterial = ShaderMaterial.new()
			ray_mat.shader = RAY_SHADER
			ray_mat.set_shader_parameter("ray_color", Color(accent_color.r, accent_color.g, accent_color.b, 0.16))
			ray_mat.set_shader_parameter("tilt", -0.32)
			ray_mat.set_shader_parameter("intensity", 1.1)
			var ray_rect: ColorRect = ColorRect.new()
			ray_rect.position = Vector2(gx, -40.0)
			ray_rect.size = Vector2(340.0, 560.0)
			ray_rect.material = ray_mat
			ray_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mid_near_layer.add_child(ray_rect)
			_shader_fx_nodes.append(ray_rect)

	# Back mist veil directly behind gameplay layer so dark foreground silhouettes pop crisply
	var mist_grad: Gradient = Gradient.new()
	mist_grad.colors = PackedColorArray([
		Color(0.28, 0.34, 0.44, 0.0),
		Color(0.32, 0.38, 0.48, 0.16),
		Color(0.22, 0.27, 0.36, 0.10),
	])
	mist_grad.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	var mist_tex: GradientTexture2D = GradientTexture2D.new()
	mist_tex.gradient = mist_grad
	mist_tex.fill_from = Vector2(0.5, 0.0)
	mist_tex.fill_to = Vector2(0.5, 1.0)
	mist_tex.width = 16
	mist_tex.height = 128
	var mist_layer: CanvasLayer = CanvasLayer.new()
	mist_layer.name = "BackMistLayer"
	mist_layer.layer = -20
	add_child(mist_layer)
	var mist_rect: TextureRect = TextureRect.new()
	mist_rect.texture = mist_tex
	mist_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mist_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	mist_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mist_layer.add_child(mist_rect)


	# 5. Drifting Spores / Atmospheric Dust Particles Layer
	var particle_layer: ParallaxLayer = ParallaxLayer.new()
	particle_layer.name = "Layer5_DriftingParticles"
	particle_layer.motion_scale = Vector2(0.78, 0.35)
	bg_parallax.add_child(particle_layer)
	_layer_nodes.append(particle_layer)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 808
	_motes.clear()
	var mote_count: int = 0 if recovery else (90 if weather_kind == 1 else (85 if weather_kind >= 2 else 65))
	for _i in range(mote_count):
		var vel_v: Vector2 = Vector2(rng.randf_range(-16.0, -5.0), rng.randf_range(-6.0, 5.0))
		var r_val: float = rng.randf_range(1.0, 2.6)
		var col_val: Color = Color(0.84, 0.89, 0.96, rng.randf_range(0.10, 0.26))
		if weather_kind == 1:
			vel_v = Vector2(rng.randf_range(-68.0, -45.0), rng.randf_range(340.0, 440.0))
			r_val = 1.4
			col_val = Color(0.68, 0.79, 0.90, rng.randf_range(0.18, 0.36))
		elif weather_kind == 2:
			vel_v = Vector2(rng.randf_range(-28.0, -10.0), rng.randf_range(32.0, 68.0))
			r_val = rng.randf_range(1.2, 3.0)
			col_val = Color(0.88, 0.93, 0.99, rng.randf_range(0.16, 0.42))
		elif weather_kind == 3:
			var is_bio: bool = rng.randf() < 0.45
			vel_v = Vector2(rng.randf_range(-12.0, 8.0), rng.randf_range(-28.0, -10.0))
			r_val = rng.randf_range(1.2, 2.8)
			col_val = Color(0.38, 0.92, 0.82, rng.randf_range(0.22, 0.48)) if is_bio else Color(accent_color.r, accent_color.g, accent_color.b, rng.randf_range(0.16, 0.36))
		else:
			if rng.randf() < 0.25:
				col_val = Color(accent_color.r, accent_color.g, accent_color.b, rng.randf_range(0.18, 0.42))
		_motes.append({
			"pos": Vector2(rng.randf_range(-200.0, level_width), rng.randf_range(40.0, 560.0)),
			"vel": vel_v,
			"r": r_val,
			"col": col_val,
		})
	_motes_canvas = Node2D.new()
	_motes_canvas.name = "MotesCanvas"
	_motes_canvas.draw.connect(_on_motes_draw)
	particle_layer.add_child(_motes_canvas)

	# 6. Foreground Fake-DoF Blurred Silhouette Layer confined gently to lower margin & corner wisps
	var fg_parallax: ParallaxBackground = ParallaxBackground.new()
	fg_parallax.name = "ForegroundDoFParallax"
	fg_parallax.layer = 5
	add_child(fg_parallax)

	var fg_layer: ParallaxLayer = ParallaxLayer.new()
	fg_layer.name = "Layer6_ForegroundBlur"
	fg_layer.motion_scale = Vector2(1.26, 1.05)
	fg_parallax.add_child(fg_layer)
	_layer_nodes.append(fg_layer)

	for i in range(16):
		var fx: float = 120.0 + float(i) * 380.0
		var branch_pts: PackedVector2Array = PackedVector2Array([
			Vector2(fx - 14.0, 740.0),
			Vector2(fx - 8.0, 625.0),
			Vector2(fx + 2.0, 575.0),
			Vector2(fx + 14.0, 558.0),
			Vector2(fx + 10.0, 635.0),
			Vector2(fx + 18.0, 740.0),
		])
		var blurred: Node2D = ProceduralArt.build_blurred_silhouette(branch_pts, Color(fg_col.r, fg_col.g, fg_col.b, 0.62), 18.0)
		fg_layer.add_child(blurred)

		if i % 3 == 1:
			var top_pts: PackedVector2Array = PackedVector2Array([
				Vector2(fx - 18.0, -30.0),
				Vector2(fx - 6.0, 26.0),
				Vector2(fx + 12.0, 44.0),
				Vector2(fx + 18.0, -30.0),
			])
			fg_layer.add_child(ProceduralArt.build_blurred_silhouette(top_pts, Color(fg_col.r, fg_col.g, fg_col.b, 0.45), 18.0))


func _update_scenery(center: Vector2) -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	if custom_landscape != null:
		if _scenery.texture != custom_landscape:
			_scenery.texture = custom_landscape
		_scenery.self_modulate = biome_tint
		var texture_size: Vector2 = _scenery.texture.get_size()
		var padded_size: Vector2 = viewport_size + Vector2(96.0, 56.0)
		var zoom: float = maxf(padded_size.x / maxf(1.0, texture_size.x), padded_size.y / maxf(1.0, texture_size.y))
		_scenery.scale = Vector2(zoom, zoom)
		var drift: Vector2 = Vector2(
			clampf((level_width * 0.5 - center.x) * 0.018, -42.0, 42.0),
			clampf((370.0 - center.y) * 0.08, -18.0, 18.0),
		)
		_scenery.position = viewport_size * 0.5 + drift
		_scenery_crossfade.visible = false
		return

	_scenery.self_modulate = Color.WHITE
	var region: int = 0
	while region < CROSSFADE_ENDS.size() and journey_x >= CROSSFADE_ENDS[region]:
		region += 1
	var blend: float = 0.0
	if region < CROSSFADE_STARTS.size():
		blend = smoothstep(CROSSFADE_STARTS[region], CROSSFADE_ENDS[region], journey_x)

	_place_landscape(_scenery, region, center, viewport_size)
	_scenery_crossfade.visible = blend > 0.0
	if blend > 0.0:
		_place_landscape(_scenery_crossfade, region + 1, center, viewport_size)
		_scenery_crossfade.self_modulate.a = blend


func _place_landscape(painting: Sprite2D, region: int, center: Vector2, viewport_size: Vector2) -> void:
	if painting.texture != LANDSCAPES[region]:
		painting.texture = LANDSCAPES[region]
	var texture_size: Vector2 = painting.texture.get_size()
	var padded_size: Vector2 = viewport_size + Vector2(76.0, 42.0)
	var zoom: float = maxf(padded_size.x / texture_size.x, padded_size.y / texture_size.y)
	painting.scale = Vector2(zoom, zoom)
	var drift: Vector2 = Vector2(
		clampf((LANDSCAPE_CENTERS[region] - center.x) * 0.048, -36.0, 36.0),
		clampf((370.0 - center.y) * 0.09, -18.0, 18.0),
	)
	painting.position = viewport_size * 0.5 + drift


func _on_motes_draw() -> void:
	if _motes_canvas == null:
		return
	var count: int = _motes.size() if _quality == 2 else int(_motes.size() * 0.72)
	for index: int in range(count):
		var mote: Dictionary = _motes[index]
		var tint: Color = mote["col"]
		tint = tint.lerp(Color(0.58, 0.84, 0.89, 0.38), underwater)
		tint.a *= 0.67 + 0.33 * sin(_mote_phase * 1.8 + index * 2.0)
		var point: Vector2 = mote["pos"]
		if weather_kind == 1 and underwater < 0.5:
			_motes_canvas.draw_line(point, point + Vector2(-4.5, 16.0), tint, 1.3, true)
		else:
			_motes_canvas.draw_circle(point, float(mote["r"]), tint, true, -1.0, true)


func _apply_quality(preset: int) -> void:
	_quality = preset
	_motes_canvas.visible = preset > 0 and not recovery
	var show_shader_fx: bool = preset >= 1
	for fx in _shader_fx_nodes:
		if is_instance_valid(fx):
			fx.visible = show_shader_fx
