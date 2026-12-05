extends Node

## Audio manager handling mixer buses, volume settings, and procedural SFX synthesis.

enum ReverbPreset {
	OPEN_AIR = 0,
	CAVE = 1,
	HALL = 2,
	UNDERWATER = 3,
}

const SAMPLE_RATE: int = 22050
const SFX_POOL_SIZE: int = 8

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _streams: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _amb_wind_player: AudioStreamPlayer = null
var _amb_water_player: AudioStreamPlayer = null
var _amb_drip_player: AudioStreamPlayer = null
var _tension_player: AudioStreamPlayer = null
var _score_player: AudioStreamPlayer = null

var _reverb_sfx_idx: int = -1
var _reverb_amb_idx: int = -1
var _current_reverb_preset: int = ReverbPreset.OPEN_AIR

var _tension_level: float = 0.0
var _target_tension: float = 0.0
var _emotional_swell: float = 0.0
var _target_emotional: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_ensure_buses()
	_setup_reverb_effects()
	_build_sfx_pool()
	_build_ambient_players()
	_synthesize_phase1_streams()
	_synthesize_phase2_streams()
	_apply_saved_volumes()
	set_reverb_preset(ReverbPreset.OPEN_AIR)
	if SaveManager != null and not SaveManager.settings_changed.is_connected(_on_settings_changed):
		SaveManager.settings_changed.connect(_on_settings_changed)


func _process(delta: float) -> void:
	_tension_level = lerpf(_tension_level, _target_tension, 1.0 - exp(-2.5 * delta))
	_emotional_swell = lerpf(_emotional_swell, _target_emotional, 1.0 - exp(-1.8 * delta))
	if _tension_player != null:
		_tension_player.volume_db = -60.0 if _tension_level <= 0.01 else lerpf(-34.0, -7.0, _tension_level)
	if _score_player != null:
		_score_player.volume_db = -60.0 if _emotional_swell <= 0.01 else lerpf(-32.0, -9.0, _emotional_swell)


func get_bus_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for idx in range(AudioServer.bus_count):
		names.append(AudioServer.get_bus_name(idx))
	return names


