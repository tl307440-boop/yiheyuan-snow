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
	player.set_movement_enabled(true)
	for _j in range(6):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(16):
		await physics_frame
		await process_frame
	var src_skel: Skeleton3D = player.motion.get("_src_skel")
	var src_player: AnimationPlayer = player.motion.get("_src_player")
	print("src_bones=", src_skel.get_bone_count() if src_skel else -1)
	if src_skel != null:
		for i in src_skel.get_bone_count():
			print(" SRC ", src_skel.get_bone_name(i))
	print("src_anims=", src_player.get_animation_list() if src_player else [])
	_pose_dump(src_skel, "IDLE")
	skate.call("_do_ollie")
	await physics_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	for _t in range(14):
		await physics_frame
		await process_frame
	print("clip=", src_player.current_animation, " pos=", src_player.current_animation_position)
	_pose_dump(src_skel, "KICK")
	quit(0)


func _pose_dump(skel: Skeleton3D, tag: String) -> void:
	if skel == null:
		return
	skel.force_update_all_bone_transforms()
	for name in ["Hips", "LeftArm", "LeftForeArm", "LeftHand", "LeftLeg", "LeftShin", "LeftFoot", "RightFoot"]:
		var i := skel.find_bone(name)
		if i >= 0:
			print(tag, " ", name, " ", skel.get_bone_global_pose(i).origin)
