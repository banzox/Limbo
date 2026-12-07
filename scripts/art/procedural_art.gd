class_name ProceduralArt
extends RefCounted

## Cached procedural texture generators and rich silhouette prop builders.

static var _light_tex_cache: Dictionary = {}
static var _noise_tex_cache: Dictionary = {}


static func clear_caches() -> void:
	_light_tex_cache.clear()
	_noise_tex_cache.clear()


static func build_additive_glow_sprite(radius_px: float, glow_col: Color, tex_size: int = 192, falloff_power: float = 2.2) -> Sprite2D:
	var spr: Sprite2D = Sprite2D.new()
	var tex: Texture2D = make_radial_light_texture(tex_size, falloff_power)
	spr.texture = tex
	var scale_factor: float = (radius_px * 2.0) / float(tex_size)
	spr.scale = Vector2(scale_factor, scale_factor)
	spr.modulate = glow_col
	var mat: CanvasItemMaterial = CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	spr.material = mat
	return spr


static func make_radial_light_texture(size: int = 256, falloff_power: float = 2.0) -> Texture2D:
	var key: String = "%d_%.2f" % [size, falloff_power]
	if _light_tex_cache.has(key):
		return _light_tex_cache[key] as Texture2D

	var grad: Gradient = Gradient.new()
	var stops: int = 8
	var colors: PackedColorArray = PackedColorArray()
	var offsets: PackedFloat32Array = PackedFloat32Array()
	for i in range(stops + 1):
		var t: float = float(i) / float(stops)
		var v: float = pow(1.0 - t, falloff_power)
		colors.append(Color(v, v, v, v))
		offsets.append(t)
	grad.colors = colors
	grad.offsets = offsets

	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = size
	tex.height = size
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_light_tex_cache[key] = tex
	return tex


static func make_noise_texture(size: int = 256, freq: float = 0.025, octaves: int = 4, seed_val: int = 42) -> NoiseTexture2D:
	var key: String = "%d_%.4f_%d_%d" % [size, freq, octaves, seed_val]
	if _noise_tex_cache.has(key):
		return _noise_tex_cache[key] as NoiseTexture2D

	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = freq
	noise.fractal_octaves = octaves
	noise.seed = seed_val

	var tex: NoiseTexture2D = NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.noise = noise
	_noise_tex_cache[key] = tex
	return tex


static func subdivide_organic_edge(a: Vector2, b: Vector2, step_px: float = 18.0, roughness: float = 3.2, seed_val: int = 1) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([a])
	var dist: float = a.distance_to(b)
	var steps: int = maxi(1, int(floorf(dist / maxf(6.0, step_px))))
	if steps <= 1:
		pts.append(b)
		return pts
	var tangent: Vector2 = (b - a).normalized()
	var normal: Vector2 = Vector2(-tangent.y, tangent.x)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_val)
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var env: float = sin(PI * t)
		var jitter: float = rng.randf_range(-roughness, roughness) * env
		pts.append(a.lerp(b, t) + normal * jitter)
	pts.append(b)
	return pts


