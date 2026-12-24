extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(8):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	for _j in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(20):
		await physics_frame
		await process_frame
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var motion = player.motion
	print("SRC_READY ", motion.get("_src_ready"), " CLIP ", motion.get("_mixamo_clip"))
	var src_skel: Skeleton3D = motion.get("_src_skel")
	if src_skel != null:
		for bone_name in ["Hips", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightHand", "LeftLeg", "LeftShin", "LeftFoot"]:
			var i := src_skel.find_bone(bone_name)
			var p: Vector3 = src_skel.get_bone_global_pose(i).origin
			print("SRC ", bone_name, " pose=", p, " conv=", Vector3(-p.x, p.y, p.z) * 0.01)
	for pair in [["upper_arm_l", "lower_arm_l"], ["lower_arm_l", "hand_l"], ["thigh_l", "shin_l"], ["shin_l", "foot_l"], ["spine", "chest"]]:
		var a: int = skel.find_bone(pair[0])
		var b: int = skel.find_bone(pair[1])
		var da: Vector3 = skel.get_bone_global_pose(a).origin
		var db: Vector3 = skel.get_bone_global_pose(b).origin
		print("DST ", pair[0], "->", pair[1], " dir=", (db - da).normalized(), " a=", da, " b=", db)
	print("ARM_POSE_L ", skel.get_bone_pose_rotation(skel.find_bone("upper_arm_l")))
	print("ARM_REST_L ", skel.get_bone_rest(skel.find_bone("upper_arm_l")))
	quit(0)
