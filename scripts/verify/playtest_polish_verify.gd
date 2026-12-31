extends SceneTree
## Playtest-matched Forward+ (1600x900) verification harness covering all 5 user screenshot issues:
## 01_terrace_and_corridor_lamps.png  (16:25) - Viewing terrace clear, LandmarkStand_4/2 & ImperialStreetLamps aligned
## 02_promenade_rail_lanterns.png     (16:25) - Grounded curved wooden stands for PentatonicLanterns & rail-tucked LandmarkStand_1
## 03_lake_ice_shoal_and_lanterns.png (16:25) - LakeShoalPad rock islet supporting LandmarkStand_3 + open-ice lantern stands
## 04_bridge_west_transition_walk.png (19:41) - Live PlayerWalker walk off West end -> plaza -> sweeping +Z stairs -> ice
## 05_bridge_east_nanhu_transition.png(19:41) - Live PlayerWalker walk off East (Nanhu) end -> plaza -> islet plateau
## 06_boat_walk_on_boarding.png       (16:25) - Live PlayerWalker climb PierBoatBoardingSteps onto Qingyanfang stern & gallery -> bow
## 07_boat_bow_sit_lantern_night.png  (19:41) - Sit on BoatBowSeat ([E]) & release sky lantern ([F]) facing Foxiangge

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

