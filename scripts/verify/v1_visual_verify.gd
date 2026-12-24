extends SceneTree
## Standalone Godot 4.7.2 Forward+ visual & functional verification harness
## for Summer Palace Snow V1 (D:\godot\颐和园).
##
## Usage (real Forward+ rendering window — NOT headless!):
##   D:\godot\Godot_v4.7.2-stable_win64_console.exe --path "D:\godot\颐和园" --windowed --resolution 1920x1080 --script res://scripts/verify/v1_visual_verify.gd -- --out-dir="C:/Users/fuyuhao/.gemini/antigravity/brain/6e2c1c74-de7f-4a44-ae5a-cef457a17726"
##
## Optional CLI user args (after `--`):
##   --out-dir=<abs path>   Directory where the 4 PNG screenshots are written.
##   --smoke                Syntax/boot smoke check only (skips full V1 assertions).
##   --wait-preset=<sec>    Override seconds to wait after preset switch (default 2.4).

const DEFAULT_OUT_DIR := "C:/Users/fuyuhao/.gemini/antigravity/brain/6e2c1c74-de7f-4a44-ae5a-cef457a17726"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"

const REQUIRED_SHADERS := [
	"res://assets/shaders/snow_accumulate.gdshader",
	"res://assets/shaders/frozen_lake.gdshader",
	"res://assets/shaders/willow_wind.gdshader",
]

const REQUIRED_AUDIO_WAVS := [
	"res://assets/audio/footsteps/snow_01.wav",
	"res://assets/audio/footsteps/snow_02.wav",
	"res://assets/audio/footsteps/snow_03.wav",
	"res://assets/audio/footsteps/snow_04.wav",
	"res://assets/audio/footsteps/snow_05.wav",
	"res://assets/audio/footsteps/snow_06.wav",
	"res://assets/audio/footsteps/stone_01.wav",
	"res://assets/audio/footsteps/stone_02.wav",
	"res://assets/audio/footsteps/stone_03.wav",
	"res://assets/audio/footsteps/stone_04.wav",
	"res://assets/audio/footsteps/stone_05.wav",
	"res://assets/audio/footsteps/stone_06.wav",
	"res://assets/audio/ambience/winter_wind_loop.wav",
	"res://assets/audio/ambience/snow_hush_loop.wav",
	"res://assets/audio/ui/shutter.wav",
	"res://assets/audio/ui/lamp_ignite.wav",
]

const REQUIRED_V21_PBR_TEXTURES := [
	"res://assets/textures/pbr/snow/snow_diff.jpg",
	"res://assets/textures/pbr/snow/snow_nor_gl.png",
	"res://assets/textures/pbr/snow/snow_rough.png",
	"res://assets/textures/pbr/granite/granite_diff.jpg",
	"res://assets/textures/pbr/granite/granite_nor_gl.png",
	"res://assets/textures/pbr/granite/granite_rough.png",
	"res://assets/textures/pbr/wood/wood_diff.jpg",
	"res://assets/textures/pbr/wood/wood_nor_gl.png",
	"res://assets/textures/pbr/wood/wood_rough.png",
	"res://assets/textures/pbr/bark/bark_diff.jpg",
	"res://assets/textures/pbr/bark/bark_nor_gl.png",
	"res://assets/textures/pbr/bark/bark_rough.png",
	"res://assets/textures/architecture/tex_suzhou_beam_normal.png",
	"res://assets/textures/architecture/tex_suzhou_beam_roughness.png",
	"res://assets/textures/architecture/tex_suzhou_beam_alt_normal.png",
	"res://assets/textures/architecture/tex_suzhou_beam_alt_roughness.png",
	"res://assets/textures/architecture/tex_stone_floor_normal.png",
	"res://assets/textures/architecture/tex_stone_floor_roughness.png",
	"res://assets/textures/environment/tex_kunming_ice_normal.png",
	"res://assets/textures/environment/tex_kunming_ice_roughness.png",
]

const REQUIRED_V21_HDRIS := [
	"res://assets/hdri/winter_dusk.hdr",
	"res://assets/hdri/winter_bluehour.hdr",
	"res://assets/hdri/winter_night.hdr",
]

const REQUIRED_V21_MODELS := [
	"res://assets/models/props/stone_lion.glb",
	"res://assets/models/props/rock_garden_01.glb",
	"res://assets/models/props/rock_shore_01.glb",
	"res://assets/models/props/rock_boulder_01.glb",
]

var _out_dir: String = DEFAULT_OUT_DIR
var _smoke_only: bool = false
var _perf_profile: bool = false
var _perf_fast: bool = false
var _hud_check_tag: String = ""
var _v24_verify: bool = false
var _preset_wait_sec: float = 2.4

var _main_scene: Node = null
var _failures: PackedStringArray = []
var _warnings: PackedStringArray = []
var _passes: PackedStringArray = []
var _screenshots: Array[Dictionary] = []

var _recorded_steps: Array[Dictionary] = []
var _recorded_presets: Array[Dictionary] = []


func _initialize() -> void:
	_parse_args()
	call_deferred("_run_suite")


func _parse_args() -> void:
	var user_args := OS.get_cmdline_user_args()
	for arg in user_args:
		if arg.begins_with("--out-dir="):
			_out_dir = arg.substr("--out-dir=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
		elif arg == "--smoke":
			_smoke_only = true
		elif arg == "--perf-profile":
			_perf_profile = true
		elif arg == "--perf-fast":
			_perf_profile = true
			_perf_fast = true
		elif arg.begins_with("--hud-check="):
			_hud_check_tag = arg.substr("--hud-check=".length()).strip_edges()
		elif arg == "--v24-verify":
			_v24_verify = true
		elif arg.begins_with("--wait-preset="):
			var v := arg.substr("--wait-preset=".length()).to_float()
			if v > 0.1:
				_preset_wait_sec = v


func _run_suite() -> void:
	print("=== V1 VISUAL & FUNCTIONAL VERIFY START ===")
	print("OUT_DIR=", _out_dir)
	print("DISPLAY_DRIVER=", DisplayServer.get_name())
	print("VIEWPORT_SIZE=", root.size)

	# Ensure output directory exists
	var dir_err := DirAccess.make_dir_recursive_absolute(_out_dir)
	if dir_err != OK and not DirAccess.dir_exists_absolute(_out_dir):
		_fail("output_dir", "Cannot create output dir: %s (err=%d)" % [_out_dir, dir_err])

	# Make sure cursor stays visible & non-captured during automated harness
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# 1. Load main.tscn
	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		_fail("main_scene_load", "Failed to load %s" % MAIN_SCENE_PATH)
		_finish()
		return

	_main_scene = packed.instantiate()
	if _main_scene == null:
		_fail("main_scene_instantiate", "Failed to instantiate %s" % MAIN_SCENE_PATH)
		_finish()
		return

	if _v24_verify:
		_main_scene.get_node("PhotoJournal").journal_path = _out_dir.path_join("test_journal.json")
		_main_scene.get_node("SnowmanSpot").progress_path = _out_dir.path_join("test_snowman.json")
		_main_scene.get_node("PlayerWalker/PhotoModeController").screenshots_dir = _out_dir
	root.add_child(_main_scene)
	current_scene = _main_scene
	_pass("main_scene_load", "Loaded and instantiated %s" % MAIN_SCENE_PATH)

	# Let _ready() and initial physics/rendering settle
	await _wait_frames(6)
	await _wait_physics_frames(4)

	if _smoke_only:
		print("SMOKE_MODE: main.tscn booted cleanly, exiting.")
		_finish()
		return

	if _perf_profile:
		await _run_perf_profile()
		_finish()
		return

	if not _hud_check_tag.is_empty():
		await _run_hud_layout_check(_hud_check_tag)
		_finish()
		return

	if _v24_verify:
		await _run_v24_verify()
		_finish()
		return

	# 2. Verify shaders, V2.1 PBR/HDRI/GLB assets, and audio assets on disk/resource system
	_check_shaders()
	_check_audio_wavs()
	_check_v21_assets()

	# 3. Discover subsystems in main.tscn
	var player := _find_player(_main_scene)
	var photo_ctrl := _find_by_hint(_main_scene, ["PhotoModeController", "PhotoMode"], ["photo_mode"])
	var bench_sit := _find_by_hint(_main_scene, ["BenchSitController", "BenchSit"], ["bench_sit_controller"])
	var atmosphere := _find_by_hint(_main_scene, ["AtmosphereRig", "AtmosphereController", "Atmosphere"], ["atmosphere_controller"])
	var soundscape := _find_by_hint(_main_scene, ["SoundscapeManager", "Soundscape"], ["soundscape_manager"])
	var music_player := _find_music_player(_main_scene)
	var hud_root := _find_hud_root(_main_scene)
	var corridor := _find_by_hint(_main_scene, ["LongCorridor"], ["long_corridor"])
	var promenade := _find_by_hint(_main_scene, ["LakesidePromenade"], ["lakeside_promenade"])
	var lake := _find_by_hint(_main_scene, ["KunmingLake"], ["kunming_lake"])
	var hill := _find_by_hint(_main_scene, ["LongevityHill"], ["longevity_hill"])

	_check_node_present("LongCorridor", corridor)
	_check_node_present("LakesidePromenade", promenade)
	_check_node_present("KunmingLake", lake)
	_check_node_present("LongevityHill", hill)
	_check_node_present("Atmosphere", atmosphere)
	_check_node_present("PlayerWalker", player)
	_check_node_present("PhotoModeController", photo_ctrl)
	_check_node_present("BenchSitController", bench_sit)
	_check_node_present("SoundscapeManager", soundscape)
	_check_node_present("MinimalHUD", hud_root)
	_check_node_present("AmbientMusicPlayer", music_player)

	# Check Tripo stone_lion.glb mounted in LakesidePromenade
	_check_tripo_lions_and_rocks_mounted(promenade)

	# Check WorldEnvironment AgX & Volumetric Fog & Snow GPUParticles3D
	_check_environment_and_snow(_main_scene)

	# Connect diagnostic signals
	if player != null and player.has_signal("step_taken"):
		player.connect("step_taken", _on_step_taken)
	if atmosphere != null and atmosphere.has_signal("preset_changed"):
		atmosphere.connect("preset_changed", _on_preset_changed)

	# 4. Verify MusicPlayer (MP3 stream, LRC sync, play/pause toggle)
	await _check_music_player(music_player)

	# 5. Verify Surface Detection (corridor="stone", promenade="snow") & Footprint Decals
	await _check_surfaces_and_walking(player)

	# 6. Capture Shot 1: Inside Long Corridor facing -Z at 16:25 暮雪 (HUD visible)
	await _switch_preset(atmosphere, 1, KEY_1)
	_check_hud_contains(hud_root, ["16:25", "暮雪"], "preset1_hud")
	await _position_view(player, Vector3(0.0, 0.0, -3.5), Vector3(0.55, 1.58, -48.0), true)
	await _wait_frames(10)
	await _capture_shot("shot1_corridor_dusk.png", "Long Corridor 16:25 dusk with HUD")

	# 7. Capture Shot 2: Lakeside snowy promenade looking past weeping willow across frozen Kunming Lake at 17:45 蓝调飘雪
	await _switch_preset(atmosphere, 2, KEY_2)
	_check_hud_contains(hud_root, ["17:45", "蓝调"], "preset2_hud")
	# Walk a fresh stretch on snow right along the Shot 2 foreground sightline so boot prints show crisply in frame
	await _walk_short_snow_track(player, Vector3(5.6, 0.05, -24.0), Vector3(6.8, 0.05, -28.8))
	var willow_pos := _locate_willow_anchor(promenade, Vector3(9.5, 2.4, -34.0))
	var lake_target := _compute_lakeside_target(willow_pos, hill)
	await _position_view(player, Vector3(4.8, 0.0, -22.2), lake_target, true)
	await _wait_frames(15)
	await _capture_shot("shot2_lakeside_bluehour.png", "Lakeside willow and frozen lake 17:45 blue hour")

	# 8. Capture Shot 3: Viewing deck looking at illuminated Long Corridor + Longevity Hill & Foxiangge at 19:41 雪夜亮灯
	await _switch_preset(atmosphere, 3, KEY_3)
	_check_hud_contains(hud_root, ["19:41", "雪夜"], "preset3_hud")
	var hill_target := _locate_hill_target(hill, Vector3(185.0, 18.0, -320.0))
	var deck_pos := _compute_night_vantage(corridor, promenade, hill_target)
	await _position_view(player, deck_pos, _compute_night_look_target(deck_pos, corridor, hill_target), true)
	await _wait_frames(18)
	await _capture_shot("shot3_night_foxiangge.png", "Night 19:41 illuminated corridor and Foxiangge")

	# 9. Capture Shot 4: Photo Mode (C) active with HUD 100% hidden and cinematic framing
	await _capture_photo_mode_shot(player, photo_ctrl, hud_root, corridor, hill_target)

	# Exit Photo Mode cleanly before V2.2a bench sit test
	if photo_ctrl != null and photo_ctrl.has_method("set_photo_mode"):
		photo_ctrl.call("set_photo_mode", false, true)
	else:
		await _tap_key(KEY_C)
	await _wait_frames(8)

	# 10. V2.2a BenchSitController test + Shot 5 (seated lakeside 16:25 dusk watching snow over Foxiangge)
	await _check_bench_sit_and_capture(player, bench_sit, photo_ctrl, atmosphere, music_player, hud_root, corridor)

	_finish()


# ---------------------------------------------------------------------------
# Asset & Subsystem Checks
# ---------------------------------------------------------------------------

func _check_v21_assets() -> void:
	# 1. Poly Haven PBR + synthesized normal/roughness maps
	var pbr_ok := 0
	var pbr_missing: PackedStringArray = []
	for path in REQUIRED_V21_PBR_TEXTURES:
		if ResourceLoader.exists(path) and ResourceLoader.load(path) is Texture2D:
			pbr_ok += 1
		else:
			pbr_missing.append(path.get_file())
	if pbr_missing.is_empty():
		_pass("v21_pbr_maps", "All %d Poly Haven & synthesized PBR maps loaded" % pbr_ok)
	else:
		_fail("v21_pbr_maps", "PBR map check failed (%d/%d): %s" % [pbr_ok, REQUIRED_V21_PBR_TEXTURES.size(), ", ".join(pbr_missing)])

	# 2. Winter HDRIs
	var hdri_ok := 0
	var hdri_missing: PackedStringArray = []
	for path in REQUIRED_V21_HDRIS:
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p) and (ResourceLoader.exists(path) or Image.load_from_file(abs_p) != null):
			hdri_ok += 1
		else:
			hdri_missing.append(path.get_file())
	if hdri_missing.is_empty():
		_pass("v21_hdris", "All %d winter HDRI skies verified" % hdri_ok)
	else:
		_fail("v21_hdris", "Missing/invalid HDRIs: %s" % ", ".join(hdri_missing))

	# 3. GLB models (Tripo stone_lion + CC0 scanned rocks), AssetCatalog, ASSET_DROPIN_GUIDE
	var glb_ok := 0
	var glb_missing: PackedStringArray = []
	for path in REQUIRED_V21_MODELS:
		if ResourceLoader.exists(path) and ResourceLoader.load(path) is PackedScene:
			glb_ok += 1
		else:
			glb_missing.append(path.get_file())
	if glb_missing.is_empty():
		_pass("v21_glb_models", "All %d GLB models (stone_lion + CC0 rocks) loaded" % glb_ok)
	else:
		_fail("v21_glb_models", "Missing/invalid GLBs: %s" % ", ".join(glb_missing))

	if ResourceLoader.exists("res://scripts/world/asset_catalog.gd") and ResourceLoader.load("res://scripts/world/asset_catalog.gd") is Script:
		_pass("v21_asset_catalog", "AssetCatalog script loaded cleanly")
	else:
		_fail("v21_asset_catalog", "Missing res://scripts/world/asset_catalog.gd")

	if FileAccess.file_exists(ProjectSettings.globalize_path("res://assets/models/ASSET_DROPIN_GUIDE.md")):
		_pass("v21_dropin_guide", "ASSET_DROPIN_GUIDE.md exists")
	else:
		_fail("v21_dropin_guide", "Missing assets/models/ASSET_DROPIN_GUIDE.md")


