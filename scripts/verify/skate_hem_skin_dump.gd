extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	print("SKIN ", mi.skin, " skeleton=", mi.skeleton, " blends=", mi.mesh.get_blend_shape_count() if mi.mesh else -1)
	for i in skel.get_bone_count():
		print("BONE ", i, " ", skel.get_bone_name(i), " parent=", skel.get_bone_parent(i), " rest=", skel.get_bone_rest(i).origin, " gorest=", skel.get_bone_global_rest(i).origin)
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones = arr[Mesh.ARRAY_BONES]
	var weights = arr[Mesh.ARRAY_WEIGHTS]
	print("HAS_BONES ", bones != null, " HAS_WEIGHTS ", weights != null, " bone_len=", 0 if bones == null else bones.size(), " w_len=", 0 if weights == null else weights.size())
	var influence := {}
	var low_n := 0
	if bones != null and weights != null:
		var stride := 4
		if bones.size() == verts.size() * 8:
			stride = 8
		for vi in verts.size():
			var v: Vector3 = verts[vi]
			if v.y > 0.42:
				continue
			var r := Vector2(v.x, v.z).length()
			if r < 0.16:
				continue
			low_n += 1
			for k in stride:
				var w: float = float(weights[vi * stride + k])
				if w < 0.08:
					continue
				var bi: int = int(bones[vi * stride + k])
				var bname := skel.get_bone_name(bi) if bi >= 0 and bi < skel.get_bone_count() else str(bi)
				influence[bname] = float(influence.get(bname, 0.0)) + w
	print("LOW_WIDE ", low_n)
	var keys: Array = influence.keys()
	keys.sort()
	for key in keys:
		print("INF ", key, " ", influence[key])
	quit(0)
