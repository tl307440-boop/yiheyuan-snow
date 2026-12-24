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
	player.set_movement_enabled(true)
	for _i in range(6):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(12):
		await physics_frame
		await process_frame
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	_bones(skel, "IDLE")
	skate.call("_do_ollie")
	await physics_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	for _k in range(12):
		await physics_frame
		await process_frame
	_bones(skel, "KICK")
	var src: Skeleton3D = player.motion.get("_src_skel")
	print("SRC LFoot=", src.get_bone_global_pose(src.find_bone("LeftFoot")).origin, " RFoot=", src.get_bone_global_pose(src.find_bone("RightFoot")).origin, " LHand=", src.get_bone_global_pose(src.find_bone("LeftHand")).origin)
	quit(0)


func _bones(skel: Skeleton3D, tag: String) -> void:
	for bone_name in ["hips", "head", "foot_l", "foot_r", "hand_l", "hand_r", "shin_l", "thigh_l"]:
		var i := skel.find_bone(bone_name)
		print(tag, " ", bone_name, " ", skel.get_bone_global_pose(i).origin)
