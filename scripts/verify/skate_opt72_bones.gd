extends SceneTree

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var motion: Node = player.motion
	var src: Skeleton3D = motion.get("_src_skel")
	print("SRC_ALL")
	if src != null:
		for i in src.get_bone_count():
			var parent := src.get_bone_parent(i)
			var pname := src.get_bone_name(parent) if parent >= 0 else "-"
			print("  ", i, " ", src.get_bone_name(i), " parent=", pname, " rest=", src.get_bone_rest(i).origin)
	var dst := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("WALK_POSE")
	_dump_dst(dst, "WALK")
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	print("GLIDE_POSE")
	_dump_dst(dst, "GLIDE")
	if motion != null:
		motion.debug_identity_retarget = true
	for _k in range(12):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	print("IDENTITY_POSE")
	_dump_dst(dst, "ID")
	print("BONES72_DONE")
	quit(0)


func _dump_dst(dst: Skeleton3D, tag: String) -> void:
	if dst == null:
		return
	for bone in ["hips", "spine", "chest", "thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r", "upper_arm_l", "lower_arm_l", "upper_arm_r"]:
		var i := dst.find_bone(bone)
		if i < 0:
			continue
		var q := dst.get_bone_pose_rotation(i)
		var rest := dst.get_bone_rest(i).basis.get_rotation_quaternion()
		var ang := q.angle_to(rest)
		print(tag, " ", bone, " pose=", q, " rest_ang_deg=", rad_to_deg(ang), " origin=", dst.get_bone_global_pose(i).origin)
