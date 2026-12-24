extends SceneTree
## A/B robe clearance, kickflip attachment, grind contact, snow mask.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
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
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 46.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(18):
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.95, 0.92, 2.15), player.global_position + Vector3(0.04, 0.48, 0.0))
	await _save("skate_opt32_diag_walk")

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		await physics_frame
		await process_frame

	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt32_diag_3p_game")
	await _cam_look(qa, player.global_position + Vector3(1.95, 0.92, 2.15), player.global_position + Vector3(0.04, 0.48, 0.0))
	await _save("skate_opt32_diag_skate_clear")

	if player._character_model != null:
		player._character_model.set_meta("debug_lock_clear", 0.0)
	for _c in range(12):
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.95, 0.92, 2.15), player.global_position + Vector3(0.04, 0.48, 0.0))
	await _save("skate_opt32_diag_skate_noclear")

	if player._character_model != null:
		player._character_model.set_meta("debug_lock_clear", 1.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _s in range(16):
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.95, 0.92, 2.15), player.global_position + Vector3(0.04, 0.48, 0.0))
	await _save("skate_opt32_diag_skate_idle_bones")
	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
	if player._character_model != null:
		player._character_model.remove_meta("debug_lock_clear")

	_dump_rider(player, skate, "IDLE")

	if skate != null and skate.owns_movement():
		player.set_movement_enabled(true)
		skate.call("_do_ollie")
		for _e in range(6):
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_dur", 1.15)
		for _f in range(34):
			await physics_frame
			await process_frame
		_dump_rider(player, skate, "KICK")
		player.set_movement_enabled(false)
		await _cam_look(qa, player.global_position + Vector3(2.15, 1.05, 1.65), player.global_position + Vector3(0.0, 0.62, 0.0))
		await _save("skate_opt32_diag_kickflip")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.global_position = Vector3(9.52, -0.580, -30.4)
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
			player.global_position = Vector3(9.52, -0.580, -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "GRIND")
	player.set_movement_enabled(false)
	await _cam_look(qa, Vector3(8.55, -0.52, -29.35), Vector3(9.52, -0.62, -30.55))
	await _save("skate_opt32_diag_grind")

	print("SKATE_OPT32_DIAG_DONE")
	quit(0)


func _dump_rider(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	var mount := player.get_node_or_null("SkateboardMount") as Node3D
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " PLAYER ", player.global_position, " MODE ", skate.mode if skate else -1)
	if root != null:
		print(tag, " ROOT pos=", root.global_position, " rot=", root.rotation_degrees)
	if mount != null:
		print(tag, " MOUNT ", mount.global_position, " rot=", mount.rotation_degrees)
	if board != null:
		print(tag, " BOARD ", board.global_position)
	if mesh != null and mesh.mesh != null:
		var aabb := mesh.global_transform * mesh.get_aabb()
		print(tag, " MESH_AABB ", aabb, " vis=", mesh.visible)
	if skel != null:
		for bone in ["hips", "head", "foot_l", "foot_r", "hem_l", "train"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				var w := skel.global_transform * skel.get_bone_global_pose(i).origin
				print(tag, " BONE ", bone, " ", w, " relY=", w.y - player.global_position.y)
	if mesh != null:
		var mat := mesh.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))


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
		if qa != null and shot != "skate_opt32_diag_3p_game":
			qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
