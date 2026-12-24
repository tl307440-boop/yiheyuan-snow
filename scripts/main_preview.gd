extends Node3D
## Bootstrap preview scene to verify Godot 4.7.2 Forward+ setup and MusicPlayer UI.

@onready var _music_player: AmbientMusicPlayer = $HUD/MusicPlayer
var _hud_visible: bool = true


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--verify-music" in args:
		await _run_verification_and_capture()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_C:
			_hud_visible = not _hud_visible
			_music_player.set_hud_visible(_hud_visible)


func _run_verification_and_capture() -> void:
	var lyric_test := _music_player.get_lyric_at(72.0)
	print("VERIFY_LRC_72S=", lyric_test)

	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var out_path := ProjectSettings.globalize_path("res://screenshots/verify_music_ui.png")
	img.save_png(out_path)
	print("VERIFY_SCREENSHOT=", out_path)

	# Verify play/pause state machine with an in-memory silent WAV stream
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.data = PackedByteArray()
	wav.data.resize(44100)
	_music_player.audio_stream = wav
	_music_player.play_music()
	await get_tree().process_frame
	var playing_after_play := _music_player._is_playing
	_music_player.toggle_play_pause()
	await get_tree().process_frame
	var playing_after_pause := _music_player._is_playing
	print("VERIFY_PLAY_PAUSE=", playing_after_play, "->", playing_after_pause)

	get_tree().quit()
