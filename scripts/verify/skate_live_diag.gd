extends SceneTree
## Live facts: board visibility, robe, mixamo clip, kickflip pose, snow mask.

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		print("LOAD_FAIL ", err)
		quit(1)
		return
	for _i in range(8):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	if player == null:
		print("NO_PLAYER")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
		await process_frame
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _k in range(20):
		await physics_frame
		await process_frame

	print("==== SKATE LIVE ====")
	print("player=", player.global_position, " skating=", skate.is_skating() if skate else false)
	print("src_ready=", player.motion.get("_src_ready") if player.motion else null)
	print("mixamo_clip=", player.motion.get("_mixamo_clip") if player.motion else null)
	print("src_player=", player.motion.get("_src_player") != null if player.motion else false)
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null:
		print("mesh_global=", mesh.global_position, " mesh_aabb=", mesh.get_aabb())
		var sm := mesh.get_surface_override_material(0)
		if sm is ShaderMaterial:
			print("skate_clear=", (sm as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("skate_origin=", (sm as ShaderMaterial).get_shader_parameter("skate_origin"))
			print("skate_axis=", (sm as ShaderMaterial).get_shader_parameter("skate_axis"))
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("board=", board)
	if board != null:
		print("board_global=", board.global_position, " visible=", board.is_visible_in_tree())
		_dump_meshes(board)
	var mount := player.find_child("SkateboardMount", true, false) as Node3D
	if mount != null:
		print("mount_global=", mount.global_position, " rot=", mount.rotation_degrees, " vis=", mount.visible)
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	if root_n != null:
		print("char_root=", root_n.position, " rot=", root_n.rotation_degrees)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		print("bones=", skel.get_bone_count())
		for name in ["hips", "hem_l", "hem_r", "train", "foot_l", "foot_r", "thigh_l", "upper_arm_l"]:
			var i := skel.find_bone(name)
			if i >= 0:
				print(" bone ", name, " global=", skel.to_global(skel.get_bone_global_pose(i).origin), " pose_rot=", skel.get_bone_pose_rotation(i))
	if skate != null:
		print("snow_mask=", skate.snow_mask, " on_ice=", skate.on_ice)

	if skate != null and skate.owns_movement():
		skate.call("_do_ollie")
		await physics_frame
		await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _t in range(12):
			await physics_frame
			await process_frame
		print("==== KICKFLIP ====")
		print("mode=", skate.mode, " trick=", skate.get("_trick_name"), " t=", skate.get("_trick_t"))
		print("clip=", player.motion.get("_mixamo_clip") if player.motion else "")
		if board != null:
			var bmesh := player.find_child("BoardMesh", true, false) as Node3D
			if bmesh != null:
				print("board_rot=", bmesh.rotation_degrees)
		if skel != null:
			for name in ["hips", "thigh_l", "shin_l", "foot_l", "upper_arm_l", "hem_l", "train"]:
				var i := skel.find_bone(name)
				if i >= 0:
					print(" kf ", name, " pose_rot=", skel.get_bone_pose_rotation(i), " pos=", skel.get_bone_global_pose(i).origin)
		var src_skel: Skeleton3D = player.motion.get("_src_skel") if player.motion else null
		if src_skel != null:
			var fi := src_skel.find_bone("LeftFoot")
			if fi >= 0:
				print("src_LFoot=", src_skel.get_bone_global_pose(fi).origin)
	print("DIAG_DONE")
	quit(0)


func _dump_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		print(" MESH ", mi.name, " vis=", mi.visible, " tree=", mi.is_visible_in_tree(), " aabb=", mi.get_aabb(), " g=", mi.global_transform.origin, " layers=", mi.layers)
	for c in n.get_children():
		_dump_meshes(c)