static func build_gnarled_tree(height: float, trunk_w: float, col: Color, seed_val: int = 11) -> Node2D:
	var root: Node2D = Node2D.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_val)

	# Flared root buttresses + crooked trunk
	var lean_mid: float = rng.randf_range(-trunk_w * 0.8, trunk_w * 0.8)
	var lean_top: float = lean_mid + rng.randf_range(-trunk_w * 1.1, trunk_w * 1.1)
	var trunk: Polygon2D = Polygon2D.new()
	trunk.color = col
	trunk.polygon = PackedVector2Array([
		Vector2(-trunk_w * 1.25, 2.0),
		Vector2(-trunk_w * 0.65, -height * 0.14),
		Vector2(-trunk_w * 0.52 + lean_mid * 0.5, -height * 0.42),
		Vector2(-trunk_w * 0.38 + lean_mid, -height * 0.72),
		Vector2(-trunk_w * 0.22 + lean_top, -height),
		Vector2(trunk_w * 0.22 + lean_top, -height),
		Vector2(trunk_w * 0.38 + lean_mid, -height * 0.70),
		Vector2(trunk_w * 0.55 + lean_mid * 0.45, -height * 0.40),
		Vector2(trunk_w * 0.70, -height * 0.12),
		Vector2(trunk_w * 1.32, 2.0),
	])
	root.add_child(trunk)

		# Crooked primary branches + secondary twigs
	var branch_specs: Array[Array] = [
		[0.48, -1.0, height * 0.30],
		[0.64, 1.0, height * 0.33],
		[0.78, -1.0, height * 0.24],
		[0.88, 1.0, height * 0.21],
	]
	for spec in branch_specs:
		var h_t: float = float(spec[0])
		var side: float = float(spec[1])
		var blen: float = float(spec[2]) * rng.randf_range(0.84, 1.12)
		var base_x: float = lerpf(lean_mid, lean_top, clampf((h_t - 0.5) * 2.0, 0.0, 1.0))
		var base_y: float = -height * h_t
		var elbow: Vector2 = Vector2(base_x + side * blen * 0.48, base_y - blen * 0.24)
		var tip: Vector2 = Vector2(base_x + side * blen, base_y - blen * 0.46 + rng.randf_range(-8.0, 6.0))
		var bw: float = maxf(1.8, trunk_w * 0.24 * (1.2 - h_t * 0.5))
		var br: Polygon2D = Polygon2D.new()
		br.color = col
		br.polygon = PackedVector2Array([
			Vector2(base_x, base_y + bw),
			Vector2(base_x, base_y - bw),
			elbow + Vector2(0.0, -bw * 0.60),
			tip,
			elbow + Vector2(0.0, bw * 0.60),
		])
		root.add_child(br)

		# Forked upward sub-twig for organic silhouette intricacy
		var twig_tip: Vector2 = elbow + Vector2(side * blen * 0.38, -blen * 0.36)
		var twig: Polygon2D = Polygon2D.new()
		twig.color = col
		twig.polygon = PackedVector2Array([
			elbow + Vector2(0.0, -bw * 0.45),
			twig_tip,
			elbow + Vector2(bw * 0.35 * side, bw * 0.35),
		])
		root.add_child(twig)

		# Clustered overlapping soft-edged foliage puffs
		var tuft_a: Polygon2D = _make_blob_poly(tip + Vector2(side * 4.0, -3.0), blen * 0.44, blen * 0.26, col, seed_val + int(h_t * 100))
		var tuft_b: Polygon2D = _make_blob_poly(twig_tip + Vector2(0.0, -4.0), blen * 0.32, blen * 0.22, col, seed_val + int(h_t * 137))
		root.add_child(tuft_a)
		root.add_child(tuft_b)

	# Multi-lobe upper crown silhouette
	root.add_child(_make_blob_poly(Vector2(lean_top, -height * 1.02), trunk_w * 3.6, height * 0.16, col, seed_val + 77))
	root.add_child(_make_blob_poly(Vector2(lean_top - trunk_w * 1.8, -height * 0.96), trunk_w * 2.4, height * 0.12, col, seed_val + 89))
	root.add_child(_make_blob_poly(Vector2(lean_top + trunk_w * 1.9, -height * 0.95), trunk_w * 2.5, height * 0.12, col, seed_val + 97))
	return root


static func build_ruin_arch(width: float, height: float, col: Color) -> Node2D:
	var root: Node2D = Node2D.new()
	var hw: float = width * 0.5
	var pier_w: float = maxf(14.0, width * 0.16)

	for side in [-1.0, 1.0]:
		var sx: float = side * (hw - pier_w * 0.5)
		var pier: Polygon2D = Polygon2D.new()
		pier.color = col
		pier.polygon = PackedVector2Array([
			Vector2(sx - pier_w * 0.62, 0.0),
			Vector2(sx - pier_w * 0.5, -height * 0.72),
			Vector2(sx - pier_w * 0.65, -height * 0.78),
			Vector2(sx + pier_w * 0.65, -height * 0.78),
			Vector2(sx + pier_w * 0.5, -height * 0.72),
			Vector2(sx + pier_w * 0.62, 0.0),
		])
		root.add_child(pier)

	# Curved broken stone arch lintel
	var arch_pts: PackedVector2Array = PackedVector2Array()
	var segs: int = 10
	for i in range(segs + 1):
		var a: float = lerpf(PI, 0.0, float(i) / float(segs))
		var rx: float = hw - pier_w * 0.3
		var ry: float = height * 0.26
		arch_pts.append(Vector2(cos(a) * rx, -height * 0.74 - sin(a) * ry))
	for i in range(segs, -1, -1):
		var a: float = lerpf(PI, 0.0, float(i) / float(segs))
		var rx2: float = hw + pier_w * 0.15
		var ry2: float = height * 0.36 + (3.0 if i % 3 == 0 else -2.0)
		arch_pts.append(Vector2(cos(a) * rx2, -height * 0.74 - sin(a) * ry2))

	var arch: Polygon2D = Polygon2D.new()
	arch.color = col
	arch.polygon = arch_pts
	root.add_child(arch)
	return root


