extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_skel("res://assets/animations/mixamo/skate_idle.glb")
	_dump_skel("res://assets/models/characters/winter_performer.glb")
	quit(0)


func _dump_skel(path: String) -> void:
	var packed := load(path) as PackedScene
	var inst := packed.instantiate()
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("FILE ", path)
	if skel == null:
		print("  NO_SKEL")
		inst.free()
		return
	print("  COUNT ", skel.get_bone_count())
	for i in skel.get_bone_count():
		var rest := skel.get_bone_rest(i)
		print("  BONE ", i, " ", skel.get_bone_name(i), " parent=", skel.get_bone_parent(i), " rest=", rest.origin)
	inst.free()
