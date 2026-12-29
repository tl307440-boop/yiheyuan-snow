extends SceneTree
## M1.5 Forward+ (1600x900) verification harness:
## 1) 16:25 Dusk & 19:41 Snow-Night lighting depth (panorama + close)
## 2) Character natural front-light vs directional backlight rim/SSS
## 3) Analytical secondary bone colliders: Pavilion & Corridor sitting zero-clip
## 4) BoardCollisionHelper + turn clearance + slope dual-ray anti-clipping

const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/m1_5"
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
	var player := _main_scene.get_node_or_null("PlayerWalker") as WalkerController
	if atmo == null or player == null:
		push_error("AtmosphereRig or PlayerWalker missing")
		quit(1)
		return

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var lm := player.lolita_motion
	var bench := _main_scene.get_node_or_null("BenchSitController") as BenchSitController
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var fill_light := player.get_node_or_null("LolitaFrontFill") as DirectionalLight3D
	var mount := player.find_child("SkateboardMount", true, false) as Node3D

	_cam = Camera3D.new()
	_cam.name = "M15VerifyCam"
	_cam.fov = 44.0
	_cam.near = 0.05
	_cam.far = 900.0
	_cam.cull_mask = 0xFFFFF
	_main_scene.add_child(_cam)
	_cam.current = true

	var ok := true

	# Check shader & front-fill isolation on Layer 2
	var shader_ok := _has_lolita_shader(player.find_child("CharacterRoot", true, false))
	var fill_ok := fill_light != null and fill_light.light_cull_mask == 2 and not fill_light.shadow_enabled
	print("M15_SHADER_ACTIVE=%s FRONT_FILL_LAYER2=%s" % [str(shader_ok), str(fill_ok)])
	if not (shader_ok and fill_ok):
		ok = false

	# --- 1 & 2: 16:25 Dusk Lighting Panorama + Close ---
	atmo.set_preset(0, true)
	await _step_frames(10)
	_aim_cam(Vector3(8.0, 1.65, -62.5), Vector3(175.0, 15.0, -320.0), 48.0)
	await _save("01_dusk_1625_panorama")

	var bridge_y := _ground_height(10.6, 27.0)
	_aim_cam(Vector3(10.6, bridge_y + 1.65, 27.0), Vector3(10.0, 4.5, -40.0), 48.0)
	await _save("02_dusk_1625_close")

	# --- 5 & 6: Character Natural Front-Lit vs Directional Backlight Rim (Preset 0, sunlit open terrace) ---
	player.set_third_person(true)
	var sun_sky := atmo.get_sun_direction()
	var sun_xz := Vector3(sun_sky.x, 0.0, sun_sky.z).normalized()
	var char_spot := Vector3(10.5, _ground_height(10.5, -61.5, [player.get_rid()]) + 0.02, -61.5)
	player.global_position = char_spot
	player.velocity = Vector3.ZERO
	if lm != null and lm.breath != null:
		lm.set_process(false)
		lm.breath.emitting = false
		lm.breath.visible = false

	# Facing straight toward sun_xz (front-lit): face -Z rotated to +sun_xz
	var yaw_to_sun := atan2(-sun_xz.x, -sun_xz.z)
	player.set_look_angles(yaw_to_sun, 0.0)
	await _sim_time(0.45)
	if lm != null and lm.breath != null:
		lm.breath.emitting = false
	_aim_cam(char_spot + sun_xz * 1.95 + Vector3(0.18, 1.24, 0.0), char_spot + Vector3(0.0, 1.05, 0.0), 34.0)
	await _save("05_lolita_front_lit")

	# Back to sun (back-lit / camera looking into sun past her twin-tails, bonnet & fur cape)
	var yaw_away_sun := atan2(sun_xz.x, sun_xz.z)
	player.set_look_angles(yaw_away_sun, 0.0)
	await _sim_time(0.45)
	if lm != null and lm.breath != null:
		lm.breath.emitting = false
	_aim_cam(char_spot - sun_xz * 2.15 + Vector3(0.32, 1.18, 0.0), char_spot + Vector3(0.0, 1.02, 0.0), 36.0)
	await _save("06_lolita_back_lit")
	if lm != null and lm.breath != null:
		lm.set_process(true)
		lm.breath.visible = true

	# --- 3 & 4: 19:41 Snow Night Panorama + Close ---
	atmo.set_preset(2, true)
	await _sim_time(0.85)
	_aim_cam(Vector3(8.0, 1.65, -62.5), Vector3(175.0, 15.0, -320.0), 48.0)
	await _save("03_night_1941_panorama")

	var pav_spot_pos := Vector3(-1.0, 0.0, -54.0)
	player.global_position = pav_spot_pos
	player.set_look_angles(deg_to_rad(-145.0), 0.0)
	await _sim_time(0.40)
	_aim_cam(pav_spot_pos + Vector3(2.25, 1.38, -2.15), pav_spot_pos + Vector3(-0.3, 0.92, -0.4), 44.0)
	await _save("04_night_1941_close")

	# Restore crisp 16:25 Dusk lighting for Sitting & Obstacle Closeups
	atmo.set_preset(0, true)
	await _step_frames(6)

	# --- 7 & 8: Pavilion & Corridor Sit Skirt/Hair Anti-Clipping ---
	if bench != null:
		var spots := bench.get_bench_spots()
		var pav_idx := -1
		var corr_idx := -1
		for idx in range(spots.size()):
			var sid := String(spots[idx].get("id", ""))
			if sid == "pavilion_west_center":
				pav_idx = idx
			elif sid == "corridor_willow":
				corr_idx = idx
		if pav_idx >= 0:
			var psp: Dictionary = spots[pav_idx]
			var ppos: Vector3 = psp.get("position", Vector3(-2.20, 0.0, -55.0))
			player.global_position = ppos
			bench.sit_at_spot_index(pav_idx, true)
			await _sim_time(1.25)
			var skirt_b_flare := _measure_skirt_flare(lm, "Skirt_B")
			var skirt_bl_flare := _measure_skirt_flare(lm, "Skirt_BL")
			var skirt_br_flare := _measure_skirt_flare(lm, "Skirt_BR")
			print("M15_PAVILION_SKIRT_FLARE B=%.3f BL=%.3f BR=%.3f" % [skirt_b_flare, skirt_bl_flare, skirt_br_flare])
			if skirt_b_flare < 0.45:
				ok = false
			# 3/4 rear-side angle inspecting back ruffles ON TOP of red wood plank + hair cheek clearance
			_aim_cam(ppos + Vector3(1.15, 0.96, 1.35), ppos + Vector3(-0.08, 0.72, 0.0), 36.0)
			await _save("07_pavilion_sit_close_v2")
			bench.stand_up(true)
			await _sim_time(0.45)

		if corr_idx >= 0:
			var csp: Dictionary = spots[corr_idx]
			var cpos: Vector3 = csp.get("position", Vector3(1.80, 0.0, -22.0))
			player.global_position = cpos
			bench.sit_at_spot_index(corr_idx, true)
			await _sim_time(1.25)
			var c_b_flare := _measure_skirt_flare(lm, "Skirt_B")
			print("M15_CORRIDOR_SKIRT_FLARE B=%.3f" % c_b_flare)
			if c_b_flare < 0.45:
				ok = false
			_aim_cam(cpos + Vector3(-1.20, 0.96, 1.30), cpos + Vector3(0.06, 0.72, 0.0), 36.0)
			await _save("08_corridor_sit_close_v2")
			bench.stand_up(true)
			await _sim_time(0.45)

	# --- 9: Board vs Vermilion Column Obstacle Anti-Clipping (EndPavilion NE column at x=2.32, z=-57.42) ---
	player.set_movement_enabled(true)
	var col_pos := Vector3(2.32, 0.0, -57.42)
	player.global_position = Vector3(3.55, _ground_height(3.55, -57.42, [player.get_rid()]) + 0.04, -57.42)
	await _step_frames(6)
	skate.try_mount(true)
	skate.heading_yaw = PI * 0.5 # straight -X into column at (2.32, -57.42)
	player.set_look_angles(skate.heading_yaw, 0.0)
	player.velocity = Vector3(-3.8, 0.0, 0.0)
	_set_key(KEY_W, true)
	await _sim_time(0.45)
	_set_key(KEY_W, false)
	var dist_to_col := Vector2(player.global_position.x - col_pos.x, player.global_position.z - col_pos.z).length()
	var col_stopped_clean := dist_to_col >= 0.45 and player.global_position.x > col_pos.x + 0.35
	print("M15_COL_CLEARANCE dist_to_center=%.3f min_allowed=0.45 stopped_in_front=%s pos=%s" % [dist_to_col, str(col_stopped_clean), str(player.global_position)])
	if not col_stopped_clean:
		ok = false
	_aim_cam(col_pos + Vector3(2.05, 0.72, 1.85), col_pos + Vector3(0.45, 0.42, 0.0), 38.0)
	await _save("09_board_pillar_clip")

	# --- 10: Board vs Balustrade & Scanned Rock Anti-Clipping ---
	var rock_pos := Vector3(8.70, 0.0, -17.0)
	player.global_position = Vector3(7.10, _ground_height(7.10, -17.0, [player.get_rid()]) + 0.04, -17.0)
	skate.heading_yaw = deg_to_rad(-90.0) # +X straight toward scanned rock & balustrade (x=10.22)
	player.velocity = Vector3(4.5, 0.0, 0.0)
	_set_key(KEY_W, true)
	await _sim_time(0.85)
	_set_key(KEY_W, false)
	var dist_to_rock := Vector2(player.global_position.x - rock_pos.x, player.global_position.z - rock_pos.z).length()
	var rock_anti_clip := player.global_position.x < 9.85 and dist_to_rock >= 0.75
	print("M15_ROCK_RAIL_CLEARANCE player_x=%.2f dist_rock=%.3f OK=%s" % [player.global_position.x, dist_to_rock, str(rock_anti_clip)])
	if not rock_anti_clip:
		ok = false
	_aim_cam(player.global_position + Vector3(-1.35, 0.85, 1.65), rock_pos + Vector3(-0.3, 0.35, 0.0), 40.0)
	await _save("10_board_balustrade_rock_clip")

	# --- 11: Board vs Bridge Convex/Concave Snow Slope Clearance ---
	player.global_position = Vector3(6.25, _ground_height(6.25, 5.5, [player.get_rid()]) + 0.04, 5.5)
	skate.heading_yaw = PI # south (+Z) onto rising Seventeen-Arch Bridge camber
	player.velocity = Vector3(0.0, 0.0, 4.6)
	_set_key(KEY_W, true)
	await _sim_time(0.95) # climbs right across t ~ 0.16 camber transition (~z=9.8)
	_set_key(KEY_W, false)
	var slope_g := _ground_height(player.global_position.x, player.global_position.z, [player.get_rid()])
	var deck_world_y := mount.global_position.y if mount != null else player.global_position.y
	var board_above_ground := deck_world_y - slope_g
	print("M15_SLOPE_CLEARANCE pos=%s deck_above_snow=%.3f dec_pitch_deg=%.1f" % [
		str(player.global_position), board_above_ground, rad_to_deg(player._visual_slope_pitch)
	])
	if board_above_ground < 0.01:
		ok = false
	_aim_cam(player.global_position + Vector3(2.25, 0.85, -1.45), player.global_position + Vector3(0.0, 0.68, 0.0), 40.0)
	await _save("11_board_slope_clearance")

	_release_all_keys()
	print("M15_VERIFY_RESULT=%s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _has_lolita_shader(node: Node) -> bool:
	if node == null:
		return false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					if mi.get_active_material(s) is ShaderMaterial:
						return true
		for c in n.get_children():
			stack.append(c)
	return false


func _measure_skirt_flare(lm: LolitaMotion, key: String) -> float:
	if lm == null or not lm.spring_angles.has(key):
		return 0.0
	var v: Vector3 = lm.spring_angles[key]
	return Vector2(v.z, -v.x).length()


func _aim_cam(eye: Vector3, focus: Vector3, fov_deg: float) -> void:
	_cam.fov = fov_deg
	_cam.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(focus, Vector3.UP)
	_cam.current = true
	await process_frame
	await process_frame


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


func _sim_time(sec: float) -> void:
	var steps := maxi(1, int(round(sec * 60.0)))
	for _i in range(steps):
		if _cam != null:
			_cam.current = true
		await physics_frame
	await process_frame


func _ground_height(x: float, z: float, excl: Array = []) -> float:
	var space := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 12.0, z), Vector3(x, -4.0, z), 1, excl)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return float((hit["position"] as Vector3).y)
	return 0.0


func _save(tag: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png("%s/%s.png" % [_out_dir, tag])
