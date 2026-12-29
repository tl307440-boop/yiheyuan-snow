extends SceneTree
## Comprehensive Forward+ visual verification capture for Modules 2 & 3:
## - LolitaPlayer 81-bone preservation & walk footprint regression
## - Wheelless Snowskate.glb on snow road (push + twin tracks + spray)
## - Wheelless Snowskate.glb on Kunming Lake ice (carve banking + ice SSR + brake)
## - EndPavilion & LongCorridor SeatAnchor sitting (Sit_Idle skirt clearance + active LolitaBreath)

const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/snowskate_sit"
var _main_scene: Node = null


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

	for _i in range(8):
		await process_frame
	for _i in range(4):
		await physics_frame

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

	player.set_process_unhandled_input(false)
	player.set_movement_enabled(false)
	player.set_physics_process(false)
	player.set_third_person(true)

	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var bench_sit := _main_scene.get_node_or_null("BenchSitController") as BenchSitController

	print("VERIFY_HAS_GLB=", player.has_loaded_character_glb())
	print("VERIFY_BONES_COUNT=", skel.get_bone_count() if skel != null else 0)
	print("VERIFY_SECONDARY_BONES=", player.lolita_motion.get_secondary_bone_names() if player.lolita_motion != null else [])
	print("VERIFY_EXTRAS_LOADED=", player.lolita_motion.has_extras_library() if player.lolita_motion != null else false)
	print("VERIFY_ALL_ANIMS=", ap.get_animation_list() if ap != null else [])
	print("VERIFY_USING_SNOWSKATE=", skate.is_using_snowskate() if skate != null else false)

	var spots := bench_sit.get_bench_spots() if bench_sit != null else []
	print("VERIFY_SEAT_COUNT=", spots.size())
	for sp in spots:
		print("VERIFY_SEAT_ANCHOR=", sp.get("id", ""), " pos=", sp.get("position", Vector3.ZERO), " yaw=", sp.get("facing_yaw", 0.0), " pavilion=", sp.get("is_pavilion", false))

	var cam := Camera3D.new()
	cam.name = "VerifyShowcaseCam"
	cam.fov = 44.0
	cam.near = 0.05
	cam.far = 900.0
	cam.cull_mask = 0xFFFFF
	_main_scene.add_child(cam)
	cam.current = true

	# 1. Walk regression on snow promenade (boot footprints + breath + Lolita materials)
	var walk_y := _ground_height(6.2, -19.5)
	player.global_position = Vector3(6.2, walk_y + 0.02, -19.5)
	player.set_look_angles(0.0, 0.0)
	player.force_refresh_surface(true)
	await _tick_walk(player, Vector3(0.0, 0.0, -1.25), 1.25, 2.2)
	print("VERIFY_WALK_FOOTPRINTS=", player.get_footprint_count())
	_place_cam(cam, player.global_position + Vector3(1.55, 1.18, 2.35), player.global_position + Vector3(0.0, 0.65, 0.55), 46.0)
	await _capture_shot(player, "01_walk_footprints", 0.0)

	# 2. Snowskate on outdoor snow road + Snow Push + Twin Track Decals + Snow Spray
	var snow_pos := Vector3(6.8, _ground_height(6.8, -22.0) + 0.02, -22.0)
	player.global_position = snow_pos
	player.set_look_angles(0.0, 0.0)
	player.force_refresh_surface(true)
	skate.try_mount(true)
	await _tick_skate_glide(player, skate, Vector3(0.0, 0.0, -4.2), 0.0, false, 1.45)
	skate.trigger_push_impulse(1.6)
	await _tick_skate_glide(player, skate, Vector3(0.0, 0.0, -4.6), -0.08, false, 0.42)
	print("VERIFY_SNOW_TRACKS=", skate.get_track_count(), " ACTIVE_TRACKS=", skate.get_active_track_decals(), " STATE=", player.get_player_state())
	_place_cam(cam, player.global_position + Vector3(1.85, 0.92, 2.15), player.global_position + Vector3(0.0, 0.62, 0.35), 44.0)
	await _capture_shot(player, "02_skate_snow_push", 0.0)

	# 3. Snowskate carving on Kunming Lake Ice
	var ice_pt := _find_ice_point()
	player.global_position = Vector3(ice_pt.x, ice_pt.y + 0.02, ice_pt.z)
	player.set_look_angles(deg_to_rad(-18.0), 0.0)
	skate.heading_yaw = deg_to_rad(-18.0)
	player.force_refresh_surface(true)
	var ice_dir := Vector3(-sin(skate.heading_yaw), 0.0, -cos(skate.heading_yaw))
	await _tick_skate_glide(player, skate, ice_dir * 5.6, 0.86, false, 0.95)
	print("VERIFY_ON_ICE=", skate.on_ice, " ICE_MODE=", skate.get_pose_state().get("surface_mode", ""))
	_place_cam(cam, player.global_position + Vector3(-1.85, 0.88, -1.95), player.global_position + Vector3(0.0, 0.72, 0.0), 44.0)
	await _capture_shot(player, "03_skate_ice_carve", 0.0)

	# 4. Side-slide Snowskate Brake
	await _tick_skate_glide(player, skate, ice_dir * 2.2, 0.35, true, 0.28)
	_place_cam(cam, player.global_position + Vector3(1.95, 0.84, -1.55), player.global_position + Vector3(0.0, 0.68, 0.0), 44.0)
	await _capture_shot(player, "04_skate_brake", 0.0)

	skate.dismount(true)
	await _tick_walk(player, Vector3.ZERO, 0.0, 0.2)

	# 5 & 6. EndPavilion WestBench SeatAnchor sitting (wide scenic + close skirt/bench fit)
	var pav_idx := -1
	var corr_idx := 0
	for i in range(spots.size()):
		var id_s := String(spots[i].get("id", ""))
		if id_s == "pavilion_west_center":
			pav_idx = i
		elif id_s == "corridor_willow":
			corr_idx = i
	if pav_idx < 0 and not spots.is_empty():
		pav_idx = spots.size() - 1

	bench_sit.sit_at_spot_index(pav_idx, true)
	player.global_position = spots[pav_idx].get("position", Vector3(-2.26, 0.0, -55.0))
	await _tick_sit(player, 2.25)
	if player.lolita_motion != null and player.lolita_motion.breath != null:
		# Advance gently into active exhale window if between breaths so frost mist shows clearly in shot
		var guard := 0
		while not player.lolita_motion.breath.emitting and guard < 45:
			await _tick_sit(player, 0.05)
			guard += 1
	print("VERIFY_PAVILION_BREATH=", player.lolita_motion.breath.emitting if (player.lolita_motion != null and player.lolita_motion.breath != null) else false)
	print("VERIFY_SIT_STATE=", player.get_player_state())

	var pav_pos: Vector3 = spots[pav_idx].get("position", Vector3(-2.26, 0.0, -55.0))
	# Wide scenic view inside open EndPavilion looking toward Lolita & west lattice/lake glow
	_place_cam(cam, pav_pos + Vector3(2.35, 1.32, 1.75), pav_pos + Vector3(0.0, 0.92, 0.0), 46.0)
	await _capture_shot(player, "05_pavilion_sit_wide", 0.0)

	# Close inspection of bench plank, thighs, dangling boots & Lolita skirt anti-clipping
	_place_cam(cam, pav_pos + Vector3(1.25, 0.88, 1.15), pav_pos + Vector3(0.02, 0.72, 0.0), 40.0)
	await _capture_shot(player, "06_pavilion_sit_close", 0.0)

	bench_sit.stand_up(true)
	await _tick_walk(player, Vector3.ZERO, 0.0, 0.25)

	# 7. Long Corridor Meirenkao Sit backward-compatibility verification
	bench_sit.sit_at_spot_index(corr_idx, true)
	player.global_position = spots[corr_idx].get("position", Vector3(1.86, 0.0, -22.0))
	await _tick_sit(player, 1.35)
	var corr_pos: Vector3 = spots[corr_idx].get("position", Vector3(1.86, 0.0, -22.0))
	_place_cam(cam, corr_pos + Vector3(-2.15, 1.24, 1.75), corr_pos + Vector3(0.0, 0.92, 0.0), 46.0)
	await _capture_shot(player, "07_corridor_sit", 0.0)

	print("SNOWSKATE_SIT_CAPTURE_DONE")
	quit(0)