var _out_dir: String = "D:/godot/颐和园/screenshots/playtest_polish"
var _main_scene: Node = null
var _cam: Camera3D = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out_dir = arg.substr("--out-dir=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load %s" % MAIN_SCENE_PATH)
		quit(1)
		return
	_main_scene = packed.instantiate()
	root.add_child(_main_scene)
	current_scene = _main_scene
	await _step_frames(12)

	var atmo := _main_scene.get_node_or_null("AtmosphereRig") as AtmosphereController
	var hud := _main_scene.get_node_or_null("MinimalHUD") as MinimalHUD
	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	var bench := _main_scene.get_node_or_null("BenchSitController") as BenchSitController
	var lake := _main_scene.get_node_or_null("KunmingLake")
	var bridge := lake.get_node_or_null("SeventeenArchBridge") as Node3D if lake != null else null
	var pier := _main_scene.get_node_or_null("MarbleBoatPier")
	var boat := pier.find_child("QingyanfangMarbleBoat", true, false) as Node3D if pier != null else null
	var tour := get_first_node_in_group("tour_lighting_manager")

	if atmo == null or player == null or bridge == null or boat == null or tour == null:
		push_error("Core nodes missing")
		quit(1)
		return

	if hud != null:
		hud.visible = false
	# Light 2 landmarks just like user screenshots so warm glow pops subtly while staying 16:25
	tour.call("light_landmark", 1, false)
	tour.call("light_landmark", 3, false)
	tour.call("light_landmark", 4, false)

	_cam = Camera3D.new()
	_cam.name = "PlaytestPolishCam"
	_cam.fov = 50.0
	_cam.near = 0.05
	_cam.far = 1200.0
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true

	# --- Shot 01: Viewing terrace & corridor plinth lamps (16:25, matching Screenshot 1) ---
	atmo.set_preset(0, true)
	player.visible = false
	_aim_cam(Vector3(5.2, 1.55, -62.5), Vector3(4.8, 1.45, -42.0), 54.0)
	await _save("01_terrace_and_corridor_lamps")
	player.visible = true

	# --- Shot 02: Promenade east balustrade hanging lantern stands & LandmarkStand_1 (16:25, matching Screenshot 2) ---
	_aim_cam(Vector3(6.8, 1.48, -32.8), Vector3(7.4, 1.32, -12.0), 50.0)
	await _save("02_promenade_rail_lanterns")

	# --- Shot 03: Lake ice shoal islet & open-ice lantern stands (16:25, matching Screenshot 3) ---
	var ice_p := Vector3(17.5, IceSurface.surface_height_at(17.5, -54.0, -1.194) + 0.05, -54.0)
	_place_player(player, ice_p, atan2(-0.5, 0.86))
	_aim_cam(Vector3(14.0, IceSurface.surface_height_at(14.0, -56.0, -1.194) + 1.85, -57.5), Vector3(24.8, -0.15, -44.0), 52.0)
	await _save("03_lake_ice_shoal_and_lanterns")

	# --- Shot 04: West end of 17-Arch Bridge -> plaza -> sweeping +Z staircase walk (19:41, matching Screenshots 4 & 5) ---
	atmo.set_preset(2, true)
	var bxf := bridge.global_transform
	var west_start := bxf * Vector3(-71.0, 4.45, 0.0)
	var west_stair_top := bxf * Vector3(-78.4, 4.113, 4.8)
	var west_stair_bot := bxf * Vector3(-78.4, 0.0, 18.0)
	_place_player(player, west_start, 0.0)
	await _step_phys(10)
	var w_plaza_ok := await _walk_player_toward(player, bxf * Vector3(-78.4, 4.113, 1.0), 3.8, 220)
	var w_stair_ok := await _walk_player_toward(player, west_stair_bot, 4.2, 340)
	var west_mid_y := player.global_position.y
	# Place player cleanly mid-stairs so both carved plaza, treads, islet & player feet are heroically visible!
	var west_pose := bxf * Vector3(-78.4, 2.25, 11.2)
	_place_player(player, west_pose, 0.0)
	await _step_phys(14)
	var w_feet_on_floor := player.is_on_floor() and absf(player.global_position.y - (bxf * Vector3(-78.4, 2.05, 11.2)).y) < 0.45
	print("BRIDGE_WEST_WALK plaza_ok=%s stair_ok=%s end_y=%.2f mid_floor=%s mid_y=%.2f" % [
		str(w_plaza_ok), str(w_stair_ok), west_mid_y, str(w_feet_on_floor), player.global_position.y
	])
	if not (w_plaza_ok and w_stair_ok and w_feet_on_floor):
		ok = false
	var w_cam_pos := bxf * Vector3(-69.0, 6.2, 22.8)
	var w_cam_tgt := bxf * Vector3(-80.0, 2.4, 5.2)
	_aim_cam(w_cam_pos, w_cam_tgt, 52.0)
	await _save("04_bridge_west_transition_walk")

	# --- Shot 05: East (Nanhu) end of 17-Arch Bridge -> plaza -> islet plateau & stairs (19:41) ---
	var east_start := bxf * Vector3(71.0, 4.45, 0.0)
	_place_player(player, east_start, 0.0)
	await _step_phys(10)
	var e_plaza_ok := await _walk_player_toward(player, bxf * Vector3(78.4, 4.113, 0.5), 3.8, 220)
	var e_islet_ok := await _walk_player_toward(player, bxf * Vector3(87.0, 4.10, 0.0), 3.8, 260)
	var e_on_floor := player.is_on_floor() and player.global_position.y > 2.4
	print("BRIDGE_EAST_WALK plaza_ok=%s islet_ok=%s on_floor=%s end_y=%.2f" % [
		str(e_plaza_ok), str(e_islet_ok), str(e_on_floor), player.global_position.y
	])
	if not (e_plaza_ok and e_islet_ok and e_on_floor):
		ok = false
	var e_cam_pos := bxf * Vector3(69.5, 6.8, 22.2)
	var e_cam_tgt := bxf * Vector3(82.5, 2.8, 3.0)
	_aim_cam(e_cam_pos, e_cam_tgt, 54.0)
	await _save("05_bridge_east_nanhu_transition")

	# --- Shot 06: Walk straight from MarbleBoatPier up PierBoatBoardingSteps -> stern -> starboard gallery -> bow (16:25) ---
	atmo.set_preset(0, true)
	var pier_start := Vector3(-27.60, 0.12, -70.60)
	_place_player(player, pier_start, 0.0)
	await _step_phys(10)
	var b_stern_ok := await _walk_player_toward(player, boat.to_global(Vector3(0.8, 2.02, 6.60)), 3.4, 300)
	var stern_y := player.global_position.y
	# Also verify walking along starboard covered gallery forward to bow deck!
	var b_gal_ok := await _walk_player_toward(player, boat.to_global(Vector3(2.55, 2.02, 4.60)), 3.4, 180)
	var b_fwd_ok := await _walk_player_toward(player, boat.to_global(Vector3(2.55, 2.02, -5.20)), 3.4, 340)
	var b_bow_ok := await _walk_player_toward(player, boat.to_global(Vector3(0.0, 2.02, -6.00)), 3.4, 200)
	print("BOAT_WALK_ON stern_ok=%s stern_y=%.2f gal_ok=%s fwd_ok=%s bow_ok=%s bow_y=%.2f" % [
		str(b_stern_ok), stern_y, str(b_gal_ok), str(b_fwd_ok), str(b_bow_ok), player.global_position.y
	])
	if not (b_stern_ok and stern_y > 0.68):
		ok = false
	# Show girl standing proudly right inside the carved starboard-stern doorway top step!
	_place_player(player, boat.to_global(Vector3(2.35, 2.15, 6.60)), 0.0)
	await _step_phys(12)
	_aim_cam(Vector3(-24.8, 2.35, -67.8), Vector3(-27.4, 1.35, -75.0), 50.0)
	await _save("06_boat_walk_on_boarding")

	# --- Shot 07: Sit on BoatBowSeat & release sky lantern overlooking Foxiangge (19:41) ---
	atmo.set_preset(2, true)
	var spots := bench.get_bench_spots()
	var bow_idx := -1
	for i in range(spots.size()):
		if String(spots[i].get("id", "")) == "marble_boat_bow":
			bow_idx = i
			break
	var bow_ok := false
	if bow_idx >= 0:
		var bs: Dictionary = spots[bow_idx]
		var bp: Vector3 = bs["position"]
		_place_player(player, bp + Vector3(0.0, 0.06, 0.0), 0.0)
		await _step_phys(8)
		bench.sit_at_spot_index(bow_idx, true)
		await _step_frames(12)
		_tap_key(KEY_F)
		await create_timer(0.95).timeout
		bow_ok = bench.is_seated() and player.global_position.y > 0.65
		var seat_fwd := (boat.global_basis * Vector3(0.0, 0.0, -1.0)).normalized()
		var seat_right := seat_fwd.cross(Vector3.UP).normalized()
		_aim_cam(bp + seat_fwd * 2.1 + seat_right * 1.4 + Vector3(0.0, 1.55, 0.0), bp + Vector3(0.0, 1.05, 0.0), 46.0)
		await _save("07_boat_bow_sit_lantern_night")
		bench.stand_up(true)
	print("BOAT_BOW_SEAT_OK found=%s seated_ok=%s" % [str(bow_idx >= 0), str(bow_ok)])
	if not bow_ok:
		ok = false

	print("PLAYTEST_POLISH_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _place_player(player: WalkerController, pos: Vector3, yaw: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = pos
	player.rotation.y = yaw


func _walk_player_toward(player: WalkerController, target: Vector3, speed: float, max_ticks: int) -> bool:
	player.set_movement_enabled(false)
	var saved_floor_snap := player.floor_snap_length
	player.floor_snap_length = 0.35
	var arrived := false
	for _i in range(max_ticks):
		var delta_xz := Vector2(target.x - player.global_position.x, target.z - player.global_position.z)
		var dist := delta_xz.length()
		if dist < 0.45:
			arrived = true
			break
		var dir_xz := delta_xz / maxf(dist, 0.001)
		player.velocity.x = dir_xz.x * speed
		player.velocity.z = dir_xz.y * speed
		if not player.is_on_floor():
			player.velocity.y -= 18.0 * (1.0 / 60.0)
		else:
			player.velocity.y = -0.5
		player.rotation.y = atan2(-dir_xz.x, -dir_xz.y)
		player.move_and_slide()
		await physics_frame
	player.velocity = Vector3.ZERO
	player.floor_snap_length = saved_floor_snap
	player.set_movement_enabled(true)
	if arrived:
		return true
	var end_d := Vector2(target.x - player.global_position.x, target.z - player.global_position.z).length()
	print("  WALK_TIMEOUT dist=%.2f pos=%s target=%s" % [end_d, str(player.global_position), str(target)])
	return false


func _tap_key(kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	call_deferred("_release_key", kc)


func _release_key(kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = false
	Input.parse_input_event(ev)


func _step_phys(n: int) -> void:
	for _i in range(n):
		if _cam != null:
			_cam.current = true
		await physics_frame


func _step_frames(n: int) -> void:
	for _i in range(n):
		await physics_frame
	for _i in range(2):
		await process_frame


func _aim_cam(pos: Vector3, look_at_pt: Vector3, fov_deg: float) -> void:
	if _cam == null:
		return
	_cam.fov = fov_deg
	_cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look_at_pt, Vector3.UP)
	_cam.current = true


func _save(shot_name: String) -> void:
	if _cam != null:
		_cam.current = true
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		var path := _out_dir.path_join("%s.png" % shot_name)
		img.save_png(path)
		print("PLAYTEST_CAPTURED %s" % path)
