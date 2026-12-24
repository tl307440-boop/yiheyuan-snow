extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var stride := 4
	if weights.size() == verts.size() * 8:
		stride = 8
	print("VERTS ", verts.size(), " STRIDE ", stride, " BLEND_SHAPES ", mi.mesh.get_blend_shape_count())
	var low := 0
	var hem_dom := 0
	var hip_dom := 0
	var foot_dom := 0
	var other_dom := 0
	var hist := {}
	for i in verts.size():
		if verts[i].y >= 0.35:
			continue
		low += 1
		var best_w := -1.0
		var best_b := -1
		for k in stride:
			var w := weights[i * stride + k]
			var b := bones[i * stride + k]
			if w > best_w:
				best_w = w
				best_b = b
		var name := "?"
		if best_b >= 0 and best_b < mi.skin.get_bind_count():
			name = String(mi.skin.get_bind_name(best_b))
			if name.is_empty() and mi.skin.get_bind_bone(best_b) >= 0:
				name = skel.get_bone_name(mi.skin.get_bind_bone(best_b))
		hist[name] = int(hist.get(name, 0)) + 1
		if name.begins_with("hem") or name == "train" or name.begins_with("ribbon") or name.begins_with("silk"):
			hem_dom += 1
		elif name.begins_with("foot") or name.begins_with("shin"):
			foot_dom += 1
		elif name == "hips" or name.begins_with("thigh"):
			hip_dom += 1
		else:
			other_dom += 1
	print("LOW ", low, " hem_dom=", hem_dom, " foot/shin=", foot_dom, " hips/thigh=", hip_dom, " other=", other_dom)
	var keys: Array = hist.keys()
	keys.sort()
	for k in keys:
		print("DOM ", k, " ", hist[k])
	quit(0)
