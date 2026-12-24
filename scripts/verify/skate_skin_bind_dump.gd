extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var skin := mi.skin
	print("BINDS ", skin.get_bind_count() if skin else -1)
	if skin != null:
		for i in skin.get_bind_count():
			print("BIND ", i, " bone=", skin.get_bind_bone(i), " name=", skin.get_bind_name(i), " pose=", skin.get_bind_pose(i).origin)
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var bones = arr[Mesh.ARRAY_BONES]
	print("bone sample ", bones[0], bones[1], bones[2], bones[3], " stride guess ", bones.size() / mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size())
	print("MI parent ", mi.get_parent().name, " xf ", mi.transform)
	print("SKEL path ", mi.get_node(mi.skeleton))
	quit(0)
