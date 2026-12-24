extends SceneTree
## Forward+ acceptance shots after robe drape, Mixamo tricks, grind contact, ice/snow split.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(18):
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
	qa.fov = 46.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(12):
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.55, 0.85, 2.15), player.global_position + Vector3(0.0, 0.85, 0.0))
	await _save("skate_opt37_after_walk")

	player.set_movement_enabled(true)
	if player.has_method("set_look_angles"):
		player.call("set_look_angles", player.rotation.y, deg_to_rad(-32.0))
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(30):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame

	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt37_after_3p_game")

	player.set_movement_enabled(false)
	if player.get_camera() != null:
		player.get_camera().current = false
	await _cam_look(qa, player.global_position + Vector3(1.85, 0.72, 2.05), player.global_position + Vector3(0.04, 0.28, 0.0))
	await _save("skate_opt37_after_3p")

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD_GLB ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	print("CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	print("TREE ", player.motion.tree.active if player.motion and player.motion.tree else -1)
	print("MODE ", skate.mode if skate else -1)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		print("HIPS_POSE_Y ", skel.get_bone_pose_position(skel.find_bone("hips")).y)
		print("HEAD_Y ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head")).origin).y - player.global_position.y)
		print("FOOT_Y ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y)
		print("HEM_Y ", skel.get_bone_pose_position(skel.find_bone("hem_l")).y)
	var board_origin := player.global_position + Vector3(0.0, 0.09, 0.0)
	if skate != null and skate.has_method("get_board_visual_origin"):
		board_origin = skate.call("get_board_visual_origin")
	print("BOARD_ORIGIN ", board_origin, " PLAYER ", player.global_position)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))

	await _cam_look(qa, player.global_position + Vector3(1.42, 0.48, 1.28), player.global_position + Vector3(0.04, 0.16, 0.0))
	await _save("skate_opt37_after_rider_close")
	_set_rider_visible(player, false)
	await _cam_look(qa, board_origin + Vector3(0.55, 0.22, 0.72), board_origin + Vector3(0.0, -0.02, 0.0))
	await _save("skate_opt37_after_board_side")
	await _cam_look(qa, board_origin + Vector3(0.18, 0.28, 0.22), board_origin + Vector3(0.0, 0.02, 0.0))
	await _save("skate_opt37_after_board_close")
	_set_rider_visible(player, true)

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
		for _f in range(9):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			player.global_position.y = maxf(player.global_position.y, hold_y + 0.42)
			player.velocity.y = maxf(player.velocity.y, 1.6)
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			await physics_frame
			await process_frame
		print("KICKFLIP clip=", player.motion.get("_mixamo_clip") if player.motion else "", " t=", skate.get("_trick_t"), " mode=", skate.mode)
		if skel != null:
			print("KICK_FOOT_L ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y)
			print("KICK_HAND_L ", skel.get_bone_global_pose(skel.find_bone("hand_l")).origin.y)
			print("KICK_THIGH ", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")))
		player.set_movement_enabled(false)
		await _cam_look(qa, player.global_position + Vector3(2.05, 0.82, 1.55), player.global_position + Vector3(0.0, 0.32, 0.0))
		await _save("skate_opt37_after_kickflip")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = true
	player.global_position = Vector3(9.52, -0.676, -30.4)
	player.velocity = Vector3(0.0, 0.0, -3.4)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		if not skate.owns_movement():
			skate.try_mount()
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.658)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(18):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, -0.676, -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	player.set_movement_enabled(false)
	var grind_board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("GRIND_BOARD ", grind_board.global_position if grind_board else Vector3.ZERO, " PLAYER ", player.global_position)
	print("SNOW ice ", IceSurfaceQuery.snow_mask_at(5.0, -76.0), " shore ", IceSurfaceQuery.snow_mask_at(8.55, -18.9), " split ", IceSurfaceQuery.snow_mask_at(8.15, -20.6), " wall ", IceSurfaceQuery.snow_mask_at(10.4, -24.0))
	await _cam_look(qa, Vector3(8.42, -0.52, -29.55), Vector3(9.52, -0.64, -30.45))
	await _save("skate_opt37_after_grind_close")
	await _cam_look(qa, Vector3(8.72, -0.22, -28.85), Vector3(9.52, -0.62, -31.05))
	await _save("skate_opt37_after_grind_crest")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = false

	await _cam_look(qa, Vector3(9.18, -0.42, -29.55), Vector3(9.52, -0.66, -30.95))
	await _save("skate_opt37_after_grind_stone")
	await _cam_look(qa, Vector3(3.4, -0.52, -75.2), Vector3(5.1, -1.18, -78.6))
	await _save("skate_opt37_after_bare_ice")
	await _cam_look(qa, Vector3(5.85, -0.42, -21.8), Vector3(8.55, -1.14, -18.9))
	await _save("skate_opt37_after_shore_snow")
	await _cam_look(qa, Vector3(4.35, -0.32, -26.4), Vector3(8.15, -1.14, -20.6))
	await _save("skate_opt37_after_zone_split")

	if flock != null:
		(flock as Node3D).visible = true
	player.visible = true
	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	print("BIRD ", bird)
	await _cam_look(qa, bird + Vector3(0.48, 0.20, 0.42), bird + Vector3(0.0, 0.10, 0.0))
	await _save("skate_opt37_after_pigeon")

	print("SKATE_OPT37_AFTER_DONE")
	quit(0)


func _set_rider_visible(player: Node, vis: bool) -> void:
	for mesh_name in ["WinterWalker", "WinterWalkerSkate"]:
		var mesh := player.find_child(mesh_name, true, false) as MeshInstance3D
		if mesh != null:
			mesh.visible = vis
	var model := player.find_child("winter_performer", true, false)
	if model is Node3D:
		(model as Node3D).visible = vis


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
		if qa != null and shot != "skate_opt37_after_3p_game":
			qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