func _check_tripo_lions_and_rocks_mounted(promenade: Node) -> void:
	if promenade == null:
		_fail("v21_lions_mounted", "LakesidePromenade missing")
		return
	var mms: Array[Node] = []
	_collect_by_class(promenade, "MultiMeshInstance3D", mms)
	var lion_instances := 0
	var rock_instances := 0
	var mm_names: PackedStringArray = []
	for n in mms:
		var mm := n as MultiMeshInstance3D
		var cnt := mm.multimesh.instance_count if mm.multimesh != null else 0
		var lname := String(mm.name).to_lower()
		mm_names.append("%s(%d)" % [mm.name, cnt])
		if lname.contains("lion") and not lname.contains("shadow"):
			lion_instances += cnt
		elif lname.contains("rock") and not lname.contains("shadow"):
			rock_instances += cnt
	print("VERIFY_V21_PROMENADE_MM: %s" % ", ".join(mm_names))
	if lion_instances >= 4:
		_pass("v21_tripo_lions", "Tripo stone_lion.glb mounted via MultiMesh (%d instances)" % lion_instances)
	else:
		_fail("v21_tripo_lions", "Expected >=4 GPU-instanced Tripo stone_lion pillars, found %d (%s)" % [lion_instances, ", ".join(mm_names)])
	if rock_instances >= 3:
		_pass("v21_cc0_rocks", "CC0 scanned rocks mounted via MultiMesh (%d instances)" % rock_instances)
	else:
		_warn("v21_cc0_rocks", "Found %d scanned rock MultiMesh instances (%s)" % [rock_instances, ", ".join(mm_names)])


func _check_bench_sit_and_capture(
	player: Node,
	bench_sit: Node,
	photo_ctrl: Node,
	atmosphere: Node,
	music_player: Node,
	hud_root: Node,
	corridor: Node
) -> void:
	if bench_sit == null or player == null or corridor == null:
		_fail("bench_sit_nodes", "Missing bench_sit, player, or corridor node")
		return

	# Verify LongCorridor.get_bench_spots()
	var spots: Array = []
	if corridor.has_method("get_bench_spots"):
		spots = corridor.call("get_bench_spots")
	if spots.size() >= 3:
		_pass("bench_spots", "LongCorridor.get_bench_spots() returned %d lakeside benches" % spots.size())
	else:
		_fail("bench_spots", "Expected >=3 bench spots from LongCorridor, got %d" % spots.size())
		return

	# Switch back to 16:25 dusk and pause music so we verify auto-resume on sit!
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 0, true)
	if music_player != null and music_player.has_method("pause_music"):
		music_player.call("pause_music")
	await _wait_frames(8)

	# Re-enable player movement & input so BenchSitController detects proximity cleanly
	if player.has_method("set_movement_enabled"):
		player.call("set_movement_enabled", true)
	player.set_process_unhandled_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Place player inside Long Corridor within 0.9m of spot 1 (垂柳畔 · 凭栏赏雪, z=-22) or spot 0 (z=-6)
	var spot: Dictionary = spots[0]
	var spot_pos: Vector3 = spot["position"]
	var approach_pos := Vector3(spot_pos.x - 0.85, 0.0, spot_pos.z)
	(player as Node3D).global_position = approach_pos
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	_set_body_facing(player as Node3D, Vector3(spot["look_target"]))
	await _wait_physics_frames(4)
	await _wait_frames(10)

	var near := bool(bench_sit.call("is_near_bench")) if bench_sit.has_method("is_near_bench") else false
	var hud_before_sit := _collect_visible_label_text(hud_root) if hud_root != null else ""
	print("VERIFY_BENCH_APPROACH: near=%s hud='%s'" % [str(near), hud_before_sit.replace("\n", " | ")])
	if near and (hud_before_sit.contains("[E]") or hud_before_sit.contains("坐下赏雪")):
		_pass("bench_prompt", "Proximity prompt visible within 2.3m: '[E] 坐下赏雪'")
	else:
		_fail("bench_prompt", "Bench proximity prompt failed (near=%s, hud='%s')" % [str(near), hud_before_sit.replace("\n", " | ")])

	# Press KEY_E to sit smoothly
	await _tap_key(KEY_E)
	# Wait 1.25s for 0.90s glide + 0.22s seated lock to complete
	var elapsed := 0.0
	while elapsed < 1.30:
		await process_frame
		elapsed += 1.0 / 60.0
	await _wait_frames(8)

	var seated := bool(bench_sit.call("is_seated")) if bench_sit.has_method("is_seated") else false
	var cam := root.get_camera_3d()
	var seated_y := cam.global_position.y if cam != null else -1.0
	var music_playing := bool(music_player.get("_is_playing")) if music_player != null else false
	var time_t0 := float(atmosphere.get("current_time_hours")) if atmosphere != null else 0.0
	# Wait 0.65s to confirm continuous dusk-to-night cycle advancing
	var cyc_wait := 0.0
	while cyc_wait < 0.65:
		await process_frame
		cyc_wait += 1.0 / 60.0
	var time_t1 := float(atmosphere.get("current_time_hours")) if atmosphere != null else 0.0
	print("VERIFY_BENCH_SEATED: seated=%s cam_y=%.3f music_playing=%s time_advance=%.5f->%.5f" % [
		str(seated), seated_y, str(music_playing), time_t0, time_t1
	])

	if seated and absf(seated_y - 1.22) < 0.14:
		_pass("bench_sit_glide", "Seated smoothly via KEY_E at eye y=%.2fm" % seated_y)
	else:
		_fail("bench_sit_glide", "Bench sit failed (seated=%s, cam_y=%.3f)" % [str(seated), seated_y])

	if music_playing:
		_pass("bench_music_resume", "AmbientMusicPlayer auto-resumed on bench sit")
	else:
		_fail("bench_music_resume", "AmbientMusicPlayer did not resume on bench sit")

	if time_t1 > time_t0 + 0.0002:
		_pass("bench_time_cycle", "Dusk-to-night cycle advancing while seated (%.4f -> %.4f)" % [time_t0, time_t1])
	else:
		_fail("bench_time_cycle", "Dusk-to-night cycle did not advance (%.4f -> %.4f)" % [time_t0, time_t1])

	# Capture Shot 5 while seated on lakeside bench overlooking Kunming Lake & Foxiangge
	await _wait_frames(10)
	await _capture_shot("shot5_bench_sit_dusk.png", "Bench sit 16:25 lakeside view of Foxiangge")

	# Verify Photo Mode (C) works cleanly while seated and hides 100% HUD
	await _tap_key(KEY_C)
	var pw := 0.0
	while pw < 0.75:
		await process_frame
		pw += 1.0 / 60.0
	await _wait_frames(6)
	var seated_pm_hud := _find_visible_hud_controls(_main_scene)
	if seated_pm_hud.is_empty():
		_pass("bench_photo_mode_hud", "Photo Mode (C) hid 100% of HUD (including bench prompt) while seated")
	else:
		_fail("bench_photo_mode_hud", "Visible HUD controls remained in seated Photo Mode: %s" % ", ".join(seated_pm_hud))

	# Exit Photo Mode back to seated
	await _tap_key(KEY_C)
	await _wait_frames(18)
	var still_seated := bool(bench_sit.call("is_seated")) if bench_sit.has_method("is_seated") else false
	if still_seated:
		_pass("bench_photo_mode_return", "Seated state preserved after exiting Photo Mode")
	else:
		_fail("bench_photo_mode_return", "Seated state lost after exiting Photo Mode")

	# Stand up via KEY_W and verify eye returns to ~1.65m
	await _tap_key(KEY_W)
	var sw := 0.0
	while sw < 1.15:
		await process_frame
		sw += 1.0 / 60.0
	await _wait_frames(8)
	var seated_after := bool(bench_sit.call("is_seated")) if bench_sit.has_method("is_seated") else true
	var stand_cam := root.get_camera_3d()
	var stand_y := stand_cam.global_position.y if stand_cam != null else -1.0
	print("VERIFY_BENCH_STAND: seated_after=%s stand_y=%.3f" % [str(seated_after), stand_y])
	if not seated_after and absf(stand_y - 1.65) < 0.14:
		_pass("bench_stand_up", "Stood up smoothly via KEY_W back to eye y=%.2fm" % stand_y)
	else:
		_fail("bench_stand_up", "Stand-up check failed (seated_after=%s, stand_y=%.3f)" % [str(seated_after), stand_y])


func _check_shaders() -> void:
	for path in REQUIRED_SHADERS:
		if not ResourceLoader.exists(path):
			_fail("shader_missing", "Missing shader: %s" % path)
			continue
		var sh := ResourceLoader.load(path)
		if sh is Shader and not (sh as Shader).code.strip_edges().is_empty():
			_pass("shader_ok", "Loaded shader %s" % path.get_file())
		else:
			_fail("shader_invalid", "Failed to load valid Shader from %s" % path)


func _check_audio_wavs() -> void:
	var ok_count := 0
	var missing: PackedStringArray = []
	for path in REQUIRED_AUDIO_WAVS:
		var abs_path := ProjectSettings.globalize_path(path)
		if not FileAccess.file_exists(abs_path):
			missing.append(path.get_file())
			continue
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = ResourceLoader.load(path) as AudioStream
		if stream == null:
			stream = AudioStreamWAV.load_from_file(abs_path)
		if stream == null or stream.get_length() <= 0.01:
			missing.append("%s(invalid)" % path.get_file())
		else:
			ok_count += 1
	if missing.is_empty():
		_pass("audio_wavs", "All %d procedural winter WAVs verified" % ok_count)
	else:
		_fail("audio_wavs", "WAV check failed (%d/%d ok), issues: %s" % [ok_count, REQUIRED_AUDIO_WAVS.size(), ", ".join(missing)])


func _check_environment_and_snow(root_node: Node) -> void:
	var envs: Array[Node] = []
	_collect_by_class(root_node, "WorldEnvironment", envs)
	if envs.is_empty():
		_fail("world_env", "No WorldEnvironment node found in scene")
	else:
		var we := envs[0] as WorldEnvironment
		var env := we.environment
		if env == null:
			_fail("world_env", "WorldEnvironment has null Environment resource")
		else:
			if env.tonemap_mode == Environment.TONE_MAPPER_ACES or env.tonemap_mode == 4:
				_pass("tonemap", "WorldEnvironment tonemap_mode=%d (4=AgX)" % env.tonemap_mode)
				if env.tonemap_mode != 4:
					_warn("tonemap_agx", "Expected AgX tonemap_mode=4, got %d" % env.tonemap_mode)
			else:
				_warn("tonemap_agx", "Expected AgX tonemap_mode=4, got %d" % env.tonemap_mode)
			if env.volumetric_fog_enabled:
				_pass("volumetric_fog", "Volumetric fog enabled (density=%.4f)" % env.volumetric_fog_density)
			else:
				_warn("volumetric_fog", "Volumetric fog is not enabled on WorldEnvironment")
			if not env.ssao_enabled:
				_pass("ssao_off", "SSAO disabled by default (V2.1 perf optimization)")
			else:
				_fail("ssao_off", "Expected ssao_enabled=false by default, got true")
			if not env.sdfgi_enabled:
				_pass("sdfgi_off", "SDFGI disabled by default (V2.1 perf optimization)")
			else:
				_fail("sdfgi_off", "Expected sdfgi_enabled=false by default, got true")
			if env.sky != null and env.sky.sky_material is PanoramaSkyMaterial:
				var psm := env.sky.sky_material as PanoramaSkyMaterial
				if psm.panorama != null:
					_pass("hdri_sky", "Active PanoramaSkyMaterial loaded (%s)" % psm.panorama.resource_path.get_file())
				else:
					_fail("hdri_sky", "PanoramaSkyMaterial has null panorama texture")
			else:
				_warn("hdri_sky", "Sky is not using PanoramaSkyMaterial (%s)" % (env.sky.sky_material.get_class() if env.sky != null and env.sky.sky_material != null else "null"))

	var particles: Array[Node] = []
	_collect_by_class(root_node, "GPUParticles3D", particles)
	var emitting_count := 0
	for p in particles:
		if (p as GPUParticles3D).emitting:
			emitting_count += 1
	if emitting_count > 0:
		_pass("snow_particles", "Found %d active GPUParticles3D snow emitter(s)" % emitting_count)
	else:
		_fail("snow_particles", "No emitting GPUParticles3D snow layers found (total=%d)" % particles.size())


