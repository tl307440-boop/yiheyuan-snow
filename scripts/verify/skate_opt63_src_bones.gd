extends SceneTree

func _initialize() -> void:
	var packed := load("res://assets/animations/mixamo/skate_kickflip.glb") as PackedScene
	var inst := packed.instantiate()
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("SRC_BONES ", skel.get_bone_count() if skel else -1)
	if skel != null:
		for i in skel.get_bone_count():
			print(i, " ", skel.get_bone_name(i))
	inst.free()
	quit(0)
