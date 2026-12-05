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
	if auto_start:
		start_emitting()


func start_emitting() -> void:
	var am: Node = get_node_or_null("/root/AudioManager")
	if am == null:
		return
	var s: AudioStream = am.call(&"get_stream", stream_key) as AudioStream
	if s != null:
		stream = s
		if not playing:
			play()