static func build_swaying_foliage(width: float, blade_count: int, blade_h: float, col: Color, sway_mat: ShaderMaterial, seed_val: int = 5) -> Node2D:
	var root: Node2D = Node2D.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_val)
	var hw: float = width * 0.5

	for i in range(maxi(3, blade_count)):
		var bx: float = rng.randf_range(-hw, hw)
		var bh: float = blade_h * rng.randf_range(0.55, 1.25)
		var curve: float = rng.randf_range(-bh * 0.35, bh * 0.35)
		var bw: float = rng.randf_range(1.6, 2.8)
		var blade: Polygon2D = Polygon2D.new()
		blade.color = col
		if sway_mat != null:
			blade.material = sway_mat
		blade.polygon = PackedVector2Array([
			Vector2(bx - bw, 1.0),
			Vector2(bx + curve * 0.45 - bw * 0.45, -bh * 0.55),
			Vector2(bx + curve, -bh),
			Vector2(bx + curve * 0.45 + bw * 0.45, -bh * 0.55),
			Vector2(bx + bw, 1.0),
		])
		root.add_child(blade)
	return root


static func build_hanging_vine(length: float, col: Color, sway_mat: ShaderMaterial, seed_val: int = 19) -> Node2D:
	var root: Node2D = Node2D.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_val)

	var segs: int = maxi(4, int(length / 18.0))
	var pts_l: PackedVector2Array = PackedVector2Array()
	var pts_r: PackedVector2Array = PackedVector2Array()
	var x_off: float = 0.0
	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		var y: float = t * length
		x_off += rng.randf_range(-3.0, 3.0)
		var w: float = lerpf(2.2, 0.6, t)
		pts_l.append(Vector2(x_off - w, y))
		pts_r.append(Vector2(x_off + w, y))

		if i > 0 and i < segs:
			var side: float = 1.0 if i % 2 == 0 else -1.0
			var leaf: Polygon2D = Polygon2D.new()
			leaf.color = col
			if sway_mat != null:
				leaf.material = sway_mat
			leaf.polygon = PackedVector2Array([
				Vector2(x_off, y),
				Vector2(x_off + side * 5.0, y + 2.0),
				Vector2(x_off + side * 8.0, y + 7.0),
				Vector2(x_off + side * 2.5, y + 5.5),
			])
			root.add_child(leaf)

	var stem_pts: PackedVector2Array = PackedVector2Array()
	for p in pts_l:
		stem_pts.append(p)
	for i in range(pts_r.size() - 1, -1, -1):
		stem_pts.append(pts_r[i])
	var stem: Polygon2D = Polygon2D.new()
	stem.color = col
	if sway_mat != null:
		stem.material = sway_mat
	stem.polygon = stem_pts
	root.add_child(stem)
	return root


static func build_rock_outcrop(w: float, h: float, col: Color, seed_val: int = 33) -> Polygon2D:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_val)
	var hw: float = w * 0.5
	var poly: Polygon2D = Polygon2D.new()
	poly.color = col
	poly.polygon = PackedVector2Array([
		Vector2(-hw, 2.0),
		Vector2(-hw * rng.randf_range(0.75, 0.95), -h * rng.randf_range(0.45, 0.65)),
		Vector2(-hw * rng.randf_range(0.25, 0.45), -h * rng.randf_range(0.85, 1.05)),
		Vector2(hw * rng.randf_range(0.20, 0.48), -h * rng.randf_range(0.75, 1.0)),
		Vector2(hw * rng.randf_range(0.75, 0.95), -h * rng.randf_range(0.35, 0.6)),
		Vector2(hw, 2.0),
	])
	return poly


