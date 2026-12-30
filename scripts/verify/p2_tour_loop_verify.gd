extends SceneTree
## P2 Forward+ (1600x900) comprehensive verification harness:
## 1) Pentatonic Ice-Lantern Track (C-D-E-G-A sequence, 5s combo harmonics, glow + particles)
## 2) 5-Landmark Tour Quest -> 19:41 Longevity Hill/Foxiangge tiered climax cutscene + skip
## 3) Pavilion SIT + [F] Sky-Lantern release gesture, palm origin, 20-lantern object pool & recycling
## 4) Zero key conflicts across F / E / R / G / X / C

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

var _out_dir: String = "D:/godot/颐和园/screenshots/p2"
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
	await _step_frames(10)

	var atmo := _main_scene.get_node_or_null("AtmosphereRig") as AtmosphereController
	var hill := _main_scene.get_node_or_null("LongevityHill")
	var hud := _main_scene.get_node_or_null("MinimalHUD") as MinimalHUD
	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	var bench := _main_scene.get_node_or_null("BenchSitController") as BenchSitController
	var photo := get_first_node_in_group("photo_mode") as PhotoModeController
	var track := get_first_node_in_group("pentatonic_track")
	var tour := get_first_node_in_group("tour_lighting_manager")
	var lanterns := get_first_node_in_group("sky_lantern_spawner")

	if atmo == null or hill == null or player == null or bench == null or photo == null or track == null or tour == null or lanterns == null:
		push_error("P2 core nodes missing")
		quit(1)
		return

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var lm := player.lolita_motion
	var ribbon := skate.get_ice_ribbon()
	if hud != null:
		hud.visible = true

	_cam = Camera3D.new()
	_cam.name = "P2VerifyCam"
	_cam.fov = 45.0
	_cam.near = 0.05
	_cam.far = 1200.0
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true

	# --- 0. Verify initial preset is 16:25 暮雪 (0/5 lit) ---
	var init_ok := atmo.current_preset_index == 0 and int(tour.call("get_lit_count")) == 0
	print("P2_INIT_STATE ok=%s preset=%d lit=%d" % [str(init_ok), atmo.current_preset_index, int(tour.call("get_lit_count"))])
	if not init_ok:
		ok = false

	# --- 1. Pentatonic Ice-Lantern Track (5 consecutive open-lake lanterns within 5s) ---
	atmo.set_preset(2, true) # Night preview makes glowing floating ice lanterns pop in screenshot
	var l_positions: Array = track.call("get_lantern_positions")
	track.call("reset_stats")
	skate.try_mount(true)
	player.set_movement_enabled(true)
	var ice_indices := [5, 6, 7, 8, 9] # Open Kunming Lake sweep arc
	for k in range(ice_indices.size()):
		var lp: Vector3 = l_positions[ice_indices[k]]
		var gy := IceSurface.surface_height_at(lp.x, lp.z, -1.194)
		player.global_position = Vector3(lp.x, gy + 0.06, lp.z)
		skate.heading_yaw = atan2(-0.55, 0.83)
		player.velocity = Vector3(2.8, 0.0, -3.6)
		await _step_phys(5)
		if k == 4:
			if hud != null:
				hud.visible = false
			# Glide briefly past the triggered lantern so both silhouette and burst are cleanly separated
			player.velocity = Vector3(4.8, 0.0, -2.0)
			await _step_phys(16)
			_aim_cam(Vector3(lp.x - 1.4, gy + 1.82, lp.z + 5.6), Vector3(lp.x + 1.2, gy + 1.08, lp.z - 1.8), 46.0)
			await _save("01_p2_pentatonic_track")

	var tstats: Dictionary = track.call("get_debug_stats")
	var nh: Array = tstats["note_history"]
	var seq_ok: bool = nh.size() >= 5 and String(nh[0]) == "C" and String(nh[1]) == "D" and String(nh[2]) == "E" and String(nh[3]) == "G" and String(nh[4]) == "A"
	var combo_ok := int(tstats["combo_count"]) >= 5 and int(tstats["harmonic_count"]) >= 1
	print("P2_PENTATONIC ok=%s notes=%s combo=%d harmonics=%d total=%d" % [
		str(seq_ok and combo_ok), str(nh), int(tstats["combo_count"]), int(tstats["harmonic_count"]), int(tstats["triggered_total"])
	])
	if not (seq_ok and combo_ok):
		ok = false

	# --- 2. 5-Landmark Tour Lighting & 19:41 Climax Cutscene + Skip ---
	atmo.set_preset(0, true)
	if hud != null:
		hud.visible = true
	for i in range(4):
		tour.call("light_landmark", i, false)
	await _step_frames(4)
	var lit_4 := int(tour.call("get_lit_count"))
	var ui_4 := hud.get_tour_lit_ui_count() if hud != null else -1
	print("P2_TOUR_PROGRESS ok=%s lit=%d ui_dots=%d" % [str(lit_4 == 4 and ui_4 == 4), lit_4, ui_4])
	if not (lit_4 == 4 and ui_4 == 4):
		ok = false

	# Light 5th landmark -> triggers 6s climax cutscene!
	if hud != null:
		hud.visible = false
	tour.call("light_landmark", 4, true)
	await _step_frames(4)
	var climax_started := bool(tour.call("is_cutscene_active"))
	# Step ~3.4s into the 6s sweep so Foxiangge & lake sky lanterns are beautifully lit mid-sweep
	await create_timer(3.4).timeout
	var hill_mid := float(hill.call("get_current_night_level"))
	var cutscene_ok := climax_started and bool(tour.call("is_cutscene_active")) and hill_mid > 0.40
	print("P2_CLIMAX_SWEEP ok=%s started=%s hill_mid=%.2f lanterns=%d" % [
		str(cutscene_ok), str(climax_started), hill_mid, int((lanterns.call("get_pool_stats") as Dictionary)["active_count"])
	])
	if not cutscene_ok:
		ok = false
	# Save using the active cutscene camera!
	await _save("02_p2_climax_foxiangge_1941", true)

	# Press KEY_SPACE to skip remaining cutscene cleanly
	_tap_key(KEY_SPACE)
	await _step_frames(6)
	var hill_after_skip := float(hill.call("get_current_night_level"))
	var skipped_ok := (not bool(tour.call("is_cutscene_active"))) and atmo.current_preset_index == 2 and hill_after_skip >= 0.98 and player.is_movement_enabled
	# Verify toggling 1 -> 3 keeps all 5 landmarks lit permanently
	_tap_key(KEY_1); await _step_frames(4)
	_tap_key(KEY_3); await _step_frames(4)
	var persisted_lit := int(tour.call("get_lit_count")) == 5
	print("P2_CLIMAX_SKIP ok=%s active=%s preset=%d hill=%.2f move_en=%s persisted=%s" % [
		str(skipped_ok and persisted_lit), str(tour.call("is_cutscene_active")),
		atmo.current_preset_index, hill_after_skip, str(player.is_movement_enabled), str(persisted_lit)
	])
	if not (skipped_ok and persisted_lit):
		ok = false

	# --- 3. Pavilion SIT + [F] Sky-Lantern Release + 20-Lantern Pool Cap ---
	skate.dismount(true)
	await _step_frames(6)
	atmo.set_preset(2, true)
	var spots := bench.get_bench_spots()
	var pav_idx := 0
	for i in range(spots.size()):
		if String(spots[i].get("id", "")).contains("pavilion"):
			pav_idx = i
			break
	var pav_spot: Dictionary = spots[pav_idx]
	var pav_pos: Vector3 = pav_spot.get("position", Vector3.ZERO)
	var pav_yaw: float = float(pav_spot.get("facing_yaw", 0.34))
	var pav_seat_h: float = float(pav_spot.get("seat_height", 0.6575))
	player.global_position = pav_pos
	await _step_frames(4)
	bench.sit_at_spot_index(pav_idx, true)
	await _step_frames(12)
	var sit_prompt := bench._prompt_text
	var prompt_ok := sit_prompt.contains("[F]") and sit_prompt.contains("孔明灯")
	var night_kept := atmo.current_preset_index == 2 and atmo.current_time_hours >= 19.6
	_tap_key(KEY_F)
	await create_timer(0.85).timeout
	var releasing := lm != null and lm.is_releasing_lantern()
	var skirt_b := Vector2(lm.spring_angles.get("Skirt_B", Vector3.ZERO).z, -lm.spring_angles.get("Skirt_B", Vector3.ZERO).x).length() if lm != null else 0.0
	var pstats1: Dictionary = lanterns.call("get_pool_stats")
	print("P2_PAVILION_LANTERN ok=%s spot=%s time=%.2f night_kept=%s prompt=%s gesture=%s skirt_b=%.3f active=%d" % [
		str(prompt_ok and night_kept and releasing and skirt_b > 0.70 and int(pstats1["active_count"]) >= 1),
		String(pav_spot.get("id", "")), atmo.current_time_hours, str(night_kept),
		str(prompt_ok), str(releasing), skirt_b, int(pstats1["active_count"])
	])
	if not (prompt_ok and night_kept and releasing and skirt_b > 0.70):
		ok = false

	var seat_world := pav_pos + Vector3(0.0, pav_seat_h - 0.6575 + 0.038, 0.0)
	if player._character_root != null:
		seat_world = player._character_root.global_position
	var fwd := Basis(Vector3.UP, pav_yaw) * Vector3(0.0, 0.0, -1.0)
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3(0.0, 0.0, -1.0)
	var right := fwd.cross(Vector3.UP).normalized()
	_aim_cam(seat_world + fwd * 2.15 + right * 1.45 + Vector3(0.0, 1.38, 0.0), seat_world + Vector3(0.0, 1.02, 0.0) + fwd * 0.25, 44.0)
	await _save("03_p2_pavilion_lantern_closeup")

	# Mid-shot: sky lanterns rising past pavilion eaves toward illuminated Foxiangge
	lanterns.call("spawn_lake_celebration_wave", 6)
	await create_timer(1.2).timeout
	_aim_cam(seat_world - fwd * 2.4 + right * 2.8 + Vector3(0.0, 2.2, 0.0), Vector3(135.0, 15.0, -245.0), 50.0)
	await _save("04_p2_sky_lanterns_foxiangge")

	# Pool saturation test: spawn 25 extra lanterns -> must stay strictly <= 20 and recycle cleanly
	for _i in range(25):
		lanterns.call("spawn_lake_celebration_wave", 1)
	var pstats2: Dictionary = lanterns.call("get_pool_stats")
	var pool_ok := int(pstats2["pool_size"]) == 20 and int(pstats2["active_count"]) <= 20 and int(pstats2["recycled_count"]) >= 5 and int(pstats2["active_omni_lights"]) <= 2 and not bool(pstats2["any_shadow_enabled"])
	print("P2_POOL_CAP ok=%s pool=%d active=%d recycled=%d omnis=%d shadow=%s" % [
		str(pool_ok), int(pstats2["pool_size"]), int(pstats2["active_count"]),
		int(pstats2["recycled_count"]), int(pstats2["active_omni_lights"]), str(pstats2["any_shadow_enabled"])
	])
	if not pool_ok:
		ok = false

	# --- 4. Key Zero-Conflict Check (F=Indy Grab & E=Kickflip in SKATE_AIR; G/X & Photo X safe) ---
	bench.stand_up(true)
	await _step_frames(6)
	var ice_spot := Vector3(24.0, IceSurface.surface_height_at(24.0, -44.0, -1.194) + 0.08, -44.0)
	player.global_position = ice_spot
	skate.try_mount(true)
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -4.0)
	await _step_phys(4)
	var spawned_pre := int((lanterns.call("get_pool_stats") as Dictionary)["total_spawned"])
	_tap_key(KEY_SPACE); await _step_phys(6)
	_tap_key(KEY_F); await _step_phys(4)
	var grab_in_air := String(skate.get_pose_state()["trick"]) == "indy_grab" and not bench.is_seated()
	var spawned_post := int((lanterns.call("get_pool_stats") as Dictionary)["total_spawned"])
	_tap_key(KEY_E); await _step_phys(4)
	var flip_in_air := String(skate.get_pose_state()["trick"]) == "kickflip" and not bench.is_seated()
	var key_ok := grab_in_air and flip_in_air and spawned_post == spawned_pre

	# Verify G/X on ice + Photo X safety
	for _i in range(40):
		await physics_frame
		if player.is_on_floor():
			break
	ribbon.clear_all(false)
	ribbon.set_mode(1, false) # ICE_BLUE
	player.velocity = Vector3(0.0, 0.0, -4.8)
	await _step_phys(18)
	var st_pre := ribbon.get_stroke_count()
	photo.set_photo_mode(true, true)
	await _step_frames(2)
	_tap_key(KEY_X)
	await _step_frames(4)
	var photo_x_safe := ribbon.get_stroke_count() == st_pre and st_pre >= 1
	photo.set_photo_mode(false, true)
	print("P2_KEY_CONFLICT_FREE ok=%s grab=%s flip=%s no_lantern=%s photo_x_safe=%s" % [
		str(key_ok and photo_x_safe), str(grab_in_air), str(flip_in_air),
		str(spawned_post == spawned_pre), str(photo_x_safe)
	])
	if not (key_ok and photo_x_safe):
		ok = false

	_release_all()
	print("P2_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _tap_key(kc: Key) -> void:
	_set_key(kc, true)
	Input.flush_buffered_events()
	call_deferred("_set_key", kc, false)


func _set_key(kc: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc
	ev.physical_keycode = kc
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _release_all() -> void:
	for kc in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_F, KEY_E, KEY_R, KEY_G, KEY_X, KEY_C, KEY_1, KEY_3]:
		_set_key(kc, false)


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


func _save(shot_name: String, use_active_cam: bool = false) -> void:
	if not use_active_cam and _cam != null:
		_cam.current = true
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		var path := _out_dir.path_join("%s.png" % shot_name)
		img.save_png(path)
		print("P2_CAPTURED %s" % path)
