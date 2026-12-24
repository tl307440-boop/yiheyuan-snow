class_name SoundscapeManager
extends Node
## Procedural winter soundscape manager for Yiheyuan Snow (V1).
## Plays randomized footsteps ("snow" / "stone"), seamless lakeside winter wind
## and snowfall hush ambience, smooth sheltered Long Corridor acoustic filtering,
## and UI one-shots (camera shutter, palace lantern ignition).

const WIND_BUS_NAME := "WinterWindBus"

@export var walker_path: NodePath
@export var atmosphere_path: NodePath
@export_range(-30.0, 0.0, 0.5) var outdoor_wind_db: float = -13.0
@export_range(-40.0, -6.0, 0.5) var sheltered_wind_db: float = -24.0
@export_range(-36.0, -6.0, 0.5) var outdoor_hush_db: float = -19.5
@export_range(-45.0, -10.0, 0.5) var sheltered_hush_db: float = -30.0
@export_range(-24.0, 0.0, 0.5) var snow_step_db: float = -7.5
@export_range(-24.0, 0.0, 0.5) var stone_step_db: float = -8.5
@export_range(-24.0, 0.0, 0.5) var ui_sfx_db: float = -6.0
@export_range(-30.0, -4.0, 0.5) var ice_creak_db: float = -16.5
@export var acoustic_smooth_speed: float = 3.2

var _snow_steps: Array[AudioStream] = []
var _stone_steps: Array[AudioStream] = []
var _ice_creaks: Array[AudioStream] = []
var _shutter_stream: AudioStream
var _lamp_ignite_stream: AudioStream
var _snow_pack_stream: AudioStream

var _wind_player: AudioStreamPlayer
var _hush_player: AudioStreamPlayer
var _ice_player: AudioStreamPlayer
var _step_players: Array[AudioStreamPlayer] = []
var _step_pool_cursor: int = 0
var _ui_player: AudioStreamPlayer

var _rng := RandomNumberGenerator.new()
var _last_snow_idx: int = -1
var _last_stone_idx: int = -1
var _last_ice_idx: int = -1
var _walker_ref: Node3D
var _ice_creak_timer: float = 12.0

var _wind_bus_idx: int = -1
var _wind_lpf: AudioEffectLowPassFilter

var _target_shelter: float = 0.0
var _current_shelter: float = 0.0
var _weather_intensity: float = 0.5


func _ready() -> void:
	add_to_group("soundscape_manager")
	_rng.randomize()
	_setup_wind_bus()
	_load_audio_assets()
	_build_players()
	_start_ambience()
	call_deferred("_auto_wire_connections")


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-acoustic_smooth_speed * delta)
	_current_shelter = lerpf(_current_shelter, _target_shelter, weight)
	_apply_acoustic_mix()
	_update_lakeside_ice_creaks(delta)


func bind_walker(walker: Node) -> void:
	if walker == null:
		return
	if walker is Node3D:
		_walker_ref = walker as Node3D
	if walker.has_signal("step_taken") and not walker.is_connected("step_taken", _on_step_taken):
		walker.connect("step_taken", _on_step_taken)
	if walker.has_signal("shelter_state_changed") and not walker.is_connected("shelter_state_changed", _on_shelter_changed):
		walker.connect("shelter_state_changed", _on_shelter_changed)
	if "is_sheltered" in walker:
		set_sheltered(bool(walker.get("is_sheltered")), true)


func bind_atmosphere(atmo: Node) -> void:
	if atmo == null:
		return
	if atmo.has_signal("lamps_ignited") and not atmo.is_connected("lamps_ignited", play_lamp_ignite):
		atmo.connect("lamps_ignited", play_lamp_ignite)
	if atmo.has_signal("snow_intensity_changed") and not atmo.is_connected("snow_intensity_changed", set_weather_intensity):
		atmo.connect("snow_intensity_changed", set_weather_intensity)
	if "current_snow_intensity" in atmo:
		set_weather_intensity(float(atmo.get("current_snow_intensity")))


func set_sheltered(sheltered: bool, instant: bool = false) -> void:
	_target_shelter = 1.0 if sheltered else 0.0
	if instant:
		_current_shelter = _target_shelter
		_apply_acoustic_mix()


func set_weather_intensity(snow_intensity: float) -> void:
	_weather_intensity = clampf(snow_intensity, 0.0, 1.0)
	_apply_acoustic_mix()