static func build_blurred_silhouette(pts: PackedVector2Array, col: Color, spread: float = 14.0) -> Node2D:
	## Fake Depth-of-Field blur via concentric soft outer shells without costly full-screen blur shaders.
	var holder: Node2D = Node2D.new()
	var center: Vector2 = Vector2.ZERO
	for p in pts:
		center += p
	if not pts.is_empty():
		center /= float(pts.size())

	var shells: Array[Array] = [
		[1.0 + spread * 0.018, 0.24],
		[1.0 + spread * 0.009, 0.45],
		[1.0, 0.88],
	]
	for s in shells:
		var scale_f: float = float(s[0])
		var alpha_f: float = float(s[1])
		var poly: Polygon2D = Polygon2D.new()
		poly.color = Color(col.r, col.g, col.b, col.a * alpha_f)
		var expanded: PackedVector2Array = PackedVector2Array()
		for p in pts:
			expanded.append(center + (p - center) * scale_f)
		poly.polygon = expanded
		holder.add_child(poly)
	return holder


static func _make_blob_poly(center: Vector2, rx: float, ry: float, col: Color, seed_val: int) -> Polygon2D:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_val)
	var pts: PackedVector2Array = PackedVector2Array()
	var count: int = 24
	var p1: float = rng.randf_range(0.0, TAU)
	var p2: float = rng.randf_range(0.0, TAU)
	for i in range(count):
		var a: float = TAU * float(i) / float(count)
		var wave: float = 0.88 + 0.14 * sin(a * 3.0 + p1) + 0.08 * cos(a * 5.0 + p2)
		var jitter: float = wave + rng.randf_range(-0.06, 0.06)
		pts.append(center + Vector2(cos(a) * rx * jitter, sin(a) * ry * jitter))
	var poly: Polygon2D = Polygon2D.new()
	poly.color = col
	poly.polygon = pts
	return poly


static func apply_textured_terrain(world_geo: Node2D, concrete_tex: Texture2D, steel_tex: Texture2D, edge_color: Color = Color(0.55, 0.66, 0.74, 0.65)) -> void:
	if world_geo == null:
		return
	for body: Node in world_geo.get_children():
		if not (body is StaticBody2D):
			continue
		var bname: String = body.name.to_lower()
		var is_steel: bool = "steel" in bname or "iron" in bname or "metal" in bname or "catwalk" in bname or "conduit" in bname or "arch" in bname or "hive" in bname or "gantry" in bname
		var tex: Texture2D = steel_tex if (is_steel and steel_tex != null) else concrete_tex
		for child: Node in body.get_children():
			if not (child is Polygon2D):
				continue
			var poly: Polygon2D = child as Polygon2D
			if "crust" in poly.name.to_lower() or "rim" in poly.name.to_lower():
				continue
			var pts: PackedVector2Array = poly.polygon
			if pts.size() < 3:
				continue
			if tex != null:
				poly.texture = tex
				poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				poly.color = Color(0.92, 0.94, 0.96, 1.0)
			var top_y: float = INF
			for pt: Vector2 in pts:
				top_y = minf(top_y, pt.y)
			var vcols: PackedColorArray = PackedColorArray()
			for pt: Vector2 in pts:
				var shade: float = lerpf(0.96, 0.36, smoothstep(20.0, 320.0, pt.y - top_y))
				vcols.append(Color(shade, shade, shade, 1.0))
			poly.vertex_colors = vcols
			if body.get_node_or_null("SurfaceRim") == null and not ("wall" in bname and not ("left" in bname or "right" in bname)):
				var rim: Line2D = Line2D.new()
				rim.name = "SurfaceRim"
				rim.width = 2.0
				rim.default_color = edge_color
				var rim_pts: PackedVector2Array = PackedVector2Array()
				for i: int in range(pts.size() - 1):
					var a: Vector2 = pts[i]
					var b: Vector2 = pts[i + 1]
					if b.x - a.x > 16.0 and absf(a.y - top_y) <= 60.0 and absf(b.y - top_y) <= 60.0:
						rim_pts.append(a)
						rim_pts.append(b)
				if rim_pts.size() >= 2:
					rim.points = rim_pts
					body.add_child(rim)
