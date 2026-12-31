class_name YiheyuanMain
extends Node3D
## Integrated V2.4 coordinator for Summer Palace Snow (颐和园 · 雪).
## Connects AtmosphereRig, LongCorridor, LakesidePromenade, KunmingLake, LongevityHill,
## optional MarbleBoatPier & BridgeApproach, SnowmanSpot, PlayerWalker (1P/3P + PhotoMode),
## BenchSitController, SoundscapeManager, MinimalHUD (+ MusicPlayer), and PhotoJournal.
## Supports optional CLI hook `-- --verify-v1 <out_dir>` without affecting normal play.

const PIER_SCENE_PATH := "res://scenes/world/marble_boat_pier.tscn"
const BRIDGE_SCENE_PATH := "res://scenes/world/bridge_approach.tscn"

@onready var atmosphere: AtmosphereController = $AtmosphereRig
@onready var kunming_lake: Node3D = $KunmingLake
@onready var longevity_hill: Node3D = $LongevityHill
@onready var long_corridor: Node3D = $LongCorridor
@onready var lakeside_promenade: Node3D = $LakesidePromenade
@onready var snowman_spot: SnowmanBuilder = get_node_or_null("SnowmanSpot") as SnowmanBuilder
@onready var player_walker: WalkerController = $PlayerWalker
@onready var photo_mode: PhotoModeController = $PlayerWalker/PhotoModeController
@onready var bench_sit: BenchSitController = $BenchSitController
@onready var soundscape: SoundscapeManager = $SoundscapeManager
@onready var minimal_hud: MinimalHUD = $MinimalHUD
@onready var photo_journal: PhotoJournal = get_node_or_null("PhotoJournal") as PhotoJournal

var marble_boat_pier: Node3D
var bridge_approach: Node3D
var pentatonic_track: Node3D
var tour_lighting: Node3D
var sky_lanterns: Node3D


func _ready() -> void:
	_cleanup_editor_bridge_previews()
	_mount_optional_world_expansions()
	_mount_ice_playground()
	_mount_p2_healing_loop()
	_mount_b3_landmark_props()
	_wire_subsystems()
	_check_cli_verify_hook()


func _cleanup_editor_bridge_previews() -> void:
	var preview_prefixes := [
		"LolitaPlayer", "Foxiangge", "SkyLantern", "PentatonicLantern", "LandmarkLampStand",
		"WisdomSea", "HillsidePavilion", "ChevronGatePavilion", "XumizuoBastion", "TaihuCliff",
		"PaiyunHall", "PaiyunSideHall", "RedWallModule", "KuoruPavilion", "MarbleBoat", "SeventeenArchBridge",
		"ImperialStreetLamp", "Paifang", "BronzeOx",
	]
	var protected_names := ["SkyLanternSpawner", "PentatonicTrack", "TourLightingManager", "B3LandmarkProps"]
	for child in get_children():
		var cname := String(child.name)
		if child == player_walker or cname in protected_names:
			continue
		for pfx in preview_prefixes:
			if cname == pfx or cname.begins_with(pfx + "_") or cname.begins_with(pfx + " "):
				child.queue_free()
				break


func _exit_tree() -> void:
	# Stop active AudioStreamPlayers cleanly before headless/abrupt exit to prevent dummy-driver leaks
	_stop_all_audio_players(self)


func _stop_all_audio_players(node: Node) -> void:
	if node is AudioStreamPlayer:
		var asp := node as AudioStreamPlayer
		asp.stop()
		asp.stream = null
	for child in node.get_children():
		_stop_all_audio_players(child)


func _mount_optional_world_expansions() -> void:
	marble_boat_pier = get_node_or_null("MarbleBoatPier") as Node3D
	if marble_boat_pier == null and _scene_exists(PIER_SCENE_PATH):
		var pier_scene := ResourceLoader.load(PIER_SCENE_PATH) as PackedScene
		if pier_scene != null:
			marble_boat_pier = pier_scene.instantiate() as Node3D
			if marble_boat_pier != null:
				marble_boat_pier.name = "MarbleBoatPier"
				add_child(marble_boat_pier)

	bridge_approach = get_node_or_null("BridgeApproach") as Node3D
	if bridge_approach == null and _scene_exists(BRIDGE_SCENE_PATH):
		var bridge_scene := ResourceLoader.load(BRIDGE_SCENE_PATH) as PackedScene
		if bridge_scene != null:
			bridge_approach = bridge_scene.instantiate() as Node3D
			if bridge_approach != null:
				bridge_approach.name = "BridgeApproach"
				add_child(bridge_approach)


func _scene_exists(res_path: String) -> bool:
	if ResourceLoader.exists(res_path):
		return true
	return FileAccess.file_exists(ProjectSettings.globalize_path(res_path))


