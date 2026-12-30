extends SceneTree
## M2 Forward+ (1600x900) comprehensive verification harness:
## 1) Reusable GrindRail deployment across IcePlayground, LakesidePromenade & curved BridgeApproach (0 legacy meta)
## 2) Falling magnetic assist + Curve3D Boardslide + floor speed + ice sparks/chips + open-lake 3P offset + Space pop-off
## 3) Coyote Time + Double Jump + shockwave mist ring
## 4) Air tricks (Q=360 Spin, E=Kickflip, F=Indy Grab), air E blocking BenchSit, C-key Photo Mode true freeze
## 5) <0.6m descent auto-leveling + landing burst/FOV kick/Skate_Land + 1P->3P->0.42s restore buffer

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const GrindRailScript := preload("res://scripts/world/grind_rail.gd")

var _out_dir: String = "D:/godot/颐和园/screenshots/m2"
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

	await _step_frames(8)

	var hud := _main_scene.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	var atmo := _main_scene.get_node_or_null("AtmosphereRig") as AtmosphereController
	if atmo != null:
		atmo.set_preset(0, true)

	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	var photo := get_first_node_in_group("photo_mode") as PhotoModeController
	var bench := _main_scene.get_node_or_null("BenchSitController") as BenchSitController
	if player == null or photo == null:
		push_error("PlayerWalker or PhotoModeController missing")
		quit(1)
		return

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var lm := player.lolita_motion
	var decouple := player.get_node_or_null("VisualDecoupleRoot") as Node3D
	var char_root := player.find_child("CharacterRoot", true, false) as Node3D
	var mount := player.find_child("SkateboardMount", true, false) as Node3D

	if lm != null and lm.breath != null:
		lm.breath.visible = false

	player.set_third_person(true)
	_cam = Camera3D.new()
	_cam.name = "M2VerifyCam"
	_cam.fov = 42.0
	_cam.near = 0.05
	_cam.far = 900.0
	_cam.cull_mask = 0xFFFFF
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true

	# --- 1. GrindRail Deployment & Zero Legacy Meta ---
	var rails: Array[Node] = get_nodes_in_group("grind_rails")
	var legacy_meta_cnt := _count_legacy_grind_meta(_main_scene)
	print("M2_RAILS count=%d legacy_meta=%d" % [rails.size(), legacy_meta_cnt])
	if rails.size() < 10 or legacy_meta_cnt > 0:
		ok = false

	var ap := lm.anim_player if lm != null else null
	var has_grab := ap != null and ap.has_animation("extras/Skate_Grab_Indy")
	var has_grind := ap != null and ap.has_animation("extras/Skate_Grind_Balance")
	var has_djump := ap != null and ap.has_animation("extras/Skate_DoubleJump")
	var has_land := ap != null and ap.has_animation("extras/Skate_Land")
	var grab_tracks := ap.get_animation("extras/Skate_Grab_Indy").get_track_count() if has_grab else 0
	print("M2_ANIMS has_grab=%s has_grind=%s has_djump=%s has_land=%s grab_tracks=%d" % [
		str(has_grab), str(has_grind), str(has_djump), str(has_land), grab_tracks
	])
	if not (has_grab and has_grind and has_djump and has_land and grab_tracks >= 20):
		ok = false

	# --- 2. Promenade Balustrade Magnet Snap + Boardslide + Open-Lake 3P Offset + Space Pop-off ---
	player.set_movement_enabled(true)
	player.global_position = Vector3(9.58, _ground_height(9.58, -8.5, [player.get_rid()]) + 0.04, -8.5)
	player.set_look_angles(0.0, 0.0)
	await _step_frames(4)
	skate.try_mount(true)
	skate.heading_yaw = atan2(-0.34, 0.94) # (-sin, -cos): +X toward 10.22 rail and -Z north along promenade
	player.velocity = Vector3(1.55, 0.0, -4.4)
	_tap_key(KEY_SPACE) # Ollie toward rail (x=10.22, y=0.975)
	var snapped_grind := false
	for _i in range(72):
		if _cam != null:
			_cam.current = true
		await physics_frame
		if skate.is_grinding():
			snapped_grind = true
			break
		# Trigger double jump mid-flight if still below 1.25m on ascent to easily reach top of balustrade
		if player.velocity.y < 0.8 and not skate._double_jump_used and player.global_position.y < 1.20:
			_tap_key(KEY_SPACE)
	await _sim_frames(player, 18)

	var rail_y_ok := absf(player.global_position.y - 0.979) < 0.035
	var grind_spd := skate.get_planar_speed()
	var board_slide_deg := rad_to_deg(absf(skate.get_grind_board_yaw()))
	var fx_ok := skate._sparks != null and skate._sparks.emitting and skate._grind_ice_chips != null and skate._grind_ice_chips.emitting
	var open_offset := player._skate_shoulder_offset()
	print("M2_GRIND_PROMENADE snapped=%s rail_y=%.3f y_ok=%s spd=%.2f boardslide_deg=%.1f fx=%s shoulder_off=%.2f" % [
		str(snapped_grind), player.global_position.y, str(rail_y_ok), grind_spd, board_slide_deg, str(fx_ok), open_offset
	])
	if not (snapped_grind and rail_y_ok and grind_spd >= 3.2 and board_slide_deg >= 65.0 and fx_ok and absf(open_offset) > 1.0):
		ok = false

	var gpos := player.global_position
	_aim_cam(gpos + Vector3(2.35, 0.95, -1.75), gpos + Vector3(0.0, 0.78, 0.0), 40.0)
	await _save("01_m2_grind_promenade")

	# Space pop-off from grind (drain any catch-up physics step from save_png first)
	await process_frame
	var was_grinding := skate.is_grinding()
	if not was_grinding:
		print("M2_GRIND_POP_OFF ok=false was_grinding=false vy=%.2f sub=%d" % [player.velocity.y, int(skate.get_sub_state())])
		ok = false
	else:
		_tap_key(KEY_SPACE)
		await _sim_frames(player, 3)
		var popped_off := (not skate.is_grinding()) and skate.is_airborne() and player.velocity.y > 2.2
		print("M2_GRIND_POP_OFF ok=%s was_grinding=true vy=%.2f sub=%d" % [str(popped_off), player.velocity.y, int(skate.get_sub_state())])
		if not popped_off:
			ok = false

	# --- 3. Curved BridgeApproach Inner Curb GrindRail Climbing Arch ---
	var bridge_rail: GrindRailScript = null
	for n in rails:
		if n is GrindRailScript and (n as GrindRailScript).rail_id == "BridgeEastCurvedRail":
			bridge_rail = n as GrindRailScript
			break
	var curve_climb_ok := false
	if bridge_rail != null:
		var s_mid: Dictionary = bridge_rail.sample_at_offset(bridge_rail.get_rail_length() * 0.36)
		var pt0: Vector3 = s_mid["point"]
		var tan0: Vector3 = (s_mid["tangent"] as Vector3).normalized()
		if tan0.z < 0.0:
			tan0 = -tan0
		skate._grind_cooldown = 0.0
		skate._jump_buffer = 0.0
		skate._active_grind_rail = null
		skate._double_jump_used = false
		player.global_position = pt0 + Vector3(-0.22, 0.24, 0.0)
		player.velocity = tan0 * 4.4 + Vector3(0.0, -0.8, 0.0)
		skate.mode = SkateStateModule.Mode.JUMP_1
		skate.sub_state = SkateStateModule.SubState.SKATE_AIR
		var curve_snapped := false
		for _i in range(25):
			await physics_frame
			if skate.is_grinding():
				curve_snapped = true
				break
		var y_start := player.global_position.y
		await _sim_time(0.55)
		var y_end := player.global_position.y
		curve_climb_ok = curve_snapped and (y_end > y_start + 0.08) and skate.get_planar_speed() >= 3.4 and skate.is_grinding()
		print("M2_GRIND_BRIDGE_CURVE snapped=%s y0=%.3f y1=%.3f spd=%.2f ok=%s" % [
			str(curve_snapped), y_start, y_end, skate.get_planar_speed(), str(curve_climb_ok)
		])
		var bg_pos := player.global_position
		_aim_cam(bg_pos + Vector3(-2.35, 0.88, -1.85), bg_pos + Vector3(0.10, 0.70, 0.0), 42.0)
		await _save("02_m2_grind_bridge_curve")
	if not curve_climb_ok:
		ok = false

	# Exit grind cleanly onto open snow area (x=6.0, z=-36.0)
	skate.dismount(true)
	await _step_frames(6)

	# --- 4. Coyote Time + Double Jump + Snow-Mist Shockwave Ring ---
	var open_snow := Vector3(6.0, _ground_height(6.0, -36.0, [player.get_rid()]) + 0.04, -36.0)
	player.global_position = open_snow
	player.set_look_angles(0.0, 0.0)
	skate.try_mount(true)
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -4.0)
	await _step_frames(6)
	_tap_key(KEY_SPACE) # 1st Ollie
	await _sim_time(0.24)
	_tap_key(KEY_SPACE) # Double Jump mid-air
	await _sim_frames(player, 4)
	var ring_active := skate.is_double_jump_ring_active()
	var djump_ok := skate._double_jump_used and player.velocity.y > 2.8 and ring_active
	print("M2_DOUBLE_JUMP_RING ok=%s used=%s vy=%.2f ring=%s" % [
		str(djump_ok), str(skate._double_jump_used), player.velocity.y, str(ring_active)
	])
	if not djump_ok:
		ok = false
	var dj_pos := player.global_position
	_aim_cam(dj_pos + Vector3(-3.15, 1.12, -3.05), dj_pos + Vector3(0.0, 0.92, 0.0), 44.0)
	await _save("03_m2_double_jump_ring")

	# Wait to land smoothly
	await _wait_until_grounded(player, 2.0)

	# --- 5A. Air E Blocks BenchSit near PavilionWestCenter ---
	var pav_air_pos := Vector3(-1.55, _ground_height(-1.55, -55.0, [player.get_rid()]) + 0.04, -55.0)
	player.global_position = pav_air_pos
	player.velocity = Vector3(0.0, 0.0, 0.0)
	await _step_frames(4)
	_tap_key(KEY_SPACE) # Ollie straight into SKATE_AIR beside pavilion bench
	await _sim_time(0.10)
	_tap_key(KEY_E) # E should start kickflip, NOT trigger BenchSitController!
	await _sim_frames(player, 4)
	var air_e_ok := String(skate.get_pose_state()["trick"]) == "kickflip" and (bench == null or not bench.is_seated())
	print("M2_AIR_E_BLOCKS_SIT ok=%s trick=%s seated=%s" % [
		str(air_e_ok), String(skate.get_pose_state()["trick"]), str(bench.is_seated() if bench != null else false)
	])
	if not air_e_ok:
		ok = false
	await _wait_until_grounded(player, 1.8)

	# --- 5B/C/D. Q=360 Spin, E=Kickflip, F=Indy Grab + C-Key Photo Mode Freeze ---
	var trick_spot := Vector3(7.5, _ground_height(7.5, -58.0, [player.get_rid()]) + 0.04, -58.0)

	# 5B: Q -> 360 Spin + Photo Freeze verification over 15 frames
	player.global_position = trick_spot
	player.set_look_angles(0.0, 0.0)
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -3.4)
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.14)
	_tap_key(KEY_SPACE)
	await _sim_frames(player, 3)
	_tap_key(KEY_Q)
	await _sim_time(0.26)
	photo.set_photo_mode(true, true)
	await _step_frames(2)
	var frozen_ok := photo.is_action_frozen()
	var q_pre := decouple.quaternion
	var spin_pre := skate.get_air_spin_yaw()
	var spark_spd := skate._sparks.speed_scale if skate._sparks != null else -1.0
	await _step_frames(15)
	var q_delta := q_pre.angle_to(decouple.quaternion)
	var spin_delta := absf(spin_pre - skate.get_air_spin_yaw())
	var spin_freeze_ok := frozen_ok and q_delta < 0.0005 and spin_delta < 0.0005 and absf(spin_pre) > 0.7 and is_zero_approx(spark_spd)
	print("M2_TRICK_SPIN360_FREEZE ok=%s spin_deg=%.1f q_delta=%.5f p_spd=%.1f" % [
		str(spin_freeze_ok), rad_to_deg(spin_pre), q_delta, spark_spd
	])
	if not spin_freeze_ok:
		ok = false
	var s_pos := player.global_position
	photo.set_camera_pose(s_pos + Vector3(-1.85, 0.85, -2.05), s_pos + Vector3(0.0, 0.72, 0.0), 42.0)
	await _save("04_m2_trick_spin360", true)
	photo.set_photo_mode(false, true)
	_cam.current = true
	await _wait_until_grounded(player, 2.5)

	# 5C: E -> Kickflip frozen mid-roll
	player.global_position = trick_spot
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -3.4)
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.14)
	_tap_key(KEY_SPACE)
	await _sim_frames(player, 3)
	_tap_key(KEY_E)
	await _sim_time(0.22)
	photo.set_photo_mode(true, true)
	await _step_frames(2)
	var board_roll := skate._board.rotation.z if skate._board != null else 0.0
	var board_drop := skate._board.position.y if skate._board != null else 0.0
	var flip_ok := absf(board_roll) > 0.8 and board_drop < -0.02
	print("M2_TRICK_KICKFLIP ok=%s roll_deg=%.1f drop=%.3f" % [str(flip_ok), rad_to_deg(board_roll), board_drop])
	if not flip_ok:
		ok = false
	var k_pos := player.global_position
	photo.set_camera_pose(k_pos + Vector3(2.25, 0.68, -2.15), k_pos + Vector3(0.0, 0.72, 0.0), 40.0)
	await _save("05_m2_trick_kickflip", true)
	photo.set_photo_mode(false, true)
	_cam.current = true
	await _wait_until_grounded(player, 2.5)

	# 5D: F -> Indy Grab frozen with front skirt guard
	player.global_position = trick_spot
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -3.4)
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.14)
	_tap_key(KEY_SPACE)
	await _sim_frames(player, 3)
	_tap_key(KEY_F)
	await _sim_time(0.28)
	photo.set_photo_mode(true, true)
	await _step_frames(2)
	var grab_val := float(skate.get_pose_state()["grab"])
	var skirt_f := _measure_skirt_flare(lm, "Skirt_F")
	var grab_ok := grab_val > 0.70 and skirt_f > 0.24
	print("M2_TRICK_INDY_GRAB ok=%s grab=%.2f skirt_f=%.3f" % [str(grab_ok), grab_val, skirt_f])
	if not grab_ok:
		ok = false
	var g_pos := player.global_position
	photo.set_camera_pose(g_pos + Vector3(2.05, 0.78, -2.05), g_pos + Vector3(0.0, 0.74, 0.0), 40.0)
	await _save("06_m2_trick_indy_grab", true)
	photo.set_photo_mode(false, true)
	_cam.current = true
	await _wait_until_grounded(player, 2.5)

	# --- 6A. <0.60m Auto-Leveling + Clean Landing Burst / FOV Kick / Skate_Land ---
	var g_y := _ground_height(7.5, -58.0, [player.get_rid()])
	player.global_position = Vector3(7.5, g_y + 2.35, -58.0)
	skate.heading_yaw = 0.0
	skate.mode = SkateStateModule.Mode.JUMP_1
	skate.sub_state = SkateStateModule.SubState.SKATE_AIR
	skate._double_jump_used = false
	skate._air_trick_count = 0
	skate._auto_leveling = false
	skate._air_spin_yaw = 0.0
	skate._board_flip_roll = 0.0
	player.velocity = Vector3(0.0, -0.4, -3.5)
	for _i in range(3):
		await physics_frame
	var fired_late_spin := false
	for _i in range(180):
		await physics_frame
		if not fired_late_spin and skate._air_height_above_ground > 0.85 and skate._air_height_above_ground < 1.55:
			_tap_key(KEY_Q)
			fired_late_spin = true
		if player.is_on_floor():
			break
	await _sim_frames(player, 3) # right inside Skate_Land knee compression!
	var linfo: Dictionary = skate.get_last_land_info()
	var saw_auto := bool(linfo.get("auto_leveled", false))
	var touch_err := float(linfo.get("touch_err", 9.9))
	var burst_ok := bool(linfo.get("burst_active", false))
	var land_ok := fired_late_spin and saw_auto and touch_err < 0.22 and player._land_fov_kick > 1.5 and burst_ok
	print("M2_AUTO_LEVEL_LAND ok=%s fired=%s auto=%s touch_err_rad=%.3f fov_kick=%.2f burst=%s" % [
		str(land_ok), str(fired_late_spin), str(saw_auto), touch_err, player._land_fov_kick, str(burst_ok)
	])
	if not land_ok:
		ok = false
	var l_pos := player.global_position
	_aim_cam(l_pos + Vector3(-2.10, 0.92, -2.20), l_pos + Vector3(0.0, 0.75, 0.0), 40.0)
	await _save("07_m2_auto_level_land")

	# --- 6B. 1P -> 3P Trick Pull-Out & 0.42s Buffer Restore ---
	await _sim_time(0.55)
	player.set_third_person(false)
	await _sim_time(0.35)
	player.global_position = trick_spot
	player.velocity = Vector3(0.0, 0.0, -3.2)
	_tap_key(KEY_SPACE)
	await _sim_time(0.10)
	_tap_key(KEY_Q)
	await _step_frames(4)
	var pulled_out_3p := player._spring_target > 2.5
	await _wait_until_grounded(player, 2.5)
	await create_timer(0.15).timeout
	var still_buffered := player._spring_target > 1.0
	await create_timer(0.42).timeout
	var restored_1p := is_zero_approx(player._spring_target)
	print("M2_1P_TRICK_CAM ok=%s pull3p=%s mid=%.2f end=%.2f" % [
		str(pulled_out_3p and still_buffered and restored_1p), str(pulled_out_3p),
		1.0 if still_buffered else 0.0, player._spring_target
	])
	if not (pulled_out_3p and still_buffered and restored_1p):
		ok = false

	_release_all_keys()
	print("M2_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _count_legacy_grind_meta(node: Node) -> int:
	var c := 0
	if node.has_meta("grind_a") or node.has_meta("grind_b"):
		c += 1
	for ch in node.get_children():
		c += _count_legacy_grind_meta(ch)
	return c


func _measure_skirt_flare(lm: LolitaMotion, bname: String) -> float:
	if lm == null:
		return 0.0
	var a: Vector3 = lm.spring_angles.get(bname, Vector3.ZERO)
	return Vector2(a.z, -a.x).length()


func _wait_until_grounded(player: WalkerController, timeout_sec: float) -> void:
	var steps := int(round(timeout_sec * 60.0))
	for _i in range(steps):
		await physics_frame
		if player != null and player.is_on_floor():
			break
	await _step_frames(6)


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


func _release_all_keys() -> void:
	for kc in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_SPACE, KEY_Q, KEY_E, KEY_F, KEY_C]:
		_set_key(kc, false)