func _tick_walk(player: WalkerController, vel: Vector3, spd: float, duration: float) -> void:
	var dt := 1.0 / 30.0
	var count := maxi(1, int(round(duration / dt)))
	for i in range(count):
		player.velocity.x = vel.x
		player.velocity.z = vel.z
		player.velocity.y = -0.25 if player.is_on_floor() else (player.velocity.y - player.gravity * dt)
		player.move_and_slide()
		player.force_refresh_surface(false)
		if spd > 0.2:
			player._gait_phase += (spd * dt / maxf(0.2, player.stride_distance)) * PI
			var idx := int(floor(player._gait_phase / PI))
			if idx > player._last_step_index:
				player._last_step_index = idx
				player._emit_footstep()
		player._update_character_animation(spd, dt)
		if i % 6 == 0 or i == count - 1:
			await process_frame


func _tick_skate_glide(player: WalkerController, skate: SkateStateModule, vel: Vector3, lean: float, is_brake: bool, duration: float) -> void:
	var dt := 1.0 / 30.0
	var count := maxi(1, int(round(duration / dt)))
	for i in range(count):
		player.velocity.x = vel.x
		player.velocity.z = vel.z
		player.velocity.y = -0.25 if player.is_on_floor() else (player.velocity.y - player.gravity * dt)
		player.move_and_slide()
		player.force_refresh_surface(false)
		skate.lean_ratio = lean
		skate.braking = is_brake
		skate._update_ice_query()
		skate._update_snow_mask()
		skate._push_anim_left = maxf(0.0, skate._push_anim_left - dt)
		skate._update_board_pose(dt)
		skate._update_fx(dt)
		skate._update_snow_tracks(dt)
		player._update_character_animation(vel.length(), dt)
		if i % 6 == 0 or i == count - 1:
			await process_frame


