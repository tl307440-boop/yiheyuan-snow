extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var i := skel.find_bone("upper_arm_l")
	var p := skel.get_bone_parent(i)
	print("INIT_POSE_R ", skel.get_bone_pose_rotation(i), " INIT_POSE ", skel.get_bone_pose(i))
	print("INIT_GLOBAL ", skel.get_bone_global_pose(i))
	skel.reset_bone_poses()
	skel.force_update_all_bone_transforms()
	print("RESET_POSE_R ", skel.get_bone_pose_rotation(i), " RESET_POSE ", skel.get_bone_pose(i))
	print("RESET_GLOBAL ", skel.get_bone_global_pose(i))
	var q := Quaternion(Vector3.RIGHT, 0.6)
	skel.set_bone_pose_rotation(i, q)
	skel.force_update_all_bone_transforms()
	print("SET_POSE_R ", skel.get_bone_pose_rotation(i), " SET_POSE ", skel.get_bone_pose(i))
	print("SET_GLOBAL ", skel.get_bone_global_pose(i))
	var parent_g := skel.get_bone_global_pose(p)
	var rest := skel.get_bone_rest(i)
	print("PRED parent*pose ", parent_g * skel.get_bone_pose(i))
	print("PRED parent*rest*pose ", parent_g * rest * skel.get_bone_pose(i))
	print("PRED parent*pose*rest ", parent_g * skel.get_bone_pose(i) * rest)

	# Spine has identity rest: compare
	var s := skel.find_bone("spine")
	skel.reset_bone_poses()
	skel.set_bone_pose_rotation(s, q)
	skel.force_update_all_bone_transforms()
	print("SPINE_REST ", skel.get_bone_rest(s))
	print("SPINE_GLOBAL ", skel.get_bone_global_pose(s))
	print("SPINE_PARENT ", skel.get_bone_global_pose(skel.get_bone_parent(s)))
	quit(0)
