extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("MESH ", mi.name if mi else "none", " SKEL ", skel != null)
	if skel != null:
		print("DST_BONES ", skel.get_bone_count())
		for i in skel.get_bone_count():
			print("DST ", i, " ", skel.get_bone_name(i))
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	print("BONES_TYPE ", typeof(bones), " WEIGHTS_TYPE ", typeof(weights))
	var per := 4
	if bones is PackedInt32Array and verts.size() > 0:
		per = int((bones as PackedInt32Array).size() / verts.size())
	print("INFLUENCES ", per)
	var bins := {
		"hem": {"n": 0, "body": 0, "cloth": 0, "leg": 0},
		"skirt": {"n": 0, "body": 0, "cloth": 0, "leg": 0},
		"torso": {"n": 0, "body": 0, "cloth": 0, "leg": 0},
	}
	var cloth_names := ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "silk_l", "silk_r"]
	var leg_names := ["thigh_l", "thigh_r", "shin_l", "shin_r", "foot_l", "foot_r"]
	for i in verts.size():
		var v: Vector3 = verts[i]
		var key := ""
		if v.y < 0.28:
			key = "hem"
		elif v.y < 0.78:
			key = "skirt"
		elif v.y < 1.15:
			key = "torso"
		else:
			continue
		bins[key]["n"] += 1
		var top_w := 0.0
		var top_b := -1
		for k in per:
			var w := 0.0
			if weights is PackedFloat32Array:
				w = (weights as PackedFloat32Array)[i * per + k]
			if w > top_w:
				top_w = w
				if bones is PackedInt32Array:
					top_b = (bones as PackedInt32Array)[i * per + k]
		var bname := skel.get_bone_name(top_b) if skel != null and top_b >= 0 else str(top_b)
		if bname in cloth_names:
			bins[key]["cloth"] += 1
		elif bname in leg_names:
			bins[key]["leg"] += 1
		else:
			bins[key]["body"] += 1
	print("WEIGHT_BINS ", bins)
	# sample a few low verts
	var shown := 0
	for i in verts.size():
		if verts[i].y > 0.16:
			continue
		var parts: Array[String] = []
		for k in per:
			var b := (bones as PackedInt32Array)[i * per + k]
			var w := (weights as PackedFloat32Array)[i * per + k]
			if w > 0.05:
				parts.append("%s:%.2f" % [skel.get_bone_name(b), w])
		print("HEM_VERT ", verts[i], " ", parts)
		shown += 1
		if shown >= 12:
			break
	inst.free()
	quit(0)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