func _mount_ice_playground() -> void:
	if get_node_or_null("IcePlayground") != null:
		return
	var playground_script := load("res://scripts/world/ice_playground.gd") as Script
	if playground_script == null:
		return
	var playground := Node3D.new()
	playground.name = "IcePlayground"
	playground.set_script(playground_script)
	add_child(playground)


func _mount_b3_landmark_props() -> void:
	if get_node_or_null("B3LandmarkProps") != null:
		return
	var b3_script := load("res://scripts/world/b3_landmark_props.gd") as Script
	if b3_script == null:
		return
	var b3 := Node3D.new()
	b3.name = "B3LandmarkProps"
	b3.set_script(b3_script)
	add_child(b3)


func _mount_p2_healing_loop() -> void:
	if get_node_or_null("PentatonicTrack") == null:
		var pt_script := load("res://scripts/world/pentatonic_track.gd") as Script
		if pt_script != null:
			pentatonic_track = Node3D.new()
			pentatonic_track.name = "PentatonicTrack"
			pentatonic_track.set_script(pt_script)
			add_child(pentatonic_track)
	else:
		pentatonic_track = get_node_or_null("PentatonicTrack") as Node3D

	if get_node_or_null("SkyLanternSpawner") == null:
		var sl_script := load("res://scripts/world/sky_lantern_spawner.gd") as Script
		if sl_script != null:
			sky_lanterns = Node3D.new()
			sky_lanterns.name = "SkyLanternSpawner"
			sky_lanterns.set_script(sl_script)
			add_child(sky_lanterns)
	else:
		sky_lanterns = get_node_or_null("SkyLanternSpawner") as Node3D

	if get_node_or_null("TourLightingManager") == null:
		var tl_script := load("res://scripts/world/tour_lighting_manager.gd") as Script
		if tl_script != null:
			tour_lighting = Node3D.new()
			tour_lighting.name = "TourLightingManager"
			tour_lighting.set_script(tl_script)
			add_child(tour_lighting)
	else:
		tour_lighting = get_node_or_null("TourLightingManager") as Node3D


func _wire_subsystems() -> void:
	# 1. AtmosphereController -> World scenes (lanterns, Longevity Hill, lake tint, Marble Boat Pier)
	if atmosphere != null:
		atmosphere.register_world_targets(long_corridor, longevity_hill, kunming_lake, marble_boat_pier)

	# 2. WalkerController + AtmosphereController -> SoundscapeManager
	if soundscape != null:
		if player_walker != null:
			soundscape.bind_walker(player_walker)
		if atmosphere != null:
			soundscape.bind_atmosphere(atmosphere)

	# 3. BenchSitController (长廊美人靠「静坐观雪」模式)
	var music_player := minimal_hud.get_music_player() if minimal_hud != null else null
	if bench_sit != null:
		bench_sit.bind_systems(player_walker, long_corridor, atmosphere, music_player, photo_mode)

	# 4. SnowmanSpot + PhotoJournal
	if snowman_spot != null and player_walker != null:
		snowman_spot.bind_walker(player_walker)
	if photo_journal != null:
		photo_journal.bind_systems(photo_mode, player_walker)

	# 5. AtmosphereController + WalkerController + PhotoModeController + BenchSit + Snowman -> MinimalHUD
	if minimal_hud != null:
		minimal_hud.bind_systems(atmosphere, player_walker, photo_mode, bench_sit, snowman_spot)

	# 6. P2 Healing Tour Loop (PentatonicTrack, TourLightingManager, SkyLanternSpawner)
	if pentatonic_track != null and pentatonic_track.has_method("bind_walker"):
		pentatonic_track.call("bind_walker", player_walker)
	if pentatonic_track != null and pentatonic_track.has_signal("lantern_triggered") and not pentatonic_track.is_connected("lantern_triggered", _on_pentatonic_lantern_triggered):
		pentatonic_track.connect("lantern_triggered", _on_pentatonic_lantern_triggered)
	var ice_pg := get_node_or_null("IcePlayground")
	if ice_pg != null and ice_pg.has_method("get_gap_manager"):
		var gm: Node = ice_pg.call("get_gap_manager")
		if gm != null and gm.has_method("bind_systems"):
			gm.call("bind_systems", player_walker, minimal_hud, soundscape)
	if sky_lanterns != null and sky_lanterns.has_method("bind_systems"):
		sky_lanterns.call("bind_systems", atmosphere, player_walker, bench_sit, photo_mode, tour_lighting)
	if tour_lighting != null and tour_lighting.has_method("bind_systems"):
		tour_lighting.call("bind_systems", atmosphere, longevity_hill, player_walker, bench_sit, photo_mode, sky_lanterns, minimal_hud)
	if minimal_hud != null and minimal_hud.has_method("bind_tour_lighting"):
		minimal_hud.call("bind_tour_lighting", tour_lighting)

	# 6. Refresh initial player surface ("stone" inside Long Corridor at spawn (0, 0, 0))
	if player_walker != null:
		player_walker.call_deferred("force_refresh_surface", true)


