extends SceneTree
## Compare walk Idle vs skate Idle-skip from the same cameras. Dump cloth bones.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(16):
		await physics_frame
		await process_frame

	var cam := Camera3D.new()
	cam.fov = 36.0
	main.add_child(cam)
	cam.current = true
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	_dump_mesh(mesh)
	_dump_pose("WALK", player, rig, skate)
	await _shot(cam, player, out_dir, "skate_opt89_walk_iso", Vector3(-2.15, 1.18, -2.25))
	await _shot(cam, player, out_dir, "skate_opt89_walk_front", Vector3(0.15, 1.12, -2.55))

	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_dump_pose("SKATE_LIVE", player, rig, skate)
	await _shot(cam, player, out_dir, "skate_opt89_skate_live", Vector3(-2.15, 1.18, -2.25))

	player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _k in range(16):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_dump_pose("SKATE_SKIP", player, rig, skate)
	await _shot(cam, player, out_dir, "skate_opt89_skate_skip", Vector3(-2.15, 1.18, -2.25))
	await _shot(cam, player, out_dir, "skate_opt89_skate_skip_front", Vector3(0.15, 1.12, -2.55))

	if mesh != null:
		for s in mesh.get_surface_count():
			var ov := mesh.get_surface_override_material(s)
			mesh.set_surface_override_material(s, null)
			if ov != null:
				mesh.set_meta("saved_mat_%d" % s, ov)
	for _m in range(6):
		await process_frame
	await _shot(cam, player, out_dir, "skate_opt89_skate_skip_noshader", Vector3(-2.15, 1.18, -2.25))
	print("skate_opt89_ROBE_DIAG_DONE")
	quit(0)


func _dump_mesh(mesh: MeshInstance3D) -> void:
	if mesh == null or mesh.mesh == null:
		print("MESH_MISSING")
		return
	print("SURFACES ", mesh.mesh.get_surface_count(), " skin=", mesh.skin != null)
	for s in mesh.mesh.get_surface_count():
		var arrays: Array = mesh.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var custom = arrays[Mesh.ARRAY_CUSTOM0]
		print("SURF ", s, " verts=", verts.size(), " bones=", bones != null, " weights=", weights != null, " custom0=", custom != null)
		if verts.is_empty():
			continue
		var ymin := 999.0
		var ymax := -999.0
		for v in verts:
			ymin = minf(ymin, v.y)
			ymax = maxf(ymax, v.y)
		print("  y=", ymin, "..", ymax)


func _dump_pose(tag: String, player: WalkerController, rig: Skeleton3D, skate: SkateStateModule) -> void:
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	print("POSE ", tag, " skate=", skate.is_skating() if skate.has_method("is_skating") else skate.mode, " root_yaw=", root_n.rotation.y if root_n else 0.0, " root_y=", root_n.position.y if root_n else 0.0)
	if player.motion != null and player.motion.tree != null:
		print("  tree_active=", player.motion.tree.active, " blend=", player.motion.tree.get("parameters/blend_position"))
	if rig == null:
		return
	for bone in ["hips", "spine", "thigh_l", "foot_l", "hem_l", "hem_r", "train", "silk_l", "silk_r", "ribbon_l", "ribbon_r"]:
		var i := rig.find_bone(bone)
		if i < 0:
			print("  missing ", bone)
			continue
		var pose := rig.get_bone_pose(i)
		var glob := rig.get_bone_global_pose(i)
		print("  ", bone, " pose_r=", pose.basis.get_euler(), " pose_p=", pose.origin, " glob_p=", glob.origin)


func _shot(cam: Camera3D, player: Node3D, out_dir: String, shot: String, offset: Vector3) -> void:
	var origin := player.global_position
	cam.global_position = origin + offset
	cam.look_at(origin + Vector3(0.0, 0.55, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