func play_footstep(surface_type: String, _foot_pos: Vector3 = Vector3.ZERO, _yaw: float = 0.0, is_left: bool = true) -> void:
	var is_stone := (surface_type == "stone")
	var bank := _stone_steps if is_stone else _snow_steps
	if bank.is_empty() or _step_players.is_empty():
		return

	var idx := _pick_non_repeating_index(bank.size(), _last_stone_idx if is_stone else _last_snow_idx)
	if is_stone:
		_last_stone_idx = idx
	else:
		_last_snow_idx = idx

	var player := _step_players[_step_pool_cursor]
	_step_pool_cursor = (_step_pool_cursor + 1) % _step_players.size()
	player.stream = bank[idx]
	player.pitch_scale = _rng.randf_range(0.94, 1.06)
	var foot_bias := -0.4 if is_left else 0.25
	var base_db := stone_step_db if is_stone else snow_step_db
	player.volume_db = base_db + _rng.randf_range(-1.1, 0.9) + foot_bias
	player.play()


func play_shutter() -> void:
	if _ui_player == null or _shutter_stream == null:
		return
	_ui_player.stream = _shutter_stream
	_ui_player.pitch_scale = 1.0
	_ui_player.volume_db = ui_sfx_db
	_ui_player.play()


func play_lamp_ignite() -> void:
	if _ui_player == null or _lamp_ignite_stream == null:
		return
	_ui_player.stream = _lamp_ignite_stream
	_ui_player.pitch_scale = 1.0
	_ui_player.volume_db = ui_sfx_db - 2.0
	_ui_player.play()


func play_snow_pack() -> void:
	if _ui_player == null or _snow_pack_stream == null:
		return
	_ui_player.stream = _snow_pack_stream
	_ui_player.pitch_scale = _rng.randf_range(0.95, 1.06)
	_ui_player.volume_db = ui_sfx_db - 1.5
	_ui_player.play()


func play_ice_creak() -> void:
	if _ice_player == null or _ice_creaks.is_empty():
		return
	var idx := _pick_non_repeating_index(_ice_creaks.size(), _last_ice_idx)
	_last_ice_idx = idx
	_ice_player.stream = _ice_creaks[idx]
	_ice_player.pitch_scale = _rng.randf_range(0.93, 1.07)
	_ice_player.volume_db = ice_creak_db + _rng.randf_range(-2.0, 1.5)
	_ice_player.play()


func get_loaded_asset_summary() -> Dictionary:
	return {
		"snow_steps": _snow_steps.size(),
		"stone_steps": _stone_steps.size(),
		"ice_creaks": _ice_creaks.size(),
		"wind_loaded": _wind_player != null and _wind_player.stream != null,
		"hush_loaded": _hush_player != null and _hush_player.stream != null,
		"shutter_loaded": _shutter_stream != null,
		"lamp_ignite_loaded": _lamp_ignite_stream != null,
		"snow_pack_loaded": _snow_pack_stream != null,
		"sheltered": _target_shelter > 0.5,
	}


func _on_step_taken(surface_type: String, foot_pos: Vector3, yaw: float, is_left: bool) -> void:
	play_footstep(surface_type, foot_pos, yaw, is_left)


func _on_shelter_changed(is_sheltered: bool, _surface_type: String) -> void:
	set_sheltered(is_sheltered, false)


func _auto_wire_connections() -> void:
	var walker: Node = null
	if not walker_path.is_empty():
		walker = get_node_or_null(walker_path)
	if walker == null:
		walker = get_tree().get_first_node_in_group("player_walker")
	if walker != null:
		bind_walker(walker)

	var atmo: Node = null
	if not atmosphere_path.is_empty():
		atmo = get_node_or_null(atmosphere_path)
	if atmo == null:
		atmo = get_tree().get_first_node_in_group("atmosphere_controller")
	if atmo != null:
		bind_atmosphere(atmo)


func _setup_wind_bus() -> void:
	_wind_bus_idx = AudioServer.get_bus_index(WIND_BUS_NAME)
	if _wind_bus_idx == -1:
		AudioServer.add_bus()
		_wind_bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(_wind_bus_idx, WIND_BUS_NAME)
		AudioServer.set_bus_send(_wind_bus_idx, "Master")

	_wind_lpf = null
	for i in range(AudioServer.get_bus_effect_count(_wind_bus_idx)):
		var fx := AudioServer.get_bus_effect(_wind_bus_idx, i)
		if fx is AudioEffectLowPassFilter:
			_wind_lpf = fx
			break

	if _wind_lpf == null:
		_wind_lpf = AudioEffectLowPassFilter.new()
		_wind_lpf.cutoff_hz = 16000.0
		_wind_lpf.resonance = 0.55
		AudioServer.add_bus_effect(_wind_bus_idx, _wind_lpf)