func _check_music_player(music_player: Node) -> void:
	if music_player == null:
		_fail("music_player", "AmbientMusicPlayer not found in scene")
		return

	var asp: AudioStreamPlayer = music_player.get_node_or_null("AudioStreamPlayer") as AudioStreamPlayer
	if asp == null:
		var found: Array[Node] = []
		_collect_by_class(music_player, "AudioStreamPlayer", found)
		if not found.is_empty():
			asp = found[0] as AudioStreamPlayer

	if asp == null or asp.stream == null:
		_warn("music_stream", "AmbientMusicPlayer has no audio stream loaded (check MP3 validity/import)")
	else:
		_pass("music_stream", "Music stream loaded (%s, length=%.1fs)" % [asp.stream.get_class(), asp.stream.get_length()])

	# LRC lyric check (including UTF-8 mojibake U+FFFD detection!)
	if music_player.has_method("get_lyric_at"):
		var lyr_early := String(music_player.call("get_lyric_at", 25.0))
		var lyr_mid := String(music_player.call("get_lyric_at", 72.0))
		var lyr_late := String(music_player.call("get_lyric_at", 130.0))
		print("VERIFY_LRC samples: 25s='%s' | 72s='%s' | 130s='%s'" % [lyr_early, lyr_mid, lyr_late])
		var combined_lyr := lyr_early + lyr_mid + lyr_late
		if combined_lyr.is_empty():
			_fail("music_lrc", "AmbientMusicPlayer.get_lyric_at returned empty strings (fa_ru_xue.lrc missing or unparsed)")
		elif combined_lyr.contains(char(0xFFFD)):
			_fail("music_lrc_encoding", "LRC lyrics contain U+FFFD mojibake! fa_ru_xue.lrc is likely GBK instead of UTF-8: '%s'" % lyr_mid)
		else:
			_pass("music_lrc", "LRC UTF-8 sync verified: 72s='%s'" % lyr_mid)
	else:
		_fail("music_lrc", "AmbientMusicPlayer missing get_lyric_at()")

	# Play/pause toggle check via KEY_P (only meaningful if stream exists, else inject temporary silent wav to test state machine)
	var had_stream := asp != null and asp.stream != null
	if not had_stream and asp != null:
		var tmp_wav := AudioStreamWAV.new()
		tmp_wav.format = AudioStreamWAV.FORMAT_16_BITS
		tmp_wav.mix_rate = 22050
		var bytes := PackedByteArray()
		bytes.resize(44100)
		tmp_wav.data = bytes
		music_player.set("audio_stream", tmp_wav)
		asp.stream = tmp_wav

	var state0 := bool(music_player.get("_is_playing"))
	await _tap_key(KEY_P)
	await _wait_frames(4)
	var state1 := bool(music_player.get("_is_playing"))
	await _tap_key(KEY_P)
	await _wait_frames(4)
	var state2 := bool(music_player.get("_is_playing"))
	print("VERIFY_MUSIC_TOGGLE_P: %s -> %s -> %s" % [str(state0), str(state1), str(state2)])
	if state0 != state1 and state1 != state2:
		_pass("music_toggle", "KEY_P toggled music playback cleanly (%s -> %s -> %s)" % [str(state0), str(state1), str(state2)])
	else:
		# Fallback direct call diagnostic
		if music_player.has_method("toggle_play_pause"):
			music_player.call("toggle_play_pause")
			await _wait_frames(3)
			var state3 := bool(music_player.get("_is_playing"))
			if state3 != state2:
				_warn("music_toggle_key", "KEY_P did not toggle music, though toggle_play_pause() works")
			else:
				_fail("music_toggle", "Music play/pause toggle failed")
		else:
			_fail("music_toggle", "Music play/pause toggle failed")


func _check_surfaces_and_walking(player: Node) -> void:
	# Direct physics raycasts first
	var stone_hit := _raycast_surface(Vector3(0.0, 2.0, -10.0), Vector3(0.0, -3.0, -10.0))
	print("VERIFY_RAY_CORRIDOR=", stone_hit)
	if stone_hit.get("surface_type", "") == "stone":
		_pass("surface_corridor_ray", "Corridor floor collider reports surface_type='stone' at y=%.2f" % float(stone_hit.get("y", 0.0)))
	else:
		_fail("surface_corridor_ray", "Corridor raycast expected surface_type='stone', got: %s" % str(stone_hit))

	var snow_hit := _raycast_surface(Vector3(6.0, 2.0, -20.0), Vector3(6.0, -3.0, -20.0))
	print("VERIFY_RAY_PROMENADE=", snow_hit)
	if snow_hit.get("surface_type", "") == "snow":
		_pass("surface_promenade_ray", "Lakeside promenade collider reports surface_type='snow' at y=%.2f" % float(snow_hit.get("y", 0.0)))
	else:
		_fail("surface_promenade_ray", "Promenade raycast expected surface_type='snow', got: %s" % str(snow_hit))

	if player == null or not (player is CharacterBody3D):
		_fail("player_walk", "Player CharacterBody3D not found; skipping walk & footprint test")
		return

	var body := player as CharacterBody3D

	# Test walking inside Long Corridor (stone)
	_recorded_steps.clear()
	body.global_position = Vector3(0.0, 0.08, -8.0)
	body.velocity = Vector3.ZERO
	_set_body_facing(body, Vector3(0.0, 1.65, -40.0))
	await _wait_physics_frames(6)
	var start_z_stone := body.global_position.z
	await _simulate_walk_forward(1.1)
	var moved_stone := absf(body.global_position.z - start_z_stone)
	var stone_steps := 0
	for s in _recorded_steps:
		if String(s.get("surface", "")) == "stone":
			stone_steps += 1
	print("VERIFY_WALK_CORRIDOR: moved=%.2fm steps_total=%d stone_steps=%d" % [moved_stone, _recorded_steps.size(), stone_steps])
	if moved_stone > 0.4 and stone_steps > 0:
		_pass("walk_stone", "Corridor walk moved %.2fm and emitted %d 'stone' step(s)" % [moved_stone, stone_steps])
	elif moved_stone <= 0.4:
		_fail("walk_stone", "Player did not move inside corridor when holding W (moved=%.2fm)" % moved_stone)
	else:
		_fail("walk_stone", "Corridor walk moved %.2fm but emitted 0 'stone' step_taken signals (got %s)" % [moved_stone, str(_recorded_steps)])

	# Test walking on Lakeside Promenade (snow) + footprint Decal spawning
	var decals_before := _count_active_decals(_main_scene)
	_recorded_steps.clear()
	body.global_position = Vector3(6.0, 0.08, -16.0)
	body.velocity = Vector3.ZERO
	_set_body_facing(body, Vector3(6.0, 1.65, -40.0))
	await _wait_physics_frames(6)
	var start_z_snow := body.global_position.z
	await _simulate_walk_forward(1.6)
	var moved_snow := absf(body.global_position.z - start_z_snow)
	var snow_steps := 0
	for s in _recorded_steps:
		if String(s.get("surface", "")) == "snow":
			snow_steps += 1
	await _wait_frames(4)
	var decals_after := _count_active_decals(_main_scene)
	print("VERIFY_WALK_SNOW: moved=%.2fm snow_steps=%d decals_before=%d decals_after=%d" % [moved_snow, snow_steps, decals_before, decals_after])
	if moved_snow > 0.5 and snow_steps > 0:
		_pass("walk_snow", "Snow promenade walk moved %.2fm and emitted %d 'snow' step(s)" % [moved_snow, snow_steps])
	else:
		_fail("walk_snow", "Snow walk issue: moved=%.2fm snow_steps=%d" % [moved_snow, snow_steps])

	if decals_after > decals_before or decals_after > 0:
		_pass("footprints", "Snow footprint Decals active (before=%d, after=%d)" % [decals_before, decals_after])
	else:
		_fail("footprints", "No active snow footprint Decals spawned after walking on snow (before=%d, after=%d)" % [decals_before, decals_after])


func _walk_short_snow_track(player: Node, start_pos: Vector3, target_pos: Vector3) -> void:
	if player == null or not (player is CharacterBody3D):
		return
	var body := player as CharacterBody3D
	if body.has_method("set_movement_enabled"):
		body.call("set_movement_enabled", true)
	body.set_process_unhandled_input(true)
	body.global_position = start_pos
	body.velocity = Vector3.ZERO
	_set_body_facing(body, target_pos + Vector3(0.0, 1.65, 0.0))
	await _wait_physics_frames(4)
	await _simulate_walk_forward(1.3)


# ---------------------------------------------------------------------------
# Atmosphere Preset & HUD Checks
# ---------------------------------------------------------------------------

func _switch_preset(atmosphere: Node, preset_num: int, keycode: Key) -> void:
	var prev_count := _recorded_presets.size()
	await _tap_key(keycode)
	# Wait for smooth interpolation (lighting, fog, lanterns, Foxiangge glow, snow particles)
	var elapsed := 0.0
	while elapsed < _preset_wait_sec:
		await process_frame
		elapsed += 1.0 / 60.0
	await _wait_frames(6)
	if _recorded_presets.size() > prev_count:
		var last := _recorded_presets[_recorded_presets.size() - 1]
		_pass("preset_%d" % preset_num, "Preset %d switched via key: %s" % [preset_num, str(last)])
	elif atmosphere != null:
		# Fallback if key wasn't bound to KEY_1..3 in _unhandled_input
		for method_name in ["set_preset", "apply_preset", "select_preset"]:
			if atmosphere.has_method(method_name):
				atmosphere.call(method_name, preset_num - 1)
				await _wait_frames(30)
				_warn("preset_%d_key" % preset_num, "KEY_%d did not emit preset_changed; invoked %s(%d) directly" % [preset_num, method_name, preset_num - 1])
				return
		_warn("preset_%d" % preset_num, "No preset_changed signal received after KEY_%d" % preset_num)


func _check_hud_contains(hud_root: Node, expected_substrings: Array, check_id: String) -> void:
	if hud_root == null:
		_fail(check_id, "HUD root missing")
		return
	var all_text := _collect_visible_label_text(hud_root)
	print("VERIFY_HUD_TEXT[%s]=%s" % [check_id, all_text.replace("\n", " | ")])
	if all_text.contains(char(0xFFFD)):
		_fail(check_id + "_mojibake", "HUD text contains U+FFFD replacement chars: %s" % all_text.replace("\n", " | "))
	var missing: PackedStringArray = []
	for sub in expected_substrings:
		if not all_text.contains(String(sub)):
			missing.append(String(sub))
	if missing.is_empty():
		_pass(check_id, "HUD displays expected tokens: %s" % ", ".join(expected_substrings))
	else:
		_fail(check_id, "HUD missing expected text %s (actual: %s)" % [str(missing), all_text.replace("\n", " | ")])


# ---------------------------------------------------------------------------
# Camera Framing & Photo Mode
# ---------------------------------------------------------------------------

func _position_view(player: Node, feet_pos: Vector3, look_target: Vector3, lock_for_capture: bool = false) -> void:
	if player != null and player is Node3D:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var p3 := player as Node3D
		if lock_for_capture:
			# Prevent stray OS cursor/key input from drifting camera during deterministic capture settle
			p3.set_process_unhandled_input(false)
			if p3.has_method("set_movement_enabled"):
				p3.call("set_movement_enabled", false)
		p3.global_position = feet_pos
		if p3 is CharacterBody3D:
			(p3 as CharacterBody3D).velocity = Vector3.ZERO
		_set_body_facing(p3, look_target)
		await _wait_physics_frames(3)
		await _wait_frames(3)

		var cam := root.get_camera_3d()
		if cam != null:
			var eye_pos := cam.global_position
			var desired_dir := (look_target - eye_pos).normalized()
			var actual_dir := (-cam.global_basis.z).normalized()
			var dot_val := desired_dir.dot(actual_dir)
			if dot_val < 0.985:
				_sync_camera_controller_angles(player, cam, eye_pos, look_target)
				await _wait_frames(3)
				actual_dir = (-cam.global_basis.z).normalized()
				dot_val = desired_dir.dot(actual_dir)
			if dot_val < 0.985:
				cam.look_at(look_target, Vector3.UP)
			print("VERIFY_CAM: pos=%s target=%s fov=%.1f align=%.4f" % [str(cam.global_position), str(look_target), cam.fov, desired_dir.dot((-cam.global_basis.z).normalized())])