func _tick_sit(player: WalkerController, duration: float) -> void:
	var dt := 1.0 / 30.0
	var count := maxi(1, int(round(duration / dt)))
	for i in range(count):
		player._update_character_animation(0.0, dt)
		if i % 6 == 0 or i == count - 1:
			await process_frame


func _find_ice_point() -> Vector3:
	var candidates := [
		Vector2(28.0, -52.0),
		Vector2(24.0, -45.0),
		Vector2(32.0, -68.0),
		Vector2(18.0, -35.0),
	]
	var space := root.world_3d.direct_space_state
	for pt in candidates:
		var q := PhysicsRayQueryParameters3D.create(Vector3(pt.x, 8.0, pt.y), Vector3(pt.x, -5.0, pt.y))
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var col: Object = hit.get("collider")
			if col is Node and ((col as Node).is_in_group("ice_surface") or col.has_meta("ice_surface") or ((col as Node).get_parent() != null and (col as Node).get_parent().is_in_group("ice_surface"))):
				return hit["position"] as Vector3
	return Vector3(28.0, _ground_height(28.0, -52.0), -52.0)


func _ground_height(x: float, z: float) -> float:
	var space := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 6.0, z), Vector3(x, -4.0, z))
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return float((hit["position"] as Vector3).y)


func _place_cam(cam: Camera3D, pos: Vector3, target: Vector3, fov_deg: float) -> void:
	cam.fov = fov_deg
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)


func _capture_shot(player: WalkerController, shot_name: String, hold_spd: float) -> void:
	for _i in range(6):
		player._update_character_animation(hold_spd, 1.0 / 60.0)
		await process_frame
	await RenderingServer.frame_post_draw
	var tex := root.get_texture()
	if tex == null:
		push_error("Viewport texture is null")
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		push_error("Captured image empty")
		return
	var path := _out_dir.path_join("%s.png" % shot_name)
	img.save_png(path)
	print("CAPTURED %s (%dx%d)" % [path, img.get_width(), img.get_height()])
