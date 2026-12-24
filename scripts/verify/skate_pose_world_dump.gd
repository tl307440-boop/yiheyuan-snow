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
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	for _i in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	print("CLIP ", anim.current_animation if anim else "none", " MIXAMO ", player.motion.get("_mixamo_clip"))
	print("PLAYER ", player.global_position, " ROOT ", (player.get_node("CharacterRoot") as Node3D).position)
	for bone_name in ["hips", "spine", "chest", "neck", "head", "thigh_l", "shin_l", "foot_l", "thigh_r", "foot_r", "upper_arm_l", "hand_l"]:
		var i := skel.find_bone(bone_name)
		var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(i).origin
		print("BONE ", bone_name, " local=", skel.get_bone_global_pose(i).origin, " world=", world, " rel_y=", world.y - player.global_position.y)
	var clip := anim.get_animation("SkateIdle")
	print("IDLE_TRACKS ", clip.get_track_count() if clip else -1, " len=", clip.length if clip else -1)
	if clip != null:
		for t in clip.get_track_count():
			if String(clip.track_get_path(t)).ends_with(":hips") and clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				print("HIPS_ROT0 ", clip.track_get_key_value(t, 0), " live=", skel.get_bone_pose_rotation(skel.find_bone("hips")))
			if String(clip.track_get_path(t)).ends_with(":spine") and clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				print("SPINE_ROT0 ", clip.track_get_key_value(t, 0), " live=", skel.get_bone_pose_rotation(skel.find_bone("spine")))
	if clip != null:
		for t in mini(clip.get_track_count(), 12):
			print("IDLE_T ", t, " ", clip.track_get_path(t), " type=", clip.track_get_type(t), " keys=", clip.track_get_key_count(t))
	quit(0)