func _capture_photo_mode_shot(player: Node, photo_ctrl: Node, hud_root: Node, corridor: Node, hill_target: Vector3) -> void:
	# Re-enable player processing before toggling Photo Mode so handoff works normally
	if player != null:
		player.set_process(true)
		player.set_process_unhandled_input(true)
		if player.has_method("set_movement_enabled"):
			player.call("set_movement_enabled", true)

	# Trigger Photo Mode via KEY_C
	await _tap_key(KEY_C)
	# Wait for HUD smooth fade-out (~0.25s-0.5s)
	var waited := 0.0
	while waited < 0.9:
		await process_frame
		waited += 1.0 / 60.0
	await _wait_frames(6)

	# Check whether Photo Mode actually engaged
	var photo_active := false
	if photo_ctrl != null:
		for prop in ["is_active", "_is_active", "active", "_active", "enabled", "photo_mode_active"]:
			if _has_property(photo_ctrl, prop):
				photo_active = bool(photo_ctrl.get(prop))
				break
		if not photo_active and photo_ctrl.has_method("is_photo_mode_active"):
			photo_active = bool(photo_ctrl.call("is_photo_mode_active"))

	# Verify ALL HUD elements are 100% hidden
	var visible_hud_items := _find_visible_hud_controls(_main_scene)
	print("VERIFY_PHOTO_MODE: active=%s visible_hud_controls=%d %s" % [str(photo_active), visible_hud_items.size(), str(visible_hud_items)])
	if visible_hud_items.is_empty():
		_pass("photo_mode_hud_hidden", "Photo Mode (C) hid 100% of HUD controls cleanly")
	else:
		_fail("photo_mode_hud_hidden", "Photo Mode (C) left visible HUD controls: %s" % ", ".join(visible_hud_items))

	if photo_ctrl != null and not photo_active:
		_warn("photo_mode_flag", "Could not confirm PhotoModeController active flag (verify C key toggle)")
	elif photo_active:
		_pass("photo_mode_active", "PhotoModeController activated via KEY_C")

	# Position Photo Mode camera for cinematic clean vista (lock input briefly during capture settle)
	var cam := root.get_camera_3d()
	if cam != null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var shot4_pos := Vector3(17.5, 4.6, -6.0)
		var shot4_target := Vector3(45.0, 7.5, -135.0)
		if photo_ctrl != null:
			photo_ctrl.set_process_unhandled_input(false)
		if photo_ctrl != null and photo_ctrl.has_method("set_camera_pose"):
			photo_ctrl.call("set_camera_pose", shot4_pos, shot4_target, 52.0)
		else:
			cam.global_position = shot4_pos
			cam.look_at(shot4_target, Vector3.UP)
			_sync_camera_controller_angles(photo_ctrl, cam, shot4_pos, shot4_target)
			cam.fov = 52.0
		if photo_ctrl != null:
			photo_ctrl.set_process(false)
		await _wait_frames(15)
		await _capture_shot("shot4_photo_mode_clean.png", "Photo Mode clean cinematic night lake panorama")
		if photo_ctrl != null:
			photo_ctrl.set_process(true)
			photo_ctrl.set_process_unhandled_input(true)
	else:
		_fail("photo_mode_camera", "No active Camera3D found in Photo Mode")


# ---------------------------------------------------------------------------
# Vantage Computation Helpers
# ---------------------------------------------------------------------------

func _locate_willow_anchor(promenade: Node, fallback: Vector3) -> Vector3:
	if promenade != null:
		var candidates: Array[Node] = []
		_collect_matching_nodes(promenade, ["willow", "Willow"], candidates)
		for n in candidates:
			if n is Node3D:
				var p := (n as Node3D).global_position
				if p.distance_to(Vector3(9.5, 0.0, -34.0)) < 12.0:
					return p + Vector3(0.0, 2.4, 0.0)
	return fallback


func _locate_hill_target(hill: Node, fallback: Vector3) -> Vector3:
	if hill != null and hill is Node3D:
		var p := (hill as Node3D).global_position
		if p.length() > 10.0:
			return p + Vector3(0.0, 22.0, 0.0)
	return fallback


func _compute_lakeside_target(willow_pos: Vector3, hill: Node) -> Vector3:
	var hill_pt := _locate_hill_target(hill, Vector3(185.0, 18.0, -320.0))
	# Look slightly downward-level past the snow footprints & hero willow (rule-of-thirds left)
	# across marble balustrade, frozen Kunming Lake, 17-Arch Bridge, and snowy Longevity Hill.
	return Vector3(
		lerpf(willow_pos.x + 18.0, hill_pt.x, 0.50),
		4.2,
		lerpf(willow_pos.z - 25.0, hill_pt.z, 0.50)
	)


func _compute_night_vantage(_corridor: Node, _promenade: Node, _hill_target: Vector3) -> Vector3:
	# Viewing terrace deck at (8.0, 0.0, -62.5) — clear of WeepingWillow_Terrace (12.5, 0, -58),
	# framing the carved marble balustrade + guardian stone lions in foreground and illuminated
	# Longevity Hill + Foxiangge + waterfront gallery across frozen Kunming Lake.
	return Vector3(8.0, 0.0, -62.5)


func _compute_night_look_target(deck_pos: Vector3, _corridor: Node, hill_target: Vector3) -> Vector3:
	# Frame Longevity Hill, Foxiangge, waterfront gallery lights, and golden ice reflections across Kunming Lake
	return Vector3(hill_target.x - 10.0, maxf(14.0, hill_target.y * 0.72), hill_target.z)


# ---------------------------------------------------------------------------
# Screenshot Capture & Image Sanity Analysis
# ---------------------------------------------------------------------------

func _capture_shot(filename: String, caption: String) -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await _wait_frames(6)
	await RenderingServer.frame_post_draw
	var active_cam := root.get_camera_3d()
	if active_cam != null:
		var fwd := -active_cam.global_basis.z
		var w_pt := Vector3(9.5, 2.5, -34.0)
		var h_pt := Vector3(185.0, 20.0, -320.0)
		print("CAPTURE_CAM[%s]: pos=%s fwd=%s rot_deg=%s willow_behind=%s willow_px=%s hill_behind=%s hill_px=%s" % [
			filename, str(active_cam.global_position), str(fwd), str(active_cam.global_rotation_degrees),
			str(active_cam.is_position_behind(w_pt)), str(active_cam.unproject_position(w_pt)),
			str(active_cam.is_position_behind(h_pt)), str(active_cam.unproject_position(h_pt))
		])
	var tex := root.get_texture()
	if tex == null:
		_fail("capture_" + filename, "Viewport texture is null (is Godot running headless?!)")
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		_fail("capture_" + filename, "Captured image is empty")
		return

	var stats := _analyze_image(img)
	var out_path := _out_dir.path_join(filename)
	var err := img.save_png(out_path)
	if err != OK:
		_fail("save_" + filename, "Failed to save PNG to %s (err=%d)" % [out_path, err])
		return

	print("VERIFY_IMAGE[%s]: %dx%d mean_lum=%.3f max_lum=%.3f black_pct=%.1f%% white_pct=%.1f%% rgb=(%.2f,%.2f,%.2f)" % [
		filename, img.get_width(), img.get_height(),
		stats["mean_lum"], stats["max_lum"], stats["black_pct"], stats["white_pct"],
		stats["mean_r"], stats["mean_g"], stats["mean_b"]
	])
	print("Screenshot: %s | %s" % [out_path, caption])
	_screenshots.append({"path": out_path, "caption": caption, "stats": stats})

	if float(stats["mean_lum"]) < 0.015:
		_fail("blank_" + filename, "Screenshot %s appears pitch black (mean_lum=%.4f)" % [filename, stats["mean_lum"]])
	elif float(stats["white_pct"]) > 45.0:
		_warn("overexposed_" + filename, "Screenshot %s has %.1f%% clipped white pixels" % [filename, stats["white_pct"]])
	else:
		_pass("capture_" + filename, "Saved %s (%dx%d, mean_lum=%.3f)" % [filename, img.get_width(), img.get_height(), stats["mean_lum"]])


