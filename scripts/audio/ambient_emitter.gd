class_name AmbientSoundEmitter
extends AudioStreamPlayer2D

## Positional 2D ambient sound source that plays synthesized looping ambience with spatial rolloff.

@export var stream_key: StringName = &"amb_cavern_drip"
@export var target_volume_db: float = -6.0
@export var audible_distance: float = 540.0
@export var auto_start: bool = true


func _ready() -> void:
	bus = &"Ambience"
	max_distance = audible_distance
	attenuation = 1.6
	volume_db = target_volume_db
	set_process(auto_start)


func _process(_delta: float) -> void:
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera == null:
		return
	var distance: float = global_position.distance_to(camera.get_screen_center_position())
	if not playing and distance < audible_distance:
		start_emitting()
	elif playing and distance > audible_distance + 80.0:
		stop()


func start_emitting() -> void:
	var am: Node = get_node_or_null("/root/AudioManager")
	if stream == null and am != null:
		stream = am.call(&"get_stream", stream_key) as AudioStream
	if stream != null and not playing:
		play()
