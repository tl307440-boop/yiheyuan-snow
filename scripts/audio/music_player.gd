class_name AmbientMusicPlayer
extends Control
## Atmospheric background music player component with play/pause, smooth fade,
## automatic audio discovery (.mp3/.ogg/.wav), synced LRC lyric display,
## and minimalist frosted-glass aesthetic matching the Yiheyuan Snow HUD.

signal play_state_changed(is_playing: bool)

@export var track_title: String = "发如雪 · 周杰伦"
@export var audio_stream: AudioStream
@export var music_dir: String = "res://assets/audio/music"
@export var external_audio_dir: String = "D:/godot/audio"
@export var lrc_path: String = "res://assets/audio/music/fa_ru_xue.lrc"
@export var autoplay_on_ready: bool = true
@export var loop_track: bool = true
@export_range(-40.0, 6.0, 0.5) var target_volume_db: float = -8.5
@export_range(0.05, 2.0, 0.05) var fade_duration: float = 0.55
@export var toggle_key: Key = KEY_P
@export var show_lyrics: bool = true

var _player: AudioStreamPlayer
var _panel: PanelContainer
var _toggle_btn: Button
var _title_label: Label
var _time_label: Label
var _lyric_label: Label
var _lyric_btn: Button
var _fade_tween: Tween
var _hud_tween: Tween
var _lyrics: Array[Dictionary] = []
var _is_playing: bool = false
var _status_hint: String = ""
var _loaded_stream_path: String = ""
var _hud_shown: bool = true


func _ready() -> void:
	add_to_group("music_player")
	_build_ui()
	_ensure_audio_player()
	_load_lyrics_with_fallback()
	_resolve_audio_stream()
	_refresh_ui()

	if autoplay_on_ready and _player.stream != null:
		play_music()


func _process(_delta: float) -> void:
	if _player == null or _player.stream == null:
		return
	var pos := _player.get_playback_position()
	var total := _player.stream.get_length()
	_time_label.text = "%s / %s" % [_format_time(pos), _format_time(total)]
	if show_lyrics and not _lyrics.is_empty():
		var line := get_lyric_at(pos)
		if not line.is_empty():
			_lyric_label.text = line
		elif _is_playing:
			_lyric_label.text = "♪ %s" % track_title


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == toggle_key:
			toggle_play_pause()
			get_viewport().set_input_as_handled()


func is_playing() -> bool:
	return _is_playing


func has_stream() -> bool:
	return _player != null and _player.stream != null


func get_loaded_track_path() -> String:
	return _loaded_stream_path


func get_lyric_count() -> int:
	return _lyrics.size()


func get_playback_position() -> float:
	if _player == null:
		return 0.0
	return _player.get_playback_position()


func toggle_play_pause() -> void:
	if _is_playing:
		pause_music()
	else:
		play_music()


func play_music() -> void:
	if _player == null:
		return
	if _player.stream == null:
		_resolve_audio_stream()
	if _player.stream == null:
		_refresh_ui()
		return

	_kill_fade_tween()
	if _player.stream_paused:
		_player.stream_paused = false
	elif not _player.playing:
		_player.volume_db = -40.0
		_player.play()

	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade_tween.tween_property(_player, "volume_db", target_volume_db, fade_duration)
	_is_playing = true
	_refresh_ui()
	play_state_changed.emit(true)


func pause_music() -> void:
	if _player == null or not _is_playing:
		return
	_kill_fade_tween()
	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade_tween.tween_property(_player, "volume_db", -40.0, fade_duration)
	_fade_tween.tween_callback(func() -> void:
		if _player != null:
			_player.stream_paused = true
	)
	_is_playing = false
	_refresh_ui()
	play_state_changed.emit(false)


func set_hud_visible(hud_visible: bool, instant: bool = false) -> void:
	_hud_shown = hud_visible
	var target_alpha := 1.0 if hud_visible else 0.0
	_set_interactive(hud_visible)
	if _hud_tween != null and _hud_tween.is_valid():
		_hud_tween.kill()
	if instant:
		modulate.a = target_alpha
		visible = hud_visible
		return
	if hud_visible:
		visible = true
	_hud_tween = create_tween()
	_hud_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hud_tween.tween_property(self, "modulate:a", target_alpha, 0.28)
	if not hud_visible:
		_hud_tween.tween_callback(func() -> void:
			if not _hud_shown:
				visible = false
		)


