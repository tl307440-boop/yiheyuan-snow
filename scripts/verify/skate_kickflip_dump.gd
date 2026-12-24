extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/animations/mixamo/skate_kickflip.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var src := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	print("KICK_CLIPS ", anim.get_animation_list() if anim else [])
	if anim != null:
		anim.play(anim.get_animation_list()[0])
		for t in [0.0, 0.25, 0.50, 0.75]:
			anim.seek(t * anim.get_animation(anim.current_animation).length, true)
			anim.advance(0.0)
			src.force_update_all_bone_transforms()
			print("SRC_T ", t, " LFoot=", src.get_bone_global_pose(src.find_bone("LeftFoot")).origin, " LHand=", src.get_bone_global_pose(src.find_bone("LeftHand")).origin, " Hips=", src.get_bone_global_pose(src.find_bone("Hips")).origin)

	var idle_packed := load("res://assets/animations/mixamo/skate_idle.glb") as PackedScene
	var idle_inst := idle_packed.instantiate()
	root.add_child(idle_inst)
	var idle_src := idle_inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var idle_anim := idle_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	idle_anim.play(idle_anim.get_animation_list()[0])
	idle_anim.seek(0.3, true)
	idle_anim.advance(0.0)
	idle_src.force_update_all_bone_transforms()
	print("IDLE LFoot=", idle_src.get_bone_global_pose(idle_src.find_bone("LeftFoot")).origin)

	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	await process_frame
	await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _i in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(16):
		await physics_frame
		await process_frame
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var src_player: AnimationPlayer = player.motion.get("_src_player")
	var src_skel: Skeleton3D = player.motion.get("_src_skel")
	print("IDLE_RUNTIME clip=", player.motion.get("_mixamo_clip"), " src_anim=", src_player.current_animation if src_player else "", " src_playing=", src_player.is_playing() if src_player else false)
	if src_skel != null:
		print("IDLE_RUNTIME src_anims=", src_player.get_animation_list())
		print("IDLE_RUNTIME LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin, " dst_foot=", skel.get_bone_global_pose(skel.find_bone("foot_l")).origin)

	skate.call("_do_ollie")
	await physics_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	for _k in range(12):
		await physics_frame
		await process_frame
	print("KICK_RUNTIME clip=", player.motion.get("_mixamo_clip"), " src_anim=", src_player.current_animation if src_player else "", " trick=", skate.get("_trick_name"), " t=", skate.get("_trick_t"), " mode=", skate.mode)
	if src_skel != null:
		src_skel.force_update_all_bone_transforms()
		print("KICK_RUNTIME LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin, " LHand=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftHand")).origin, " dst_foot=", skel.get_bone_global_pose(skel.find_bone("foot_l")).origin, " dst_hand=", skel.get_bone_global_pose(skel.find_bone("hand_l")).origin)
	quit(0)
