extends SceneTree
## Dump Mixamo kickflip foot lift vs performer bones.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(12):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(18):
		await physics_frame
		await process_frame
	var motion = player.motion
	var src_skel: Skeleton3D = motion.get("_src_skel")
	var src_player: AnimationPlayer = motion.get("_src_player")
	print("SRC_READY ", motion.get("_src_ready"), " CLIP ", motion.get("_mixamo_clip"))
	if src_player != null:
		print("SRC_ANIMS ", src_player.get_animation_list())
		print("SRC_CURRENT ", src_player.current_animation, " LEN ", src_player.get_animation("SkateKickflip").length if src_player.has_animation("SkateKickflip") else -1.0)
	if src_skel != null:
		var names: PackedStringArray = PackedStringArray()
		for i in src_skel.get_bone_count():
			names.append(src_skel.get_bone_name(i))
		print("SRC_BONES ", names)
		var idle_map: Dictionary = motion.get("_src_idle_origin")
		print("IDLE_LEFTFOOT ", idle_map.get("LeftFoot", Vector3.INF))
		print("IDLE_HIPS ", idle_map.get("Hips", Vector3.INF))
	skate.call("_do_ollie")
	await physics_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_dur", 0.56)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	for step in range(12):
		player.global_position.x = 5.0
		player.global_position.z = -74.5
		player.global_position.y = maxf(player.global_position.y, -0.70)
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		await physics_frame
		await process_frame
		var src_foot := Vector3.ZERO
		if src_skel != null:
			var fi := src_skel.find_bone("LeftFoot")
			if fi >= 0:
				src_foot = src_skel.get_bone_global_pose(fi).origin
		var dst_foot := 0.0
		if skel != null:
			dst_foot = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y
		print("KICK step=", step, " t=", skate.get("_trick_t"), " src=", src_foot, " dst_y=", dst_foot, " clip=", motion.get("_mixamo_clip"))
	print("KICK_DUMP_DONE")
	quit(0)