func _set_interactive(enabled: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS if enabled else Control.MOUSE_FILTER_IGNORE
	if _panel != null:
		_panel.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	if _toggle_btn != null:
		_toggle_btn.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	if _lyric_btn != null:
		_lyric_btn.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE


func _ensure_audio_player() -> void:
	_player = get_node_or_null("AudioStreamPlayer") as AudioStreamPlayer
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.name = "AudioStreamPlayer"
		add_child(_player)
	_player.volume_db = target_volume_db
	if not _player.finished.is_connected(_on_track_finished):
		_player.finished.connect(_on_track_finished)


func _on_track_finished() -> void:
	if loop_track and _player.stream != null and _is_playing:
		_player.play()
	else:
		_is_playing = false
		_refresh_ui()
		play_state_changed.emit(false)


func _resolve_audio_stream() -> void:
	if audio_stream != null:
		_player.stream = audio_stream
		_loaded_stream_path = audio_stream.resource_path
		_status_hint = ""
		return

	var res_stream := _scan_directory_for_stream(music_dir)
	if res_stream != null:
		_player.stream = res_stream
		_status_hint = ""
		return

	var ext_stream := _scan_directory_for_stream(external_audio_dir)
	if ext_stream != null:
		_player.stream = ext_stream
		_status_hint = ""
		return

	_status_hint = "未找到标准 .mp3 / .ogg / .wav 音频"


func _scan_directory_for_stream(dir_path: String) -> AudioStream:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return null

	var supported_exts := [".mp3", ".ogg", ".wav"]
	var candidates: Array[String] = []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and not file_name.ends_with(".import"):
			var lower := file_name.to_lower()
			for ext in supported_exts:
				if lower.ends_with(ext):
					candidates.append(file_name)
					break
		file_name = dir.get_next()
	dir.list_dir_end()
	candidates.sort()

	for cand in candidates:
		var lower := cand.to_lower()
		var matched_ext := ""
		for ext in supported_exts:
			if lower.ends_with(ext):
				matched_ext = ext
				break
		var full_path := dir_path.path_join(cand)
		var loaded := _load_stream_by_path(full_path, matched_ext)
		if loaded != null:
			_loaded_stream_path = full_path
			return loaded
	return null


func _load_stream_by_path(path: String, ext: String) -> AudioStream:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is AudioStream:
			return res

	var abs_path := ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	if not FileAccess.file_exists(abs_path):
		return null

	match ext:
		".ogg":
			return AudioStreamOggVorbis.load_from_file(abs_path)
		".mp3":
			var mp3 := AudioStreamMP3.load_from_file(abs_path)
			if mp3 != null:
				return mp3
			var raw := FileAccess.get_file_as_bytes(abs_path)
			if not raw.is_empty():
				var fallback := AudioStreamMP3.new()
				fallback.data = raw
				return fallback
		".wav":
			return AudioStreamWAV.load_from_file(abs_path)
	return null


func _load_lyrics_with_fallback() -> void:
	_load_lyrics(lrc_path)
	if not _lyrics.is_empty():
		return
	for dir_path in [music_dir, external_audio_dir]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.to_lower().ends_with(".lrc"):
				_load_lyrics(dir_path.path_join(fname))
				if not _lyrics.is_empty():
					dir.list_dir_end()
					return
			fname = dir.get_next()
		dir.list_dir_end()


func _parse_timestamp_sec(raw: String) -> float:
	var parts := raw.split(":")
	if parts.size() != 2:
		return -1.0
	if not parts[0].is_valid_int():
		return -1.0
	var minutes := parts[0].to_int()
	var seconds := parts[1].to_float()
	return float(minutes) * 60.0 + seconds


func _load_lyrics(path: String) -> void:
	_lyrics.clear()
	var resolved := path
	if not FileAccess.file_exists(resolved):
		resolved = ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
		if not FileAccess.file_exists(resolved):
			return
	var text := FileAccess.get_file_as_string(resolved)
	var regex := RegEx.new()
	regex.compile("^\\[(\\d{1,2}:\\d{2}(?:\\.\\d{1,3})?)\\](.*)$")

	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line.is_empty():
			continue
		var m := regex.search(line)
		if m == null:
			continue
		var t := _parse_timestamp_sec(m.get_string(1))
		var lyric_text := m.get_string(2).strip_edges()
		if t >= 0.0 and not lyric_text.is_empty():
			_lyrics.append({"time": t, "text": lyric_text})

	_lyrics.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])


