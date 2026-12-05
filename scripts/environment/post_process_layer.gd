class_name PostProcessLayer
extends CanvasLayer

## Full-screen post-processing overlay (bloom, vignette, grain, chromatic aberration) scaled by QualityPreset.

const POST_SHADER: Shader = preload("res://shaders/post_process.gdshader")

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _accent_tint: Color = Color(1.0, 0.96, 0.90, 1.0)


func _ready() -> void:
	layer = 10
	_setup_overlay()
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		apply_quality(int(gm.get(&"quality_preset")))
		if not gm.is_connected(&"quality_changed", _on_quality_changed):
			gm.connect(&"quality_changed", _on_quality_changed)
	else:
		apply_quality(1)


func set_accent_tint(tint: Color) -> void:
	_accent_tint = tint
	if _mat != null:
		_mat.set_shader_parameter("accent_tint", _accent_tint)


func set_underwater(amount: float) -> void:
	_mat.set_shader_parameter("underwater", amount)


func apply_quality(preset: int) -> void:
	if _mat == null:
		return
	match preset:
		0: # LOW: vignette only, minimal shader cost
			_mat.set_shader_parameter("vignette_strength", 0.42)
			_mat.set_shader_parameter("grain_strength", 0.0)
			_mat.set_shader_parameter("chromatic_strength", 0.0)
			_mat.set_shader_parameter("bloom_strength", 0.0)
		1: # MEDIUM: vignette + soft bloom + light grain
			_mat.set_shader_parameter("vignette_strength", 0.48)
			_mat.set_shader_parameter("grain_strength", 0.022)
			_mat.set_shader_parameter("chromatic_strength", 0.0)
			_mat.set_shader_parameter("bloom_strength", 0.24)
		_: # HIGH: full bloom + film grain + subtle edge chromatic aberration
			_mat.set_shader_parameter("vignette_strength", 0.50)
			_mat.set_shader_parameter("grain_strength", 0.030)
			_mat.set_shader_parameter("chromatic_strength", 0.0014)
			_mat.set_shader_parameter("bloom_strength", 0.34)


func get_shader_material() -> ShaderMaterial:
	return _mat


func _setup_overlay() -> void:
	_rect = get_node_or_null("ScreenFilter") as ColorRect
	if _rect == null:
		_rect = ColorRect.new()
		_rect.name = "ScreenFilter"
		_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_rect)
	_mat = ShaderMaterial.new()
	_mat.shader = POST_SHADER
	_mat.set_shader_parameter("accent_tint", _accent_tint)
	_rect.material = _mat


func _on_quality_changed(preset: int) -> void:
	apply_quality(preset)
