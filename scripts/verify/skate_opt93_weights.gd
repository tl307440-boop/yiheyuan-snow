extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	for _i in range(16):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var fmt: int = mi.mesh.surface_get_format(0)
	var stride := 8 if (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	var names: Array[String] = []
	for i in mi.skin.get_bind_count():
		var n := String(mi.skin.get_bind_name(i))
		if n.is_empty():
			var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
			n = skel.get_bone_name(mi.skin.get_bind_bone(i))
		names.append(n)
	print("BINDS ", names)
	var buckets := {}
	var hang := 0
	for i in verts.size():
		var v: Vector3 = verts[i]
		if v.y > 0.82 or v.y < 0.02:
			continue
		var radial := Vector2(v.x, v.z).length()
		if radial < 0.10:
			continue
		hang += 1
		var best_w := 0.0
		var best := "?"
		for k in stride:
			var idx := i * stride + k
			if idx >= bones.size():
				break
			var w := float(weights[idx])
			if w > best_w:
				best_w = w
				var bi := int(bones[idx])
				best = names[bi] if bi >= 0 and bi < names.size() else str(bi)
		buckets[best] = int(buckets.get(best, 0)) + 1
	print("HANG ", hang, " ", buckets)
	print("skate_opt93_WEIGHTS_DONE")
	quit(0)
