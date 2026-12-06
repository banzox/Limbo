class_name CourierSkin
extends RefCounted

## Painted cutouts share a single mipmapped texture. Each local rect is measured from its joint.

enum Part { HEAD, COAT, HEM, SLEEVE, CUFF, HAND, THIGH, SHIN, BOOT }

const ATLAS: Texture2D = preload("res://assets/characters/niran_atlas.png")
const REAR_TINT: Color = Color("#a1b2ba")
const SCARF_PATCH: Rect2 = Rect2(608, 45, 61, 16)
const REGIONS: Array[Rect2] = [
	Rect2(38, 52, 337, 307), Rect2(473, 12, 287, 389), Rect2(894, 81, 289, 303),
	Rect2(117, 450, 183, 357), Rect2(556, 462, 130, 349), Rect2(981, 499, 135, 266),
	Rect2(108, 857, 185, 378), Rect2(537, 859, 163, 376), Rect2(895, 949, 309, 231),
]
const DRAW_RECTS: Array[Rect2] = [
	Rect2(-12.5, -13.6, 23.0, 20.9), Rect2(-13.0, -13.0, 25.0, 33.8), Rect2(-17, -9, 24, 22),
	Rect2(-5.1, -4.8, 10.0, 20.0), Rect2(-3.4, -2.9, 6.6, 17.5), Rect2(-2.1, -1.2, 4.2, 7.5),
	Rect2(-5.3, -3.5, 10.3, 21.2), Rect2(-4.0, -2.2, 8.0, 19.5), Rect2(-4.7, -7.3, 15.3, 10.7),
]

static var _textures: Dictionary[Part, AtlasTexture] = {}


static func attach(parent: Node2D, part: Part, order: int, tint: Color = Color.WHITE, offset: Vector2 = Vector2.ZERO) -> Sprite2D:
	if not _textures.has(part):
		var piece: AtlasTexture = AtlasTexture.new()
		piece.atlas = ATLAS
		piece.region = REGIONS[part]
		piece.filter_clip = true
		_textures[part] = piece

	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = Part.keys()[int(part)].capitalize()
	sprite.texture = _textures[part]
	sprite.centered = false
	sprite.position = DRAW_RECTS[part].position + offset
	sprite.scale = DRAW_RECTS[part].size / REGIONS[part].size
	sprite.modulate = tint
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.z_as_relative = false
	sprite.z_index = order
	parent.add_child(sprite)
	return sprite