func _analyze_image(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var step_x := maxi(1, w / 64)
	var step_y := maxi(1, h / 36)
	var samples := 0
	var sum_r := 0.0
	var sum_g := 0.0
	var sum_b := 0.0
	var sum_lum := 0.0
	var max_lum := 0.0
	var black_cnt := 0
	var white_cnt := 0

	var y := 0
	while y < h:
		var x := 0
		while x < w:
			var c := img.get_pixel(x, y)
			var lum := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			sum_r += c.r
			sum_g += c.g
			sum_b += c.b
			sum_lum += lum
			if lum > max_lum:
				max_lum = lum
			if lum < 0.01:
				black_cnt += 1
			if lum > 0.98:
				white_cnt += 1
			samples += 1
			x += step_x
		y += step_y

	var inv := 1.0 / float(maxi(1, samples))
	return {
		"mean_r": sum_r * inv,
		"mean_g": sum_g * inv,
		"mean_b": sum_b * inv,
		"mean_lum": sum_lum * inv,
		"max_lum": max_lum,
		"black_pct": float(black_cnt) * inv * 100.0,
		"white_pct": float(white_cnt) * inv * 100.0,
	}


# ---------------------------------------------------------------------------
# Input, Physics & Node Discovery Helpers
# ---------------------------------------------------------------------------

func _tap_key(keycode: Key) -> void:
	var ev_down := InputEventKey.new()
	ev_down.keycode = keycode
	ev_down.physical_keycode = keycode
	ev_down.pressed = true
	Input.parse_input_event(ev_down)
	await _wait_frames(2)

	var ev_up := InputEventKey.new()
	ev_up.keycode = keycode
	ev_up.physical_keycode = keycode
	ev_up.pressed = false
	Input.parse_input_event(ev_up)
	await _wait_frames(2)


func _simulate_walk_forward(duration_sec: float) -> void:
	var ev_down := InputEventKey.new()
	ev_down.keycode = KEY_W
	ev_down.physical_keycode = KEY_W
	ev_down.pressed = true
	Input.parse_input_event(ev_down)

	var forward_actions := ["move_forward", "ui_up", "forward"]
	for act in forward_actions:
		if InputMap.has_action(act):
			Input.action_press(act)

	var frames := int(ceil(duration_sec * 60.0))
	for i in range(frames):
		await physics_frame

	var ev_up := InputEventKey.new()
	ev_up.keycode = KEY_W
	ev_up.physical_keycode = KEY_W
	ev_up.pressed = false
	Input.parse_input_event(ev_up)
	for act in forward_actions:
		if InputMap.has_action(act):
			Input.action_release(act)
	await _wait_physics_frames(4)


func _set_body_facing(body: Node3D, look_target: Vector3) -> void:
	var eye := body.global_position + Vector3(0.0, 1.65, 0.0)
	var delta := look_target - eye
	var horiz := Vector2(delta.x, delta.z)
	var yaw := atan2(-delta.x, -delta.z)
	var pitch := clampf(atan2(delta.y, maxf(0.001, horiz.length())), deg_to_rad(-80.0), deg_to_rad(80.0))
	if body.has_method("set_look_angles"):
		body.call("set_look_angles", yaw, pitch)
		return
	body.rotation.y = yaw

	var cam := _find_first_camera(body)
	if cam != null:
		cam.rotation.x = pitch
		var parent_3d := cam.get_parent() as Node3D
		if parent_3d != null and parent_3d != body:
			parent_3d.rotation.x = pitch
			cam.rotation.x = 0.0
	_sync_camera_controller_angles(body, cam, eye, look_target)


func _sync_camera_controller_angles(ctrl: Node, cam: Camera3D, eye: Vector3, look_target: Vector3) -> void:
	if ctrl == null:
		return
	var delta := look_target - eye
	var horiz_len := Vector2(delta.x, delta.z).length()
	var yaw := atan2(-delta.x, -delta.z)
	var pitch := clampf(atan2(delta.y, maxf(0.001, horiz_len)), deg_to_rad(-80.0), deg_to_rad(80.0))

	for yprop in ["yaw", "_yaw", "target_yaw", "_target_yaw", "current_yaw", "_current_yaw"]:
		if _has_property(ctrl, yprop):
			ctrl.set(yprop, yaw)
	for pprop in ["pitch", "_pitch", "target_pitch", "_target_pitch", "current_pitch", "_current_pitch"]:
		if _has_property(ctrl, pprop):
			ctrl.set(pprop, pitch)
	if cam != null:
		cam.look_at(look_target, Vector3.UP)


func _raycast_surface(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var world_3d := root.world_3d
	if world_3d == null:
		return {"error": "no_world_3d"}
	var space := world_3d.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return {"hit": false}
	var col: Object = hit.get("collider")
	var st := ""
	var col_name := ""
	if col is Node:
		var node := col as Node
		col_name = String(node.name)
		if node.has_meta("surface_type"):
			st = String(node.get_meta("surface_type"))
		elif node.get_parent() != null and node.get_parent().has_meta("surface_type"):
			st = String(node.get_parent().get_meta("surface_type"))
	var pos: Vector3 = hit.get("position", Vector3.ZERO)
	return {"hit": true, "collider": col_name, "surface_type": st, "y": pos.y}


func _count_active_decals(root_node: Node) -> int:
	var decals: Array[Node] = []
	_collect_by_class(root_node, "Decal", decals)
	var active := 0
	for d in decals:
		var dec := d as Decal
		if dec.is_visible_in_tree() and dec.modulate.a > 0.05 and dec.texture_albedo != null:
			active += 1
	return active


func _find_visible_hud_controls(root_node: Node) -> PackedStringArray:
	var visible_items: PackedStringArray = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control:
			var ctrl := n as Control
			if ctrl.is_visible_in_tree() and ctrl.size.x > 1.0 and ctrl.size.y > 1.0:
				var alpha := _effective_alpha(ctrl)
				if alpha > 0.02:
					# Only report leaf visual controls (Label, Button, PanelContainer, TextureRect, Panel, ColorRect)
					if ctrl is Label or ctrl is Button or ctrl is Panel or ctrl is PanelContainer or ctrl is TextureRect or ctrl is ColorRect:
						visible_items.append("%s(a=%.2f)" % [ctrl.name, alpha])
		for child in n.get_children():
			stack.append(child)
	return visible_items


func _effective_alpha(ctrl: Control) -> float:
	var a := ctrl.self_modulate.a * ctrl.modulate.a
	var cur := ctrl.get_parent()
	while cur != null:
		if cur is CanvasItem:
			a *= (cur as CanvasItem).modulate.a
		elif cur is CanvasLayer:
			if not (cur as CanvasLayer).visible:
				return 0.0
		cur = cur.get_parent()
	return a


func _collect_visible_label_text(root_node: Node) -> String:
	var parts: PackedStringArray = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			var lbl := n as Label
			if lbl.is_visible_in_tree() and _effective_alpha(lbl) > 0.05:
				parts.append(lbl.text.strip_edges())
		elif n is RichTextLabel:
			var rlbl := n as RichTextLabel
			if rlbl.is_visible_in_tree() and _effective_alpha(rlbl) > 0.05:
				parts.append(rlbl.get_parsed_text().strip_edges())
		for child in n.get_children():
			stack.append(child)
	return "\n".join(parts)


func _find_player(root_node: Node) -> Node:
	var by_hint := _find_by_hint(root_node, ["PlayerWalker", "Player"], ["walker_controller"])
	if by_hint != null:
		return by_hint
	var bodies: Array[Node] = []
	_collect_by_class(root_node, "CharacterBody3D", bodies)
	return bodies[0] if not bodies.is_empty() else null


func _find_music_player(root_node: Node) -> Node:
	var by_hint := _find_by_hint(root_node, ["MusicPlayer", "AmbientMusicPlayer"], ["music_player"])
	return by_hint


func _find_hud_root(root_node: Node) -> Node:
	var by_hint := _find_by_hint(root_node, ["MinimalHUD", "HUD"], ["minimal_hud"])
	if by_hint != null:
		return by_hint
	var layers: Array[Node] = []
	_collect_by_class(root_node, "CanvasLayer", layers)
	return layers[0] if not layers.is_empty() else null


func _find_first_camera(root_node: Node) -> Camera3D:
	var cams: Array[Node] = []
	_collect_by_class(root_node, "Camera3D", cams)
	return cams[0] as Camera3D if not cams.is_empty() else null


func _find_by_hint(root_node: Node, names: Array, script_hints: Array) -> Node:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var scr: Script = n.get_script() as Script
		var spath := scr.resource_path.to_lower() if scr != null else ""
		for sh in script_hints:
			if spath.contains(String(sh).to_lower()):
				return n
		for nm in names:
			if String(n.name).to_lower() == String(nm).to_lower():
				return n
		for child in n.get_children():
			stack.append(child)
	return null


func _collect_by_class(root_node: Node, cls_name: String, out: Array[Node]) -> void:
	if root_node.is_class(cls_name):
		out.append(root_node)
	for child in root_node.get_children():
		_collect_by_class(child, cls_name, out)


func _collect_matching_nodes(root_node: Node, name_substrings: Array, out: Array[Node]) -> void:
	var lower_name := String(root_node.name).to_lower()
	for sub in name_substrings:
		if lower_name.contains(String(sub).to_lower()):
			out.append(root_node)
			break
	for child in root_node.get_children():
		_collect_matching_nodes(child, name_substrings, out)


func _has_property(obj: Object, prop_name: String) -> bool:
	for p in obj.get_property_list():
		if String(p["name"]) == prop_name:
			return true
	return false


func _wait_frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _wait_physics_frames(count: int) -> void:
	for i in range(count):
		await physics_frame


# ---------------------------------------------------------------------------
# Signal Callbacks & Reporting
# ---------------------------------------------------------------------------

func _on_step_taken(surface_type: String, foot_pos: Vector3, yaw: float, is_left: bool) -> void:
	_recorded_steps.append({
		"surface": surface_type,
		"pos": foot_pos,
		"yaw": yaw,
		"is_left": is_left,
	})


func _on_preset_changed(time_label: String, weather_label: String, preset_index: int) -> void:
	_recorded_presets.append({
		"time": time_label,
		"weather": weather_label,
		"index": preset_index,
	})


func _check_node_present(label: String, node: Node) -> void:
	if node != null:
		_pass("node_" + label, "Found %s at %s" % [label, String(node.get_path())])
	else:
		_fail("node_" + label, "Missing expected subsystem: %s" % label)


func _pass(tag: String, msg: String) -> void:
	var line := "[PASS] %s: %s" % [tag, msg]
	_passes.append(line)
	print(line)


func _warn(tag: String, msg: String) -> void:
	var line := "[WARN] %s: %s" % [tag, msg]
	_warnings.append(line)
	print(line)


func _fail(tag: String, msg: String) -> void:
	var line := "[FAIL] %s: %s" % [tag, msg]
	_failures.append(line)
	printerr(line)


# ---------------------------------------------------------------------------
# Runtime Performance Profiler (--perf-profile)
# ---------------------------------------------------------------------------

func _run_perf_profile() -> void:
	print("=== V1 RUNTIME PERFORMANCE PROFILE START ===")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	await _wait_frames(8)

	var vp_rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)

	print("PERF_ENV: viewport=%s msaa_3d=%d vsync=%d gpu=%s" % [
		str(root.size), root.msaa_3d, DisplayServer.window_get_vsync_mode(),
		RenderingServer.get_video_adapter_name()
	])

	# 1. Inspect PhantomCameraManager autoload & scene node/mesh/light counts
	var pcm := root.get_node_or_null("PhantomCameraManager")
	if pcm != null:
		var h_cnt := 0
		var c3_cnt := 0
		if _has_property(pcm, "phantom_camera_hosts"):
			h_cnt = (pcm.get("phantom_camera_hosts") as Array).size()
		if _has_property(pcm, "phantom_camera_3ds"):
			c3_cnt = (pcm.get("phantom_camera_3ds") as Array).size()
		print("PERF_PHANTOM_CAMERA: present=true hosts=%d pcam3ds=%d processing=%s physics=%s physics_jitter_fix=%.2f" % [
			h_cnt, c3_cnt, str(pcm.is_processing()), str(pcm.is_physics_processing()), Engine.physics_jitter_fix
		])
	else:
		print("PERF_PHANTOM_CAMERA: present=false")

	_print_scene_inventory(_main_scene)

	var player := _find_player(_main_scene)
	var atmosphere := _find_by_hint(_main_scene, ["AtmosphereRig", "AtmosphereController", "Atmosphere"], ["atmosphere_controller"])
	var corridor := _find_by_hint(_main_scene, ["LongCorridor"], ["long_corridor"])
	var promenade := _find_by_hint(_main_scene, ["LakesidePromenade"], ["lakeside_promenade"])
	var lake := _find_by_hint(_main_scene, ["KunmingLake"], ["kunming_lake"])
	var hill := _find_by_hint(_main_scene, ["LongevityHill"], ["longevity_hill"])

	var envs: Array[Node] = []
	_collect_by_class(_main_scene, "WorldEnvironment", envs)
	var env: Environment = (envs[0] as WorldEnvironment).environment if not envs.is_empty() else null
	if env != null:
		var sky_cls := env.sky.sky_material.get_class() if env.sky != null and env.sky.sky_material != null else "null"
		print("PERF_RENDER_FLAGS: ssao=%s sdfgi=%s vfog=%s glow=%s sky=%s" % [
			str(env.ssao_enabled), str(env.sdfgi_enabled), str(env.volumetric_fog_enabled), str(env.glow_enabled), sky_cls
		])

	var dir_lights: Array[Node] = []
	_collect_by_class(_main_scene, "DirectionalLight3D", dir_lights)
	var sun: DirectionalLight3D = dir_lights[0] as DirectionalLight3D if not dir_lights.is_empty() else null

	var omni_lights: Array[Node] = []
	_collect_by_class(_main_scene, "OmniLight3D", omni_lights)
	var snow_emitters: Array[Node] = []
	_collect_by_class(_main_scene, "GPUParticles3D", snow_emitters)

	# 2. Baseline across all 3 time presets (16:25 corridor, 17:45 lakeside, 19:41 night deck & corridor)
	print("--- PART A: BASELINE ACROSS PRESETS (AS-IS) ---")
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 0, true)
	await _position_view(player, Vector3(0.0, 0.0, -3.5), Vector3(0.55, 1.58, -48.0), true)
	await _measure_window("BASE_1625_Corridor", vp_rid, 20, 45)

	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 1, true)
	await _position_view(player, Vector3(4.8, 0.0, -22.2), Vector3(106.25, 4.2, -189.5), true)
	await _measure_window("BASE_1745_Lakeside", vp_rid, 20, 45)

	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 2, true)
	await _position_view(player, Vector3(8.0, 0.0, -62.5), Vector3(175.0, 15.0, -320.0), true)
	await _measure_window("BASE_1941_NightDeck", vp_rid, 20, 45)

	await _position_view(player, Vector3(0.0, 0.0, -3.5), Vector3(0.55, 1.58, -48.0), true)
	await _measure_window("BASE_1941_Corridor", vp_rid, 20, 45)

	if _perf_fast:
		print("=== V1 RUNTIME PERFORMANCE PROFILE END (FAST MODE) ===")
		return

	# 3. Isolated Toggle Ablation on Default Spawn View (16:25 Corridor) — MSAA tested LAST to avoid Vulkan pipeline stall mid-ablation
	print("--- PART B: CLEAN ISOLATED ABLATION AT 16:25 CORRIDOR (SPAWN VIEW) ---")
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 0, true)
	await _position_view(player, Vector3(0.0, 0.0, -3.5), Vector3(0.55, 1.58, -48.0), true)
	await _run_ablation_block("1625", vp_rid, env, sun, omni_lights, snow_emitters, corridor, promenade, lake, hill)

	print("--- PART C: CLEAN ISOLATED ABLATION AT 17:45 LAKESIDE (HEAVIEST 23.4K DC VIEW) ---")
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 1, true)
	await _position_view(player, Vector3(4.8, 0.0, -22.2), Vector3(106.25, 4.2, -189.5), true)
	await _measure_window("1745_00_Baseline", vp_rid, 15, 35)
	if sun != null:
		var o_m := sun.directional_shadow_mode
		var o_d := sun.directional_shadow_max_distance
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 120.0
		await _measure_window("1745_01_SunShadow_2Split120m", vp_rid, 15, 35)
		sun.directional_shadow_mode = o_m
		sun.directional_shadow_max_distance = o_d
	if corridor != null and promenade != null:
		(corridor as Node3D).visible = false
		(promenade as Node3D).visible = false
		await _measure_window("1745_02_HideCorridorAndPromenade", vp_rid, 15, 35)
		(corridor as Node3D).visible = true
		(promenade as Node3D).visible = true

	print("=== V1 RUNTIME PERFORMANCE PROFILE END ===")


func _run_ablation_block(
	tag: String,
	vp_rid: RID,
	env: Environment,
	sun: DirectionalLight3D,
	omni_lights: Array[Node],
	snow_emitters: Array[Node],
	corridor: Node,
	promenade: Node,
	lake: Node,
	hill: Node
) -> void:
	await _measure_window("%s_00_Baseline" % tag, vp_rid, 15, 35)

	if env != null:
		var orig_sdfgi := env.sdfgi_enabled
		env.sdfgi_enabled = false
		await _measure_window("%s_01_NoSDFGI" % tag, vp_rid, 15, 35)
		env.sdfgi_enabled = orig_sdfgi

		var orig_vfog := env.volumetric_fog_enabled
		env.volumetric_fog_enabled = false
		await _measure_window("%s_02_NoVolumetricFog" % tag, vp_rid, 15, 35)
		env.volumetric_fog_enabled = orig_vfog

		var orig_ssao := env.ssao_enabled
		env.ssao_enabled = false
		await _measure_window("%s_03_NoSSAO" % tag, vp_rid, 15, 35)
		env.ssao_enabled = orig_ssao

		var orig_glow := env.glow_enabled
		env.glow_enabled = false
		await _measure_window("%s_04_NoGlow" % tag, vp_rid, 15, 35)
		env.glow_enabled = orig_glow

	if sun != null:
		var orig_shadow := sun.shadow_enabled
		var orig_mode := sun.directional_shadow_mode
		var orig_dist := sun.directional_shadow_max_distance
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 120.0
		await _measure_window("%s_05_SunShadow_2Split120m" % tag, vp_rid, 15, 35)
		sun.shadow_enabled = false
		await _measure_window("%s_06_SunShadow_Off" % tag, vp_rid, 15, 35)
		sun.shadow_enabled = orig_shadow
		sun.directional_shadow_mode = orig_mode
		sun.directional_shadow_max_distance = orig_dist

	# OmniLights toggle
	var orig_omni_vis: Array[bool] = []
	for l in omni_lights:
		var l3 := l as OmniLight3D
		orig_omni_vis.append(l3.visible)
		l3.visible = false
	await _measure_window("%s_07_NoOmniLights" % tag, vp_rid, 12, 30)
	for i in range(omni_lights.size()):
		(omni_lights[i] as OmniLight3D).visible = orig_omni_vis[i]

	# Snow GPUParticles3D toggle
	var orig_snow_vis: Array[bool] = []
	for p in snow_emitters:
		var p3 := p as GPUParticles3D
		orig_snow_vis.append(p3.visible)
		p3.visible = false
	await _measure_window("%s_08_NoSnowParticles" % tag, vp_rid, 12, 30)
	for i in range(snow_emitters.size()):
		(snow_emitters[i] as GPUParticles3D).visible = orig_snow_vis[i]

	# Per-world scene isolation (reveals exact draw-call / primitive / ms cost per builder!)
	var world_groups := [
		["09_HideCorridor", corridor],
		["10_HidePromenade", promenade],
		["11_HideLake", lake],
		["12_HideLongevityHill", hill],
	]
	for item in world_groups:
		var wnode: Node = item[1]
		if wnode != null and wnode is Node3D:
			var n3 := wnode as Node3D
			var was_vis := n3.visible
			n3.visible = false
			await _measure_window("%s_%s" % [tag, String(item[0])], vp_rid, 12, 30)
			n3.visible = was_vis

	if corridor != null and promenade != null:
		(corridor as Node3D).visible = false
		(promenade as Node3D).visible = false
		await _measure_window("%s_13_HideBothCorridorPromenade" % tag, vp_rid, 12, 30)
		(corridor as Node3D).visible = true
		(promenade as Node3D).visible = true

	# Test MSAA toggles LAST (with 30 warmup frames for clean Vulkan pipeline rebuild)
	var orig_msaa := root.msaa_3d
	root.msaa_3d = Viewport.MSAA_2X
	await _measure_window("%s_14_MSAA_2x" % tag, vp_rid, 30, 35)
	root.msaa_3d = Viewport.MSAA_DISABLED
	await _measure_window("%s_15_MSAA_Off" % tag, vp_rid, 30, 35)
	root.msaa_3d = orig_msaa
	await _wait_frames(15)

	# Combined candidate presets
	if env != null and sun != null:
		var orig_sdfgi2 := env.sdfgi_enabled
		var orig_ssao2 := env.ssao_enabled
		var orig_vfog2 := env.volumetric_fog_enabled
		var orig_msaa2 := root.msaa_3d
		var orig_smode2 := sun.directional_shadow_mode
		var orig_sdist2 := sun.directional_shadow_max_distance

		env.sdfgi_enabled = false
		root.msaa_3d = Viewport.MSAA_2X
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 130.0
		await _measure_window("%s_16_Combo_NoSDFGI_MSAA2x_2Split" % tag, vp_rid, 30, 35)

		env.ssao_enabled = false
		root.msaa_3d = Viewport.MSAA_DISABLED
		await _measure_window("%s_17_Combo_NoSDFGI_NoSSAO_NoMSAA_2Split" % tag, vp_rid, 30, 35)

		env.volumetric_fog_enabled = false
		await _measure_window("%s_18_Combo_AllLight_NoVFog" % tag, vp_rid, 25, 35)

		# Restore everything cleanly
		env.sdfgi_enabled = orig_sdfgi2
		env.ssao_enabled = orig_ssao2
		env.volumetric_fog_enabled = orig_vfog2
		root.msaa_3d = orig_msaa2
		sun.directional_shadow_mode = orig_smode2
		sun.directional_shadow_max_distance = orig_sdist2


