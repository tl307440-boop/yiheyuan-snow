extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	await process_frame
	await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _i in range(8):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame

	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))
	print("MESH_AABB ", mi.get_aabb() if mi else AABB())
	print("MESH_GXF ", mi.global_transform if mi else Transform3D.IDENTITY)
	if mi != null and mi.mesh != null:
		var faces := mi.mesh.get_faces()
		var mn := Vector3(INF, INF, INF)
		var mx := Vector3(-INF, -INF, -INF)
		var step := maxi(1, faces.size() / 400)
		var i := 0
		while i < faces.size():
			var p: Vector3 = mi.global_transform * faces[i]
			mn = mn.min(p)
			mx = mx.max(p)
			i += step
		print("SKINNED_SAMPLE rest_mesh_faces=", faces.size(), " world_min=", mn, " world_max=", mx, " size=", mx - mn)

	for bone_name in ["hips", "spine", "chest", "neck", "head", "thigh_l", "shin_l", "foot_l", "thigh_r", "foot_r", "upper_arm_l", "lower_arm_l", "hand_l", "upper_arm_r", "hand_r", "train", "hem_l", "hem_r"]:
		var bi := skel.find_bone(bone_name)
		if bi < 0:
			print("MISSING ", bone_name)
			continue
		var local: Vector3 = skel.get_bone_global_pose(bi).origin
		var world: Vector3 = skel.global_transform * local
		print("BONE ", bone_name, " local=", local, " rel=", world - player.global_position)

	var src: Skeleton3D = player.motion.get("_src_skel")
	if src != null:
		src.force_update_all_bone_transforms()
		for bone_name in ["Hips", "Spine1", "Chest", "Head", "LeftLeg", "LeftFoot", "RightFoot", "LeftArm", "LeftHand"]:
			var si := src.find_bone(bone_name)
			var rest := src.get_bone_global_rest(si).origin
			var pose := src.get_bone_global_pose(si).origin
			print("SRC ", bone_name, " rest=", rest, " pose=", pose, " mapped=", Vector3(-pose.x, pose.y, pose.z) * 0.01)

	var mat := mi.get_surface_override_material(0) as ShaderMaterial
	if mat != null:
		print("CLEAR ", mat.get_shader_parameter("skate_clear"), " FOOT_L ", mat.get_shader_parameter("skate_foot_l"), " FOOT_R ", mat.get_shader_parameter("skate_foot_r"))

	player.motion.set("debug_skip_skate_bones", true)
	player.motion.set("debug_keep_tree", true)
	for _k in range(12):
		await physics_frame
		await process_frame
	print("AFTER_SKIP_BONES")
	for bone_name in ["hips", "head", "foot_l", "hand_l", "train"]:
		var bi := skel.find_bone(bone_name)
		var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
		print("BONE ", bone_name, " rel=", world - player.global_position)
	quit(0)
