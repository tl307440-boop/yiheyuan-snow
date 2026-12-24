extends SceneTree
## Forward+ acceptance shots after intact robe lift, Mixamo tricks, stone grind, ice/snow split.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
		(flock as Node3D).visible = true
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(18):
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(-1.55, 1.05, -1.72), player.global_position + Vector3(0.0, 0.92, 0.0))
	await _save("skate_opt46_walk")

	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame

	if player.get_camera() != null:
		player.get_camera().current = true
	var view_cam := player.get_viewport().get_camera_3d()
	print("GAME_CAM ", view_cam.global_position if view_cam else Vector3.ZERO, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "")
	await _save("skate_opt46_3p_game")

	player.set_movement_enabled(false)
	if player.get_camera() != null:
		player.get_camera().current = false
	await _cam_look(qa, player.global_position + Vector3(1.95, 1.18, 2.15), player.global_position + Vector3(0.04, 0.62, 0.0))
	await _save("skate_opt46_3p")
	await _cam_look(qa, player.global_position + Vector3(-1.82, 1.12, -1.98), player.global_position + Vector3(0.04, 0.64, 0.0))
	await _save("skate_opt46_3p_front")
	await _cam_look(qa, player.global_position + Vector3(0.18, 2.05, 0.42), player.global_position + Vector3(0.02, 0.10, 0.0))
	await _save("skate_opt46_lookdown")

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD_GLB ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	print("CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	print("WALKER_VISIBLE ", (player.find_child("WinterWalker", true, false) as MeshInstance3D).visible if player.find_child("WinterWalker", true, false) else false)
	print("PLAY_ICE ", main.find_child("PlayIceDetail", true, false) != null)
	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	if lake != null and lake.get_active_material(0) is ShaderMaterial:
		print("PLAY_HOLE ", (lake.get_active_material(0) as ShaderMaterial).get_shader_parameter("play_hole"))
		print("ICE_SCALE ", (lake.get_active_material(0) as ShaderMaterial).get_shader_parameter("ice_scale"))
		print("DEEP_ICE ", (lake.get_active_material(0) as ShaderMaterial).get_shader_parameter("deep_ice_color"))
		print("SNOW_COVERAGE ", (lake.get_active_material(0) as ShaderMaterial).get_shader_parameter("snow_coverage"))
	var play_ice := main.find_child("PlayIceDetail", true, false) as MeshInstance3D
	if play_ice != null and play_ice.material_override is ShaderMaterial:
		print("PLAY_SNOW_COVERAGE ", (play_ice.material_override as ShaderMaterial).get_shader_parameter("snow_coverage"))
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		print("MESH_AABB ", mi.get_aabb())
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("SKATE_BODY ", (mat as ShaderMaterial).get_shader_parameter("skate_body"))

	await _cam_look(qa, player.global_position + Vector3(1.28, 0.72, 1.32), player.global_position + Vector3(0.04, 0.38, 0.0))
	await _save("skate_opt46_rider_close")

	if skate != null and skate.owns_movement():
		player.set_movement_enabled(true)
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(6):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_dur", 0.56)
		var hold_y := player.global_position.y
		for _f in range(14):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			player.global_position.y = maxf(player.global_position.y, hold_y + 0.42)
			player.velocity.y = maxf(player.velocity.y, 1.6)
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			await physics_frame
			await process_frame
		print("KICKFLIP clip=", player.motion.get("_mixamo_clip") if player.motion else "", " t=", skate.get("_trick_t"), " mode=", skate.mode)
		var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel != null:
			print("KICK_FOOT_L ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y)
			print("KICK_HAND_L ", skel.get_bone_global_pose(skel.find_bone("hand_l")).origin.y)
			print("KICK_HIPS ", skel.get_bone_global_pose(skel.find_bone("hips")).origin.y)
			print("KICK_HEAD ", skel.get_bone_global_pose(skel.find_bone("head")).origin.y)
		player.set_movement_enabled(false)
		await _cam_look(qa, player.global_position + Vector3(2.05, 1.05, 1.15), player.global_position + Vector3(0.0, 0.48, 0.0))
		await _save("skate_opt46_kickflip")
		await _cam_look(qa, player.global_position + Vector3(-1.88, 1.08, -1.32), player.global_position + Vector3(0.0, 0.50, 0.0))
		await _save("skate_opt46_kickflip_front")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = true
	player.global_position = Vector3(9.52, -0.648, -30.4)
	player.velocity = Vector3(0.0, 0.0, -3.4)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		if not skate.owns_movement():
			skate.try_mount()
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.630)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(18):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, -0.648, -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	player.set_movement_enabled(false)
	print("GRIND_BOARD ", player.find_child("StreetSkateboard", true, false).global_position if player.find_child("StreetSkateboard", true, false) else Vector3.ZERO)
	print("SNOW ice ", IceSurface.snow_mask_at(5.0, -76.0), " shore ", IceSurface.snow_mask_at(8.55, -18.9), " split ", IceSurface.snow_mask_at(6.4, -22.4), " open ", IceSurface.snow_mask_at(-8.0, -90.0))
	await _cam_look(qa, Vector3(7.55, -0.28, -29.05), Vector3(9.52, -0.58, -30.55))
	await _save("skate_opt46_grind_close")
	await _cam_look(qa, Vector3(8.35, -0.08, -29.85), Vector3(9.52, -0.62, -30.85))
	await _save("skate_opt46_grind_crest")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = false

	await _cam_look(qa, Vector3(8.05, -0.38, -31.55), Vector3(9.52, -0.68, -30.85))
	await _save("skate_opt46_grind_stone")
	await _cam_look(qa, Vector3(3.55, -0.32, -75.1), Vector3(5.15, -1.18, -76.8))
	await _save("skate_opt46_bare_ice")
	await _cam_look(qa, Vector3(6.35, -0.28, -22.8), Vector3(8.52, -1.00, -22.8))
	await _save("skate_opt46_shore_snow")
	await _cam_look(qa, Vector3(5.15, -0.22, -24.6), Vector3(8.40, -1.05, -21.6))
	await _save("skate_opt46_zone_split")
	await _cam_look(qa, Vector3(1.8, -0.22, -78.4), Vector3(5.2, -1.16, -82.6))
	await _save("skate_opt46_open_zone")

	if flock != null:
		(flock as Node3D).visible = true
	player.visible = true
	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	await _cam_look(qa, bird + Vector3(0.48, 0.20, 0.42), bird + Vector3(0.0, 0.10, 0.0))
	await _save("skate_opt46_pigeon")

	print("SKATE_OPT46_AFTER_DONE")
	quit(0)


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(12):
		cam.current = true
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	var qa := current_scene.get_node_or_null("SkateQaCam") as Camera3D if current_scene != null else null
	for _i in range(10):
		if qa != null and shot != "skate_opt46_3p_game":
			qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
