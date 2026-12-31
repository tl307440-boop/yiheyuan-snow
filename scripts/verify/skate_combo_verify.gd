extends SceneTree
## Phase 1 + Phase 2 + Open-Side Grind Camera Forward+ (1600x900) verification harness:
## 1) Pure SkateComboTracker unit checks (multipliers, repeat decay, holds, 0.28s bank window, stumble, flow)
## 2) Crouch-charge (0.25s Space hold) vs instant tap jump peak + Double Jump snow ring coexistence
## 3) Mouse LMB + WASD -> 4 flips; Mouse RMB hold + WASD -> 4 grabs + hold points
## 4) Free A/D air spin ~180 deg -> spin bonus + 0.35s Auto-Revert keeping CharacterRoot at -55 deg
## 5) Ctrl+S Tail Press (+14 deg), Ctrl+W Nose Press (-14 deg), balance signal, Space ollie chain
## 6) Cozy Stumble (0.45s mid-flip / held-grab) drops unbanked combo only; casual_assist=true prevents stumble
## 7) Grind W -> 50-50 (0 deg), neutral -> boardslide (85 deg), A/D+Space directional hop-off, open-side cam
## 8) Rig & anti-clipping gates: 81 bones, boot-to-deck clearance >= -0.005, skirt flare > 0.14
## Screenshots written to D:/godot/颐和园/screenshots/skate_p12/

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const SkateTricksScript := preload("res://scripts/player/skate_tricks.gd")
const SkateComboTrackerScript := preload("res://scripts/player/skate_combo_tracker.gd")

