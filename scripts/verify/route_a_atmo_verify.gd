extends SceneTree
## Verification harness for Route A Atmosphere & Soft Adaptive Exposure upgrade:
## 1) Continuous dual-HDRI transition (zero hard pop at 17:15 / 18:65) + 5 scrub shots
## 2) Cloud drift in normal mode vs frozen phase & pixel determinism in capture mode
## 3) Soft adaptive exposure (glare darken, corridor lift, fast-whip damping, night safety)
## 4) Forward+ 1600x900 median frame-time delta vs legacy single PanoramaSkyMaterial

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const OUT_DIR := "D:/godot/颐和园/screenshots/review/route_a_atmo"
const SCRUB_DIR := "D:/godot/颐和园/screenshots/review/route_a_atmo/scrub"

var _main_scene: Node = null
var _cam: Camera3D = null


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(SCRUB_DIR)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load %s" % MAIN_SCENE_PATH)
		quit(1)
		return
	_main_scene = packed.instantiate()
	root.add_child(_main_scene)
	current_scene = _main_scene
	await _wait_frames(12)

	var hud := _main_scene.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	var atmo := _main_scene.get_node_or_null("AtmosphereRig") as AtmosphereController
	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	if atmo == null or player == null:
		push_error("AtmosphereRig or PlayerWalker missing")
		quit(1)
		return
	player.set_process_unhandled_input(false)
	player.set_movement_enabled(false)

	_cam = Camera3D.new()
	_cam.name = "RouteAVerifyCam"
	_cam.fov = 52.0
	_cam.near = 0.1
	_cam.far = 1200.0
	_main_scene.add_child(_cam)
	_cam.current = true

	var all_ok := true

	# --- 1. Continuous Time Transition (16:25 -> 17:15 -> 17:45 -> 18:65 -> 19:41) ---
	atmo.set_deterministic_capture_mode(true)
	_aim_cam(Vector3(8.0, 2.2, -62.5), Vector3(175.0, 28.0, -320.0))

	# Dense numeric sweep checking continuity across 17.15 and 18.65 boundaries
	var prev_amb := -1.0
	var prev_bw := -1.0
	var max_amb_step := 0.0
	var max_bw_step_in_seg := 0.0
	var last_seg := -1
	var steps := 130
	var t_start := 16.4167
	var t_end := 19.6833
	for i in range(steps + 1):
		var h := lerpf(t_start, t_end, float(i) / float(steps))
		atmo.set_time_hours(h, true)
		var dbg := atmo.get_adaptive_exposure_debug()
		var amb := float(dbg["ambient_sky_contribution"])
		var bw := float(dbg["blend_weight"])
		var seg := 0 if h <= 17.75 else 1
		if prev_amb >= 0.0:
			max_amb_step = maxf(max_amb_step, absf(amb - prev_amb))
		if prev_bw >= 0.0 and seg == last_seg:
			max_bw_step_in_seg = maxf(max_bw_step_in_seg, absf(bw - prev_bw))
		prev_amb = amb
		prev_bw = bw
		last_seg = seg

	var scrub_points := [
		["scrub_0_1625", 16.4167],
		["scrub_1_1715", 17.15],
		["scrub_2_1745", 17.75],
		["scrub_3_1865", 18.65],
		["scrub_4_1941", 19.6833],
	]
	for sp in scrub_points:
		var lbl := String(sp[0])
		var h := float(sp[1])
		atmo.set_time_hours(h, true)
		var dbg := atmo.get_adaptive_exposure_debug()
		print("SCRUB %s h=%.4f mode=%s bw=%.3f amb_sky=%.4f exp=%.4f" % [
			lbl, h, String(dbg["sky_mode"]), float(dbg["blend_weight"]),
			float(dbg["ambient_sky_contribution"]), float(dbg["final_exposure"])
		])
		await _save_shot(SCRUB_DIR.path_join(lbl + ".png"), 18)

	var scrub_ok := max_amb_step < 0.02 and max_bw_step_in_seg < 0.04
	print("CHECK_CONTINUITY ok=%s max_amb_step=%.5f max_bw_step=%.5f" % [str(scrub_ok), max_amb_step, max_bw_step_in_seg])
	if not scrub_ok:
		all_ok = false

	# --- 2. Cloud Drift vs Deterministic Capture Lock ---
	atmo.set_preset(0, true)
	var fixed_phase := Vector2(1.25, 0.65)
	atmo.set_deterministic_capture_mode(true, fixed_phase)
	await _wait_frames(30)
	var det_dbg := atmo.get_adaptive_exposure_debug()
	var det_phase: Vector2 = det_dbg["cloud_phase"]
	var det_ev := float(det_dbg["ev_offset"])
	var snow := _main_scene.find_child("SnowWeather", true, false) as Node3D
	var snow_was_vis := snow.visible if snow != null else false
	if snow != null:
		snow.visible = false
	var img_a := await _grab_image(12)
	await _wait_frames(20)
	var img_b := await _grab_image(12)
	if snow != null:
		snow.visible = snow_was_vis
	var det_full_mae := _compute_rgb_mae(img_a, img_b)
	var det_sky_mae := _compute_rect_rgb_mae(img_a, img_b, 80, 10, 1520, 200)
	var det_ok := det_phase.distance_to(fixed_phase) < 0.0001 and absf(det_ev) < 0.0001 and det_sky_mae < 0.25
	print("CHECK_DETERMINISTIC ok=%s phase=%s ev=%.5f sky_mae=%.4f full_mae=%.4f" % [str(det_ok), str(det_phase), det_ev, det_sky_mae, det_full_mae])
	if not det_ok:
		all_ok = false

	# Normal mode drift over 45 frames
	atmo.set_deterministic_capture_mode(false)
	var p_before: Vector2 = atmo.get_adaptive_exposure_debug()["cloud_phase"]
	await _wait_frames(45)
	var p_after: Vector2 = atmo.get_adaptive_exposure_debug()["cloud_phase"]
	var drift_dist := p_after.distance_to(p_before)
	var drift_ok := drift_dist > 0.002
	print("CHECK_CLOUD_DRIFT ok=%s before=%s after=%s dist=%.5f" % [str(drift_ok), str(p_before), str(p_after), drift_dist])
	if not drift_ok:
		all_ok = false

	# --- 3. Soft Adaptive Exposure Behavior ---
	atmo.set_process(false)
	atmo.adaptive_exposure_enabled = true

	# 3a. 16:25 staring directly at low winter sun -> glare darken in (-0.25, -0.10)
	atmo.set_preset(0, true)
	var sun_dir := atmo.get_sun_direction().normalized()
	var glare_pos := Vector3(18.0, 2.0, -40.0)
	_aim_cam(glare_pos, glare_pos + sun_dir * 40.0)
	atmo.set_deterministic_capture_mode(true, fixed_phase)
	await _save_shot(OUT_DIR.path_join("glare_off.png"), 12)

	atmo.set_deterministic_capture_mode(false, fixed_phase)
	atmo.adaptive_exposure_enabled = true
	for _i in range(150): # 2.5s @ 60Hz
		atmo.step_atmosphere_for_verify(1.0 / 60.0)
	var glare_dbg := atmo.get_adaptive_exposure_debug()
	var glare_ev := float(glare_dbg["ev_offset"])
	await _save_shot(OUT_DIR.path_join("glare_on.png"), 12)
	var glare_ok := glare_ev < -0.10 and glare_ev >= -0.25
	print("CHECK_GLARE_DARKEN ok=%s ev=%.4f target=%.4f exp=%.4f" % [
		str(glare_ok), glare_ev, float(glare_dbg["target_ev"]), float(glare_dbg["final_exposure"])
	])
	if not glare_ok:
		all_ok = false

	# 3b. 16:25 inside Long Corridor looking backlit -> shade lift in (0.08, 0.25)
	atmo.set_deterministic_capture_mode(false, fixed_phase)
	atmo.set_preset(0, true)
	atmo.step_atmosphere_for_verify(0.016)
	player.global_position = Vector3(0.0, 0.0, -10.0)
	player.force_refresh_surface(true)
	var corr_pos := Vector3(0.0, 1.65, -10.0)
	_aim_cam(corr_pos, corr_pos - sun_dir * 20.0)
	# Reset exposure cleanly by toggling deterministic on/off once
	atmo.set_deterministic_capture_mode(true, fixed_phase)
	atmo.set_deterministic_capture_mode(false, fixed_phase)
	for _i in range(180): # 3.0s @ 60Hz
		atmo.step_atmosphere_for_verify(1.0 / 60.0)
	var shade_dbg := atmo.get_adaptive_exposure_debug()
	var shade_ev := float(shade_dbg["ev_offset"])
	var shade_ok := shade_ev > 0.08 and shade_ev <= 0.25
	print("CHECK_SHADE_LIFT ok=%s ev=%.4f target=%.4f exp=%.4f" % [
		str(shade_ok), shade_ev, float(shade_dbg["target_ev"]), float(shade_dbg["final_exposure"])
	])
	if not shade_ok:
		all_ok = false

	# 3c. Rapid 360 deg camera whip / flick (18 deg per frame @ 60Hz for 0.35s = 21 frames)
	atmo.set_deterministic_capture_mode(true, fixed_phase)
	atmo.set_deterministic_capture_mode(false, fixed_phase)
	var whip_base := Vector3(18.0, 2.0, -40.0)
	var ev_min := 99.0
	var ev_max := -99.0
	for i in range(21):
		var yaw := deg_to_rad(float(i) * 18.0)
		var dir := Vector3(-sin(yaw), 0.15, -cos(yaw)).normalized()
		_aim_cam(whip_base, whip_base + dir * 30.0)
		atmo.step_atmosphere_for_verify(1.0 / 60.0)
		var e := float(atmo.get_adaptive_exposure_debug()["ev_offset"])
		ev_min = minf(ev_min, e)
		ev_max = maxf(ev_max, e)
	var whip_span := ev_max - ev_min
	var whip_ok := whip_span < 0.03
	print("CHECK_WHIP_DAMPING ok=%s min=%.4f max=%.4f span=%.4f" % [str(whip_ok), ev_min, ev_max, whip_span])
	if not whip_ok:
		all_ok = false

	# 3d. 19:41 night staring at moon -> no false glare darkening (ev >= -0.02)
	atmo.set_preset(2, true)
	atmo.set_deterministic_capture_mode(true, fixed_phase)
	atmo.set_deterministic_capture_mode(false, fixed_phase)
	var moon_dir := atmo.get_sun_direction().normalized()
	_aim_cam(glare_pos, glare_pos + moon_dir * 40.0)
	for _i in range(150):
		atmo.step_atmosphere_for_verify(1.0 / 60.0)
	var night_ev := float(atmo.get_adaptive_exposure_debug()["ev_offset"])
	var night_ok := night_ev >= -0.02
	print("CHECK_NIGHT_NO_GLARE ok=%s ev=%.4f" % [str(night_ok), night_ev])
	if not night_ok:
		all_ok = false

	atmo.set_process(true)

	# --- 4. Performance Benchmark (lake_hill @ 1600x900 Forward+, 120 frames median) ---
	atmo.set_preset(0, true)
	atmo.set_deterministic_capture_mode(false, fixed_phase)
	_aim_cam(Vector3(8.0, 1.67, -62.5), Vector3(175.0, 15.0, -320.0))
	await _wait_frames(20)

	# New Route A live mode (dual-HDRI blend shader + drifting clouds + incremental cubemap + adaptive exp)
	var new_med_ms := await _measure_median_frame_ms(120)

	# Legacy baseline mode (single PanoramaSkyMaterial + automatic process + adaptive exp off)
	var world_env := atmo.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var orig_sky_mat: Material = world_env.environment.sky.sky_material
	var orig_proc_mode: Sky.ProcessMode = world_env.environment.sky.process_mode
	var legacy_pano := PanoramaSkyMaterial.new()
	legacy_pano.filter = true
	legacy_pano.energy_multiplier = 0.82
	legacy_pano.panorama = load("res://assets/hdri/winter_dusk.hdr") as Texture2D
	world_env.environment.sky.sky_material = legacy_pano
	world_env.environment.sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	atmo.adaptive_exposure_enabled = false
	await _wait_frames(20)
	var old_med_ms := await _measure_median_frame_ms(120)

	# Restore
	world_env.environment.sky.sky_material = orig_sky_mat
	world_env.environment.sky.process_mode = orig_proc_mode
	atmo.adaptive_exposure_enabled = true

	var delta_ms := new_med_ms - old_med_ms
	print("PERF_OLD_MED_MS=%.3f PERF_NEW_MED_MS=%.3f PERF_DELTA_MS=%.3f" % [old_med_ms, new_med_ms, delta_ms])

	print("ROUTE_A_VERIFY_RESULT=%s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)


func _measure_median_frame_ms(count: int) -> float:
	var times: Array[float] = []
	var prev_us := Time.get_ticks_usec()
	for _i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw
		var now_us := Time.get_ticks_usec()
		times.append(float(now_us - prev_us) / 1000.0)
		prev_us = now_us
	times.sort()
	return times[times.size() / 2]


func _aim_cam(pos: Vector3, look_at_pt: Vector3) -> void:
	_cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look_at_pt, Vector3.UP)
	_cam.current = true


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _grab_image(settle_frames: int) -> Image:
	await _wait_frames(settle_frames)
	await RenderingServer.frame_post_draw
	var tex := root.get_texture()
	return tex.get_image() if tex != null else null


func _save_shot(abs_path: String, settle_frames: int) -> void:
	var img := await _grab_image(settle_frames)
	if img != null and not img.is_empty():
		img.save_png(abs_path)
		print("SAVED %s" % abs_path)


func _compute_rect_rgb_mae(a: Image, b: Image, x0: int, y0: int, x1: int, y1: int) -> float:
	if a == null or b == null or a.get_size() != b.get_size():
		return 255.0
	var sum := 0.0
	var cnt := 0
	for y in range(y0, mini(y1, a.get_height()), 2):
		for x in range(x0, mini(x1, a.get_width()), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			sum += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) * 255.0
			cnt += 3
	return sum / maxf(float(cnt), 1.0)


func _compute_rgb_mae(a: Image, b: Image) -> float:
	if a == null or b == null or a.get_size() != b.get_size():
		return 255.0
	var w := a.get_width()
	var h := a.get_height()
	var step := 4
	var sum := 0.0
	var cnt := 0
	for y in range(0, h, step):
		for x in range(0, w, step):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			sum += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) * 255.0
			cnt += 3
	return sum / maxf(float(cnt), 1.0)
