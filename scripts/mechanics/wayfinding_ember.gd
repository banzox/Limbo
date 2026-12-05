class_name WayfindingEmber
extends Area2D

signal recovered(id: String)

@export var ember_id: String
var _time: float = 0.0
var _collected: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitorable = false
	var detector: CollisionShape2D = CollisionShape2D.new()
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = 29.0
	detector.shape = shape
	add_child(detector)
	z_index = 5
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var point: Vector2 = Vector2(0.0, cos(_time * 2.2) * 4.0)
	var gold: Color = Color("#e6c485")
	draw_circle(point, 22.0, Color(gold, 0.08), true, -1.0, true)
	draw_circle(point, 13.0, Color(gold, 0.16), true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([
		point + Vector2(0.0, -9.0), point + Vector2(5.0, 0.0),
		point + Vector2(0.0, 8.0), point + Vector2(-5.0, 0.0),
	]), gold)
	for index: int in range(4):
		var angle: float = index * TAU / 4.0 + _time
		draw_circle(point + Vector2.from_angle(angle) * 18.0, 1.4, Color(gold, 0.65), true, -1.0, true)


func _on_body_entered(body: Node2D) -> void:
	if _collected or not body is Boy or (body as Boy).state == Boy.State.DEAD:
		return
	_collected = true
	set_deferred(&"monitoring", false)
	AudioManager.play_sfx(&"checkpoint", 0.01, -10.0, 1.50)
	recovered.emit(ember_id)
	var dissolve: Tween = create_tween().set_parallel(true)
	dissolve.tween_property(self, "modulate:a", 0.0, 0.35)
	dissolve.tween_property(self, "scale", Vector2(2.2, 2.2), 0.35)
	dissolve.finished.connect(queue_free)
