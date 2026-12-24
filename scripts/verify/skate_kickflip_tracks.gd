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
	print("ROOT ", src_player.root_node, " SKEL ", src_skel.get_path() if src_skel else "none")
	for clip_name in ["SkateIdle", "SkateKickflip"]:
		var clip := src_player.get_animation(clip_name)
		print("CLIP ", clip_name, " len=", clip.length, " tracks=", clip.get_track_count())
		for t in mini(clip.get_track_count(), 6):
			print("  T", t, " ", clip.track_get_path(t), " type=", clip.track_get_type(t), " keys=", clip.track_get_key_count(t))
		var bone_tracks := 0
		for t in clip.get_track_count():
			if String(clip.track_get_path(t)).contains("LeftFoot") or String(clip.track_get_path(t)).ends_with(":LeftFoot"):
				print("  FOOT_TRACK ", clip.track_get_path(t), " type=", clip.track_get_type(t))
				bone_tracks += 1
		print("  FOOT_TRACKS ", bone_tracks)
	src_player.play("SkateKickflip")
	src_player.seek(0.35, true)
	src_player.advance(0.0)
	src_skel.force_update_all_bone_transforms()
	print("MANUAL_SEEK LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin, " anim=", src_player.current_animation, " pos=", src_player.current_animation_position)
	src_player.play("SkateIdle")
	src_player.seek(0.30, true)
	src_player.advance(0.0)
	src_skel.force_update_all_bone_transforms()
	print("MANUAL_IDLE LFoot=", src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin)
	quit(0)
