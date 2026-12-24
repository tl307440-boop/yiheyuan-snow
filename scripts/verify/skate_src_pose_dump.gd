extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/animations/mixamo/skate_idle.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	anim.play(anim.get_animation_list()[0])
	anim.seek(0.4, true)
	anim.advance(0.0)
	print("SRC_CLIP ", anim.current_animation)
	for bone_name in ["Hips", "Spine1", "Chest", "Neck1", "Head", "LeftLeg", "LeftShin", "LeftFoot", "RightFoot", "LeftArm", "LeftHand"]:
		var i := skel.find_bone(bone_name)
		var rest := skel.get_bone_global_rest(i)
		var pose := skel.get_bone_global_pose(i)
		print("SRC ", bone_name, " rest=", rest.origin, " pose=", pose.origin, " rest_q=", rest.basis.get_rotation_quaternion(), " pose_r=", skel.get_bone_pose_rotation(i))
	var performer := (load("res://assets/models/characters/winter_performer.glb") as PackedScene).instantiate()
	root.add_child(performer)
	var pskel := performer.find_child("Skeleton3D", true, false) as Skeleton3D
	for bone_name in ["hips", "spine", "chest", "head", "thigh_l", "shin_l", "foot_l", "upper_arm_l"]:
		var i := pskel.find_bone(bone_name)
		var rest := pskel.get_bone_global_rest(i)
		print("DST ", bone_name, " rest=", rest.origin, " rest_q=", rest.basis.get_rotation_quaternion(), " local_r=", pskel.get_bone_rest(i).basis.get_rotation_quaternion())
	quit(0)