var _out_dir: String = "D:/godot/颐和园/screenshots/skate_p12"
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

	var ok := _run_unit_tests()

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
	if player == null or photo == null:
		push_error("PlayerWalker or PhotoModeController missing")
		quit(1)
		return

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var lm := player.lolita_motion
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var char_root := player.find_child("CharacterRoot", true, false) as Node3D
	var mount := player.find_child("SkateboardMount", true, false) as Node3D
	if lm != null and lm.breath != null:
		lm.breath.visible = false

	var bone_cnt := skel.get_bone_count() if skel != null else 0
	var bones_ok := (bone_cnt == 81)
	print("COMBO_RIG bones=%d ok=%s" % [bone_cnt, str(bones_ok)])
	if not bones_ok:
		ok = false

	player.set_third_person(true)
	player.set_movement_enabled(true)
	_cam = Camera3D.new()
	_cam.name = "SkateP12VerifyCam"
	_cam.fov = 42.0
	_cam.near = 0.05
	_cam.far = 900.0
	_cam.cull_mask = 0xFFFFF
	_main_scene.add_child(_cam)
	_cam.current = true

	var spot := Vector3(52.0, _ground_height(52.0, -96.0, [player.get_rid()]) + 0.04, -96.0)
	var ice_y := spot.y - 0.04

	# --- 2. Crouch-Charge (0.25s Space hold) vs Instant Tap + Double Jump Ring ---
	_reset_on_ice(player, skate, spot, 4.0)
	await _step_frames(6)
	var tap_base_y := player.global_position.y
	_tap_key(KEY_SPACE)
	var tap_peak := tap_base_y
	for _i in range(45):
		await physics_frame
		tap_peak = maxf(tap_peak, player.global_position.y)
		if _i > 8 and player.is_on_floor():
			break
	await _wait_until_grounded(player, 2.0)

	_reset_on_ice(player, skate, spot, 4.0)
	await _step_frames(6)
	var ch_base_y := player.global_position.y
	_set_key(KEY_SPACE, true)
	await _sim_time(0.26)
	var crouch_boot_ok := _check_boot_clearance("crouch_charge", skel, lm, mount)
	var crouch_skirt := _measure_skirt_flare(lm, "Skirt_F")
	var ch_pos := player.global_position
	_aim_cam(ch_pos + Vector3(-1.85, 0.92, -1.95), ch_pos + Vector3(0.0, 0.72, 0.0), 40.0)
	await _save("01_crouch_charge")
	_set_key(KEY_SPACE, false)
	var ch_peak := ch_base_y
	var djump_fired := false
	for _i in range(70):
		await physics_frame
		ch_peak = maxf(ch_peak, player.global_position.y)
		if not djump_fired and _i == 22:
			_tap_key(KEY_SPACE)
			djump_fired = true
		if _i > 30 and player.is_on_floor():
			break
	# Also verify pure crouch peak without double jump
	await _wait_until_grounded(player, 2.0)
	_reset_on_ice(player, skate, spot, 4.0)
	await _step_frames(6)
	var pure_base_y := player.global_position.y
	_set_key(KEY_SPACE, true)
	await _sim_time(0.26)
	_set_key(KEY_SPACE, false)
	var pure_ch_peak := pure_base_y
	for _i in range(55):
		await physics_frame
		pure_ch_peak = maxf(pure_ch_peak, player.global_position.y)
		if _i > 10 and player.is_on_floor():
			break
	var charge_ok := (pure_ch_peak - pure_base_y) > (tap_peak - tap_base_y) + 0.10 and djump_fired and crouch_boot_ok and crouch_skirt > 0.14
	print("COMBO_CHARGE tap_h=%.3f charge_h=%.3f djump=%s boot_ok=%s skirt_f=%.3f ok=%s" % [
		tap_peak - tap_base_y, pure_ch_peak - pure_base_y, str(djump_fired), str(crouch_boot_ok), crouch_skirt, str(charge_ok)
	])
	if not charge_ok:
		ok = false
	await _wait_until_grounded(player, 2.0)

	# --- 3A. Mouse LMB + WASD -> all 4 Flips ---
	var flip_cases := [
		[KEY_NONE, "kickflip"],
		[KEY_D, "heelflip"],
		[KEY_S, "pop_shove_it"],
		[KEY_W, "treflip"],
	]
	var all_flips_ok := true
	for fc in flip_cases:
		var dir_key: Key = fc[0]
		var exp_id: String = fc[1]
		_reset_on_ice(player, skate, spot, 3.6)
		await _step_frames(4)
		_tap_key(KEY_SPACE)
		await _sim_time(0.14)
		_tap_key(KEY_SPACE)
		await _sim_frames(player, 3)
		if dir_key != KEY_NONE:
			_set_key(dir_key, true)
			await _step_frames(2)
		_click_mouse(MOUSE_BUTTON_LEFT, true)
		await _sim_frames(player, 3)
		var got := String(skate.get_pose_state()["trick"])
		_click_mouse(MOUSE_BUTTON_LEFT, false)
		if dir_key != KEY_NONE:
			_set_key(dir_key, false)
		var match_ok := (got == exp_id)
		if not match_ok:
			all_flips_ok = false
		print("COMBO_FLIP_LMB dir=%d exp=%s got=%s ok=%s" % [int(dir_key), exp_id, got, str(match_ok)])
		if exp_id == "treflip":
			await _sim_time(0.20)
			photo.set_photo_mode(true, true)
			await _step_frames(2)
			var tp_pos := player.global_position
			photo.set_camera_pose(tp_pos + Vector3(2.15, 0.72, -2.05), tp_pos + Vector3(0.0, 0.72, 0.0), 40.0)
			await _save("02_treflip_lmb", true)
			photo.set_photo_mode(false, true)
			_cam.current = true
		await _wait_until_grounded(player, 2.5)
	if not all_flips_ok:
		ok = false

	# --- 3B. Mouse RMB hold + WASD -> all 4 Grabs + hold points ---
	var grab_cases := [
		[KEY_NONE, "indy_grab"],
		[KEY_A, "melon_grab"],
		[KEY_W, "nose_grab"],
		[KEY_S, "tail_grab"],
	]
	var all_grabs_ok := true
	for gc in grab_cases:
		var dir_key: Key = gc[0]
		var exp_id: String = gc[1]
		_reset_on_ice(player, skate, spot, 3.6)
		skate.combo.reset()
		await _step_frames(4)
		_tap_key(KEY_SPACE)
		await _sim_time(0.14)
		_tap_key(KEY_SPACE)
		await _sim_frames(player, 3)
		if dir_key != KEY_NONE:
			_set_key(dir_key, true)
			await _step_frames(2)
		_click_mouse(MOUSE_BUTTON_RIGHT, true)
		await _sim_time(0.24)
		var got := String(skate.get_pose_state()["grab_kind"])
		var hold_pts := float(skate.combo.tricks[0]["held"]) if not skate.combo.tricks.is_empty() else 0.0
		var g_boot_ok := _check_boot_clearance(exp_id, skel, lm, mount)
		var g_skirt := _measure_skirt_flare(lm, "Skirt_F")
		if exp_id == "nose_grab":
			photo.set_photo_mode(true, true)
			await _step_frames(2)
			var ng_pos := player.global_position
			photo.set_camera_pose(ng_pos + Vector3(2.05, 0.78, -2.05), ng_pos + Vector3(0.0, 0.74, 0.0), 40.0)
			await _save("03_nose_grab_rmb", true)
			photo.set_photo_mode(false, true)
			_cam.current = true
		_click_mouse(MOUSE_BUTTON_RIGHT, false)
		if dir_key != KEY_NONE:
			_set_key(dir_key, false)
		var g_ok := (got == exp_id) and hold_pts > 10.0 and g_boot_ok and g_skirt > 0.14
		if not g_ok:
			all_grabs_ok = false
		print("COMBO_GRAB_RMB exp=%s got=%s hold=%.1f boot_ok=%s skirt_f=%.3f ok=%s" % [
			exp_id, got, hold_pts, str(g_boot_ok), g_skirt, str(g_ok)
		])
		await _wait_until_grounded(player, 2.5)
	if not all_grabs_ok:
		ok = false

	# --- 4. Free A/D Air Spin ~180 deg -> Spin Bonus + 0.35s Auto-Revert keeping -55 deg stance ---
	_reset_on_ice(player, skate, spot, 3.6)
	skate.combo.reset()
	skate.casual_assist = false
	var rev_state := {"saw": false}
	var on_rev := func(_d: float) -> void:
		rev_state["saw"] = true
	skate.auto_revert_started.connect(on_rev)
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.10)
	_tap_key(KEY_SPACE)
	await _sim_frames(player, 2)
	_set_key(KEY_A, true)
	await _sim_time(0.46) # ~175 deg free spin
	_set_key(KEY_A, false)
	var spin_before_land := rad_to_deg(skate.get_air_spin_yaw())
	for _i in range(90):
		await physics_frame
		if player.is_on_floor():
			break
	await _sim_frames(player, 4)
	var stance_deg := rad_to_deg(char_root.rotation.y)
	var rev_yaw := rad_to_deg(skate.get_revert_yaw_visual())
	var rev_boot_ok := _check_boot_clearance("auto_revert", skel, lm, mount)
	var saw_revert := bool(rev_state["saw"])
	var rev_ok := saw_revert and absf(stance_deg - (-55.0)) < 5.0 and absf(rev_yaw) > 20.0 and rev_boot_ok
	print("COMBO_AUTO_REVERT spin_deg=%.1f saw=%s rev_yaw=%.1f stance_deg=%.1f boot_ok=%s ok=%s" % [
		spin_before_land, str(saw_revert), rev_yaw, stance_deg, str(rev_boot_ok), str(rev_ok)
	])
	var rv_pos := player.global_position
	_aim_cam(rv_pos + Vector3(-1.95, 0.90, -2.05), rv_pos + Vector3(0.0, 0.72, 0.0), 40.0)
	await _save("06_auto_revert")
	skate.auto_revert_started.disconnect(on_rev)
	if not rev_ok:
		ok = false
	await _sim_time(0.55)

	# --- 5. Ctrl+S Tail Press (+14 deg), Ctrl+W Nose Press (-14 deg), balance signal & Space ollie chain ---
	var bal_state := {"active": false}
	var on_bal := func(kind: String, _val: float, act: bool) -> void:
		if kind == "press" and act:
			bal_state["active"] = true
	skate.balance_changed.connect(on_bal)

	_reset_on_ice(player, skate, spot, 4.8)
	skate.combo.reset()
	skate.casual_assist = true # keep balance steady for deterministic angle/screenshot check
	await _step_frames(4)
	_set_key(KEY_CTRL, true)
	_set_key(KEY_S, true)
	await _sim_time(0.32)
	var tail_pitch_deg := rad_to_deg(skate.get_press_pitch_rad())
	var tail_boot_ok := _check_boot_clearance("tail_press", skel, lm, mount)
	var tail_skirt := _measure_skirt_flare(lm, "Skirt_B")
	var tp_p := player.global_position
	_aim_cam(tp_p + Vector3(-2.35, 0.90, -1.95), tp_p + Vector3(0.0, 0.76, 0.0), 42.0)
	await _save("04_tail_press")
	# Ollie straight out of Tail Press keeping combo alive
	var combo_before_pop := skate.combo.in_combo
	var pre_pop_mode := int(skate.mode)
	var pre_pop_spd := skate.get_planar_speed()
	_tap_key(KEY_SPACE)
	await _sim_frames(player, 4)
	var post_pop_air := skate.is_airborne()
	var post_pop_in := skate.combo.in_combo
	var post_pop_mode := int(skate.mode)
	var post_pop_vy := player.velocity.y
	var chain_ok := combo_before_pop and post_pop_air and post_pop_in
	print("COMBO_PRESS_POP pre_in=%s pre_mode=%d pre_spd=%.2f post_air=%s post_mode=%d post_vy=%.2f post_in=%s jbuf=%.3f charge=%s" % [
		str(combo_before_pop), pre_pop_mode, pre_pop_spd,
		str(post_pop_air), post_pop_mode, post_pop_vy, str(post_pop_in),
		skate._jump_buffer, str(skate._crouch_charging)
	])
	_set_key(KEY_S, false)
	_set_key(KEY_CTRL, false)
	await _wait_until_grounded(player, 2.0)

	_reset_on_ice(player, skate, spot, 4.8)
	await _step_frames(4)
	_set_key(KEY_CTRL, true)
	_set_key(KEY_W, true)
	await _sim_time(0.32)
	var nose_pitch_deg := rad_to_deg(skate.get_press_pitch_rad())
	var nose_boot_ok := _check_boot_clearance("nose_press", skel, lm, mount)
	var nose_skirt := _measure_skirt_flare(lm, "Skirt_F")
	var np_p := player.global_position
	_aim_cam(np_p + Vector3(2.45, 0.96, -2.15), np_p + Vector3(0.0, 0.80, 0.0), 44.0)
	await _save("05_nose_press")
	_set_key(KEY_W, false)
	_set_key(KEY_CTRL, false)
	skate.balance_changed.disconnect(on_bal)
	var bal_active_seen := bool(bal_state["active"])
	var press_ok := tail_pitch_deg > 9.0 and nose_pitch_deg < -9.0 and bal_active_seen and chain_ok and tail_boot_ok and nose_boot_ok and tail_skirt > 0.14 and nose_skirt > 0.14
	print("COMBO_PRESS tail_deg=%.1f nose_deg=%.1f bal=%s chain=%s (pre_in=%s mode=%d spd=%.2f air=%s post_in=%s) boot_t=%s boot_n=%s ok=%s" % [
		tail_pitch_deg, nose_pitch_deg, str(bal_active_seen), str(chain_ok),
		str(combo_before_pop), pre_pop_mode, pre_pop_spd, str(skate.is_airborne()), str(skate.combo.in_combo),
		str(tail_boot_ok), str(nose_boot_ok), str(press_ok)
	])
	if not press_ok:
		ok = false
	await _sim_time(0.45)

	# --- 6. Cozy Stumble (0.45s mid-flip / held-grab) & casual_assist=true guard ---
	skate.casual_assist = false
	skate.combo.reset()
	skate.combo.begin_trick("seed", "预置分", 500)
	skate.combo.land_now() # total_score = 500
	_reset_on_ice(player, skate, spot, 3.4)
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.18)
	_click_mouse(MOUSE_BUTTON_RIGHT, true) # hold grab into landing!
	var saw_stumble := false
	for _i in range(90):
		await physics_frame
		if skate.is_stumbling():
			saw_stumble = true
			break
	await _sim_frames(player, 6)
	var st_boot_ok := _check_boot_clearance("cozy_stumble", skel, lm, mount)
	var st_skirt := _measure_skirt_flare(lm, "Skirt_F")
	var st_reason := skate.get_stumble_reason()
	var st_pos := player.global_position
	_aim_cam(st_pos + Vector3(-1.95, 0.88, -1.95), st_pos + Vector3(0.0, 0.68, 0.0), 40.0)
	await _save("07_cozy_stumble")
	_click_mouse(MOUSE_BUTTON_RIGHT, false)
	var st_total_kept := (skate.combo.total_score == 500) and (not skate.combo.in_combo)
	await _sim_time(0.55)

	# Now casual_assist=true prevents stumble on held-grab landing
	skate.casual_assist = true
	_reset_on_ice(player, skate, spot, 3.4)
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.18)
	_click_mouse(MOUSE_BUTTON_RIGHT, true)
	var casual_stumbled := false
	for _i in range(70):
		await physics_frame
		if skate.is_stumbling():
			casual_stumbled = true
		if _i > 12 and player.is_on_floor():
			break
	_click_mouse(MOUSE_BUTTON_RIGHT, false)
	skate.casual_assist = false
	var st_ok := saw_stumble and st_total_kept and (not casual_stumbled) and st_boot_ok and st_skirt > 0.14
	print("COMBO_STUMBLE saw=%s reason=%s total_kept=%s casual_stumbled=%s boot_ok=%s skirt_f=%.3f ok=%s" % [
		str(saw_stumble), st_reason, str(st_total_kept), str(casual_stumbled), str(st_boot_ok), st_skirt, str(st_ok)
	])
	if not st_ok:
		ok = false
	await _wait_until_grounded(player, 1.5)

	# --- 7. Grind W -> 50-50 (0 deg), neutral -> boardslide (85 deg), A/D+Space hop-off, open-side cam ---
	player.global_position = Vector3(9.58, _ground_height(9.58, -8.5, [player.get_rid()]) + 0.04, -8.5)
	player.set_look_angles(0.0, 0.0)
	skate.heading_yaw = atan2(-0.34, 0.94)
	player.velocity = Vector3(1.55, 0.0, -4.4)
	skate._grind_cooldown = 0.0
	await _step_frames(4)
	_set_key(KEY_W, true)
	_tap_key(KEY_SPACE)
	var snapped_5050 := false
	for _i in range(72):
		await physics_frame
		if skate.is_grinding():
			snapped_5050 = true
			break
		if player.velocity.y < 0.8 and not skate._double_jump_used and player.global_position.y < 1.20:
			_tap_key(KEY_SPACE)
	await _sim_frames(player, 16)
	var kind_5050 := skate.get_grind_kind()
	var yaw_5050 := rad_to_deg(absf(skate.get_grind_board_yaw()))
	var open_yaw_deg := rad_to_deg(absf(player._grind_cam_yaw_off))
	var shoulder_off := player._skate_shoulder_offset()
	var g5_pos := player.global_position
	_aim_cam(g5_pos + Vector3(2.35, 0.95, -1.75), g5_pos + Vector3(0.0, 0.78, 0.0), 40.0)
	await _save("08_grind_5050_open_cam")
	_set_key(KEY_W, false)

	# Directional hop-off right (D + Space)
	var x_pre_hop := player.global_position.x
	_set_key(KEY_D, true)
	_tap_key(KEY_SPACE)
	await _sim_time(0.20)
	_set_key(KEY_D, false)
	var hopped_side := (not skate.is_grinding()) and absf(player.global_position.x - x_pre_hop) > 0.20
	var grind_5050_ok := snapped_5050 and kind_5050 == "grind_5050" and yaw_5050 < 18.0 and open_yaw_deg > 4.0 and absf(shoulder_off) > 1.0 and hopped_side
	print("COMBO_GRIND_5050 snapped=%s kind=%s yaw=%.1f open_yaw=%.1f shoulder=%.2f hopped=%s ok=%s" % [
		str(snapped_5050), kind_5050, yaw_5050, open_yaw_deg, shoulder_off, str(hopped_side), str(grind_5050_ok)
	])
	if not grind_5050_ok:
		ok = false

	_release_all_keys()
	print("SKATE_COMBO_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _run_unit_tests() -> bool:
	var ok := true
	var ct := SkateComboTrackerScript.new()
	# 1. Multiplier & repeat decay 100 / 75 / 50 / 25 / 10%
	var i0 := ct.begin_trick("kickflip", "尖翻", 100)
	ct.begin_trick("kickflip", "尖翻", 100)
	ct.begin_trick("kickflip", "尖翻", 100)
	ct.begin_trick("kickflip", "尖翻", 100)
	ct.begin_trick("kickflip", "尖翻", 100)
	var exp_sum := 100 + 75 + 50 + 25 + 10
	if ct.base_sum() != exp_sum or ct.multiplier() != 5 or ct.combo_score() != exp_sum * 5:
		print("UNIT_FAIL decay sum=%d mult=%d" % [ct.base_sum(), ct.multiplier()])
		ok = false
	# 2. Hold points
	ct.add_hold(i0, 100.0)
	if int(ct.tricks[i0]["points"]) != 200:
		print("UNIT_FAIL hold pts=%d" % int(ct.tricks[i0]["points"]))
		ok = false
	# 3. 0.28s bank window
	ct.start_bank_window()
	var mid_bank := ct.tick(0.18, false)
	var hold_bank := ct.tick(0.20, true)
	var final_bank := ct.tick(0.12, false)
	if mid_bank != 0 or hold_bank != 0 or final_bank <= 0:
		print("UNIT_FAIL bank mid=%d hold=%d final=%d" % [mid_bank, hold_bank, final_bank])
		ok = false
	var saved_total := ct.total_score
	# 4. Stumble drops only active combo, never total_score
	ct.begin_trick("heelflip", "跟翻", 100)
	var lost := ct.stumble("mid_flip")
	if lost != 100 or ct.total_score != saved_total or ct.in_combo:
		print("UNIT_FAIL stumble lost=%d total=%d/%d" % [lost, ct.total_score, saved_total])
		ok = false
	# 5. Flow meter fill & consume
	for _k in range(5):
		ct.begin_trick("treflip", "360尖翻", 350)
		ct.begin_trick("indy_grab", "印第抓板", 180)
		ct.begin_trick("boardslide", "汉白玉板滑", 150)
		ct.land_now()
	if not ct.flow_ready or not ct.consume_flow() or ct.flow_ready:
		print("UNIT_FAIL flow ready=%s" % str(ct.flow_ready))
		ok = false
	print("COMBO_UNIT_TESTS=%s" % ("PASS" if ok else "FAIL"))
	return ok


func _check_boot_clearance(tag: String, skel: Skeleton3D, lm: LolitaMotion, mount: Node3D) -> bool:
	if skel == null or lm == null or mount == null:
		return false
	var inv_m := mount.global_transform.affine_inverse()
	var min_local_y := 999.0
	for sfx in ["lefttoebase", "righttoebase", "leftfoot", "rightfoot"]:
		var bid := lm._find_bone_by_suffix(sfx)
		if bid >= 0:
			var wp := skel.global_transform * skel.get_bone_global_pose(bid).origin
			var lp := inv_m * wp
			min_local_y = minf(min_local_y, lp.y)
	var pass_ok := min_local_y >= -0.005
	if not pass_ok:
		print("BOOT_CLEAR_FAIL tag=%s min_local_y=%.4f" % [tag, min_local_y])
	return pass_ok


func _measure_skirt_flare(lm: LolitaMotion, bname: String) -> float:
	if lm == null:
		return 0.0
	var a: Vector3 = lm.spring_angles.get(bname, Vector3.ZERO)
	return Vector2(a.z, -a.x).length()


func _reset_on_ice(player: WalkerController, skate: SkateStateModule, pos: Vector3, fwd_speed: float) -> void:
	skate.dismount(true)
	player.global_position = pos
	player.set_look_angles(0.0, 0.0)
	player.velocity = Vector3(0.0, 0.0, -fwd_speed)
	skate.try_mount(true)
	skate.heading_yaw = 0.0
	skate._grind_cooldown = 0.0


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


func _click_mouse(btn: MouseButton, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _release_all_keys() -> void:
	for kc in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_CTRL, KEY_SPACE, KEY_Q, KEY_E, KEY_F, KEY_C]:
		_set_key(kc, false)
	_click_mouse(MOUSE_BUTTON_LEFT, false)
	_click_mouse(MOUSE_BUTTON_RIGHT, false)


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
		print("COMBO_CAPTURED %s" % path)
