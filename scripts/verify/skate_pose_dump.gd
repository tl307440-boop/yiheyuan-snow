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
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
	var animp := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animp != null and animp.has_animation("Idle"):
		var idle := animp.get_animation("Idle")
		print("IDLE_TRACKS ", idle.get_track_count(), " len=", idle.length)
		for t in mini(idle.get_track_count(), 12):
			print("IDLE_TRACK ", t, " type=", idle.track_get_type(t), " path=", idle.track_get_path(t))
	if animp != null and animp.has_animation("SkateIdle"):
		var skate_idle := animp.get_animation("SkateIdle")
		print("SKATEIDLE_TRACKS ", skate_idle.get_track_count(), " len=", skate_idle.length)
		for t in mini(skate_idle.get_track_count(), 8):
			print("SKATE_TRACK ", t, " type=", skate_idle.track_get_type(t), " path=", skate_idle.track_get_path(t), " keys=", skate_idle.track_get_key_count(t))
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(24):
		await physics_frame
		await process_frame
	print("MIXAMO_CLIP ", player.motion._mixamo_clip if player.motion else "")
	print("ANIM ", animp.current_animation if animp else "", " playing=", animp.is_playing() if animp else false)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone_name in ["hips", "spine", "thigh_l", "shin_l", "foot_l", "hem_l", "train", "locks", "upper_arm_l"]:
			var i := skel.find_bone(bone_name)
			print("POSE ", bone_name, " rot=", skel.get_bone_pose_rotation(i), " pos=", skel.get_bone_pose_position(i), " global=", skel.get_bone_global_pose(i).origin)
			print("REST ", bone_name, " rot=", skel.get_bone_rest(i).basis.get_rotation_quaternion(), " pos=", skel.get_bone_rest(i).origin)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		print("MI_AABB ", mi.get_aabb())
		print("MI_GLOBAL_AABB ", mi.global_transform * mi.get_aabb())
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT_ROT ", root.rotation, " pos=", root.position, " scale=", root.scale)
	print("DUMP_DONE")
	quit(0)
