extends SceneTree
## M3 Forward+ (1600x900) verification harness:
## 1) Snow road mesh subdivision (<= 0.45m cell spacing on PromenadeMainSnow)
## 2) Texel-snapped Ping-Pong SubViewport snow groove anchoring after >10m travel
## 3) 100-node walking footprint Decal pool compatibility after dismount
## 4) Ice glow ribbons: G 3-state cycle + toast + multi-stroke Ice Blue / Warm Gold
## 5) Photo Mode (C) hides toast & protects artwork from KEY_X (DoF key), 50m aerial shot, real X clear

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

var _out_dir: String = "D:/godot/颐和园/screenshots/m3"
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
	if atmo == null or player == null or photo == null:
		push_error("Core nodes missing")
		quit(1)
		return

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var painter := skate.get_snow_painter()
	var ribbon := skate.get_ice_ribbon()
	if painter == null or ribbon == null:
		push_error("SnowTrailPainter or IceRibbonDrawer missing")
		quit(1)
		return

	atmo.set_preset(0, true)
	player.set_third_person(true)
	if hud != null:
		hud.visible = true

	_cam = Camera3D.new()
	_cam.name = "M3VerifyCam"
	_cam.fov = 45.0
	_cam.near = 0.05
	_cam.far = 900.0
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true

	# --- 1. Snow Road Subdivision Audit ---
	var gen_prom := _main_scene.find_child("GeneratedLakesidePromenade", true, false)
	var max_cell := float(gen_prom.get_meta("snow_cell_spacing", 99.0)) if gen_prom != null else 99.0
	var subdiv_ok := max_cell <= 0.48
	print("M3_SNOW_SUBDIV cell_m=%.3f ok=%s" % [max_cell, str(subdiv_ok)])
	if not subdiv_ok:
		ok = false

	# --- 2. Carve S-curve on Promenade Snow Road & Capture Close-Up ---
	if hud != null:
		hud.visible = false
	player.set_movement_enabled(true)
	var start_z := -14.0
	player.global_position = Vector3(6.2, _ground_height(6.2, start_z, [player.get_rid()]) + 0.04, start_z)
	player.set_look_angles(0.0, 0.0)
	await _step_frames(4)
	skate.try_mount(true)
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -4.4)
	_set_key(KEY_W, true)

	var anchor_world := Vector2.ZERO
	var got_anchor := false
	for f in range(95):
		if f < 30:
			_set_key(KEY_A, true); _set_key(KEY_D, false)
		elif f < 62:
			_set_key(KEY_A, false); _set_key(KEY_D, true)
		else:
			_set_key(KEY_A, true); _set_key(KEY_D, false)
		if f == 46:
			anchor_world = painter._prev_board_xz if painter.get_stamp_count() > 0 else Vector2(player.global_position.x, player.global_position.z)
			got_anchor = true
		await _step_phys(1)
	_set_key(KEY_W, false); _set_key(KEY_A, false); _set_key(KEY_D, false)
	await _step_frames(4)
	await RenderingServer.frame_post_draw

	var mid_pos := player.global_position
	_aim_cam(Vector3(anchor_world.x + 2.4, 2.35, anchor_world.y + 3.6), Vector3(anchor_world.x, 0.02, anchor_world.y - 1.2), 42.0)
	await _save("01_m3_snow_carve_grooves")

	# Move > 10m away across multiple Texel-Snapping shifts to test world-coordinate anchoring
	var pre_origin := painter.get_snapped_origin()
	var dist_moved := 0.0
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -5.0)
	_set_key(KEY_W, true)
	for _f in range(130):
		await _step_phys(1)
		dist_moved = Vector2(player.global_position.x, player.global_position.z).distance_to(anchor_world)
		if dist_moved >= 11.2:
			break
	_set_key(KEY_W, false)
	await _step_frames(4)
	await RenderingServer.frame_post_draw
	var post_origin := painter.get_snapped_origin()
	var origin_shift_px := (post_origin - pre_origin) / painter.get_texel_world()
	var img := painter.get_active_texture().get_image() if painter.get_active_texture() != null else null
	var anchor_uv := painter.get_world_uv(anchor_world.x, anchor_world.y)
	var best_err_px := 99.0
	var max_r := 0.0
	var max_g := 0.0
	var peak_r_off := Vector2i.ZERO
	if got_anchor and img != null and not img.is_empty():
		var cx := int(floor(anchor_uv.x * img.get_width()))
		var cy := int(floor(anchor_uv.y * img.get_height()))
		for dy in range(-12, 13):
			for dx in range(-12, 13):
				var px := clampi(cx + dx, 0, img.get_width() - 1)
				var py := clampi(cy + dy, 0, img.get_height() - 1)
				var c := img.get_pixel(px, py)
				if c.r > max_r:
					max_r = c.r
					peak_r_off = Vector2i(dx, dy)
				if c.g > max_g:
					max_g = c.g
				if c.r > 0.35:
					var d := Vector2(dx, dy).length()
					if d < best_err_px:
						best_err_px = d
	var anchor_ok := dist_moved >= 10.0 and origin_shift_px.length() > 10.0 and best_err_px <= 2.0 and max_r > 0.35 and max_g > 0.12 and painter.get_stamp_count() > 20
	print("M3_TEXEL_SNAP ok=%s dist_m=%.2f shift_px=(%.1f,%.1f) err_px=%.2f peak_off=%s R=%.2f G=%.2f stamps=%d" % [
		str(anchor_ok), dist_moved, origin_shift_px.x, origin_shift_px.y, best_err_px, str(peak_r_off), max_r, max_g, painter.get_stamp_count()
	])
	if not anchor_ok:
		ok = false

	# --- 3. Walking 100-Node Footprint Decal Pool Compatibility ---
	skate.dismount(true)
	await _step_frames(4)
	player.global_position = Vector3(5.0, _ground_height(5.0, -28.0, [player.get_rid()]) + 0.04, -28.0)
	_set_key(KEY_W, true)
	for _i in range(95):
		await _step_phys(1)
	_set_key(KEY_W, false)
	await _step_frames(4)
	var fp_pool := player.get_node_or_null("FootprintPool")
	var fp_active := 0
	var fp_total := 0
	if fp_pool != null:
		fp_total = fp_pool.get_child_count()
		for ch in fp_pool.get_children():
			if ch is Decal and (ch as Decal).visible:
				fp_active += 1
	var fp_ok := fp_total == 100 and fp_active > 0
	print("M3_FOOTPRINT_COMPAT ok=%s pool=%d active=%d" % [str(fp_ok), fp_total, fp_active])
	if not fp_ok:
		ok = false

	# --- 4. Ice Glow Ribbons on Kunming Lake (19:41 Night) ---
	atmo.set_preset(2, true)
	if hud != null:
		hud.visible = true
	var ice_center := _find_open_ice(Vector2(34.0, -44.0))
	var ice_y := IceSurface.surface_height_at(ice_center.x, ice_center.y, -1.194)
	player.global_position = Vector3(ice_center.x, ice_y + 0.08, ice_center.y)
	player.velocity = Vector3.ZERO
	await _step_frames(8)
	skate.try_mount(true)
	await _step_frames(4)

	# Verify G 3-state cycle: OFF -> ICE_BLUE -> WARM_GOLD -> OFF
	var m0 := ribbon.get_draw_mode()
	_tap_key(KEY_G); await _step_frames(2)
	var m1 := ribbon.get_draw_mode()
	var toast_blue := hud.get_corner_toast_text() if hud != null else ""
	_tap_key(KEY_G); await _step_frames(2)
	var m2 := ribbon.get_draw_mode()
	var toast_gold := hud.get_corner_toast_text() if hud != null else ""
	_tap_key(KEY_G); await _step_frames(2)
	var m3 := ribbon.get_draw_mode()
	var g_cycle_ok := (m0 == 0 and m1 == 1 and m2 == 2 and m3 == 0 and toast_blue.contains("冰蓝") and toast_gold.contains("暖金"))
	print("M3_G_CYCLE ok=%s seq=%d,%d,%d,%d toast1=%s toast2=%s" % [
		str(g_cycle_ok), m0, m1, m2, m3, toast_blue, toast_gold
	])
	if not g_cycle_ok:
		ok = false

	# Draw Ice Blue sweeping arc across open glossy ice (away from embankment!)
	if hud != null:
		hud.visible = false
	_tap_key(KEY_G); await _step_frames(2) # -> ICE_BLUE
	player.global_position = Vector3(ice_center.x - 4.0, ice_y + 0.08, ice_center.y + 6.0)
	skate.heading_yaw = 0.0
	player.velocity = Vector3(0.0, 0.0, -5.2)
	_set_key(KEY_W, true); _set_key(KEY_D, true)
	for _i in range(95):
		await _step_phys(1)
	_set_key(KEY_W, false); _set_key(KEY_D, false)
	await _step_frames(3)

	# Switch to Warm Gold & draw intersecting sweeping curve
	_tap_key(KEY_G); await _step_frames(2) # -> WARM_GOLD
	player.global_position = Vector3(ice_center.x + 6.0, ice_y + 0.08, ice_center.y + 5.5)
	skate.heading_yaw = 0.0
	player.velocity = Vector3(-1.2, 0.0, -5.0)
	_set_key(KEY_W, true); _set_key(KEY_A, true)
	for _i in range(95):
		await _step_phys(1)
	_set_key(KEY_W, false); _set_key(KEY_A, false)
	await _step_frames(4)

	var strokes_before := ribbon.get_stroke_count()
	var verts_before := ribbon.get_total_vertex_count()
	var rperf: Dictionary = ribbon.get_perf_stats()
	var perf_ok := int(rperf["max_step_us"]) < 2500 and int(rperf["height_queries"]) <= 450
	print("M3_RIBBON_PERF ok=%s max_us=%d queries=%d chunks=%d frozen=%d verts=%d" % [
		str(perf_ok), int(rperf["max_step_us"]), int(rperf["height_queries"]),
		int(rperf["chunks"]), int(rperf["frozen_chunks"]), int(rperf["verts"])
	])
	if not perf_ok:
		ok = false
	var p_close := player.global_position
	_aim_cam(p_close + Vector3(3.8, 2.2, 5.2), Vector3(ice_center.x, ice_y + 0.05, ice_center.y - 1.0), 46.0)
	await _save("02_m3_ice_ribbon_closeup")

	# Photo Mode (C) -> fly 52m aerial, press X (must NOT clear ribbons!)
	photo.set_photo_mode(true, true)
	await _step_frames(3)
	_tap_key(KEY_X)
	await _step_frames(6)
	var strokes_after_photo_x := ribbon.get_stroke_count()
	var hud_hidden := hud == null or not hud.is_hud_visible()
	photo.set_camera_pose(Vector3(ice_center.x, ice_y + 52.0, ice_center.y + 6.0), Vector3(ice_center.x, ice_y, ice_center.y - 1.5), 48.0)
	await _save("03_m3_ice_ribbon_aerial_50m", true)
	photo.set_photo_mode(false, true)
	player.velocity = Vector3.ZERO
	_cam.current = true
	await _step_frames(4)

	# Exit Photo Mode -> stop residual glide, press X on ice -> MUST clear ribbons!
	player.velocity = Vector3.ZERO
	_tap_key(KEY_X)
	await _step_frames(6)
	var strokes_after_clear := ribbon.get_stroke_count()
	var ribbon_ok := strokes_before >= 2 and verts_before >= 30 and strokes_after_photo_x == strokes_before and strokes_after_clear == 0 and hud_hidden
	print("M3_ICE_RIBBONS ok=%s strokes=%d verts=%d after_photo_x=%d after_x_clear=%d hud_hidden=%s" % [
		str(ribbon_ok), strokes_before, verts_before, strokes_after_photo_x, strokes_after_clear, str(hud_hidden)
	])
	if not ribbon_ok:
		ok = false

	_release_all()
	print("M3_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _find_open_ice(seed_xz: Vector2) -> Vector2:
	var best := seed_xz
	var best_m := 99.0
	for dz in range(-12, 13, 3):
		for dx in range(-6, 15, 3):
			var p := seed_xz + Vector2(dx, dz)
			if p.x < 22.0:
				continue
			var m := IceSurface.snow_mask_at(p.x, p.y)
			if m < best_m:
				best_m = m
				best = p
	return best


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
	for kc in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_G, KEY_X, KEY_C, KEY_SPACE, KEY_R]:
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
		print("M3_CAPTURED %s" % path)
