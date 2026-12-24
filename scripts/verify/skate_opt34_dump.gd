extends SceneTree
## Dump Mixamo clip motion, skate pose, grind contact, cloth shader params.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(14):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame

	var src_skel: Skeleton3D = player.motion.get("_src_skel") if player.motion else null
	var src_player: AnimationPlayer = player.motion.get("_src_player") if player.motion else null
	print("SRC_READY ", player.motion.get("_src_ready") if player.motion else false)
	print("MIXAMO_CLIP ", player.motion.get("_mixamo_clip") if player.motion else "")
	if src_skel != null:
		print("SRC_BONES ", src_skel.get_bone_count())
		for i in mini(src_skel.get_bone_count(), 24):
			print("SRC_BONE ", i, " ", src_skel.get_bone_name(i))
	if src_player != null:
		for clip in src_player.get_animation_list():
			print("SRC_ANIM ", clip, " len=", src_player.get_animation(clip).length, " tracks=", src_player.get_animation(clip).get_track_count())
		if src_player.has_animation("SkateKickflip"):
			src_player.play("SkateKickflip")
			for u in [0.0, 0.25, 0.5, 0.75, 1.0]:
				var clip := src_player.get_animation("SkateKickflip")
				src_player.seek(u * clip.length, true)
				src_player.advance(0.0)
				src_skel.force_update_all_bone_transforms()
				var lf := src_skel.find_bone("LeftFoot")
				var hips := src_skel.find_bone("Hips")
				var la := src_skel.find_bone("LeftArm")
				print("KICK_SRC u=", u, " hipsY=", src_skel.get_bone_global_pose(hips).origin.y if hips >= 0 else -1.0, " footY=", src_skel.get_bone_global_pose(lf).origin.y if lf >= 0 else -1.0, " arm=", src_skel.get_bone_global_pose(la).basis.get_euler() if la >= 0 else Vector3.ZERO)
		if src_player.has_animation("SkateIdle"):
			src_player.play("SkateIdle")
			src_player.seek(0.2, true)
			src_player.advance(0.0)
			src_skel.force_update_all_bone_transforms()
			var hips2 := src_skel.find_bone("Hips")
			var lf2 := src_skel.find_bone("LeftFoot")
			var rf2 := src_skel.find_bone("RightFoot")
			print("IDLE_SRC hips=", src_skel.get_bone_global_pose(hips2).origin, " lf=", src_skel.get_bone_global_pose(lf2).origin, " rf=", src_skel.get_bone_global_pose(rf2).origin)

	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		print("DST_HIPS_POSE_Y ", skel.get_bone_pose_position(skel.find_bone("hips")).y)
		print("DST_HEAD_Y ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head")).origin).y - player.global_position.y)
		print("DST_FOOT_L ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y)
		print("DST_HAND_L ", skel.get_bone_global_pose(skel.find_bone("hand_l")).origin)
		print("DST_THIGH_L ", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")))

	if skate != null:
		skate.call("_do_ollie")
		await physics_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _k in range(12):
			await physics_frame
			await process_frame
		print("KICK_CLIP ", player.motion.get("_mixamo_clip"))
		print("KICK_DST_FOOT_L ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y)
		print("KICK_DST_THIGH ", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")))
		print("KICK_MODE ", skate.mode, " t=", skate.get("_trick_t"))

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		var aabb := AABB()
		var first := true
		var stack: Array[Node] = [board]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				var mi := n as MeshInstance3D
				var a := mi.global_transform * mi.mesh.get_aabb()
				if first:
					aabb = a
					first = false
				else:
					aabb = aabb.merge(a)
			for c in n.get_children():
				stack.append(c)
		print("BOARD_AABB ", aabb, " bottom=", aabb.position.y, " playerY=", player.global_position.y)

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		print("CLOTH_AABB ", mi.mesh.get_aabb())
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))

	print("DUMP_DONE")
	quit(0)
