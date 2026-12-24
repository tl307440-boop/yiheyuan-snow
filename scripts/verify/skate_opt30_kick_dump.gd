extends SceneTree
## Dump Mixamo kickflip source vs rider bones.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(18):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	var src_player: AnimationPlayer = player.motion.get("_src_player")
	var src_skel: Skeleton3D = player.motion.get("_src_skel")
	print("SRC_CLIP ", src_player.current_animation if src_player else "", " MIXAMO ", player.motion.get("_mixamo_clip"))
	if src_player != null:
		print("SRC_ANIMS ", src_player.get_animation_list())
		if src_player.has_animation("SkateKickflip"):
			print("KICK_LEN ", src_player.get_animation("SkateKickflip").length)
	skate.call("_do_ollie")
	for _e in range(4):
		await physics_frame
		await process_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_dur", 1.15)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	for step in range(16):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity.y = maxf(player.velocity.y, 2.4)
		await physics_frame
		await process_frame
		var t := float(skate.get("_trick_t"))
		var foot := 0.0
		var hand := 0.0
		if skel != null:
			foot = (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y
			hand = skel.get_bone_global_pose(skel.find_bone("hand_l")).origin.y
		var src_foot := Vector3.ZERO
		var src_hand := Vector3.ZERO
		if src_skel != null:
			src_skel.force_update_all_bone_transforms()
			var fi := src_skel.find_bone("LeftFoot")
			var hi := src_skel.find_bone("LeftHand")
			if fi >= 0:
				src_foot = src_skel.get_bone_global_pose(fi).origin
			if hi >= 0:
				src_hand = src_skel.get_bone_global_pose(hi).origin
		print("KICK t=", t, " clip=", player.motion.get("_mixamo_clip"), " src=", src_player.current_animation if src_player else "", " foot=", foot, " hand=", hand, " src_foot=", src_foot, " src_hand=", src_hand)
	print("KICK_DUMP_DONE")
	quit(0)
