extends SceneTree
## M1 Forward+ showcase & telemetry verification for 55-deg snowboard stance,
## orthogonal carving physics, soft decoupling, and SKATE_AIR bench gating.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/m1"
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

	await _step_frames(6)

	var hud := _main_scene.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	var atmo := _main_scene.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)

	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker not found")
		quit(1)
		return

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var lm := player.lolita_motion
	var bench := _main_scene.get_node_or_null("BenchSitController") as BenchSitController
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var decouple := player.get_node_or_null("VisualDecoupleRoot") as Node3D
	var char_root := player.find_child("CharacterRoot", true, false) as Node3D
	var mount := player.find_child("SkateboardMount", true, false) as Node3D

	player.set_third_person(true)
	_cam = Camera3D.new()
	_cam.name = "M1VerifyCam"
	_cam.fov = 42.0
	_cam.near = 0.05
	_cam.far = 900.0
	_cam.cull_mask = 0xFFFFF
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true
	var bone_cnt := skel.get_bone_count() if skel != null else 0
	var sec_cnt := lm.get_secondary_bone_names().size() if lm != null else 0
	var has_lib := lm.has_extras_library() if lm != null else false
	print("M1_BONES=%d SECONDARY=%d HAS_EXTRAS=%s" % [bone_cnt, sec_cnt, str(has_lib)])
	if bone_cnt != 81 or sec_cnt != 16 or not has_lib:
		ok = false

	var decouple_ok := decouple != null and char_root != null and mount != null and char_root.get_parent() == decouple and mount.get_parent() == decouple
	print("M1_DECOUPLE_HIERARCHY=%s LEGACY_CLEAN=%s" % [str(decouple_ok), str(skate != null and skate.is_using_snowskate())])
	if not decouple_ok or skate == null:
		ok = false

	# Ground on outdoor snow promenade near (6.0, -22.0) heading -Z toward lake
	var snow_y := _ground_height(6.0, -22.0)
	player.global_position = Vector3(6.0, snow_y + 0.04, -22.0)
	player.set_look_angles(0.0, 0.0)
	player.force_refresh_surface(true)
	await _step_frames(6)

	skate.try_mount(true)
	await _step_frames(18)
	var stance_deg := rad_to_deg(char_root.rotation.y)
	print("M1_STANCE_YAW_DEG=%.2f SUBSTATE=%d" % [stance_deg, int(skate.get_sub_state())])
	if absf(stance_deg - (-55.0)) > 4.0:
		ok = false

	# 1. Stationary Stand
	_set_key(KEY_S, true)
	await _sim_time(player, 0.65)
	_set_key(KEY_S, false)
	await _sim_time(player, 0.45)
	_log_pose("01_stand", player, skate, skel, mount)
	await _snap_rider_cam(player, Vector3(-1.35, 1.05, -1.95), Vector3(0.0, 0.80, 0.0), "01_m1_stand")

	# 2. Push
	_set_key(KEY_W, true)
	await _sim_time(player, 0.24)
	_log_pose("02_push", player, skate, skel, mount)
	await _snap_rider_cam(player, Vector3(1.65, 1.00, -1.55), Vector3(0.0, 0.76, 0.0), "02_m1_push")

	# 3. Cruise (Skate_Idle — continue steady push-off past 0.80s into clean planted cruise)
	await _sim_time(player, 0.92)
	_log_pose("03_cruise", player, skate, skel, mount)
	await _snap_rider_cam(player, Vector3(-1.55, 1.02, -1.85), Vector3(0.0, 0.78, 0.0), "03_m1_cruise")

	# 4. Tuck Sprint (Shift + W)
	_set_key(KEY_SHIFT, true)
	await _sim_time(player, 1.15)
	_log_pose("04_tuck", player, skate, skel, mount)
	await _snap_rider_cam(player, Vector3(-1.85, 0.88, -1.35), Vector3(0.0, 0.68, 0.0), "04_m1_tuck_sprint")
	_set_key(KEY_SHIFT, false)
	_set_key(KEY_W, false)

	# 5. Move to Kunming Lake wide ice/snow area for high-speed carving left & right + brake
	var ice_pos := Vector3(52.0, _ground_height(52.0, -96.0) + 0.04, -96.0)
	player.global_position = ice_pos
	player.set_look_angles(0.0, 0.0)
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -4.4)
	await _sim_time(player, 0.20)

	# Carve Left (A + W)
	_set_key(KEY_W, true)
	_set_key(KEY_A, true)
	await _sim_time(player, 0.65)
	var slip_l := skate.lateral_slip
	var spray_l_em := (skate.get_node_or_null("../VisualDecoupleRoot/SkateboardMount/SnowSprayLeft") as GPUParticles3D)
	var spray_r_em := (skate.get_node_or_null("../VisualDecoupleRoot/SkateboardMount/SnowSprayRight") as GPUParticles3D)
	print("M1_CARVE_LEFT v_fwd=%.2f lat_slip=%.3f edging=%.2f surface=%s sprayR=%s sprayL=%s" % [
		skate.v_fwd, slip_l, skate.edging, skate.surface_kind,
		str(spray_r_em.emitting if spray_r_em != null else false),
		str(spray_l_em.emitting if spray_l_em != null else false)
	])
	_log_pose("05_carve_left", player, skate, skel, mount)
	await _snap_rider_cam_heading(player, skate.heading_yaw, Vector3(-1.45, 0.96, -1.95), Vector3(0.0, 0.72, 0.0), "05_m1_carve_left")
	_set_key(KEY_A, false)

	# Carve Right (D + W)
	_set_key(KEY_D, true)
	await _sim_time(player, 0.75)
	var slip_r := skate.lateral_slip
	print("M1_CARVE_RIGHT v_fwd=%.2f lat_slip=%.3f edging=%.2f surface=%s sprayL=%s sprayR=%s" % [
		skate.v_fwd, slip_r, skate.edging, skate.surface_kind,
		str(spray_l_em.emitting if spray_l_em != null else false),
		str(spray_r_em.emitting if spray_r_em != null else false)
	])
	_log_pose("06_carve_right", player, skate, skel, mount)
	await _snap_rider_cam_heading(player, skate.heading_yaw, Vector3(1.45, 0.96, -1.95), Vector3(0.0, 0.72, 0.0), "06_m1_carve_right")
	_set_key(KEY_D, false)
	_set_key(KEY_W, false)

	# 7. Side Powerslide Brake (S)
	_set_key(KEY_S, true)
	await _sim_time(player, 0.28)
	_log_pose("07_brake", player, skate, skel, mount)
	await _snap_rider_cam_heading(player, skate.heading_yaw, Vector3(1.75, 0.94, -1.75), Vector3(0.0, 0.72, 0.0), "07_m1_brake")
	_set_key(KEY_S, false)

	# Stress-test: rapid A/D wiggle soft speed cap (must not infinitely accelerate)
	player.velocity = Vector3(0.0, 0.0, -5.0)
	skate.heading_yaw = 0.0
	var max_wiggle_spd := 0.0
	for alt_i in range(8):
		_set_key(KEY_A if (alt_i % 2 == 0) else KEY_D, true)
		_set_key(KEY_D if (alt_i % 2 == 0) else KEY_A, false)
		await _sim_time(player, 0.14)
		max_wiggle_spd = maxf(max_wiggle_spd, skate.get_planar_speed())
	_set_key(KEY_A, false)
	_set_key(KEY_D, false)
	var surf_cap := 8.64 if skate.surface_kind == "ice" else 6.75
	print("M1_WIGGLE_MAX_SPD=%.2f SOFT_CAP_LIMIT=%.2f SURF=%s" % [max_wiggle_spd, surf_cap, skate.surface_kind])
	if max_wiggle_spd > surf_cap:
		ok = false

	# Test SKATE_AIR blocks BenchSitController + 0.42s trick-cam restore buffer
	if bench != null:
		var test_spots := bench.get_bench_spots()
		var test_sp: Vector3 = (test_spots[0].get("position", Vector3(1.86, 0.0, -34.0)) as Vector3) if not test_spots.is_empty() else Vector3(1.86, 0.0, -34.0)
		var g_pos := Vector3(test_sp.x + 0.85, _ground_height(test_sp.x + 0.85, test_sp.z) + 0.02, test_sp.z)
		player.global_position = g_pos
		player.velocity = Vector3.ZERO
		await _step_frames(10)
		var ground_near_bench := bench.is_near_bench()
		_set_key(KEY_SPACE, true)
		await _sim_time(player, 0.08)
		_set_key(KEY_SPACE, false)
		await _sim_time(player, 0.12)
		var is_air := player.is_skating_air()
		var blocked_call := not bench.sit_at_nearest_bench(false)
		var blocked_e_evt := InputEventKey.new()
		blocked_e_evt.keycode = KEY_E
		blocked_e_evt.physical_keycode = KEY_E
		blocked_e_evt.pressed = true
		Input.parse_input_event(blocked_e_evt)
		await _step_frames(3)
		blocked_e_evt.pressed = false
		Input.parse_input_event(blocked_e_evt)
		var air_blocks_seat := is_air and blocked_call and (not bench.is_near_bench()) and (not bench.is_seated())
		print("M1_AIR_BLOCKS_SEAT=%s ground_near=%s is_air=%s near_bench=%s seated=%s spot=%s" % [
			str(air_blocks_seat), str(ground_near_bench), str(is_air), str(bench.is_near_bench()), str(bench.is_seated()), str(test_sp)
		])
		if not (air_blocks_seat and ground_near_bench):
			ok = false
		# Land cleanly before seat regression
		await _sim_time(player, 0.85)

	# 1P Trick-camera 0.42s restore buffer test using wall-clock SceneTree timers
	player.set_third_person(false)
	player.begin_trick_camera()
	await _step_frames(2)
	player.end_trick_camera()
	await create_timer(0.18).timeout
	var mid_target := player._spring_target
	var still_buffered := mid_target > 1.0
	await create_timer(0.32).timeout
	var end_target := player._spring_target
	var restored_after_buf := is_zero_approx(end_target)
	print("M1_TRICK_CAM_BUFFER_OK=%s mid_target=%.2f end_target=%.2f" % [
		str(still_buffered and restored_after_buf), mid_target, end_target
	])
	if not (still_buffered and restored_after_buf):
		ok = false

	# 8. Pavilion Sit regression check (wait >= 1.25s for Walk->Sit crossfade + Sit_Idle settle)
	player.set_third_person(true)
	skate.dismount(true)
	await _sim_time(player, 0.35)
	if bench != null:
		var spots := bench.get_bench_spots()
		var pav_idx := -1
		for idx in range(spots.size()):
			if String(spots[idx].get("id", "")) == "pavilion_west_center":
				pav_idx = idx
				break
		if pav_idx < 0:
			for idx in range(spots.size()):
				if bool(spots[idx].get("is_pavilion", false)):
					pav_idx = idx
					break
		if pav_idx >= 0:
			var sp: Dictionary = spots[pav_idx]
			var sp_pos: Vector3 = sp.get("position", Vector3(-2.26, 0.0, -55.0))
			player.global_position = sp_pos
			bench.sit_at_spot_index(pav_idx, true)
			await _sim_time(player, 1.35)
			var sit_decouple_id := decouple.transform.is_equal_approx(Transform3D.IDENTITY)
			var sit_node := String(lm._playback.get_current_node()) if (lm != null and lm._playback != null) else ""
			var thigh_deg := 0.0
			if skel != null:
				var lu_id := lm._find_bone_by_suffix("leftupleg") if lm != null else -1
				if lu_id >= 0:
					thigh_deg = rad_to_deg(skel.get_bone_pose_rotation(lu_id).get_euler().x)
			print("M1_PAVILION_SIT=%s DECOUPLE_ID=%s SIT_NODE=%s THIGH_DEG=%.1f SEAT_ID=%s" % [
				str(bench.is_seated()), str(sit_decouple_id), sit_node, thigh_deg, String(sp.get("id", ""))
			])
			if not bench.is_seated() or not sit_decouple_id or sit_node != "Sit":
				ok = false
			var look := sp_pos + Vector3(0.02, 0.72, 0.0)
			_cam.global_transform = Transform3D(Basis.IDENTITY, sp_pos + Vector3(1.25, 0.88, 1.15)).looking_at(look, Vector3.UP)
			await _step_frames(4)
			await _save("08_m1_pavilion_sit_regression")

	_release_all_keys()
	print("M1_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _set_key(kc: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc
	ev.physical_keycode = kc
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _release_all_keys() -> void:
	for kc in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_SPACE, KEY_E]:
		_set_key(kc, false)


