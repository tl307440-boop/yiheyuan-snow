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
	var src_root: Node = player.motion.get("_src_root")
	var src_player: AnimationPlayer = player.motion.get("_src_player")
	var src_skel: Skeleton3D = player.motion.get("_src_skel")
	print("SRC_ROOT ", src_root.get_path() if src_root else "none")
	_print_players(src_root)
	print("ACTIVE ", src_player.active, " cb=", src_player.callback_mode_process, " root=", src_player.root_node, " anim=", src_player.current_animation, " LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin)

	player.motion.set("debug_skip_skate_bones", true)
	player.set_movement_enabled(false)
	src_player.play("SkateOllie")
	src_player.seek(0.40, true)
	src_player.advance(0.0)
	src_skel.force_update_all_bone_transforms()
	print("AFTER_MANUAL_OLLIE LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin, " anim=", src_player.current_animation, " pos=", src_player.current_animation_position)

	src_player.play("SkateIdle")
	src_player.advance(0.2)
	src_skel.force_update_all_bone_transforms()
	print("AFTER_MANUAL_IDLE LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin)

	src_player.play("SkateKickflip")
	src_player.seek(0.35, true)
	src_player.advance(0.0)
	src_skel.force_update_all_bone_transforms()
	print("AFTER_MANUAL_KICK LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin)
	quit(0)


func _print_players(n: Node) -> void:
	if n is AnimationPlayer:
		var ap := n as AnimationPlayer
		print("PLAYER ", ap.get_path(), " anim=", ap.current_animation, " playing=", ap.is_playing(), " active=", ap.active, " cb=", ap.callback_mode_process, " libs=", ap.get_animation_library_list())
	for c in n.get_children():
		_print_players(c)
