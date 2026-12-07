class_name DestructibleBarrier
extends Node2D

## Brittle wooden/ruin barrier that Boy passes beneath or leaps over, shattered violently by pursuers on impact.

signal shattered

@export var barrier_height: float = 96.0
@export var crawl_clearance: float = 42.0
@export var smash_radius: float = 72.0
@export var solid_upper: bool = false

var broken: bool = false

var _shards: Array[Dictionary] = []
var _break_timer: float = 0.0
var _upper_col: CollisionShape2D = null


func _ready() -> void:
	add_to_group(&"resettable")
	add_to_group(&"world_reactors")
	if solid_upper:
		var body: StaticBody2D = StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		_upper_col = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		var beam_h: float = maxf(24.0, barrier_height - crawl_clearance)
		rect.size = Vector2(20.0, beam_h)
		_upper_col.shape = rect
		_upper_col.position = Vector2(0.0, -crawl_clearance - beam_h * 0.5)
		body.add_child(_upper_col)
		add_child(body)
	reset_state()


func reset_state() -> void:
	broken = false
	_break_timer = 0.0
	_shards.clear()
	if _upper_col != null:
		_upper_col.set_deferred(&"disabled", false)
	queue_redraw()


func react_to_shockwave(at_pos: Vector2, _strength: float) -> void:
	if broken:
		return
	if absf(at_pos.x - global_position.x) <= smash_radius and absf(at_pos.y - global_position.y) <= 130.0:
		shatter(signf(global_position.x - at_pos.x))


func _physics_process(delta: float) -> void:
	if not broken:
		if get_tree() != null:
			for p: Node in get_tree().get_nodes_in_group(&"pursuers"):
				if p is Node2D and p.has_method(&"get_chase_focus"):
					var focus: Dictionary = p.call(&"get_chase_focus") as Dictionary
					if bool(focus.get("active", false)):
						var px: float = (focus["world_pos"] as Vector2).x
						var py: float = (p as Node2D).global_position.y
						if absf(px - global_position.x) <= smash_radius * 0.85 and absf(py - global_position.y) <= 130.0:
							shatter(1.0)
							break
		return

	if _break_timer > 0.0:
		_break_timer = maxf(0.0, _break_timer - delta)
		for shard: Dictionary in _shards:
			shard["vel"] = (shard["vel"] as Vector2) + Vector2(0.0, 920.0) * delta
			shard["pos"] = (shard["pos"] as Vector2) + (shard["vel"] as Vector2) * delta
			shard["rot"] = float(shard["rot"]) + float(shard["spin"]) * delta
		queue_redraw()


func shatter(dir: float = 1.0) -> void:
	if broken:
		return
	broken = true
	_break_timer = 0.85
	if _upper_col != null:
		_upper_col.set_deferred(&"disabled", true)
	var push_dir: float = 1.0 if is_zero_approx(dir) else signf(dir)
	_shards.clear()
	for i: int in range(8):
		var vy: float = -lerpf(110.0, 290.0, float(i % 4) / 3.0)
		var vx: float = push_dir * lerpf(90.0, 260.0, float(i) / 7.0)
		_shards.append({
			"pos": Vector2(float(i % 3 - 1) * 5.0, -crawl_clearance - float(i) * 6.0),
			"vel": Vector2(vx, vy),
			"rot": float(i) * 0.4,
			"spin": push_dir * (5.0 + float(i % 3) * 3.5),
			"len": 16.0 + float(i % 3) * 6.0,
		})
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		am.call(&"play_spatial_sfx", &"wood_break", global_position, -2.5, 0.94)
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		gm.call(&"request_camera_shake", 0.16, 0.22)
	shattered.emit()
	queue_redraw()


func _draw() -> void:
	var timber: Color = Color("#1b211e")
	var highlight: Color = Color("#4d594e")
	if not broken:
		# Overhead beam + splintered side struts leaving crawl_clearance open beneath
		draw_rect(Rect2(-8.0, -barrier_height, 16.0, barrier_height - crawl_clearance), timber)
		draw_line(Vector2(-7.0, -barrier_height), Vector2(-7.0, -crawl_clearance), highlight, 2.0, true)
		draw_line(Vector2(-13.0, -barrier_height + 10.0), Vector2(13.0, -crawl_clearance - 6.0), timber, 5.0, true)
		draw_line(Vector2(12.0, -barrier_height + 12.0), Vector2(-12.0, -crawl_clearance - 8.0), timber, 4.0, true)
		return

	# Broken stumps + flying splinters
	draw_colored_polygon(PackedVector2Array([
		Vector2(-8, -barrier_height), Vector2(8, -barrier_height),
		Vector2(5, -barrier_height + 14.0), Vector2(-4, -barrier_height + 18.0),
	]), timber)
	if _break_timer > 0.01:
		var alpha: float = clampf(_break_timer / 0.85, 0.0, 1.0)
		for shard: Dictionary in _shards:
			var p: Vector2 = shard["pos"] as Vector2
			var half: Vector2 = Vector2.from_angle(float(shard["rot"])) * (float(shard["len"]) * 0.5)
			draw_line(p - half, p + half, Color(timber, alpha), 4.2, true)
			draw_line(p - half * 0.8, p + half * 0.8, Color(highlight, alpha * 0.65), 1.4, true)
