extends SceneTree
## Dump winter_performer cloth bones, welded islands, board world scale.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_char("res://assets/models/characters/winter_performer.glb")
	_dump_board_scale()
	print("DIAG63B_DONE")
	quit(0)


func _dump_char(path: String) -> void:
	var packed := load(path) as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("CHAR ", path.get_file(), " MESH ", mi.name if mi else "none")
	if skel != null:
		print("BONES ", skel.get_bone_count())
		for i in skel.get_bone_count():
			print("  BONE ", i, " ", skel.get_bone_name(i), " parent ", skel.get_bone_parent(i), " rest ", skel.get_bone_rest(i).origin)
	if mi != null and mi.mesh != null and mi.skin != null:
		print("BINDS ", mi.skin.get_bind_count())
		for b in mi.skin.get_bind_count():
			print("  BIND ", b, " ", mi.skin.get_bind_name(b), " bone=", mi.skin.get_bind_bone(b))
		_dump_welded(mi.mesh, mi.skin)
	inst.queue_free()


func _dump_welded(mesh: Mesh, skin: Skin) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var stride := 4 if bones.size() == verts.size() * 4 else 8
	print("VERTS ", verts.size(), " INDEX ", idx.size(), " STRIDE ", stride)
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(verts.size())
	for i in verts.size():
		parent[i] = i
	if idx.is_empty():
		idx.resize(verts.size())
		for i in verts.size():
			idx[i] = i
	var t := 0
	while t + 2 < idx.size():
		_union(parent, idx[t], idx[t + 1])
		_union(parent, idx[t + 1], idx[t + 2])
		t += 3
	var raw := _count_roots(parent)
	print("RAW_ISLANDS ", raw)
	# Weld nearby rest-pose verts so UV-split silk cards stay one piece.
	var cell := 0.0025
	var buckets := {}
	for i in verts.size():
		var p: Vector3 = verts[i]
		var key := Vector3i(int(floor(p.x / cell)), int(floor(p.y / cell)), int(floor(p.z / cell)))
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(i)
	for key in buckets.keys():
		var ids: Array = buckets[key]
		for a in ids:
			for ox in range(-1, 2):
				for oy in range(-1, 2):
					for oz in range(-1, 2):
						var nk := Vector3i(key.x + ox, key.y + oy, key.z + oz)
						if not buckets.has(nk):
							continue
						for b in buckets[nk]:
							if int(b) <= int(a):
								continue
							if verts[int(a)].distance_to(verts[int(b)]) <= 0.0035:
								_union(parent, int(a), int(b))
	var groups := {}
	for i in verts.size():
		var r := _find(parent, i)
		if not groups.has(r):
			groups[r] = PackedInt32Array()
		var arr: PackedInt32Array = groups[r]
		arr.append(i)
		groups[r] = arr
	print("WELDED_ISLANDS ", groups.size())
	var sizes: Array = []
	var mixed := 0
	var cloth_n := 0
	var cloth_mixed := 0
	for isl in groups.values():
		var ids: PackedInt32Array = isl
		sizes.append(ids.size())
		var bone_set := {}
		var ymin := 99.0
		var ymax := -99.0
		var c := Vector3.ZERO
		for vi in ids:
			c += verts[vi]
			ymin = minf(ymin, verts[vi].y)
			ymax = maxf(ymax, verts[vi].y)
			var best_w := -1.0
			var best_b := 0
			for k in stride:
				var w := weights[vi * stride + k]
				var b := bones[vi * stride + k]
				if w > best_w:
					best_w = w
					best_b = b
			bone_set[best_b] = true
		if bone_set.size() > 1:
			mixed += 1
		c /= float(ids.size())
		if c.y < 1.15 and (ymax - ymin) > 0.12:
			cloth_n += 1
			if bone_set.size() > 1:
				cloth_mixed += 1
	sizes.sort()
	print("WELD_SIZES_HEAD ", sizes.slice(0, mini(8, sizes.size())), " TAIL ", sizes.slice(maxi(sizes.size() - 10, 0), sizes.size()))
	print("WELD_MIXED ", mixed, " CLOTHISH ", cloth_n, " CLOTH_MIXED ", cloth_mixed)
	var shown := 0
	var cloth_shown := 0
	for isl in groups.values():
		var ids: PackedInt32Array = isl
		if ids.size() < 20:
			continue
		var c := Vector3.ZERO
		var ymin := 99.0
		var ymax := -99.0
		var hist := {}
		for vi in ids:
			c += verts[vi]
			ymin = minf(ymin, verts[vi].y)
			ymax = maxf(ymax, verts[vi].y)
			var best_w := -1.0
			var best_b := 0
			for k in stride:
				var w := weights[vi * stride + k]
				var b := bones[vi * stride + k]
				if w > best_w:
					best_w = w
					best_b = b
			var bn := str(best_b)
			if best_b >= 0 and best_b < skin.get_bind_count():
				bn = String(skin.get_bind_name(best_b))
			hist[bn] = int(hist.get(bn, 0)) + 1
		c /= float(ids.size())
		if shown < 16:
			print("  WISL n=", ids.size(), " c=", c, " y=", ymin, "..", ymax, " ", hist)
			shown += 1
		if cloth_shown < 12 and c.y < 0.85 and (ymax - ymin) > 0.20:
			print("  CLOTH n=", ids.size(), " c=", c, " y=", ymin, "..", ymax, " ", hist)
			cloth_shown += 1


func _dump_board_scale() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	var inst := packed.instantiate() as Node3D
	root.add_child(inst)
	inst.scale = Vector3.ONE * 1.08
	_print_xf(inst, 0)
	inst.queue_free()


func _print_xf(n: Node, depth: int) -> void:
	if n is Node3D:
		var n3 := n as Node3D
		var extra := ""
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var aabb := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).mesh.get_aabb()
			extra = " world_aabb=" + str(aabb)
		print("  ".repeat(depth), n.name, " pos=", n3.position, " scale=", n3.scale, extra)
	for c in n.get_children():
		_print_xf(c, depth + 1)


func _count_roots(parent: PackedInt32Array) -> int:
	var n := 0
	for i in parent.size():
		if _find(parent, i) == i:
			n += 1
	return n


func _find(parent: PackedInt32Array, i: int) -> int:
	var x := i
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[rb] = ra


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