func _step_frames(n: int) -> void:
	for _i in range(n):
		await physics_frame
	for _i in range(2):
		await process_frame


func _sim_time(player: WalkerController, sec: float) -> void:
	var steps := maxi(1, int(round(sec * 60.0)))
	for _i in range(steps):
		if _cam != null:
			_cam.current = true
		await physics_frame
	await process_frame
	if player != null:
		pass


func _log_pose(tag: String, player: WalkerController, skate: SkateStateModule, skel: Skeleton3D, mount: Node3D) -> void:
	var l_foot_y := 0.0
	var r_foot_y := 0.0
	var deck_y := mount.global_position.y if mount != null else 0.0
	var lm := player.lolita_motion
	if skel != null and lm != null:
		var lf := lm._find_bone_by_suffix("lefttoebase")
		var rf := lm._find_bone_by_suffix("righttoebase")
		if lf < 0:
			lf = lm._find_bone_by_suffix("leftfoot")
		if rf < 0:
			rf = lm._find_bone_by_suffix("rightfoot")
		if lf >= 0:
			l_foot_y = (skel.global_transform * skel.get_bone_global_pose(lf)).origin.y - deck_y
		if rf >= 0:
			r_foot_y = (skel.global_transform * skel.get_bone_global_pose(rf)).origin.y - deck_y
	print("M1_POSE %s anim=%s spd=%.2f norm=%.2f carve=%.2f v_fwd=%.2f slip=%.2f lt_above=%.3f rt_above=%.3f" % [
		tag, player._current_anim, skate.get_planar_speed(), skate.speed_norm,
		skate.lean_ratio, skate.v_fwd, skate.lateral_slip, l_foot_y, r_foot_y
	])


func _snap_rider_cam(player: WalkerController, local_off: Vector3, focus_off: Vector3, filename: String) -> void:
	await _snap_rider_cam_heading(player, 0.0, local_off, focus_off, filename)


func _snap_rider_cam_heading(player: WalkerController, yaw: float, local_off: Vector3, focus_off: Vector3, filename: String) -> void:
	var rot := Basis(Vector3.UP, yaw)
	var focus := player.global_position + focus_off
	var eye := player.global_position + rot * local_off
	_cam.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(focus, Vector3.UP)
	_cam.current = true
	await process_frame
	await process_frame
	await _save(filename)


func _ground_height(x: float, z: float) -> float:
	var space := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 12.0, z), Vector3(x, -4.0, z))
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return float((hit["position"] as Vector3).y)
	return 0.0


func _save(tag: String) -> void:
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png("%s/%s.png" % [_out_dir, tag])
