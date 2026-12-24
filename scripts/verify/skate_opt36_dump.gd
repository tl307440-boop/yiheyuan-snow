extends SceneTree
## Dump Mixamo source clips, retarget deltas, and ice/snow query at capture cameras.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_mixamo_files()
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame
	var motion = player.motion
	print("CLIP ", motion.get("_mixamo_clip") if motion else "", " SRC ", motion.get("_src_ready") if motion else false)
	print("SRC_PLAYER ", motion.get("_src_player") != null if motion else false)
	var src_player: AnimationPlayer = motion.get("_src_player") as AnimationPlayer if motion else null
	if src_player != null:
		print("SRC_ANIMS ", src_player.get_animation_list())
		print("SRC_CUR ", src_player.current_animation, " t=", src_player.current_animation_position)
	var src_skel: Skeleton3D = motion.get("_src_skel") as Skeleton3D if motion else null
	if src_skel != null:
		print("SRC_BONES ", src_skel.get_bone_count())
		var names: PackedStringArray = PackedStringArray()
		for i in mini(src_skel.get_bone_count(), 40):
			names.append(src_skel.get_bone_name(i))
		print("SRC_BONE_NAMES ", names)
		var hips := src_skel.find_bone("Hips")
		if hips < 0:
			hips = src_skel.find_bone("mixamorig:Hips")
		if hips >= 0:
			print("SRC_HIPS ", src_skel.get_bone_name(hips), " rest=", src_skel.get_bone_global_rest(hips).origin, " pose=", src_skel.get_bone_global_pose(hips).origin)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null and motion != null and motion.has_method("_cache_retarget_refs"):
		print("DST_BONES ", skel.get_bone_count())
		var dst_names: PackedStringArray = PackedStringArray()
		for i in mini(skel.get_bone_count(), 40):
			dst_names.append(skel.get_bone_name(i))
		print("DST_BONE_NAMES ", dst_names)
		print("HEAD_Y ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head")).origin).y - player.global_position.y)
		print("HAND_L_Y ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("hand_l")).origin).y - player.global_position.y)
		print("FOOT_L_Y ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y)
		print("HIPS_POSE ", skel.get_bone_pose_position(skel.find_bone("hips")))
		print("SPINE_Q ", skel.get_bone_pose_rotation(skel.find_bone("spine")))
		print("UPPER_ARM_L_Q ", skel.get_bone_pose_rotation(skel.find_bone("upper_arm_l")))
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		print("MESH_AABB ", mi.get_aabb(), " VIS ", mi.visible, " SCALE ", mi.global_transform.basis.get_scale())
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))
			print("FOOT_L ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_l"))
	print("SNOW 5,-74 ", IceSurfaceQuery.snow_mask_at(5.0, -74.2))
	print("SNOW 5,-78 ", IceSurfaceQuery.snow_mask_at(5.1, -78.6))
	print("SNOW 8.55,-18.9 ", IceSurfaceQuery.snow_mask_at(8.55, -18.9))
	print("SNOW 8.15,-20.6 ", IceSurfaceQuery.snow_mask_at(8.15, -20.6))
	print("SNOW 9.52,-30.4 ", IceSurfaceQuery.snow_mask_at(9.52, -30.4))
	print("DUMP_DONE")
	quit(0)


func _dump_mixamo_files() -> void:
	for path in [
		"res://assets/animations/mixamo/skate_idle.glb",
		"res://assets/animations/mixamo/skate_kickflip.glb",
	]:
		var packed := load(path) as PackedScene
		if packed == null:
			print("MIXAMO_LOAD_FAIL ", path)
			continue
		var inst := packed.instantiate()
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var sk := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		print("MIXAMO ", path, " anims=", ap.get_animation_list() if ap else [], " bones=", sk.get_bone_count() if sk else -1, " meshes=", meshes.size())
		if sk != null:
			var names: PackedStringArray = PackedStringArray()
			for i in mini(sk.get_bone_count(), 24):
				names.append(sk.get_bone_name(i))
			print("  BONES ", names)
			var hips := sk.find_bone("Hips")
			if hips < 0:
				hips = sk.find_bone("mixamorig_Hips")
			if hips < 0:
				hips = sk.find_bone("mixamorig:Hips")
			if hips >= 0:
				print("  HIPS_REST ", sk.get_bone_global_rest(hips).origin)
		if ap != null and ap.get_animation_list().size() > 0:
			var anim := ap.get_animation(ap.get_animation_list()[0])
			print("  CLIP ", ap.get_animation_list()[0], " len=", anim.length, " tracks=", anim.get_track_count())
			if anim.get_track_count() > 0:
				print("  TRACK0 ", anim.track_get_path(0), " type=", anim.track_get_type(0))
		inst.free()
