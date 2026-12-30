extends SceneTree
## M4 + Real-World Lighting Forward+ (1600x900) verification harness:
## 1) Streetlamp dynamic shadow budget (<= 2 OmniLights), local lamp shadow relief on moonlight,
##    and LolitaFrontFill locked to real world lamp direction (invariant to 180 deg mouse orbit!)
## 2) Global shader parameters sync across 16:25 dusk vs 19:41 snowy night & close-up glitter captures
## 3) Dual-track dynamic skate audio (low-freq glide + high-freq lat_slip carve/LPF + grind + djump + land)

const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/m4"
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
	var hud := _main_scene.get_node_or_null("MinimalHUD")
	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	var soundscape := _main_scene.get_node_or_null("SoundscapeManager") as SoundscapeManager
	if atmo == null or player == null or soundscape == null:
		push_error("Core nodes missing")
		quit(1)
		return

	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule

	_cam = Camera3D.new()
	_cam.name = "M4VerifyCam"
	_cam.fov = 44.0
	_cam.near = 0.05
	_cam.far = 900.0
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true

	# --- 1. Streetlamp Dynamic Shadow & World-Locked Lighting (19:41 Night) ---
	atmo.set_preset(2, true)
	player.set_third_person(true)
	player.set_movement_enabled(true)

	# Locate closest PierLanternLight on the viewing terrace/pier edge
	var pier_lamp := _find_first_lamp(_main_scene, "PierLanternLight")
	if pier_lamp != null:
		var lp := pier_lamp.global_position
		var stand_x := lp.x + 1.85
		var stand_z := lp.z + 1.25
		player.global_position = Vector3(stand_x, _ground_height(stand_x, stand_z, [player.get_rid()]) + 0.04, stand_z)
	else:
		player.global_position = Vector3(-4.0, 0.04, -58.0)

	player.set_look_angles(0.0, 0.0)
	await _step_frames(18)

	var dbg_a := player.get_character_lighting_debug()
	var active_lamps: Array = dbg_a["active_shadow_lamps"]
	var fill_a: Vector3 = dbg_a["fill_forward"]
	var sun_op := float(dbg_a["sun_shadow_opacity"])

	var lpos_ref: Vector3 = pier_lamp.global_position if pier_lamp != null else player.global_position + Vector3(-1, 2, 0)
	var away_dir := (player.global_position - lpos_ref)
	away_dir.y = 0.0
	away_dir = away_dir.normalized() if away_dir.length_squared() > 0.001 else Vector3.RIGHT
	_aim_cam(
		player.global_position + away_dir * 4.2 + Vector3(-away_dir.z * 2.2, 2.35, away_dir.x * 2.2),
		player.global_position + Vector3(0.0, 0.75, 0.0) - away_dir * 0.4,
		46.0
	)
	await _save("01_lighting_streetlamp_shadow_1941")

	# Orbit mouse/look yaw 180 deg and verify fill_forward stays locked to the world lamp!
	player.set_look_angles(PI, 0.0)
	await _step_frames(12)
	var dbg_b := player.get_character_lighting_debug()
	var fill_b: Vector3 = dbg_b["fill_forward"]
	var fill_delta := fill_a.angle_to(fill_b)
	var lamp_ok := active_lamps.size() >= 1 and active_lamps.size() <= 2 and sun_op < 0.36 and fill_delta < 0.02
	print("M4_LIGHTING_SHADOW ok=%s lamps=%d sun_op=%.3f fill_delta_rad=%.5f" % [
		str(lamp_ok), active_lamps.size(), sun_op, fill_delta
	])
	if not lamp_ok:
		ok = false
	_aim_cam(
		player.global_position + away_dir * 2.2 + Vector3(away_dir.z * 1.4, 1.38, -away_dir.x * 1.4),
		player.global_position + Vector3(0.0, 1.05, 0.0),
		42.0
	)
	await _save("02_lighting_mouse_orbit_check")

	# --- 2. Global Shader Parameters & Snow Glitter Close-Ups (16:25 vs 19:41) ---
	atmo.set_preset(0, true)
	await _step_frames(6)
	var day_dbg := atmo.get_glitter_debug_params()
	var day_glint := float(day_dbg["lantern_glint_intensity"])
	var day_sun_dir: Vector3 = day_dbg["sun_dir_world"]
	player.global_position = Vector3(6.2, _ground_height(6.2, -20.0, [player.get_rid()]) + 0.04, -20.0)
	player.set_look_angles(0.0, 0.0)
	await _step_frames(8)
	_aim_cam(Vector3(5.1, 0.72, -19.2), Vector3(5.6, 0.0, -24.5), 38.0)
	await _save("03_m4_glitter_1625_closeup")

	atmo.set_preset(2, true)
	await _step_frames(8)
	var night_dbg := atmo.get_glitter_debug_params()
	var night_glint := float(night_dbg["lantern_glint_intensity"])
	var night_sun_dir: Vector3 = night_dbg["sun_dir_world"]
	var sun_changed := day_sun_dir.angle_to(night_sun_dir) > 0.05
	var glint_ok := night_glint > day_glint * 5.0 and sun_changed
	print("M4_GLITTER_GLOBALS ok=%s day_glint=%.3f night_glint=%.3f sun_changed=%s" % [
		str(glint_ok), day_glint, night_glint, str(sun_changed)
	])
	if not glint_ok:
		ok = false
	_aim_cam(Vector3(5.1, 0.72, -19.2), Vector3(5.6, 0.0, -24.5), 38.0)
	await _save("04_m4_glitter_1941_closeup")

	# --- 3. Dual-Track Dynamic Skate Audio Telemetry ---
	atmo.set_preset(0, true)
	player.global_position = Vector3(24.0, _ground_height(24.0, -40.0, [player.get_rid()]) + 0.08, -40.0)
	skate.try_mount(true)
	skate.heading_yaw = 0.0

	# Slow straight glide
	player.velocity = Vector3(0.0, 0.0, -1.8)
	await _step_phys(25)
	var t_slow := soundscape.get_skate_audio_telemetry()

	# Fast straight glide
	player.velocity = Vector3(0.0, 0.0, -5.8)
	await _step_phys(25)
	var t_fast := soundscape.get_skate_audio_telemetry()

	# Hard carve / side-brake with strong lateral slip
	_set_key(KEY_A, true); _set_key(KEY_S, true)
	player.velocity = Vector3(2.4, 0.0, -5.2)
	await _step_phys(18)
	var t_carve := soundscape.get_skate_audio_telemetry()
	_set_key(KEY_A, false); _set_key(KEY_S, false)

	# Trigger Double Jump + Clean Land SFX
	var dj_pre := int(soundscape.get_skate_audio_telemetry()["djump_count"])
	var ld_pre := int(soundscape.get_skate_audio_telemetry()["land_count"])
	_tap_key(KEY_SPACE)
	await _step_phys(12)
	_tap_key(KEY_SPACE)
	await _step_phys(10)
	for _i in range(120):
		await physics_frame
		if player.is_on_floor():
			break
	await _step_phys(4)
	var t_after_jump := soundscape.get_skate_audio_telemetry()

	# Trigger Grind marble loop
	var rails := get_nodes_in_group("grind_rails")
	var grind_active := false
	if not rails.is_empty():
		var rail := rails[0] as GrindRail
		var s0 := rail.sample_at_offset(rail.get_rail_length() * 0.3)
		var pt0: Vector3 = s0["point"]
		var tan0: Vector3 = (s0["tangent"] as Vector3).normalized()
		skate._grind_cooldown = 0.0
		skate._jump_buffer = 0.0
		player.global_position = pt0 + Vector3(0.0, 0.14, 0.0)
		player.velocity = tan0 * 4.2 + Vector3(0.0, -0.5, 0.0)
		skate.mode = SkateStateModule.Mode.JUMP_1
		skate.sub_state = SkateStateModule.SubState.SKATE_AIR
		for _i in range(15):
			await physics_frame
			if skate.is_grinding():
				break
		await _step_phys(12)
		grind_active = bool(soundscape.get_skate_audio_telemetry()["grind_active"])

	var assets_ok := bool(t_fast["assets_ready"])
	var glide_pitch_ok := float(t_fast["glide_pitch"]) > float(t_slow["glide_pitch"]) + 0.08
	var carve_db_delta := float(t_carve["carve_db"]) - float(t_fast["carve_db"])
	var carve_cut_delta := float(t_carve["carve_cutoff"]) - float(t_fast["carve_cutoff"])
	var carve_ok := carve_db_delta > 10.0 and carve_cut_delta > 2000.0
	var sfx_ok := int(t_after_jump["djump_count"]) > dj_pre and int(t_after_jump["land_count"]) > ld_pre and grind_active
	var audio_ok := assets_ok and glide_pitch_ok and carve_ok and sfx_ok
	print("M4_AUDIO ok=%s assets=%s glide_pitch=%.2f->%.2f carve_db=%.1f->%.1f(d=%.1f) carve_cut=%.0f->%.0f(d=%.0f) grind=%s djump=%d land=%d" % [
		str(audio_ok), str(assets_ok),
		float(t_slow["glide_pitch"]), float(t_fast["glide_pitch"]),
		float(t_fast["carve_db"]), float(t_carve["carve_db"]), carve_db_delta,
		float(t_fast["carve_cutoff"]), float(t_carve["carve_cutoff"]), carve_cut_delta,
		str(grind_active), int(t_after_jump["djump_count"]) - dj_pre, int(t_after_jump["land_count"]) - ld_pre
	])
	if not audio_ok:
		ok = false

	_release_all()
	print("M4_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _find_first_lamp(node: Node, lname: String) -> OmniLight3D:
	if node is OmniLight3D and String(node.name) == lname:
		return node as OmniLight3D
	for ch in node.get_children():
		var f := _find_first_lamp(ch, lname)
		if f != null:
			return f
	return null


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
	for kc in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_R]:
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


func _ground_height(x: float, z: float, excl: Array[RID] = []) -> float:
	var space := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 15.0, z), Vector3(x, -5.0, z), 1, excl)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return float((hit["position"] as Vector3).y)
	return 0.0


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
		print("M4_CAPTURED %s" % path)
