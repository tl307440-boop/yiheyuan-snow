extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	print("CLASS_METHODS")
	for m in ClassDB.class_get_method_list("SkeletonModifier3D", true):
		print("  ", m.get("name"))
	print("VIRTUALS")
	for m in ClassDB.class_get_method_list("SkeletonModifier3D", false):
		var n := String(m.get("name"))
		if n.begins_with("_"):
			print("  V ", n)
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(6):
		await process_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	for _j in range(10):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(20):
		await physics_frame
		await process_frame
	if player.motion != null:
		print("MIXAMO_CLIP ", player.motion._mixamo_clip)
		print("GENERATED ", player.motion._generated_skate_clips)
		print("TREE_ACTIVE ", player.motion.tree.active if player.motion.tree else false)
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		print("ANIM_PLAYING ", anim.is_playing(), " current=", anim.current_animation, " assigned=", anim.assigned_animation)
		print("HAS_SKATEIDLE ", anim.has_animation("SkateIdle"))
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("HIPS ", skel.get_bone_pose_position(skel.find_bone("hips")))
	print("THIGH ", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")))
	quit(0)
