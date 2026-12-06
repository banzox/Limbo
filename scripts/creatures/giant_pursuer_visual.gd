class_name GiantPursuerVisual
extends Node2D

const ATLAS_PATH: String = "res://assets/creatures/colossus_atlas.webp"
const ATLAS_RESCALE: float = 832.0 / 1254.0
const BODY: Rect2 = Rect2(110, 16, 457, 547)
const HEAD: Rect2 = Rect2(707, 39, 449, 475)
const ARM: Rect2 = Rect2(206, 611, 214, 630)
const LEG: Rect2 = Rect2(727, 619, 399, 596)
const FAR_SIDE: Color = Color("#89928f")
const EYE: Color = Color("#ffbe72")

var _hips: Node2D
var _atlas: Texture2D
var _head: Sprite2D
var _front_arm: Sprite2D
var _back_arm: Sprite2D
var _legs: Array[Sprite2D] = []
var _eye: Sprite2D
var _effects: Node2D
var _breath: float = 0.0
var _stride_blend: float = 0.0
var _attack_pose: float = 0.0
var _recoil_pose: float = 0.0
var _trap_time: float = -1.0
var _trap_tint: Color = Color.WHITE
var _trap_kind: int = 0


func _ready() -> void:
	_atlas = load(ATLAS_PATH) as Texture2D
	var back_leg: Sprite2D = _add_piece(self, LEG, Vector2(106, 555), 0.146)
	back_leg.self_modulate = FAR_SIDE
	_legs.append(back_leg)
	_legs.append(_add_piece(self, LEG, Vector2(106, 555), 0.155))

	_hips = Node2D.new()
	add_child(_hips)
	_back_arm = _add_piece(_hips, ARM, Vector2(95, 38), 0.154)
	_back_arm.position = Vector2(-6, -74)
	_back_arm.self_modulate = FAR_SIDE
	_add_piece(_hips, BODY, Vector2(235, 493), 0.192)
	_head = _add_piece(_hips, HEAD, Vector2(251, 253), 0.158)
	_front_arm = _add_piece(_hips, ARM, Vector2(95, 38), 0.175)
	_eye = ProceduralArt.build_additive_glow_sprite(48.0, Color(EYE, 0.68), 96, 2.0)
	add_child(_eye)

	_effects = Node2D.new()
	add_child(_effects)
	_effects.draw.connect(_draw_trap)
	update_pose(0.0, 0.0, 0.0, 0.0, 0.0, false)


func _add_piece(parent: Node2D, region: Rect2, anchor: Vector2, piece_scale: float) -> Sprite2D:
	var piece: Sprite2D = Sprite2D.new()
	piece.texture = _atlas
	piece.region_enabled = true
	piece.region_rect = Rect2(region.position * ATLAS_RESCALE, region.size * ATLAS_RESCALE)
	piece.region_filter_clip_enabled = true
	piece.centered = false
	piece.offset = -anchor * ATLAS_RESCALE
	piece.scale = Vector2.ONE * piece_scale / ATLAS_RESCALE
	parent.add_child(piece)
	return piece