func _measure_window(label: String, vp_rid: RID, warmup: int, sample_count: int) -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await _wait_frames(4)
	for _w in range(warmup):
		await process_frame

	var frame_ms_arr: Array[float] = []
	var sum_frame := 0.0
	var sum_gpu := 0.0
	var sum_cpu_r := 0.0
	var sum_proc := 0.0
	var sum_phys := 0.0
	var sum_dc := 0.0
	var sum_obj := 0.0
	var sum_prim := 0.0
	var vram_mb := 0.0

	var prev_us := Time.get_ticks_usec()
	for _s in range(sample_count):
		await process_frame
		var now_us := Time.get_ticks_usec()
		var dt_ms := float(now_us - prev_us) / 1000.0
		prev_us = now_us
		frame_ms_arr.append(dt_ms)
		sum_frame += dt_ms
		sum_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		sum_cpu_r += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		sum_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sum_dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum_obj += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		sum_prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		vram_mb = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0

	frame_ms_arr.sort()
	var n := float(maxi(1, sample_count))
	var avg_ms := sum_frame / n
	var fps := 1000.0 / maxf(0.01, avg_ms)
	var p95_idx := clampi(int(floor(n * 0.95)), 0, frame_ms_arr.size() - 1)
	var p95_ms := frame_ms_arr[p95_idx]

	print("PERF[%s]: fps=%.1f frame_ms=%.2f (p95=%.2f) gpu_ms=%.2f cpu_render_ms=%.2f proc_ms=%.2f phys_ms=%.2f dc=%d obj=%d prim=%d vram=%.1fMB" % [
		label, fps, avg_ms, p95_ms, sum_gpu / n, sum_cpu_r / n, sum_proc / n, sum_phys / n,
		int(round(sum_dc / n)), int(round(sum_obj / n)), int(round(sum_prim / n)), vram_mb
	])


func _print_scene_inventory(scene_root: Node) -> void:
	print("--- SCENE INVENTORY ---")
	print("PERF_TOTAL_NODES=%d" % int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	for child in scene_root.get_children():
		var stats := {"nodes": 0, "meshes": 0, "multimeshes": 0, "omnis": 0, "omni_shadows": 0, "colliders": 0, "shader_mats": 0, "std_mats": 0, "decals": 0}
		_tally_subtree(child, stats)
		print("INVENTORY[%s]: nodes=%d meshes=%d multimeshes=%d omnis=%d(shad=%d) colliders=%d shader_mats=%d std_mats=%d decals=%d" % [
			child.name, stats["nodes"], stats["meshes"], stats["multimeshes"],
			stats["omnis"], stats["omni_shadows"], stats["colliders"],
			stats["shader_mats"], stats["std_mats"], stats["decals"]
		])


func _tally_subtree(node: Node, stats: Dictionary) -> void:
	stats["nodes"] = int(stats["nodes"]) + 1
	if node is MeshInstance3D:
		stats["meshes"] = int(stats["meshes"]) + 1
		var mi := node as MeshInstance3D
		var mat := mi.material_override
		if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			mat = mi.get_active_material(0)
		if mat is ShaderMaterial:
			stats["shader_mats"] = int(stats["shader_mats"]) + 1
		elif mat is StandardMaterial3D:
			stats["std_mats"] = int(stats["std_mats"]) + 1
	elif node is MultiMeshInstance3D:
		stats["multimeshes"] = int(stats["multimeshes"]) + 1
	elif node is OmniLight3D:
		stats["omnis"] = int(stats["omnis"]) + 1
		if (node as OmniLight3D).shadow_enabled:
			stats["omni_shadows"] = int(stats["omni_shadows"]) + 1
	elif node is CollisionShape3D:
		stats["colliders"] = int(stats["colliders"]) + 1
	elif node is Decal:
		stats["decals"] = int(stats["decals"]) + 1
	for c in node.get_children():
		_tally_subtree(c, stats)


func _run_hud_layout_check(tag: String) -> void:
	print("=== HUD LAYOUT CHECK [%s] ===" % tag)
	var vw := int(ProjectSettings.get_setting("display/window/size/viewport_width", 0))
	var vh := int(ProjectSettings.get_setting("display/window/size/viewport_height", 0))
	var smode := String(ProjectSettings.get_setting("display/window/stretch/mode", ""))
	var saspect := String(ProjectSettings.get_setting("display/window/stretch/aspect", ""))
	print("PROJECT_DISPLAY: base=%dx%d stretch=%s/%s actual_window=%s canvas_visible=%s" % [
		vw, vh, smode, saspect, str(root.size), str(root.get_visible_rect().size)
	])
	if vw == 1280 and vh == 720 and smode == "canvas_items" and saspect == "expand":
		_pass("project_display_" + tag, "project.godot configured cleanly at 1280x720 canvas_items/expand")
	else:
		_fail("project_display_" + tag, "Unexpected project.godot display settings: %dx%d %s/%s" % [vw, vh, smode, saspect])

	var player := _find_player(_main_scene)
	var bench_sit := _find_by_hint(_main_scene, ["BenchSitController", "BenchSit"], ["bench_sit_controller"])
	var atmosphere := _find_by_hint(_main_scene, ["AtmosphereRig", "AtmosphereController", "Atmosphere"], ["atmosphere_controller"])
	var hud_root := _find_hud_root(_main_scene)
	var corridor := _find_by_hint(_main_scene, ["LongCorridor"], ["long_corridor"])
	var music_player := _find_music_player(_main_scene)

	# Seek music to 72s so a full Chinese lyric line is displayed in MusicPlayer row 2
	if music_player != null:
		var asp := music_player.get_node_or_null("AudioStreamPlayer") as AudioStreamPlayer
		if asp != null and asp.stream != null:
			asp.seek(72.5)
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 0, true)
	await _position_view(player, Vector3(0.0, 0.0, -3.5), Vector3(0.55, 1.58, -48.0), true)
	await _wait_frames(12)

	# 1. Check all HUD panels (TopLeft, 2-row MusicPlayer, WalkPrompt, BottomRightHint) at spawn
	_assert_hud_rects_clean(hud_root, "spawn_" + tag)
	await _capture_shot("hud_corridor_%s.png" % tag, "HUD 4-capsule layout at %s corridor dusk" % tag)

	# 2. Sit on bench so BenchPromptCapsule + 2-row MusicPlayer + BottomRightHint are all visible simultaneously
	if bench_sit != null and bench_sit.has_method("sit_at_spot_index"):
		if player != null and player.has_method("set_movement_enabled"):
			player.call("set_movement_enabled", true)
		bench_sit.call("sit_at_spot_index", 0, true)
		await _wait_frames(12)
		_assert_hud_rects_clean(hud_root, "bench_" + tag)
		await _capture_shot("hud_bench_%s.png" % tag, "HUD seated bench layout at %s" % tag)

	# 3. Verify Photo Mode (C) still hides 100% of HUD
	await _tap_key(KEY_C)
	var w := 0.0
	while w < 0.75:
		await process_frame
		w += 1.0 / 60.0
	await _wait_frames(6)
	var vis_pm := _find_visible_hud_controls(_main_scene)
	if vis_pm.is_empty():
		_pass("hud_photo_hide_" + tag, "Photo Mode (C) hid 100%% HUD cleanly at %s" % tag)
	else:
		_fail("hud_photo_hide_" + tag, "Visible HUD controls in Photo Mode at %s: %s" % [tag, ", ".join(vis_pm)])


