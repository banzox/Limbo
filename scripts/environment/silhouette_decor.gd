class_name SilhouetteDecor
extends Node2D

## Procedural industrial/cavern silhouettes, diagonal volumetric light shafts, and foreground framing beams.

@export_enum("IRON_SANCTUARY:0", "ABYSSAL_HIVE:1") var theme_kind: int = 0
@export var level_length: float = 7200.0

var _pillars: Array[Dictionary] = []
var _shafts: Array[Dictionary] = []
var _motes: Array[Dictionary] = []
var _fg_layer: Node2D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	z_index = -2
	_rng.seed = 409 if theme_kind == 0 else 917
	_build_elements()
	_fg_layer = Node2D.new()
	_fg_layer.name = "ForegroundFraming"
	_fg_layer.z_index = 9
	_fg_layer.draw.connect(_draw_foreground)
	add_child(_fg_layer)


func _build_elements() -> void:
	_pillars.clear()
	_shafts.clear()
	_motes.clear()

	var x: float = 80.0
	while x < level_length:
		_pillars.append({
			"x": x,
			"w": _rng.randf_range(18.0, 44.0),
			"top": _rng.randf_range(-190.0, -60.0),
			"kind": _rng.randi_range(0, 2),
		})
		if _rng.randf() < 0.55:
			_shafts.append({
				"x": x + _rng.randf_range(40.0, 140.0),
				"w": _rng.randf_range(42.0, 96.0),
				"alpha": _rng.randf_range(0.035, 0.068),
			})
		x += _rng.randf_range(190.0, 310.0)

	for i: int in range(42):
		_motes.append({
			"x": _rng.randf_range(0.0, level_length),
			"y": _rng.randf_range(120.0, 460.0),
			"vx": _rng.randf_range(-24.0, -8.0) if theme_kind == 0 else _rng.randf_range(-8.0, 8.0),
			"vy": _rng.randf_range(26.0, 48.0) if theme_kind == 0 else _rng.randf_range(-14.0, 10.0),
			"r": _rng.randf_range(1.4, 2.8),
		})


func _process(delta: float) -> void:
	for m: Dictionary in _motes:
		m["x"] = fposmod(float(m["x"]) + float(m["vx"]) * delta, level_length)
		m["y"] = float(m["y"]) + float(m["vy"]) * delta
		if float(m["y"]) > 490.0:
			m["y"] = 110.0
		elif float(m["y"]) < 100.0:
			m["y"] = 470.0
	queue_redraw()


func _draw() -> void:
	var sil_col: Color = Color(0.04, 0.055, 0.068, 0.72) if theme_kind == 0 else Color(0.035, 0.055, 0.052, 0.74)
	var beam_col: Color = Color(0.68, 0.85, 0.96) if theme_kind == 0 else Color(0.62, 0.90, 0.76)

	for s: Dictionary in _shafts:
		var sx: float = float(s["x"])
		var sw: float = float(s["w"])
		var a: float = float(s["alpha"])
		draw_colored_polygon(PackedVector2Array([
			Vector2(sx, -160.0), Vector2(sx + sw, -160.0),
			Vector2(sx + sw + 95.0, 560.0), Vector2(sx + 65.0, 560.0),
		]), Color(beam_col, a))

	for p: Dictionary in _pillars:
		var px: float = float(p["x"])
		var pw: float = float(p["w"])
		var pt: float = float(p["top"])
		var kind: int = int(p["kind"])
		draw_rect(Rect2(px, pt, pw, 620.0 - pt), sil_col)
		if theme_kind == 0 and kind == 0:
			# Industrial overhead crane girder + cross cable
			draw_line(Vector2(px - 65.0, pt + 48.0), Vector2(px + pw + 75.0, pt + 48.0), sil_col, 7.0, false)
			draw_line(Vector2(px + pw, pt + 48.0), Vector2(px + pw + 95.0, pt + 170.0), Color(sil_col, 0.55), 1.8, true)
		elif theme_kind == 1 and kind == 1:
			# Subterranean stalactite spires
			draw_colored_polygon(PackedVector2Array([
				Vector2(px - 18.0, pt), Vector2(px + pw + 24.0, pt), Vector2(px + pw * 0.5, pt + 145.0),
			]), sil_col)

	var mote_col: Color = Color("#d8e8f2", 0.36) if theme_kind == 0 else Color("#9bf0cb", 0.44)
	for m: Dictionary in _motes:
		draw_circle(Vector2(float(m["x"]), float(m["y"])), float(m["r"]), mote_col, true, -1.0, true)


func _draw_foreground() -> void:
	var fg_col: Color = Color(0.012, 0.015, 0.019, 0.92)
	var x: float = 420.0
	while x < level_length - 300.0:
		_fg_layer.draw_rect(Rect2(x, -220.0, 22.0, 420.0), fg_col)
		_fg_layer.draw_line(Vector2(x + 11.0, -220.0), Vector2(x + 64.0, 40.0), Color(fg_col, 0.72), 3.0, true)
		x += 880.0
