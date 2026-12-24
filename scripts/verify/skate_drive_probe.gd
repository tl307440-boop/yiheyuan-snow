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
	for _j in range(10):
		await physics_frame
		await process_frame
	var src_player: AnimationPlayer = player.motion.get("_src_player")
	var src_skel: Skeleton3D = player.motion.get("_src_skel")
	print("BEFORE LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin, " anim=", src_player.current_animation)

	player.set_movement_enabled(false)
	player.motion.call("_drive_source_clip", "SkateKickflip", 0.35, true, 0.016)
	print("AFTER_DRIVE_CALL LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin, " anim=", src_player.current_animation, " pos=", src_player.current_animation_position)

	src_player.play("SkateIdle")
	src_player.advance(0.2)
	src_skel.force_update_all_bone_transforms()
	print("RESET_IDLE LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin)

	src_player.play("SkateKickflip", 0.08)
	src_player.seek(0.35, true)
	src_player.advance(0.0)
	src_skel.force_update_all_bone_transforms()
	print("BLEND_SEEK LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin, " pos=", src_player.current_animation_position)

	src_player.play("SkateIdle")
	src_player.advance(0.2)
	src_player.play("SkateKickflip")
	src_player.seek(0.35, true)
	src_player.advance(0.0)
	src_skel.force_update_all_bone_transforms()
	print("NOBLEND_SEEK LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin)
	quit(0)