func set_bus_volume(bus_name: StringName, linear_value: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped: float = clampf(linear_value, 0.0, 1.0)
	var db: float = -80.0 if clamped <= 0.001 else linear_to_db(clamped)
	AudioServer.set_bus_volume_db(idx, db)
	AudioServer.set_bus_mute(idx, clamped <= 0.001)


func play_sfx(sfx_name: StringName, pitch_jitter: float = 0.08, volume_db: float = 0.0, base_pitch: float = 1.0) -> void:
	if not _streams.has(sfx_name):
		return
	var stream: AudioStream = _streams[sfx_name] as AudioStream
	if stream == null or _sfx_players.is_empty():
		return

	var player: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = maxf(0.35, base_pitch + _rng.randf_range(-pitch_jitter, pitch_jitter))
	player.play()


func play_footstep(surface: int, intensity: float = 1.0) -> void:
	var key: StringName = &"step_stone"
	match surface:
		SurfaceTag.SurfaceType.DIRT:
			key = &"step_dirt"
		SurfaceTag.SurfaceType.STONE:
			key = &"step_stone"
		SurfaceTag.SurfaceType.METAL:
			key = &"step_metal"
		SurfaceTag.SurfaceType.WOOD:
			key = &"step_wood"
		SurfaceTag.SurfaceType.WATER:
			key = &"step_water"
		SurfaceTag.SurfaceType.SNOW:
			key = &"step_snow"
	var vol_db: float = linear_to_db(clampf(intensity, 0.2, 1.2))
	play_sfx(key, 0.11, vol_db - 4.0, 1.0)


func has_sfx(sfx_name: StringName) -> bool:
	return _streams.has(sfx_name)


func has_stream(stream_name: StringName) -> bool:
	return _streams.has(stream_name)


func get_stream(stream_name: StringName) -> AudioStream:
	return _streams.get(stream_name, null) as AudioStream


func start_level_ambience(preset: String = "forest") -> void:
	if _amb_wind_player != null and _streams.has(&"amb_wind"):
		_amb_wind_player.stream = _streams[&"amb_wind"]
		_amb_wind_player.volume_db = -14.0 if preset == "forest" else -19.0
		if not _amb_wind_player.playing:
			_amb_wind_player.play()
	if _amb_drip_player != null and _streams.has(&"amb_cavern_drip"):
		_amb_drip_player.stream = _streams[&"amb_cavern_drip"]
		_amb_drip_player.volume_db = -21.0
		if not _amb_drip_player.playing:
			_amb_drip_player.play()
	if _amb_water_player != null and _streams.has(&"amb_water"):
		_amb_water_player.stream = _streams[&"amb_water"]
		_amb_water_player.volume_db = -28.0
		if not _amb_water_player.playing:
			_amb_water_player.play()
	if _tension_player != null and _streams.has(&"amb_tension_low"):
		_tension_player.stream = _streams[&"amb_tension_low"]
		_tension_player.volume_db = -60.0
		if not _tension_player.playing:
			_tension_player.play()
	if _score_player != null and _streams.has(&"amb_score_light"):
		_score_player.stream = _streams[&"amb_score_light"]
		_score_player.volume_db = -60.0
		if not _score_player.playing:
			_score_player.play()


func stop_level_ambience() -> void:
	for p in [_amb_wind_player, _amb_water_player, _amb_drip_player, _tension_player, _score_player]:
		if p != null:
			(p as AudioStreamPlayer).stop()


func set_reverb_preset(preset: int) -> void:
	_current_reverb_preset = clampi(preset, 0, 3)
	_apply_reverb_to_bus(&"SFX", _reverb_sfx_idx, _current_reverb_preset)
	_apply_reverb_to_bus(&"Ambience", _reverb_amb_idx, _current_reverb_preset)


func get_reverb_preset() -> int:
	return _current_reverb_preset


func set_tension(level: float) -> void:
	_target_tension = clampf(level, 0.0, 1.0)


func get_tension() -> float:
	return _target_tension


func set_emotional_swell(level: float) -> void:
	_target_emotional = clampf(level, 0.0, 1.0)


func get_emotional_swell() -> float:
	return _target_emotional


func _ensure_buses() -> void:
	var required: Array[StringName] = [&"Master", &"Ambience", &"SFX", &"Music"]
	for bus_name in required:
		if AudioServer.get_bus_index(bus_name) < 0:
			var new_idx: int = AudioServer.bus_count
			AudioServer.add_bus(new_idx)
			AudioServer.set_bus_name(new_idx, bus_name)
			if bus_name != &"Master":
				AudioServer.set_bus_send(new_idx, &"Master")


func _setup_reverb_effects() -> void:
	_reverb_sfx_idx = _ensure_reverb_on_bus(&"SFX")
	_reverb_amb_idx = _ensure_reverb_on_bus(&"Ambience")


func _ensure_reverb_on_bus(bus_name: StringName) -> int:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return -1
	for fx_i in range(AudioServer.get_bus_effect_count(idx)):
		if AudioServer.get_bus_effect(idx, fx_i) is AudioEffectReverb:
			return fx_i
	var rev: AudioEffectReverb = AudioEffectReverb.new()
	AudioServer.add_bus_effect(idx, rev)
	return AudioServer.get_bus_effect_count(idx) - 1


func _apply_reverb_to_bus(bus_name: StringName, fx_idx: int, preset: int) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0 or fx_idx < 0:
		return
	var rev: AudioEffectReverb = AudioServer.get_bus_effect(bus_idx, fx_idx) as AudioEffectReverb
	if rev == null:
		return
	if preset == ReverbPreset.OPEN_AIR:
		AudioServer.set_bus_effect_enabled(bus_idx, fx_idx, false)
		return
	AudioServer.set_bus_effect_enabled(bus_idx, fx_idx, true)
	match preset:
		ReverbPreset.CAVE:
			rev.room_size = 0.78
			rev.damping = 0.42
			rev.spread = 0.85
			rev.wet = 0.34
			rev.dry = 0.82
		ReverbPreset.HALL:
			rev.room_size = 0.92
			rev.damping = 0.28
			rev.spread = 0.95
			rev.wet = 0.42
			rev.dry = 0.78
		ReverbPreset.UNDERWATER:
			rev.room_size = 0.56
			rev.damping = 0.88
			rev.hipass = 0.05
			rev.wet = 0.52
			rev.dry = 0.55


func _build_sfx_pool() -> void:
	for i in range(SFX_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		player.bus = &"SFX"
		add_child(player)
		_sfx_players.append(player)


func _build_ambient_players() -> void:
	_amb_wind_player = _create_loop_player("AmbWind", &"Ambience", -16.0)
	_amb_water_player = _create_loop_player("AmbWater", &"Ambience", -28.0)
	_amb_drip_player = _create_loop_player("AmbDrip", &"Ambience", -22.0)
	_tension_player = _create_loop_player("TensionStem", &"Music", -60.0)
	_score_player = _create_loop_player("ScoreStem", &"Music", -60.0)


func _create_loop_player(node_name: String, bus_name: StringName, initial_db: float) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name
	p.volume_db = initial_db
	add_child(p)
	return p


func _apply_saved_volumes() -> void:
	if SaveManager == null:
		return
	set_bus_volume(&"Master", SaveManager.get_volume("master"))
	set_bus_volume(&"Ambience", SaveManager.get_volume("ambience"))
	set_bus_volume(&"SFX", SaveManager.get_volume("sfx"))
	set_bus_volume(&"Music", SaveManager.get_volume("music"))


func _on_settings_changed(key: String, _value: Variant) -> void:
	if key == "volumes":
		_apply_saved_volumes()


func _synthesize_phase1_streams() -> void:
	# Surface footsteps
	_streams[&"step_dirt"] = _gen_noise_burst(0.085, 130.0, 0.42, 0.35, 0.25)
	_streams[&"step_stone"] = _gen_noise_burst(0.065, 190.0, 0.52, 0.55, 0.18)
	_streams[&"step_metal"] = _gen_metallic_tap(0.14, 340.0, 690.0, 0.38)
	_streams[&"step_wood"] = _gen_noise_burst(0.08, 165.0, 0.58, 0.30, 0.20)
	_streams[&"step_water"] = _gen_water_step(0.16, 0.40)
	_streams[&"step_snow"] = _gen_snow_crunch(0.11, 0.38)

	# Movement actions
	_streams[&"jump"] = _gen_whoosh(0.14, 150.0, 340.0, 0.32)
	_streams[&"land_soft"] = _gen_noise_burst(0.11, 105.0, 0.65, 0.35, 0.28)
	_streams[&"land_heavy"] = _gen_noise_burst(0.19, 78.0, 0.85, 0.45, 0.35)
	_streams[&"grab"] = _gen_noise_burst(0.055, 220.0, 0.38, 0.42, 0.15)
	_streams[&"splash"] = _gen_water_step(0.32, 0.55)
	_streams[&"bubble"] = _gen_bubble(0.14, 0.32)
	_streams[&"checkpoint"] = _gen_chime(0.72, 330.0, 495.0, 0.30)
	_streams[&"death"] = _gen_death_impact(0.42, 0.62)


func _synthesize_phase2_streams() -> void:
	_streams[&"amb_wind"] = _gen_wind_loop(3.0, 0.30)
	_streams[&"amb_water"] = _gen_water_loop(2.5, 0.28)
	_streams[&"amb_cavern_drip"] = _gen_cavern_drip_loop(3.0, 0.28)
	_streams[&"amb_tension_low"] = _gen_tension_loop(3.0, 0.34)
	_streams[&"amb_score_light"] = _gen_score_pad_loop(3.0, 0.26)


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(round(samples[i] * 32767.0)), -32768, 32767)
		bytes.encode_s16(i * 2, v)
	wav.data = bytes
	return wav


func _gen_noise_burst(duration: float, body_freq: float, body_weight: float, noise_weight: float, lp_alpha: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = exp(-t * 6.5) * minf(1.0, t * 28.0)
		var white: float = _rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, lp_alpha)
		phase += TAU * (body_freq * lerpf(1.0, 0.55, t)) / float(SAMPLE_RATE)
		var body: float = sin(phase)
		samples[i] = clampf((body * body_weight + lp * noise_weight) * env, -0.95, 0.95)
	return _make_wav(samples)


func _gen_metallic_tap(duration: float, f1: float, f2: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t: float = float(i) / float(count)
		var sec: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 7.5) * minf(1.0, t * 40.0)
		var tone: float = sin(TAU * f1 * sec) * 0.55 + sin(TAU * f2 * sec) * 0.35 + sin(TAU * (f2 * 1.47) * sec) * 0.2
		var click: float = _rng.randf_range(-0.3, 0.3) * exp(-t * 25.0)
		samples[i] = clampf((tone + click) * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_water_step(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(PI * minf(1.0, t * 1.2)) * exp(-t * 3.8)
		var n: float = _rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, n, 0.22)
		lp2 = lerpf(lp2, lp1, 0.14)
		var band: float = lp1 - lp2 * 0.65
		var drop: float = sin(TAU * lerpf(420.0, 740.0, t) * (float(i) / float(SAMPLE_RATE))) * 0.22 * exp(-t * 8.0)
		samples[i] = clampf((band * 1.4 + drop) * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_snow_crunch(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var prev: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(PI * t) * (0.65 + 0.35 * sin(t * 26.0))
		var n: float = _rng.randf_range(-1.0, 1.0)
		var hp: float = (n - prev) * 0.55
		prev = n
		samples[i] = clampf(hp * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_whoosh(duration: float, f_start: float, f_end: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(PI * t) * exp(-t * 2.2)
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.16)
		phase += TAU * lerpf(f_start, f_end, t) / float(SAMPLE_RATE)
		samples[i] = clampf((lp * 0.75 + sin(phase) * 0.35) * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_bubble(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(PI * t) * exp(-t * 2.5)
		phase += TAU * lerpf(320.0, 880.0, t * t) / float(SAMPLE_RATE)
		samples[i] = clampf(sin(phase) * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_chime(duration: float, f1: float, f2: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t: float = float(i) / float(count)
		var sec: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 3.6) * minf(1.0, t * 25.0)
		var wave: float = sin(TAU * f1 * sec) * 0.55 + sin(TAU * f2 * sec) * 0.45 + sin(TAU * (f1 * 2.0) * sec) * 0.2
		samples[i] = clampf(wave * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _gen_death_impact(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var env: float = exp(-t * 4.2) * minf(1.0, t * 40.0)
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.12)
		phase += TAU * lerpf(115.0, 42.0, t) / float(SAMPLE_RATE)
		samples[i] = clampf((sin(phase) * 0.65 + lp * 0.55) * env * amp, -0.95, 0.95)
	return _make_wav(samples)


func _make_loop_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	# Crossfade tail into head over 512 samples for click-free seamless looping
	var fade: int = mini(512, samples.size() / 6)
	if fade > 4:
		var n: int = samples.size()
		for i in range(fade):
			var w: float = float(i) / float(fade)
			var tail_idx: int = n - fade + i
			var blended: float = lerpf(samples[tail_idx], samples[i], w)
			samples[i] = blended
			samples[tail_idx] = blended
	var wav: AudioStreamWAV = _make_wav(samples)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	return wav


func _gen_wind_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(256, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var gust: float = 0.55 + 0.35 * sin(TAU * t) + 0.15 * sin(TAU * 2.0 * t + 1.1)
		var white: float = _rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, white, 0.032)
		lp2 = lerpf(lp2, lp1, 0.018)
		var whistle: float = sin(TAU * 4.0 * t) * 0.05 * lp1
		samples[i] = clampf((lp2 * 2.4 + whistle) * gust * amp, -0.92, 0.92)
	return _make_loop_wav(samples)


func _gen_water_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(256, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(count)
		var mod: float = 0.72 + 0.28 * sin(TAU * 2.0 * t)
		var n: float = _rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, n, 0.14)
		lp2 = lerpf(lp2, lp1, 0.055)
		var band: float = lp1 - lp2 * 0.75
		samples[i] = clampf((band * 1.9 + lp2 * 0.45) * mod * amp, -0.92, 0.92)
	return _make_loop_wav(samples)


func _gen_cavern_drip_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(256, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	# Integer harmonic frequencies guarantee zero phase jump across loop boundary
	var drone_cycles: float = float(roundi(55.0 * duration))
	var drip_times: Array[float] = [0.18, 0.54, 0.81]
	var drip_freqs: Array[float] = [780.0, 960.0, 640.0]
	for i in range(count):
		var t: float = float(i) / float(count)
		var sec: float = float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.015)
		var drone: float = sin(TAU * drone_cycles * t) * 0.18 + lp * 0.45
		var drip: float = 0.0
		for d_i in range(drip_times.size()):
			var dt: float = sec - drip_times[d_i] * duration
			if dt >= 0.0 and dt < 0.24:
				var f: float = drip_freqs[d_i] + dt * 620.0
				drip += sin(TAU * f * dt) * exp(-dt * 18.0) * 0.55
		samples[i] = clampf((drone + drip) * amp, -0.92, 0.92)
	return _make_loop_wav(samples)


func _gen_tension_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(256, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var c1: float = float(roundi(48.0 * duration))
	var c2: float = float(roundi(72.0 * duration))
	var c3: float = float(roundi(145.0 * duration))
	for i in range(count):
		var t: float = float(i) / float(count)
		var pulse: float = 0.65 + 0.35 * sin(TAU * 2.0 * t)
		var sub: float = sin(TAU * c1 * t) * 0.55 + sin(TAU * c2 * t + 0.4) * 0.35 + sin(TAU * c3 * t) * 0.15
		samples[i] = clampf(sub * pulse * amp, -0.92, 0.92)
	return _make_loop_wav(samples)


func _gen_score_pad_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(256, int(duration * SAMPLE_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	# Warm ambient minor-9th chord snapped to integer loop cycles (A2, E3, B3, C4)
	var freqs: Array[float] = [110.0, 165.0, 246.0, 261.0]
	var weights: Array[float] = [0.42, 0.30, 0.16, 0.18]
	for i in range(count):
		var t: float = float(i) / float(count)
		var swell: float = 0.78 + 0.22 * sin(TAU * t - PI * 0.5)
		var chord: float = 0.0
		for k in range(freqs.size()):
			var cyc: float = float(roundi(freqs[k] * duration))
			chord += sin(TAU * cyc * t + float(k) * 0.35) * weights[k]
		samples[i] = clampf(chord * swell * amp, -0.92, 0.92)
	return _make_loop_wav(samples)