func update_pose(delta: float, stride: float, speed: float, attack: float, pinned: float, retreating: bool) -> void:
	_breath += delta * 2.3
	_stride_blend = lerpf(_stride_blend, clampf(speed / 104.0, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_attack_pose = lerpf(_attack_pose, attack, 1.0 - exp(-16.0 * delta))
	_recoil_pose = lerpf(_recoil_pose, pinned, 1.0 - exp(-11.0 * delta))
	var facing: float = -1.0 if retreating else 1.0
	transform = Transform2D(Vector2(facing, 0.0), Vector2.DOWN, Vector2.ZERO)
	var swipe: float = maxf(0.0, _attack_pose)
	var windup: float = maxf(0.0, -_attack_pose)
	pinned = _recoil_pose
	var bob: float = sin(stride * 2.0) * _stride_blend * 4.0
	_hips.position = Vector2(9.0 + swipe * 19.0 - pinned * 17.0, -108.0 + bob + swipe * 32.0 + pinned * 18.0)
	_hips.rotation = 0.09 + sin(_breath) * 0.027 + swipe * 0.27 - windup * 0.19 - pinned * 0.19
	_head.position = Vector2(21.0 + swipe * 14.0, -84.0 + windup * 8.0)
	_head.rotation = -0.09 + sin(_breath + stride) * 0.05 + swipe * 0.3
	_front_arm.position = Vector2(15.0 + swipe * 16.0, -77.0 + swipe * 58.0)
	_front_arm.rotation = sin(stride) * _stride_blend * 0.59 + windup * 1.04 - swipe * 0.98 - pinned * 1.24
	_back_arm.rotation = -sin(stride) * _stride_blend * 0.54 - 0.12

	for index: int in range(_legs.size()):
		var loop: float = fposmod(stride / TAU + 0.5 * index, 1.0)
		var travel: float = lerpf(47.0, -53.0, loop / 0.53) if loop < 0.53 else lerpf(-53.0, 47.0, (loop - 0.53) / 0.47)
		var lift: float = 0.0 if loop < 0.53 else sin((loop - 0.53) / 0.47 * PI) * 42.0
		var leg: Sprite2D = _legs[index]
		leg.position = Vector2((index * 2.0 - 1.0) * 15.0 + travel * _stride_blend, -lift * _stride_blend)
		leg.rotation = clampf(-travel * _stride_blend * 0.005, -0.24, 0.24) + pinned * (0.14 if index == 0 else -0.11)

	_eye.position = _hips.transform * (_head.transform * (Vector2(121.0, 7.0) * ATLAS_RESCALE))
	_eye.self_modulate.a = 0.54 + 0.41 * maxf(swipe, windup)
	_eye.scale = Vector2.ONE * (0.36 + windup * 0.275)
	_trap_time = -1.0
	queue_redraw()
	_effects.queue_redraw()


func reset_pose() -> void:
	position = Vector2.ZERO
	_breath = 0.0
	_stride_blend = 0.0
	_attack_pose = 0.0
	_recoil_pose = 0.0
	update_pose(0.0, 0.0, 0.0, 0.0, 0.0, false)


func forearm_start() -> Vector2:
	return _front_arm.to_global(Vector2.DOWN * (218.0 * ATLAS_RESCALE))


func forearm_end() -> Vector2:
	return _front_arm.to_global(Vector2.DOWN * (574.0 * ATLAS_RESCALE))


func show_trap(tint: Color, kind: int, elapsed: float) -> void:
	_trap_tint = tint
	_trap_kind = kind
	_trap_time = elapsed


func _draw() -> void:
	for index: int in range(_legs.size()):
		var leg: Sprite2D = _legs[index]
		var hip: Vector2 = _hips.position + Vector2(7.0 if index == 1 else -7.0, -3.0)
		var knee: Vector2 = leg.position + Vector2(0.0, -75.0).rotated(leg.rotation)
		draw_line(hip, knee, Color("#202925"), 25.0 if index == 1 else 19.0, true)
		draw_line(hip + Vector2(7.0, -1.0), knee + Vector2(5.0, -4.0), Color("#526057"), 3.4, true)


func _draw_trap() -> void:
	if _trap_time < 0.0:
		return
	var fade: float = 1.0 - smoothstep(0.18, 0.72, _trap_time)
	if _trap_kind == 1:
		var snag: Vector2 = Vector2(79.0, -34.0)
		var shoulder: Vector2 = _hips.position + Vector2(13.0, -61.0)
		_effects.draw_line(snag, shoulder, Color("#2c2926"), 7.0, true)
		for link: int in range(8):
			var point: Vector2 = snag.lerp(shoulder, float(link) / 8.0)
			_effects.draw_arc(point, 5.0, 0.0, TAU, 12, Color(_trap_tint, fade), 2.1, true)
	for index: int in range(9):
		var direction: Vector2 = Vector2.from_angle(-0.24 - float(index) * 0.24)
		var drift: Vector2 = direction * _trap_time * float(52 + index * 9)
		var shard: Vector2 = Vector2(55.0, -40.0) + drift + Vector2.DOWN * _trap_time * _trap_time * 55.0
		_effects.draw_line(shard, shard + direction * 9.0 * fade, Color(_trap_tint, fade * 0.72),
			3.0 - float(index % 3) * 0.65, true)