func _load_wav(res_path: String, make_loop: bool = false) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path)
		if res is AudioStream:
			stream = res
	if stream == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			stream = AudioStreamWAV.load_from_file(abs_path)

	if make_loop and stream is AudioStreamWAV:
		var wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels := 2 if wav.stereo else 1
		var frame_size := maxi(1, bytes_per_sample * channels)
		@warning_ignore("integer_division")
		var frame_count := wav.data.size() / frame_size
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = frame_count
		return wav
	return stream


func _load_audio_assets() -> void:
	_snow_steps.clear()
	_stone_steps.clear()
	for i in range(1, 7):
		var s_snow := _load_wav("res://assets/audio/footsteps/snow_%02d.wav" % i)
		if s_snow != null:
			_snow_steps.append(s_snow)
		var s_stone := _load_wav("res://assets/audio/footsteps/stone_%02d.wav" % i)
		if s_stone != null:
			_stone_steps.append(s_stone)

	_shutter_stream = _load_wav("res://assets/audio/ui/shutter.wav")
	_lamp_ignite_stream = _load_wav("res://assets/audio/ui/lamp_ignite.wav")
	_snow_pack_stream = _load_wav("res://assets/audio/ui/snow_pack.wav")

	_ice_creaks.clear()
	for i in range(1, 3):
		var s_ice := _load_wav("res://assets/audio/ambience/ice_creak_%02d.wav" % i)
		if s_ice != null:
			_ice_creaks.append(s_ice)


func _build_players() -> void:
	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "WinterWindPlayer"
	_wind_player.bus = WIND_BUS_NAME
	_wind_player.stream = _load_wav("res://assets/audio/ambience/winter_wind_loop.wav", true)
	_wind_player.finished.connect(func() -> void:
		if _wind_player.stream != null:
			_wind_player.play()
	)
	add_child(_wind_player)

	_hush_player = AudioStreamPlayer.new()
	_hush_player.name = "SnowHushPlayer"
	_hush_player.bus = WIND_BUS_NAME
	_hush_player.stream = _load_wav("res://assets/audio/ambience/snow_hush_loop.wav", true)
	_hush_player.finished.connect(func() -> void:
		if _hush_player.stream != null:
			_hush_player.play()
	)
	add_child(_hush_player)

	_ice_player = AudioStreamPlayer.new()
	_ice_player.name = "IceCreakPlayer"
	_ice_player.bus = WIND_BUS_NAME
	add_child(_ice_player)

	_step_players.clear()
	for i in range(3):
		var sp := AudioStreamPlayer.new()
		sp.name = "FootstepPlayer_%d" % i
		sp.bus = "Master"
		add_child(sp)
		_step_players.append(sp)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.name = "UISfxPlayer"
	_ui_player.bus = "Master"
	add_child(_ui_player)


func _start_ambience() -> void:
	_apply_acoustic_mix()
	if _wind_player.stream != null:
		_wind_player.play()
	if _hush_player.stream != null:
		_hush_player.play()


func _apply_acoustic_mix() -> void:
	var weather_wind_boost := lerpf(-2.0, 2.2, _weather_intensity)
	var weather_hush_boost := lerpf(-4.0, 2.5, _weather_intensity)

	if _wind_player != null:
		_wind_player.volume_db = lerpf(outdoor_wind_db + weather_wind_boost, sheltered_wind_db, _current_shelter)
	if _hush_player != null:
		_hush_player.volume_db = lerpf(outdoor_hush_db + weather_hush_boost, sheltered_hush_db, _current_shelter)
	if _wind_lpf != null:
		# Smooth log-like cutoff sweep from open lakeside air (16kHz) to sheltered corridor (520Hz)
		var open_hz := 16000.0
		var sheltered_hz := 520.0
		var t := clampf(_current_shelter, 0.0, 1.0)
		_wind_lpf.cutoff_hz = open_hz * pow(sheltered_hz / open_hz, t)


func _update_lakeside_ice_creaks(delta: float) -> void:
	if _ice_creaks.is_empty() or _walker_ref == null or _target_shelter > 0.5:
		return
	var p := _walker_ref.global_position
	var near_lake_edge := (p.x >= 5.5) or (p.x <= -3.5) or (p.z <= -48.0) or (p.z >= 5.0)
	if not near_lake_edge:
		return
	_ice_creak_timer -= delta
	if _ice_creak_timer <= 0.0:
		_ice_creak_timer = _rng.randf_range(14.0, 24.0)
		play_ice_creak()


func _pick_non_repeating_index(count: int, prev: int) -> int:
	if count <= 1:
		return 0
	var idx := _rng.randi_range(0, count - 1)
	if idx == prev:
		idx = (idx + 1 + _rng.randi_range(0, count - 2)) % count
	return idx