func _step_frames(n: int) -> void:
	for _i in range(n):
		await physics_frame
	for _i in range(2):
		await process_frame


func _sim_frames(player: WalkerController, n: int) -> void:
	for _i in range(n):
		if _cam != null and not (player != null and player.is_photo_mode_active()):
			_cam.current = true
		await physics_frame
	await process_frame


func _sim_time(sec: float) -> void:
	var steps := maxi(1, int(round(sec * 60.0)))
	for _i in range(steps):
		if _cam != null:
			_cam.current = true
		await physics_frame
	await process_frame


func _aim_cam(pos: Vector3, look_at_pt: Vector3, fov_deg: float) -> void:
	if _cam == null:
		return
	_cam.fov = fov_deg
	_cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look_at_pt, Vector3.UP)
	_cam.current = true


func _ground_height(x: float, z: float, excl: Array[RID] = []) -> float:
	var space := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 15.0, z), Vector3(x, -5.0, z), 1, excl)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return float((hit["position"] as Vector3).y)
	return 0.0


func _save(shot_name: String, use_photo_cam: bool = false) -> void:
	if not use_photo_cam and _cam != null:
		_cam.current = true
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		var path := _out_dir.path_join("%s.png" % shot_name)
		img.save_png(path)
		print("M2_CAPTURED %s" % path)
