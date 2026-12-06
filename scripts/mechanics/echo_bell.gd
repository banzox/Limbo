class_name EchoBell
extends Node2D

var player: Boy
var pursuer: GiantPursuer
var _spent: bool = false
var _flash: float = 0.0


func _ready() -> void:
	add_to_group(&"resettable")
	z_index = 5


func reset_state() -> void:
	_spent = false
	_flash = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		queue_redraw()
	if _spent or not is_instance_valid(player) or not is_instance_valid(pursuer):
		return
	if GameManager.state != GameManager.GameState.PLAYING or not InputManager.is_grab_just_pressed():
		return
	if player.global_position.distance_to(global_position) > 58.0:
		return
	_spent = true
	_flash = 1.0
	AudioManager.play_spatial_sfx(&"checkpoint", global_position, -1.0, 0.72)
	pursuer.distract(global_position)
	queue_redraw()


func _draw() -> void:
	var bronze: Color = Color("#9d8056") if not _spent else Color("#4b514b")
	draw_line(Vector2(0, 0), Vector2(0, -62), Color("#28342f"), 5.0, true)
	draw_line(Vector2(-12, -64), Vector2(12, -64), bronze, 3.0, true)
	draw_line(Vector2(0, -62), Vector2(0, -49), bronze, 2.0, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -36), Vector2(-8, -48), Vector2(0, -52),
		Vector2(8, -48), Vector2(12, -36),
	]), bronze)
	draw_line(Vector2(-13, -36), Vector2(13, -36), bronze.lightened(0.35), 2.0, true)
	draw_circle(Vector2(0, -32), 2.5, bronze.lightened(0.25), true, -1.0, true)
	if _flash > 0.0:
		draw_arc(Vector2(0, -42), 20.0 + (1.0 - _flash) * 55.0, 0.0, TAU, 32,
			Color("#ddc38c", _flash * 0.7), 2.0, true)
