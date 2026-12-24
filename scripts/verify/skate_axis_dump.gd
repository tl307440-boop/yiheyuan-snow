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
	anim.seek(0.0, true)
	anim.advance(0.0)
	skel.force_update_all_bone_transforms()
	for bone_name in ["Hips", "Head", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot", "LeftArm", "RightArm"]:
		var i := skel.find_bone(bone_name)
		print("POSE0 ", bone_name, " ", skel.get_bone_global_pose(i).origin, " q=", skel.get_bone_global_pose(i).basis.get_rotation_quaternion())
		print("REST  ", bone_name, " ", skel.get_bone_global_rest(i).origin, " q=", skel.get_bone_global_rest(i).basis.get_rotation_quaternion())
	quit(0)
