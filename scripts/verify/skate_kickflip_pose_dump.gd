extends SceneTree

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	for _i in range(6):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(6):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(18):
		await physics_frame
		await process_frame
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	_dump(player, skel, "IDLE")
	skate.call("_do_ollie")
	await physics_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	for _t in range(10):
		await physics_frame
		await process_frame
	_dump(player, skel, "KICK")
	quit(0)


func _dump(player: WalkerController, skel: Skeleton3D, tag: String) -> void:
	print("==== ", tag, " clip=", player.motion.get("_mixamo_clip"), " src_ready=", player.motion.get("_src_ready"))
	for name in ["hips", "upper_arm_l", "lower_arm_l", "hand_l", "thigh_l", "shin_l", "foot_l"]:
		var i := skel.find_bone(name)
		if i >= 0:
			print(tag, " ", name, " pose=", skel.get_bone_global_pose(i).origin, " rot=", skel.get_bone_pose_rotation(i))
	var src: Skeleton3D = player.motion.get("_src_skel")
	if src != null:
		src.force_update_all_bone_transforms()
		for name in ["LeftArm", "LeftForeArm", "LeftHand", "LeftFoot"]:
			var i := src.find_bone(name)
			if i >= 0:
				print(tag, " SRC ", name, " ", src.get_bone_global_pose(i).origin)
