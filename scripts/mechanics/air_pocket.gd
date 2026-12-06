class_name BasinAirPocket
extends Area2D

var player: Boy
var _clock: float = 0.0


func _process(delta: float) -> void:
	if not is_instance_valid(player) or absf(player.global_position.x - global_position.x) > 400.0:
		return
	_clock += delta
	queue_redraw()


func _draw() -> void:
	var mist: Color = Color("#b5eae6")
	draw_circle(Vector2(0, -4), 25.0, Color(mist, 0.11), true, -1.0, true)
	draw_arc(Vector2(0, -4), 24.0, -PI * 0.91, -PI * 0.09, 24, Color(mist, 0.62), 2.0, true)
	for index: int in range(8):
		var phase: float = fposmod(_clock * 0.56 + float(index) * 0.183, 1.0)
		var width: float = 25.0 if index < 5 else 54.0
		var x: float = cos(float(index) * 2.4 + phase * 3.0) * width
		var point: Vector2 = Vector2(x, 29.0 - phase * 83.0)
		draw_arc(point, 2.3 + float(index % 3), 0.0, TAU, 10, Color(mist, sin(PI * phase) * 0.66), 1.25, true)
