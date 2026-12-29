extends SceneTree
## Forward+ visual verification capture for LolitaPlayer integration in Yiheyuan Snow.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/lolita"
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

	# Diagnostics printout
	print("LOLITA_HAS_GLB=", player.has_loaded_character_glb())
	print("LOLITA_MESH_VISIBLE=", player.is_character_mesh_visible())
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("LOLITA_BONES_COUNT=", skel.get_bone_count() if skel != null else 0)
	if player.lolita_motion != null:
		print("LOLITA_MOTION_READY=true")
		print("LOLITA_SECONDARY_BONES=", player.lolita_motion.get_secondary_bone_names())
	else:
		print("LOLITA_MOTION_MISSING=true")
	var ap := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	print("LOLITA_ANIMS=", ap.get_animation_list() if ap != null else [])

	# Dedicated showcase Camera3D with full cull_mask (all layers including layer 2)
	var cam := Camera3D.new()
	cam.name = "LolitaVerifyCam"
	cam.fov = 44.0
	cam.near = 0.05
	cam.far = 900.0
	cam.cull_mask = 0xFFFFF
	_main_scene.add_child(cam)
	cam.current = true

	# Ground player cleanly on snow promenade outside Long Corridor
	var start_y := _ground_height(6.0, -18.0)
	player.global_position = Vector3(6.0, start_y + 0.02, -18.0)
	player.set_look_angles(deg_to_rad(15.0), 0.0)
	player.force_refresh_surface(true)
	print("LOLITA_SURFACE=", player.get_surface_type(), " sheltered=", player.is_sheltered)

	# Shot 1: Front 3/4 portrait in Idle + breath mist (advance 0.65s so breath emits)
	await _tick_motion(player, Vector3.ZERO, 0.0, 0.65)
	_place_cam(cam, player.global_position + Vector3(-1.15, 1.22, -2.05), player.global_position + Vector3(0.0, 0.86, 0.0), 42.0)
	await _save_with_motion(player, "lolita_ingame_front", 0.0)

	# Shot 2: Snow Walk (1.25 m/s) leaving footprints behind along -Z
	player.global_position = Vector3(6.2, _ground_height(6.2, -19.5) + 0.02, -19.5)
	player.set_look_angles(0.0, 0.0)
	await _tick_motion(player, Vector3(0.0, 0.0, -1.25), 1.25, 3.05)
	print("LOLITA_FOOTPRINTS_TOTAL=", player.get_footprint_count(), " ACTIVE_DECALS=", player.get_active_footprint_decals())
	_place_cam(cam, player.global_position + Vector3(1.55, 1.18, 2.35), player.global_position + Vector3(0.0, 0.62, 0.65), 46.0)
	await _save_with_motion(player, "lolita_ingame_walk_footprints", 1.25)

	# Shot 3: Snow Run (3.5 m/s) side-front 3/4 view showing hair & skirt billowing
	await _tick_motion(player, Vector3(0.0, 0.0, -3.5), 3.5, 1.45)
	_place_cam(cam, player.global_position + Vector3(-1.95, 1.15, -1.65), player.global_position + Vector3(0.0, 0.82, 0.0), 45.0)
	await _save_with_motion(player, "lolita_ingame_run", 3.5)

	# Shot 4: Look_Around admiring snow scenery
	await _tick_motion(player, Vector3.ZERO, 0.0, 0.45)
	if player.lolita_motion != null:
		player.lolita_motion.trigger_look_around()
	await _tick_motion(player, Vector3.ZERO, 0.0, 2.0)
	_place_cam(cam, player.global_position + Vector3(1.10, 1.26, -2.05), player.global_position + Vector3(0.0, 0.92, 0.0), 42.0)
	await _save_with_motion(player, "lolita_ingame_look", 0.0)

	print("LOLITA_CAPTURE_DONE")
	quit(0)


func _tick_motion(player: WalkerController, target_vel: Vector3, planar_spd: float, duration: float) -> void:
	var dt := 1.0 / 30.0
	var steps := maxi(1, int(round(duration / dt)))
	for _s in range(steps):
		player.velocity.x = target_vel.x
		player.velocity.z = target_vel.z
		if not player.is_on_floor():
			player.velocity.y -= player.gravity * dt
		else:
			player.velocity.y = -0.25
		player.move_and_slide()
		player.force_refresh_surface(false)
		if planar_spd > 0.2:
			player._gait_phase += (planar_spd * dt / maxf(0.2, player.stride_distance)) * PI
			var step_index := int(floor(player._gait_phase / PI))
			if step_index > player._last_step_index:
				player._last_step_index = step_index
				player._emit_footstep()
		if player.lolita_motion != null:
			player.lolita_motion.update_motion(dt, planar_spd, 0.0)
		await process_frame


func _place_cam(cam: Camera3D, pos: Vector3, target: Vector3, fov_deg: float) -> void:
	cam.fov = fov_deg
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)


func _ground_height(x: float, z: float) -> float:
	var space := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 6.0, z), Vector3(x, -3.0, z))
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return float((hit["position"] as Vector3).y)


func _save_with_motion(player: WalkerController, shot_name: String, hold_speed: float) -> void:
	for _i in range(18):
		if player.lolita_motion != null:
			player.lolita_motion.update_motion(1.0 / 60.0, hold_speed, 0.0)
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
