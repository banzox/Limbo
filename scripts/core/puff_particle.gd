class_name PuffParticle
extends Node2D

## Pooled silhouette dust/bubble puff particle.

var vel: Vector2 = Vector2.ZERO
var radius: float = 4.0
var life: float = 0.35
var max_life: float = 0.35
var pool_ref: ObjectPool = null


func trigger(world_pos: Vector2, v: Vector2, r: float, pool: ObjectPool) -> void:
	global_position = world_pos
	vel = v
	radius = r
	life = 0.35
	max_life = 0.35
	pool_ref = pool
	queue_redraw()


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		if is_instance_valid(pool_ref):
			pool_ref.release(self)
		else:
			visible = false
		return
	global_position += vel * delta
	vel *= (1.0 - 4.0 * delta)
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(life / maxf(0.01, max_life), 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius * (1.4 - 0.5 * t), Color(0.70, 0.78, 0.88, 0.28 * t))