func _on_pentatonic_lantern_triggered(_idx: int, note_name: String, combo_count: int, harmonic_played: bool) -> void:
	if player_walker == null:
		return
	var skate := player_walker.get_node_or_null("SkateStateModule") as SkateStateModule
	if skate != null and skate.is_skating():
		skate.notify_pentatonic_lantern(note_name, combo_count, harmonic_played)


func _check_cli_verify_hook() -> void:
	var user_args := OS.get_cmdline_user_args()
	var verify_out_dir := ""
	var trigger_verify := false
	for i in range(user_args.size()):
		var arg := user_args[i]
		if arg == "--verify-v1":
			trigger_verify = true
			if i + 1 < user_args.size() and not user_args[i + 1].begins_with("--"):
				verify_out_dir = user_args[i + 1]
		elif arg.begins_with("--verify-v1="):
			trigger_verify = true
			verify_out_dir = arg.substr("--verify-v1=".length())

	if trigger_verify:
		call_deferred("_run_inline_verify_v1", verify_out_dir.strip_edges().trim_prefix("\"").trim_suffix("\""))


func _run_inline_verify_v1(out_dir_raw: String) -> void:
	var out_dir := out_dir_raw
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

	var surf_corridor := player_walker.force_refresh_surface(true)
	print("MAIN_VERIFY_CORRIDOR_SURFACE=", surf_corridor, " sheltered=", player_walker.is_sheltered)

	# Shot 1: Inside Long Corridor facing -Z at 16:25 暮雪 (HUD visible)
	atmosphere.set_preset(0, true)
	player_walker.global_position = Vector3(0.0, 0.0, -3.5)
	player_walker.set_look_angles(0.0, deg_to_rad(-2.0))
	await _wait_and_save(out_dir.path_join("shot1_corridor_dusk.png"), 10)

	# Shot 2: Lakeside snowy promenade looking past weeping willow at 17:45 蓝调飘雪
	atmosphere.set_preset(1, true)
	player_walker.global_position = Vector3(6.0, 0.05, -22.0)
	await get_tree().physics_frame
	var surf_snow := player_walker.force_refresh_surface(true)
	print("MAIN_VERIFY_PROMENADE_SURFACE=", surf_snow, " sheltered=", player_walker.is_sheltered)
	for step_i in range(4):
		player_walker.global_position = Vector3(6.0, 0.05, -22.0 - float(step_i) * 0.72)
		player_walker.trigger_step_at_current_position()
	print("MAIN_VERIFY_FOOTPRINTS=", player_walker.get_footprint_count())
	player_walker.global_position = Vector3(5.8, 0.0, -24.5)
	player_walker.set_look_angles(deg_to_rad(-36.0), deg_to_rad(2.0))
	await _wait_and_save(out_dir.path_join("shot2_lakeside_bluehour.png"), 10)

	# Shot 3: Viewing deck at 19:41 雪夜亮灯 facing Foxiangge
	atmosphere.set_preset(2, true)
	player_walker.global_position = Vector3(10.2, 0.0, -56.0)
	var look_delta := Vector3(175.0, 18.0, -320.0) - (player_walker.global_position + Vector3(0.0, 1.65, 0.0))
	var yaw3 := atan2(-look_delta.x, -look_delta.z)
	var pitch3 := atan2(look_delta.y, Vector2(look_delta.x, look_delta.z).length())
	player_walker.set_look_angles(yaw3, pitch3)
	await _wait_and_save(out_dir.path_join("shot3_night_foxiangge.png"), 12)

	# Shot 4: Photo Mode clean with HUD 100% hidden
	photo_mode.set_photo_mode(true, true)
	photo_mode.set_camera_pose(Vector3(17.5, 4.6, -6.0), Vector3(45.0, 7.5, -135.0), 52.0)
	print("MAIN_VERIFY_PHOTO_HUD_VISIBLE=", minimal_hud.is_hud_visible())
	await _wait_and_save(out_dir.path_join("shot4_photo_mode_clean.png"), 12)

	print("MAIN_VERIFY_V1_DONE")
	get_tree().quit(0)


func _wait_and_save(abs_path: String, frames: int) -> void:
	for _i in range(frames):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var tex := get_viewport().get_texture()
	if tex != null:
		var img := tex.get_image()
		if img != null and not img.is_empty():
			img.save_png(abs_path)
			print("MAIN_VERIFY_SAVED=", abs_path)
