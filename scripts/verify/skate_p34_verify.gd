extends SceneTree
## Phase 3 & Phase 4 Forward+ (1600x900) comprehensive verification harness:
## 1) Frosted-glass skate HUD visibility lifecycle (Walk hidden / Grind & Press visible / Photo C hidden)
## 2) Pentatonic audio telemetry (assets ready, catch snap, combo bank chord, soft stumble, gap chime)
## 3) Unified P2 flow kickers clearance (>= 2.5m from all 20 PentatonicTrack lanterns)
## 4) P2 lantern -> skate combo synergy ("冰灯·宫/商/角...")
## 5) All 4 Named Gaps triggered (terrace_stairs_gap, embankment_rail_transfer, kicker_to_coping, pentatonic_arc_air)
## Captures 5 HUD-visible + Photo-hidden screenshots to D:/godot/颐和园/screenshots/skate_p34/

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

var _out_dir: String = "D:/godot/颐和园/screenshots/skate_p34"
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
	var hud := _main_scene.get_node_or_null("MinimalHUD") as MinimalHUD
	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	var photo := get_first_node_in_group("photo_mode") as PhotoModeController
	var soundscape := _main_scene.get_node_or_null("SoundscapeManager") as SoundscapeManager
	var track := get_first_node_in_group("pentatonic_track")
	var gap_mgr := get_first_node_in_group("skate_gap_manager")
	var ice_pg := _main_scene.get_node_or_null("IcePlayground")

	if atmo == null or hud == null or player == null or photo == null or soundscape == null or track == null or gap_mgr == null or ice_pg == null:
		push_error("Phase 3/4 required nodes missing")
		quit(1)
		return

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var lm := player.lolita_motion
	if lm != null and lm.breath != null:
		lm.breath.visible = false

	hud.visible = true
	atmo.set_preset(0, true)
	player.set_third_person(true)
	player.set_movement_enabled(true)

	_cam = Camera3D.new()
	_cam.name = "SkateP34VerifyCam"
	_cam.fov = 44.0
	_cam.near = 0.05
	_cam.far = 900.0
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true

	# --- 1. Audio Assets & Walk HUD Hidden Gate ---
	var t_init := soundscape.get_skate_audio_telemetry()
	var penta_ready := bool(t_init.get("penta_assets_ready", false))
	var walk_hud := hud.get_skate_hud_state()
	var walk_hidden_ok := (not bool(walk_hud["combo_visible"])) and (not bool(walk_hud["flow_visible"])) and (not bool(walk_hud["balance_active"]))
	print("P34_INIT penta_ready=%s walk_hidden=%s" % [str(penta_ready), str(walk_hidden_ok)])
	if not (penta_ready and walk_hidden_ok):
		ok = false

	# --- 2. Flow Kickers Presence & >= 2.5m Lantern Clearance ---
	var kn := ice_pg.get_node_or_null("FlowKicker_NorthEntry") as Node3D
	var ka := ice_pg.get_node_or_null("FlowKicker_ArcMid") as Node3D
	var l_positions: Array = track.call("get_lantern_positions")
	var min_clear := 999.0
	var kickers_present := kn != null and ka != null
	if kickers_present:
		for k in [kn, ka]:
			var kxz := Vector2(k.global_position.x, k.global_position.z)
			if absf(k.global_position.y - (-1.2)) > 0.02:
				kickers_present = false
			for lp_v in l_positions:
				var lp: Vector3 = lp_v
				var d := kxz.distance_to(Vector2(lp.x, lp.z))
				min_clear = minf(min_clear, d)
	var clearance_ok := kickers_present and min_clear >= 2.5
	print("P34_FLOW_KICKERS present=%s min_lantern_clear=%.2f ok=%s" % [
		str(kickers_present), min_clear, str(clearance_ok)
	])
	if not clearance_ok:
		ok = false

	# --- 3. HUD Screenshot 1: Skating Grind Combo + Horizontal Balance + Flow Pill (16:25 Dusk) ---
	skate.combo.reset()
	skate.casual_assist = true
	player.global_position = Vector3(9.58, _ground_height(9.58, -8.5, [player.get_rid()]) + 0.04, -8.5)
	player.set_look_angles(0.0, 0.0)
	skate.try_mount(true)
	skate.heading_yaw = atan2(-0.34, 0.94)
	player.velocity = Vector3(1.55, 0.0, -4.4)
	skate._grind_cooldown = 0.0
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	for _i in range(72):
		await physics_frame
		if skate.is_grinding():
			break
		if player.velocity.y < 0.8 and not skate._double_jump_used and player.global_position.y < 1.20:
			_tap_key(KEY_SPACE)
	await _sim_frames(player, 18)
	var grind_hud := hud.get_skate_hud_state()
	var grind_hud_ok := bool(grind_hud["combo_visible"]) and bool(grind_hud["flow_visible"]) and bool(grind_hud["balance_active"]) and String(grind_hud["balance_kind"]) == "grind"
	print("P34_HUD_GRIND ok=%s state=%s" % [str(grind_hud_ok), str(grind_hud)])
	if not grind_hud_ok:
		ok = false
	var gpos := player.global_position
	_aim_cam(gpos + Vector3(2.45, 0.96, -1.85), gpos + Vector3(0.0, 0.78, 0.0), 42.0)
	await _save("01_hud_combo_grind_balance")

	# --- 4. HUD Screenshot 2: Tail Press + Vertical Balance Bar (16:25 Dusk) ---
	var spot := Vector3(52.0, _ground_height(52.0, -96.0, [player.get_rid()]) + 0.04, -96.0)
	_reset_on_ice(player, skate, spot, 4.8)
	await _step_frames(4)
	_set_key(KEY_CTRL, true)
	_set_key(KEY_S, true)
	await _sim_time(0.32)
	var press_hud := hud.get_skate_hud_state()
	var press_hud_ok := bool(press_hud["combo_visible"]) and bool(press_hud["balance_active"]) and String(press_hud["balance_kind"]) == "press"
	print("P34_HUD_PRESS ok=%s state=%s" % [str(press_hud_ok), str(press_hud)])
	if not press_hud_ok:
		ok = false
	var ppos := player.global_position
	_aim_cam(ppos + Vector3(-2.35, 0.90, -1.95), ppos + Vector3(0.0, 0.76, 0.0), 42.0)
	await _save("02_hud_press_vertical_balance")
	_set_key(KEY_S, false)
	_set_key(KEY_CTRL, false)
	await _sim_time(0.45)

	# --- 5. Catch Snap + Combo Bank Chord + Stumble Soft Feedback ---
	skate.casual_assist = false
	var catch_pre := int(soundscape.get_skate_audio_telemetry()["catch_count"])
	var bank_pre := int(soundscape.get_skate_audio_telemetry()["bank_count"])
	var stumble_pre := int(soundscape.get_skate_audio_telemetry()["stumble_count"])

	_reset_on_ice(player, skate, spot, 3.8)
	skate.combo.reset()
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.10)
	_tap_key(KEY_SPACE)
	await _sim_frames(player, 3)
	_click_mouse(MOUSE_BUTTON_LEFT, true) # kickflip
	await _sim_frames(player, 2)
	_click_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait_until_grounded(player, 2.2)
	await _sim_time(0.45) # let 0.28s bank window fire pentatonic chord!

	var catch_post := int(soundscape.get_skate_audio_telemetry()["catch_count"])
	var bank_post := int(soundscape.get_skate_audio_telemetry()["bank_count"])

	# Trigger soft stumble via held RMB grab into landing
	_reset_on_ice(player, skate, spot, 3.4)
	await _step_frames(4)
	_tap_key(KEY_SPACE)
	await _sim_time(0.18)
	_click_mouse(MOUSE_BUTTON_RIGHT, true)
	for _i in range(90):
		await physics_frame
		if skate.is_stumbling():
			break
	await _sim_frames(player, 6)
	var stumble_hud := hud.get_skate_hud_state()
	var stumble_post := int(soundscape.get_skate_audio_telemetry()["stumble_count"])
	var st_pos := player.global_position
	_aim_cam(st_pos + Vector3(-2.15, 0.92, -2.15), st_pos + Vector3(0.0, 0.72, 0.0), 42.0)
	await _save("04_hud_stumble_soft_feedback")
	_click_mouse(MOUSE_BUTTON_RIGHT, false)
	var sfx_ok := (catch_post > catch_pre) and (bank_post > bank_pre) and (stumble_post > stumble_pre) and String(stumble_hud["combo_score_text"]).contains("失衡")
	print("P34_AUDIO_SFX ok=%s catch=%d bank=%d stumble=%d hud_txt=%s" % [
		str(sfx_ok), catch_post - catch_pre, bank_post - bank_pre, stumble_post - stumble_pre, String(stumble_hud["combo_score_text"])
	])
	if not sfx_ok:
		ok = false
	await _sim_time(0.60)

	# --- 6. Phase 4 P2 Lantern Synergy + All 4 Named Gaps (19:41 Night) ---
	atmo.set_preset(2, true)
	gap_mgr.call("reset_gaps")
	track.call("reset_stats")
	skate.combo.reset()
	skate.casual_assist = true
	var gap_pre := int(soundscape.get_skate_audio_telemetry()["gap_count"])

	# Pass 3 consecutive P2 lanterns (#5, #6, #7) -> must enter skate combo with "冰灯·"
	for idx in [5, 6, 7]:
		var lp: Vector3 = l_positions[idx]
		var gy := IceSurface.surface_height_at(lp.x, lp.z, -1.194)
		player.global_position = Vector3(lp.x, gy + 0.06, lp.z)
		skate.heading_yaw = atan2(-0.55, 0.83)
		player.velocity = Vector3(2.8, 0.0, -3.6)
		await _step_phys(5)
	var lantern_combo_txt := skate.combo.combo_text()
	var lantern_syn_ok := skate.combo.in_combo and lantern_combo_txt.contains("冰灯·")

	# Gap 1: pentatonic_arc_air (pass FlowKicker_ArcMid then airborne height >= 0.38m)
	player.global_position = Vector3(27.8, IceSurface.surface_height_at(27.8, -34.4, -1.194) + 0.08, -34.4)
	player.velocity = Vector3(0.0, 0.0, -4.2)
	await _step_phys(4)
	_tap_key(KEY_SPACE)
	await _step_phys(18)

	# Gap 2: kicker_to_coping (FlowKicker_NorthEntry -> EastIceCoping_GrindRail)
	player.global_position = Vector3(12.0, IceSurface.surface_height_at(12.0, -15.2, -1.194) + 0.08, -15.2)
	player.velocity = Vector3(-4.0, 0.0, -1.0)
	await _step_phys(4)
	_force_enter_rail_by_id(skate, "EastIceCoping_GrindRail", 0.5)
	await _step_phys(5)

	# Gap 3: embankment_rail_transfer (EastIceCoping_GrindRail -> TerraceEastIceCoping_GrindRail)
	_force_enter_rail_by_id(skate, "TerraceEastIceCoping_GrindRail", 0.5)
	await _step_phys(5)

	# Gap 4: terrace_stairs_gap (airborne over TerraceIceStairs)
	skate._active_grind_rail = null
	skate.mode = SkateStateModule.Mode.JUMP_1
	skate.sub_state = SkateStateModule.SubState.SKATE_AIR
	player.global_position = Vector3(5.0, -0.35, -69.0)
	player.velocity = Vector3(0.0, 0.8, -3.5)
	await _step_phys(6)

	var cleared: Array = gap_mgr.call("get_cleared_gaps")
	var gap_post := int(soundscape.get_skate_audio_telemetry()["gap_count"])
	var toast_txt := hud.get_corner_toast_text()
	var gaps_ok := lantern_syn_ok and cleared.has("pentatonic_arc_air") and cleared.has("kicker_to_coping") and cleared.has("embankment_rail_transfer") and cleared.has("terrace_stairs_gap") and (gap_post - gap_pre) >= 4 and toast_txt.contains("飞跃 ·")
	print("P34_GAPS_P2 ok=%s lantern_syn=%s cleared=%s gap_sfx=%d toast=%s combo=%s" % [
		str(gaps_ok), str(lantern_syn_ok), str(cleared), gap_post - gap_pre, toast_txt, lantern_combo_txt
	])
	if not gaps_ok:
		ok = false

	# Capture night HUD shot showing gap toast + combo capsule + glowing P2 lanterns
	var lp8: Vector3 = l_positions[8]
	var gy8 := IceSurface.surface_height_at(lp8.x, lp8.z, -1.194)
	player.global_position = Vector3(lp8.x - 1.2, gy8 + 0.08, lp8.z + 1.2)
	skate.mode = SkateStateModule.Mode.GLIDE
	skate.sub_state = SkateStateModule.SubState.SKATE_GROUND
	skate.heading_yaw = atan2(-0.55, 0.83)
	player.velocity = Vector3(3.2, 0.0, -3.2)
	skate.combo.begin_trick("gap_pentatonic_arc_air", "飞跃·冰灯飞渡", 220)
	hud.show_gap_toast("冰灯飞渡", 220)
	await _step_frames(6)
	_aim_cam(Vector3(lp8.x - 2.6, gy8 + 1.75, lp8.z + 5.2), Vector3(lp8.x + 0.6, gy8 + 0.95, lp8.z - 1.4), 46.0)
	await _save("03_hud_gap_toast_bank_night")

	# --- 7. Photo Mode C Full Hide Gate ---
	photo.set_photo_mode(true, true)
	await create_timer(0.45).timeout
	var photo_hidden_ok := not hud.is_hud_visible()
	print("P34_PHOTO_MODE_HIDDEN ok=%s" % str(photo_hidden_ok))
	if not photo_hidden_ok:
		ok = false
	photo.set_camera_pose(Vector3(lp8.x - 2.6, gy8 + 1.75, lp8.z + 5.2), Vector3(lp8.x + 0.6, gy8 + 0.95, lp8.z - 1.4), 46.0)
	await _save("05_hud_photo_mode_hidden", true)
	photo.set_photo_mode(false, true)

	_release_all()
	print("SKATE_P34_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _force_enter_rail_by_id(skate: SkateStateModule, rail_id: String, frac: float) -> void:
	for n in get_nodes_in_group("grind_rails"):
		if n is GrindRail and (n as GrindRail).rail_id == rail_id:
			var r := n as GrindRail
			var s := r.sample_at_offset(r.get_rail_length() * frac)
			var q := r.query_closest(s["point"])
			skate._grind_cooldown = 0.0
			skate._enter_grind(r, q)
			return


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


func _release_all() -> void:
	for kc in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_CTRL, KEY_SPACE, KEY_Q, KEY_E, KEY_F, KEY_R, KEY_C]:
		_set_key(kc, false)
	_click_mouse(MOUSE_BUTTON_LEFT, false)
	_click_mouse(MOUSE_BUTTON_RIGHT, false)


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
		print("P34_CAPTURED %s" % path)
