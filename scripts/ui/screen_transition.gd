extends CanvasLayer

## Full-screen smooth fade and damage flash layer for transitions and respawns.

@onready var _fade_rect: ColorRect = $FadeRect
@onready var _flash_rect: ColorRect = $FlashRect

var _active_tween: Tween = null


func _ready() -> void:
	if _fade_rect != null:
		_fade_rect.color = Color(0.02, 0.025, 0.035, 0.0)
	if _flash_rect != null:
		_flash_rect.color = Color(0.85, 0.90, 1.0, 0.0)


func fade_out(duration: float = 0.35) -> void:
	if _fade_rect == null:
		return
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_active_tween.tween_property(_fade_rect, "color:a", 1.0, maxf(0.02, duration))
	await _active_tween.finished


func fade_in(duration: float = 0.40) -> void:
	if _fade_rect == null:
		return
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(_fade_rect, "color:a", 0.0, maxf(0.02, duration))
	await _active_tween.finished


func flash_damage(tint: Color = Color(0.95, 0.95, 1.0, 0.25), duration: float = 0.22) -> void:
	if _flash_rect == null:
		return
	_flash_rect.color = tint
	var t: Tween = create_tween()
	t.tween_property(_flash_rect, "color:a", 0.0, maxf(0.05, duration))