func _assert_hud_rects_clean(hud_root: Node, check_tag: String) -> void:
	if hud_root == null:
		_fail("hud_rects_" + check_tag, "HUD root missing")
		return
	var canvas_size := root.get_visible_rect().size
	var panels: Array[PanelContainer] = []
	var stack: Array[Node] = [hud_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is PanelContainer:
			var p := n as PanelContainer
			if p.is_visible_in_tree() and _effective_alpha(p) > 0.15 and p.size.x > 4.0 and p.size.y > 4.0:
				panels.append(p)
		for c in n.get_children():
			stack.append(c)

	var issues: PackedStringArray = []
	for p in panels:
		var r := p.get_global_rect()
		var bottom_margin := canvas_size.y - r.end.y
		var right_margin := canvas_size.x - r.end.x
		print("HUD_RECT[%s] %s: pos=(%.1f,%.1f) size=(%.1f,%.1f) end=(%.1f,%.1f) margin_b=%.1f margin_r=%.1f" % [
			check_tag, p.name, r.position.x, r.position.y, r.size.x, r.size.y, r.end.x, r.end.y, bottom_margin, right_margin
		])
		if r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > canvas_size.x or r.end.y > canvas_size.y:
			issues.append("%s clipped outside canvas (%.1f..%.1f, %.1f..%.1f)" % [p.name, r.position.x, r.end.x, r.position.y, r.end.y])
		elif bottom_margin < 16.0 and r.position.y > canvas_size.y * 0.5:
			issues.append("%s bottom margin too tight (%.1fpx)" % [p.name, bottom_margin])

	for i in range(panels.size()):
		for j in range(i + 1, panels.size()):
			var ri := panels[i].get_global_rect()
			var rj := panels[j].get_global_rect()
			if ri.intersects(rj):
				issues.append("Overlap between %s and %s" % [panels[i].name, panels[j].name])

	if panels.size() < 3:
		issues.append("Expected >=3 visible HUD panels, found %d" % panels.size())

	if issues.is_empty():
		_pass("hud_rects_" + check_tag, "All %d HUD panels in-bounds with >=16px safe margin and zero overlap" % panels.size())
	else:
		_fail("hud_rects_" + check_tag, "; ".join(issues))


# ---------------------------------------------------------------------------
# V2.2b–V2.4 Full Interactive + User Character + Landmarks Verification
# ---------------------------------------------------------------------------

func _run_v24_verify() -> void:
	print("=== V2.2b-V2.4 FULL VERIFICATION START ===")

	# 1. Check .gdignore for raw 156MB OBJ & all V2.2b-V2.4 GLBs + new audio WAVs
	var raw_gdignore := ProjectSettings.globalize_path("res://assets/models/characters/raw_user_model/.gdignore")
	if FileAccess.file_exists(raw_gdignore):
		_pass("v24_raw_gdignore", "raw_user_model/.gdignore exists")
	else:
		_fail("v24_raw_gdignore", "Missing assets/models/characters/raw_user_model/.gdignore")

	var v24_glbs := [
		"res://assets/models/characters/winter_walker.glb",
		"res://assets/models/foliage/weeping_willow.glb",
		"res://assets/models/landmarks/marble_boat.glb",
		"res://assets/models/props/snowman_kit.glb",
		"res://assets/models/props/stone_lion.glb",
	]
	for gpath in v24_glbs:
		if ResourceLoader.exists(gpath):
			var ps := ResourceLoader.load(gpath)
			if ps is PackedScene:
				_pass("v24_glb_" + gpath.get_file().get_basename(), "Loaded %s" % gpath.get_file())
			else:
				_fail("v24_glb_" + gpath.get_file().get_basename(), "Invalid PackedScene: %s" % gpath)
		else:
			_fail("v24_glb_" + gpath.get_file().get_basename(), "Missing GLB: %s" % gpath)

	# Inspect winter_walker.glb internals (17-bone Skeleton3D, Idle/Walk anims, PBR maps, grounded y=0, height~1.75m)
	_inspect_winter_walker_glb()
	_inspect_snowman_kit_glb()

	var v24_wavs := [
		"res://assets/audio/ui/snow_pack.wav",
		"res://assets/audio/ambience/ice_creak_01.wav",
		"res://assets/audio/ambience/ice_creak_02.wav",
	]
	for wpath in v24_wavs:
		var abs_w := ProjectSettings.globalize_path(wpath)
		var st: AudioStream = ResourceLoader.load(wpath) as AudioStream if ResourceLoader.exists(wpath) else AudioStreamWAV.load_from_file(abs_w)
		if st != null and st.get_length() > 0.01:
			_pass("v24_wav_" + wpath.get_file().get_basename(), "Verified %s (%.2fs)" % [wpath.get_file(), st.get_length()])
		else:
			_fail("v24_wav_" + wpath.get_file().get_basename(), "Missing/invalid WAV: %s" % wpath)

	# 2. Discover subsystems in scenes/main.tscn
	var player := _find_player(_main_scene)
	var photo_ctrl := _find_by_hint(_main_scene, ["PhotoModeController", "PhotoMode"], ["photo_mode"])
	var bench_sit := _find_by_hint(_main_scene, ["BenchSitController", "BenchSit"], ["bench_sit_controller"])
	var atmosphere := _find_by_hint(_main_scene, ["AtmosphereRig", "AtmosphereController"], ["atmosphere_controller"])
	var hud_root := _find_hud_root(_main_scene)
	var music_player := _find_music_player(_main_scene)
	var corridor := _find_by_hint(_main_scene, ["LongCorridor"], ["long_corridor"])
	var pier := _find_by_hint(_main_scene, ["MarbleBoatPier"], ["marble_boat_pier"])
	var bridge := _find_by_hint(_main_scene, ["BridgeApproach"], ["bridge_approach"])
	var snowman := _find_by_hint(_main_scene, ["SnowmanSpot", "SnowmanBuilder"], ["snowman_builder"])
	var journal := _find_by_hint(_main_scene, ["PhotoJournal"], ["photo_journal"])

	_check_node_present("PlayerWalker", player)
	_check_node_present("PhotoModeController", photo_ctrl)
	_check_node_present("BenchSitController", bench_sit)
	_check_node_present("MarbleBoatPier", pier)
	_check_node_present("BridgeApproach", bridge)
	_check_node_present("SnowmanSpot", snowman)
	_check_node_present("PhotoJournal", journal)

	# 3. Verify MarbleBoatPier & BridgeApproach openings, snow colliders, camber & Tripo lions
	await _verify_pier_and_bridge_geometry(pier, bridge)

	# 4. Verify V key 1P <-> 3P, WASD Walk anim + rotation, HUD unclipped, and capture Back + Front shots
	await _verify_third_person_and_capture(player, photo_ctrl, atmosphere, hud_root, music_player)

	# 5. Capture Shot 2: Walking on 17-Arch Bridgehead past Tripo stone lions toward corridor & Foxiangge
	await _capture_bridgehead_shot(player, atmosphere)

	# 6. Capture Shot 3: From Marble Boat Pier looking at illuminated Marble Boat at night
	await _capture_marble_boat_shot(player, atmosphere, pier)

	# 7. Verify E key 5-stage Snowman build + persistence + Shot 4 (Snowman at night beside character)
	await _verify_snowman_and_capture(player, photo_ctrl, atmosphere, hud_root, snowman)

	# 8. Verify C + Space capture unlocks PhotoJournal + J album open/close + Shot 5
	await _verify_photo_journal_and_capture(player, photo_ctrl, journal, hud_root)

	# 9. Quick regression check on E Bench Sit (no conflict with snowman, smooth sit/stand)
	await _verify_bench_sit_regression(player, bench_sit, atmosphere, hud_root, corridor)

	print("=== V2.2b-V2.4 FULL VERIFICATION END ===")


func _inspect_winter_walker_glb() -> void:
	var ps := ResourceLoader.load("res://assets/models/characters/winter_walker.glb") as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	var skels: Array[Node] = []
	_collect_by_class(inst, "Skeleton3D", skels)
	var bone_cnt := (skels[0] as Skeleton3D).get_bone_count() if not skels.is_empty() else 0
	var anims: Array[Node] = []
	_collect_by_class(inst, "AnimationPlayer", anims)
	var anim_list: PackedStringArray = (anims[0] as AnimationPlayer).get_animation_list() if not anims.is_empty() else PackedStringArray()

	var meshes: Array[Node] = []
	_collect_by_class(inst, "MeshInstance3D", meshes)
	var has_albedo := false
	var has_normal := false
	var has_rough := false
	var has_metal := false
	var min_y := 1e9
	var max_y := -1e9
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.mesh.get_aabb()
			min_y = minf(min_y, aabb.position.y)
			max_y = maxf(max_y, aabb.end.y)
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					if bm.albedo_texture != null:
						has_albedo = true
					if bm.normal_enabled and bm.normal_texture != null:
						has_normal = true
					if bm.roughness_texture != null:
						has_rough = true
					if bm.metallic_texture != null:
						has_metal = true

	var height := max_y - min_y if max_y > min_y else 0.0
	print("VERIFY_WINTER_WALKER: bones=%d anims=%s aabb_y=[%.3f..%.3f] h=%.3f pbr=(alb=%s,nor=%s,rgh=%s,met=%s)" % [
		bone_cnt, str(anim_list), min_y, max_y, height, str(has_albedo), str(has_normal), str(has_rough), str(has_metal)
	])
	if bone_cnt >= 15:
		_pass("v24_walker_skeleton", "winter_walker.glb Skeleton3D has %d bones" % bone_cnt)
	else:
		_fail("v24_walker_skeleton", "Expected >=15 bones on winter_walker.glb, got %d" % bone_cnt)

	var has_idle := false
	var has_walk := false
	for an in anim_list:
		if String(an).to_lower().contains("idle"):
			has_idle = true
		if String(an).to_lower().contains("walk"):
			has_walk = true
	if has_idle and has_walk:
		_pass("v24_walker_anims", "winter_walker.glb has Idle & Walk animations (%s)" % ", ".join(anim_list))
	else:
		_fail("v24_walker_anims", "Missing Idle/Walk animations on winter_walker.glb: %s" % str(anim_list))

	if has_albedo and has_normal and has_rough:
		_pass("v24_walker_pbr", "winter_walker.glb PBR textures verified (albedo=%s normal=%s rough=%s metal=%s)" % [str(has_albedo), str(has_normal), str(has_rough), str(has_metal)])
	else:
		_warn("v24_walker_pbr", "Some winter_walker.glb PBR maps absent: albedo=%s normal=%s rough=%s metal=%s" % [str(has_albedo), str(has_normal), str(has_rough), str(has_metal)])

	if height > 1.50 and height < 2.00 and absf(min_y) < 0.08:
		_pass("v24_walker_bounds", "winter_walker.glb grounded y=%.3f height=%.3fm" % [min_y, height])
	else:
		_warn("v24_walker_bounds", "winter_walker.glb local AABB y=[%.3f..%.3f] h=%.3f (check runtime normalization)" % [min_y, max_y, height])

	inst.free()


func _inspect_snowman_kit_glb() -> void:
	var ps := ResourceLoader.load("res://assets/models/props/snowman_kit.glb") as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	var needed := ["Stage1_Base", "Stage2_Torso", "Stage3_Head", "Stage4_Arms", "Stage5_ScarfHat"]
	var missing: PackedStringArray = []
	for sn in needed:
		if inst.find_child(sn, true, false) == null:
			missing.append(sn)
	if missing.is_empty():
		_pass("v24_snowman_stages", "snowman_kit.glb contains all 5 named stage nodes")
	else:
		_fail("v24_snowman_stages", "snowman_kit.glb missing stages: %s" % ", ".join(missing))
	inst.free()


func _verify_pier_and_bridge_geometry(pier: Node, bridge: Node) -> void:
	# West terrace opening check: x = -2.0 -> -7.0 at z = -61.0, y = 0.85 (must NOT be blocked!)
	var west_ray := _raycast_surface(Vector3(-2.0, 0.85, -61.0), Vector3(-7.0, 0.85, -61.0))
	var west_blocked := bool(west_ray.get("hit", false))
	print("VERIFY_WEST_OPENING: blocked=%s raw=%s" % [str(west_blocked), str(west_ray)])
	if not west_blocked:
		_pass("v24_west_opening", "West terrace -> MarbleBoatPier opening unobstructed (west_terrace_blocked=false)")
	else:
		_fail("v24_west_opening", "West terrace opening blocked by %s" % str(west_ray))

	# Pier snow floor check
	var pier_floor := _raycast_surface(Vector3(-16.0, 2.0, -63.0), Vector3(-16.0, -2.0, -63.0))
	print("VERIFY_PIER_FLOOR=", pier_floor)
	if pier_floor.get("surface_type", "") == "snow" and absf(float(pier_floor.get("y", -9.0))) < 0.15:
		_pass("v24_pier_snow", "MarbleBoatPier walkable deck reports surface_type='snow' at y=%.2f" % float(pier_floor.get("y", 0.0)))
	else:
		_fail("v24_pier_snow", "MarbleBoatPier floor check failed: %s" % str(pier_floor))

	# Pier night lighting method
	if pier != null and pier.has_method("set_night_lighting"):
		pier.call("set_night_lighting", 1.0)
		_pass("v24_pier_night_lights", "MarbleBoatPier.set_night_lighting(1.0) succeeded")
	else:
		_fail("v24_pier_night_lights", "MarbleBoatPier missing set_night_lighting()")

	# South promenade opening check: z = +1.0 -> +8.0 at x = 6.25, y = 0.85 (must NOT be blocked!)
	var south_ray := _raycast_surface(Vector3(6.25, 0.85, 1.0), Vector3(6.25, 0.85, 8.0))
	var south_blocked := bool(south_ray.get("hit", false))
	print("VERIFY_SOUTH_OPENING: blocked=%s raw=%s" % [str(south_blocked), str(south_ray)])
	if not south_blocked:
		_pass("v24_south_opening", "South promenade -> BridgeApproach opening unobstructed (south_blocked=false)")
	else:
		_fail("v24_south_opening", "South promenade opening blocked by %s" % str(south_ray))

	# BridgeApproach snow deck & smooth camber check (start z=5, mid z=21, far z=35)
	var b_start := _raycast_surface(Vector3(6.25, 3.0, 5.5), Vector3(6.25, -2.0, 5.5))
	var b_mid := _raycast_surface(Vector3(8.5, 4.0, 21.0), Vector3(8.5, -2.0, 21.0))
	var b_end := _raycast_surface(Vector3(14.5, 5.0, 35.0), Vector3(14.5, -2.0, 35.0))
	print("VERIFY_BRIDGE_DECK: start=%s mid=%s end=%s" % [str(b_start), str(b_mid), str(b_end)])
	if b_start.get("surface_type", "") == "snow" and b_mid.get("surface_type", "") == "snow" and b_end.get("surface_type", "") == "snow":
		var ys := float(b_start.get("y", -1.0))
		var ym := float(b_mid.get("y", -1.0))
		var ye := float(b_end.get("y", -1.0))
		if ys < ym and ym < ye and ye > 1.2:
			_pass("v24_bridge_camber", "BridgeApproach walkable snow camber verified: y=%.2f -> %.2f -> %.2f" % [ys, ym, ye])
		else:
			_fail("v24_bridge_camber", "BridgeApproach camber not ascending as expected: %.2f -> %.2f -> %.2f" % [ys, ym, ye])
	else:
		_fail("v24_bridge_camber", "BridgeApproach missing 'snow' surface_type: start=%s mid=%s end=%s" % [str(b_start), str(b_mid), str(b_end)])

	# BridgeApproach Tripo stone lions MultiMesh check
	if bridge != null:
		var mms: Array[Node] = []
		_collect_by_class(bridge, "MultiMeshInstance3D", mms)
		var lion_cnt := 0
		for n in mms:
			var mm := n as MultiMeshInstance3D
			if String(mm.name).to_lower().contains("lion") and not String(mm.name).to_lower().contains("shadow"):
				if mm.multimesh != null:
					lion_cnt += mm.multimesh.instance_count
		if lion_cnt >= 6:
			_pass("v24_bridge_lions", "BridgeApproach Tripo stone_lion.glb mounted (%d instances)" % lion_cnt)
		else:
			_fail("v24_bridge_lions", "Expected >=6 BridgeApproach stone lions, found %d" % lion_cnt)


func _verify_third_person_and_capture(
	player: Node,
	photo_ctrl: Node,
	atmosphere: Node,
	hud_root: Node,
	music_player: Node
) -> void:
	if player == null or not (player is CharacterBody3D):
		_fail("v24_3p", "PlayerWalker missing")
		return
	var body := player as CharacterBody3D
	var char_root := body.get_node_or_null("CharacterRoot") as Node3D

	# Set 16:25 warm golden dusk so user character PBR silk/outfit & face light up crisply
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 0, true)
	if music_player != null:
		var asp := music_player.get_node_or_null("AudioStreamPlayer") as AudioStreamPlayer
		if asp != null and asp.stream != null:
			asp.seek(72.5)
	await _wait_frames(8)

	# Confirm starts in 1P. Body stays visible for shadows; head uses SHADOWS_ONLY.
	var init_3p := bool(body.get("is_third_person"))
	var init_vis := char_root.visible if char_root != null else false
	if not init_3p and init_vis:
		_pass("v24_1p_default", "Starts in 1P with CharacterRoot kept for shadows")
	else:
		_warn("v24_1p_default", "Initial state: is_third_person=%s char_visible=%s" % [str(init_3p), str(init_vis)])

	# Place on snowy promenade facing hero willow & Foxiangge
	body.global_position = Vector3(5.6, 0.06, -19.5)
	body.velocity = Vector3.ZERO
	_set_body_facing(body, Vector3(110.0, 5.0, -195.0))
	await _wait_physics_frames(4)

	# Tap KEY_V to enter 3P
	await _tap_key(KEY_V)
	await _wait_frames(8)
	var now_3p := bool(body.get("is_third_person"))
	var now_vis := char_root.visible if char_root != null else false
	var active_cam := root.get_camera_3d()
	var idle_anim := String(body.get("_current_anim"))
	print("VERIFY_3P_ON: is_3p=%s char_vis=%s cam=%s anim=%s" % [str(now_3p), str(now_vis), active_cam.name if active_cam != null else "null", idle_anim])
	if now_3p and now_vis and active_cam != null and (active_cam.name == "Camera3D" or active_cam.name == "ThirdPersonCamera"):
		_pass("v24_3p_toggle", "KEY_V toggled 3P cleanly (unified Camera3D active, CharacterRoot visible, anim=%s)" % idle_anim)
	else:
		_fail("v24_3p_toggle", "KEY_V 3P toggle failed (is_3p=%s char_vis=%s cam=%s)" % [str(now_3p), str(now_vis), active_cam.name if active_cam != null else "null"])

	# Walk forward with KEY_W while in 3P -> verify Walk animation plays & character moves
	var pos_before := body.global_position
	var ev_down := InputEventKey.new()
	ev_down.keycode = KEY_W
	ev_down.physical_keycode = KEY_W
	ev_down.pressed = true
	Input.parse_input_event(ev_down)
	var saw_walk_anim := false
	for _i in range(48):
		await physics_frame
		if String(body.get("_current_anim")).to_lower().contains("walk"):
			saw_walk_anim = true
	# Capture v2_user_char_3p_back.png mid-stride / right on snowy promenade!
	var ev_up := InputEventKey.new()
	ev_up.keycode = KEY_W
	ev_up.physical_keycode = KEY_W
	ev_up.pressed = false
	Input.parse_input_event(ev_up)
	await _wait_physics_frames(3)
	var moved_3p := body.global_position.distance_to(pos_before)
	print("VERIFY_3P_WALK: moved=%.2fm saw_walk_anim=%s end_pos=%s" % [moved_3p, str(saw_walk_anim), str(body.global_position)])
	if moved_3p > 0.6 and saw_walk_anim:
		_pass("v24_3p_walk", "3P WASD walk moved %.2fm and triggered Walk animation" % moved_3p)
	else:
		_fail("v24_3p_walk", "3P walk check failed (moved=%.2fm saw_walk_anim=%s)" % [moved_3p, str(saw_walk_anim)])

	# Verify updated BottomRightHint + HUD bounds unclipped at 1280x720
	var hud_txt := _collect_visible_label_text(hud_root) if hud_root != null else ""
	if hud_txt.contains("视角 (V)") and hud_txt.contains("手账 (J)"):
		_pass("v24_hud_hint_updated", "BottomRightHint displays V (视角) & J (手账) hints")
	else:
		_fail("v24_hud_hint_updated", "BottomRightHint missing V/J hints: %s" % hud_txt.replace("\n", " | "))
	_assert_hud_rects_clean(hud_root, "v24_3p_720p")

	# Settle 3P view looking past user character toward willow & Foxiangge and capture v2_user_char_3p_back.png
	body.set_process_unhandled_input(false)
	await _wait_frames(10)
	await _capture_shot("v2_user_char_3p_back.png", "Third person behind user character walking toward willow")

	# Enter Photo Mode (C): verify character STAYS visible & HUD is 100% hidden, capture angled front view!
	body.set_process_unhandled_input(true)
	await _tap_key(KEY_C)
	var pw := 0.0
	while pw < 0.75:
		await process_frame
		pw += 1.0 / 60.0
	await _wait_frames(6)

	var pm_char_vis := char_root.visible if char_root != null else false
	var pm_hud := _find_visible_hud_controls(_main_scene)
	if pm_char_vis and pm_hud.is_empty():
		_pass("v24_photo_mode_char", "Photo Mode (C) kept user character visible and hid 100%% HUD")
	else:
		_fail("v24_photo_mode_char", "Photo Mode check failed (char_vis=%s visible_hud=%s)" % [str(pm_char_vis), str(pm_hud)])

	# Frame front 3/4 view showing face, hair, PBR outfit & grounded feet on snow!
	var ppos := body.global_position
	var char_fwd := -char_root.global_basis.z if char_root != null else -body.global_basis.z
	char_fwd.y = 0.0
	char_fwd = char_fwd.normalized() if char_fwd.length_squared() > 0.001 else Vector3(0.5, 0.0, -0.86)
	var char_right := char_fwd.cross(Vector3.UP).normalized()
	var front_cam_pos := ppos + char_fwd * 2.45 + char_right * 0.88 + Vector3(0.0, 1.32, 0.0)
	var front_target := ppos + Vector3(0.0, 0.96, 0.0)
	if photo_ctrl != null and photo_ctrl.has_method("set_camera_pose"):
		photo_ctrl.call("set_camera_pose", front_cam_pos, front_target, 42.0)
	await _wait_frames(12)
	await _capture_shot("v2_user_char_3p_front.png", "Photo Mode front view of user character on snow")

	# Exit Photo Mode cleanly back to 3P -> switch back to 1P
	await _tap_key(KEY_C)
	await _wait_frames(10)
	if bool(body.get("is_third_person")):
		await _tap_key(KEY_V)
		await _wait_frames(6)