func get_lyric_at(pos_sec: float) -> String:
	var active := ""
	for item in _lyrics:
		if float(item["time"]) <= pos_sec:
			active = String(item["text"])
		else:
			break
	return active


func _format_time(sec: float) -> String:
	var clamped := maxi(0, int(floor(sec)))
	@warning_ignore("integer_division")
	var mins := clamped / 60
	var rem := clamped % 60
	return "%02d:%02d" % [mins, rem]


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()


func _refresh_ui() -> void:
	if _toggle_btn == null:
		return
	if _player.stream == null:
		_toggle_btn.text = "▶"
		_toggle_btn.disabled = true
		_title_label.text = track_title
		_time_label.text = "待导入"
		_lyric_label.visible = true
		_lyric_label.text = _status_hint
		return

	_toggle_btn.disabled = false
	_toggle_btn.text = "❚❚" if _is_playing else "▶"
	_title_label.text = track_title
	_lyric_label.visible = show_lyrics
	if show_lyrics and not _is_playing and _player.get_playback_position() <= 0.01:
		_lyric_label.text = "按 P 键播放背景音乐"


func _make_chip_style(bg_alpha: float, border_alpha: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, bg_alpha)
	sb.border_color = Color(1.0, 1.0, 1.0, border_alpha)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


func _style_glass_button(btn: Button, sys_font: Font, font_size: int) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", sys_font)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99, 0.94))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.96, 0.88, 0.72, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.65, 0.68, 0.75, 0.45))
	btn.add_theme_stylebox_override("normal", _make_chip_style(0.08, 0.14))
	btn.add_theme_stylebox_override("hover", _make_chip_style(0.16, 0.28))
	btn.add_theme_stylebox_override("pressed", _make_chip_style(0.22, 0.34))
	btn.add_theme_stylebox_override("disabled", _make_chip_style(0.04, 0.08))


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(300, 0)

	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"])
	sys_font.antialiasing = TextServer.FONT_ANTIALIASING_LCD

	_panel = PanelContainer.new()
	_panel.name = "FrostedPill"
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = 0.0
	_panel.offset_right = 300.0
	_panel.offset_top = 0.0
	_panel.offset_bottom = 0.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.072, 0.102, 0.56)
	style.border_color = Color(1.0, 1.0, 1.0, 0.16)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	style.shadow_size = 7
	style.shadow_offset = Vector2(0, 2)
	style.content_margin_left = 11
	style.content_margin_right = 11
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 7)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(top_row)

	_toggle_btn = Button.new()
	_toggle_btn.name = "PlayPauseButton"
	_toggle_btn.custom_minimum_size = Vector2(26, 22)
	_style_glass_button(_toggle_btn, sys_font, 10)
	_toggle_btn.pressed.connect(toggle_play_pause)
	top_row.add_child(_toggle_btn)

	_title_label = Label.new()
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_override("font", sys_font)
	_title_label.add_theme_font_size_override("font_size", 12)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.94))
	top_row.add_child(_title_label)

	_time_label = Label.new()
	_time_label.add_theme_font_override("font", sys_font)
	_time_label.add_theme_font_size_override("font_size", 10)
	_time_label.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90, 0.78))
	_time_label.text = "00:00 / 00:00"
	top_row.add_child(_time_label)

	_lyric_btn = Button.new()
	_lyric_btn.name = "LyricToggleButton"
	_lyric_btn.text = "词"
	_lyric_btn.custom_minimum_size = Vector2(24, 22)
	_style_glass_button(_lyric_btn, sys_font, 10)
	_lyric_btn.pressed.connect(func() -> void:
		show_lyrics = not show_lyrics
		_lyric_label.visible = show_lyrics or _player.stream == null
	)
	top_row.add_child(_lyric_btn)

	_lyric_label = Label.new()
	_lyric_label.name = "LyricLabel"
	_lyric_label.add_theme_font_override("font", sys_font)
	_lyric_label.add_theme_font_size_override("font_size", 11)
	_lyric_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72, 0.92))
	_lyric_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_lyric_label)