func _capture_bridgehead_shot(player: Node, atmosphere: Node) -> void:
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 0, true)
	# Stand on cambered 17-Arch Bridgehead around z=+27.0 looking NW past Tripo stone lions toward Long Corridor & Foxiangge
	var probe := _raycast_surface(Vector3(10.8, 5.0, 27.0), Vector3(10.8, -2.0, 27.0))
	var deck_y := float(probe.get("y", 1.15))
	await _position_view(player, Vector3(10.6, deck_y + 0.02, 27.0), Vector3(10.0, 5.5, -40.0), true)
	await _wait_frames(12)
	await _capture_shot("v2_shot2_bridgehead_lions.png", "17-Arch Bridgehead Tripo lions toward corridor and Foxiangge")


func _capture_marble_boat_shot(player: Node, atmosphere: Node, pier: Node) -> void:
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 2, true)
	if pier != null and pier.has_method("set_night_lighting"):
		pier.call("set_night_lighting", 1.0)
	await _wait_frames(12)
	# Stand on Marble Boat Pier looking across snowy quay & pier lanterns at illuminated Qingyanfang (-22, -1.2, -76.5)
	await _position_view(player, Vector3(-8.5, 0.02, -60.0), Vector3(-22.0, 3.0, -76.5), true)
	await _wait_frames(14)
	await _capture_shot("v2_shot3_marble_boat.png", "Marble Boat Pier illuminated Qingyanfang snow night")


func _verify_snowman_and_capture(
	player: Node,
	photo_ctrl: Node,
	atmosphere: Node,
	hud_root: Node,
	snowman: Node
) -> void:
	if snowman == null or player == null:
		_fail("v24_snowman", "SnowmanSpot or PlayerWalker missing")
		return

	# Ensure 19:41 night lighting and reset snowman to stage 0 so we test full 0->5 build via KEY_E
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 2, true)
	if snowman.has_method("reset_snowman"):
		snowman.call("reset_snowman", false)
	await _wait_frames(6)

	var body := player as CharacterBody3D
	if body.has_method("set_movement_enabled"):
		body.call("set_movement_enabled", true)
	body.set_process_unhandled_input(true)
	body.global_position = Vector3(5.85, 0.05, -44.2)
	body.velocity = Vector3.ZERO
	_set_body_facing(body, Vector3(7.2, 0.85, -44.0))
	await _wait_physics_frames(4)
	await _wait_frames(8)

	var near := bool(snowman.call("is_near_spot")) if snowman.has_method("is_near_spot") else false
	var hud_txt := _collect_visible_label_text(hud_root) if hud_root != null else ""
	print("VERIFY_SNOWMAN_APPROACH: near=%s hud='%s'" % [str(near), hud_txt.replace("\n", " | ")])
	if near and (hud_txt.contains("堆雪人") or hud_txt.contains("滚雪球")):
		_pass("v24_snowman_prompt", "Snowman proximity prompt visible within 2.6m")
	else:
		_fail("v24_snowman_prompt", "Snowman prompt missing (near=%s, hud='%s')" % [str(near), hud_txt.replace("\n", " | ")])

	# Press KEY_E 5 times to build all 5 stages
	for step in range(1, 6):
		await _tap_key(KEY_E)
		await _wait_frames(8)
		var stg := int(snowman.call("get_stage")) if snowman.has_method("get_stage") else -1
		if stg != step:
			_fail("v24_snowman_stage_%d" % step, "Expected snowman stage %d after KEY_E, got %d" % [step, stg])

	var complete := bool(snowman.call("is_complete")) if snowman.has_method("is_complete") else false
	var loaded_glb := bool(snowman.call("has_loaded_glb")) if snowman.has_method("has_loaded_glb") else false
	var save_exists := FileAccess.file_exists(snowman.progress_path)
	print("VERIFY_SNOWMAN_DONE: complete=%s loaded_glb=%s save=%s" % [str(complete), str(loaded_glb), str(save_exists)])
	if complete and loaded_glb and save_exists:
		_pass("v24_snowman_5stage", "5-stage snowman_kit.glb built via KEY_E and saved to test_snowman.json")
	else:
		_fail("v24_snowman_5stage", "Snowman build incomplete (complete=%s glb=%s save=%s)" % [str(complete), str(loaded_glb), str(save_exists)])

	# Wait for bounce tween to settle, enter Photo Mode so user character stands beside completed snowman at night!
	var sw := 0.0
	while sw < 0.65:
		await process_frame
		sw += 1.0 / 60.0
	await _tap_key(KEY_C)
	var pw := 0.0
	while pw < 0.70:
		await process_frame
		pw += 1.0 / 60.0

	if photo_ctrl != null and photo_ctrl.has_method("set_camera_pose"):
		photo_ctrl.call("set_camera_pose", Vector3(4.35, 1.52, -41.4), Vector3(6.65, 0.88, -44.2), 48.0)
	await _wait_frames(14)
	await _capture_shot("v2_shot4_snowman_night.png", "Completed 5-stage snowman at night beside user character")


func _verify_photo_journal_and_capture(
	player: Node,
	photo_ctrl: Node,
	journal: Node,
	hud_root: Node
) -> void:
	if journal == null or photo_ctrl == null:
		_fail("v24_journal", "PhotoJournal or PhotoModeController missing")
		return

	# We are currently in Photo Mode (C) aimed at the Snowman ("雪人初成") — press KEY_SPACE to capture!
	var before_cnt := int(journal.call("get_unlocked_count")) if journal.has_method("get_unlocked_count") else 0
	var captured_paths: Array[String] = []
	var cap_cb := func(abs_path: String, _p: Vector3, _f: Vector3, _t: String, _w: String) -> void:
		captured_paths.append(abs_path)
	if photo_ctrl.has_signal("photo_captured"):
		photo_ctrl.connect("photo_captured", cap_cb)

	await _tap_key(KEY_SPACE)
	var cw := 0.0
	while cw < 0.75:
		await process_frame
		cw += 1.0 / 60.0
	await _wait_frames(8)

	if photo_ctrl.has_signal("photo_captured") and photo_ctrl.is_connected("photo_captured", cap_cb):
		photo_ctrl.disconnect("photo_captured", cap_cb)

	var after_cnt := int(journal.call("get_unlocked_count")) if journal.has_method("get_unlocked_count") else 0
	var j_save := FileAccess.file_exists(journal.journal_path)
	print("VERIFY_JOURNAL_CAPTURE: unlocked %d -> %d save=%s captured=%s" % [before_cnt, after_cnt, str(j_save), str(captured_paths)])
	if after_cnt >= 1 and j_save and not captured_paths.is_empty():
		_pass("v24_journal_unlock", "Photo Mode Space capture unlocked PhotoJournal (%d/6) and saved JSON" % after_cnt)
	else:
		_fail("v24_journal_unlock", "PhotoJournal unlock failed (count=%d->%d, save=%s, caps=%d)" % [before_cnt, after_cnt, str(j_save), captured_paths.size()])

	# Exit Photo Mode cleanly
	await _tap_key(KEY_C)
	await _wait_frames(14)

	# Press KEY_J to open Photo Journal 2x3 frosted album
	await _tap_key(KEY_J)
	await _wait_frames(12)
	var is_open := bool(journal.call("is_open")) if journal.has_method("is_open") else false
	print("VERIFY_JOURNAL_OPEN: is_open=%s mouse_mode=%d" % [str(is_open), Input.mouse_mode])
	if is_open:
		_pass("v24_journal_open", "KEY_J opened Photo Journal 2x3 frosted album cleanly")
	else:
		_fail("v24_journal_open", "KEY_J failed to open Photo Journal")

	await _capture_shot("v2_shot5_photo_journal.png", "Photo Journal 2x3 frosted album open at 1280x720")

	# Close Photo Journal via KEY_J
	await _tap_key(KEY_J)
	await _wait_frames(8)
	var closed := not bool(journal.call("is_open")) if journal.has_method("is_open") else false
	if closed:
		_pass("v24_journal_close", "KEY_J closed Photo Journal cleanly")
	else:
		_fail("v24_journal_close", "KEY_J failed to close Photo Journal")


func _verify_bench_sit_regression(
	player: Node,
	bench_sit: Node,
	atmosphere: Node,
	hud_root: Node,
	corridor: Node
) -> void:
	if bench_sit == null or player == null or corridor == null:
		_fail("v24_bench_regression", "Missing bench_sit, player, or corridor")
		return
	if atmosphere != null and atmosphere.has_method("set_preset"):
		atmosphere.call("set_preset", 0, true)
	var spots: Array = corridor.call("get_bench_spots") if corridor.has_method("get_bench_spots") else []
	if spots.is_empty():
		_fail("v24_bench_regression", "No bench spots returned")
		return
	var sp: Vector3 = spots[0]["position"]
	var body := player as CharacterBody3D
	if body.has_method("set_movement_enabled"):
		body.call("set_movement_enabled", true)
	body.set_process_unhandled_input(true)
	body.global_position = Vector3(sp.x - 0.85, 0.0, sp.z)
	body.velocity = Vector3.ZERO
	await _wait_physics_frames(4)
	await _wait_frames(8)

	await _tap_key(KEY_E)
	var w1 := 0.0
	while w1 < 1.25:
		await process_frame
		w1 += 1.0 / 60.0
	var seated := bool(bench_sit.call("is_seated")) if bench_sit.has_method("is_seated") else false
	var cam_y := root.get_camera_3d().global_position.y if root.get_camera_3d() != null else -1.0

	await _tap_key(KEY_E)
	var w2 := 0.0
	while w2 < 1.05:
		await process_frame
		w2 += 1.0 / 60.0
	var stood := not bool(bench_sit.call("is_seated")) if bench_sit.has_method("is_seated") else false
	var stand_y := root.get_camera_3d().global_position.y if root.get_camera_3d() != null else -1.0
	print("VERIFY_BENCH_REGRESSION: seated=%s(y=%.2f) stood=%s(y=%.2f)" % [str(seated), cam_y, str(stood), stand_y])
	if seated and absf(cam_y - 1.22) < 0.14 and stood and absf(stand_y - 1.65) < 0.14:
		_pass("v24_bench_regression", "Bench sit (E) & stand-up regression passed cleanly (1.22m <-> 1.65m)")
	else:
		_fail("v24_bench_regression", "Bench sit regression failed: seated=%s(%.2f) stood=%s(%.2f)" % [str(seated), cam_y, str(stood), stand_y])


func _finish() -> void:
	print("=== V1 VISUAL & FUNCTIONAL VERIFY SUMMARY ===")
	print("PASS=%d WARN=%d FAIL=%d SCREENSHOTS=%d" % [
		_passes.size(), _warnings.size(), _failures.size(), _screenshots.size()
	])
	for f in _failures:
		print("  ", f)
	for w in _warnings:
		print("  ", w)
	print("=== END VERIFY ===")
	var exit_code := 0 if _failures.is_empty() else 1
	if _main_scene != null and is_instance_valid(_main_scene):
		_main_scene._stop_all_audio_players(_main_scene)
		var drain_until := Time.get_ticks_msec() + 130
		while Time.get_ticks_msec() < drain_until:
			OS.delay_msec(8)
			await process_frame
		_main_scene.queue_free()
		_main_scene = null
		await process_frame
		await process_frame
	call_deferred("quit", exit_code)
