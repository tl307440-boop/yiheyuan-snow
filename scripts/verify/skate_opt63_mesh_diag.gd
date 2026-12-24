extends SceneTree
## Dump walker mesh islands, skin binds, Mixamo clips, board/pigeon assets.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_walker.glb") as PackedScene
	if packed == null:
		push_error("winter_walker missing")
		quit(1)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("MESH ", mi.name if mi else "none", " SKIN ", mi.skin != null if mi else false)
	if skel != null:
		print("BONES ", skel.get_bone_count())
		for i in skel.get_bone_count():
			print("  BONE ", i, " ", skel.get_bone_name(i), " parent ", skel.get_bone_parent(i), " rest ", skel.get_bone_rest(i).origin)
	if mi != null and mi.mesh != null:
		_dump_mesh(mi.mesh, mi.skin)
	var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		print("CLIPS ", anim.get_animation_list())
	inst.queue_free()

	for clip in ["skate_idle", "skate_kickflip", "skate_ollie", "skate_grind"]:
		_dump_mixamo("res://assets/animations/mixamo/%s.glb" % clip)

	_dump_board()
	_dump_pigeon()
	print("DIAG63_DONE")
	quit(0)


func _dump_mesh(mesh: Mesh, skin: Skin) -> void:
	print("SURFACES ", mesh.get_surface_count())
	if skin != null:
		print("BINDS ", skin.get_bind_count())
		for b in skin.get_bind_count():
			print("  BIND ", b, " name=", skin.get_bind_name(b), " bone=", skin.get_bind_bone(b))
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	print("VERTS ", verts.size(), " BONES_ARR ", bones.size(), " WEIGHTS ", weights.size(), " INDEX ", idx.size())
	var stride := 4 if bones.size() == verts.size() * 4 else 8
	print("STRIDE ", stride)
	var ymin := 99.0
	var ymax := -99.0
	for p in verts:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	print("YRANGE ", ymin, " ", ymax)
	var islands := _islands(verts.size(), idx)
	print("ISLANDS ", islands.size())
	var sizes: Array = []
	for isl in islands:
		sizes.append((isl as PackedInt32Array).size())
	sizes.sort()
	print("ISLAND_SIZES_HEAD ", sizes.slice(0, mini(12, sizes.size())), " TAIL ", sizes.slice(maxi(sizes.size() - 8, 0), sizes.size()))
	var mixed := 0
	var cloth_islands := 0
	for isl in islands:
		var ids: PackedInt32Array = isl
		if ids.is_empty():
			continue
		var ysum := 0.0
		var ymin_i := 99.0
		var ymax_i := -99.0
		var bone_set := {}
		for vi in ids:
			var p: Vector3 = verts[vi]
			ysum += p.y
			ymin_i = minf(ymin_i, p.y)
			ymax_i = maxf(ymax_i, p.y)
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
		var cy := ysum / float(ids.size())
		if cy < 1.20 and ymax_i - ymin_i > 0.18:
			cloth_islands += 1
	print("MIXED_BONE_ISLANDS ", mixed, " CLOTHISH ", cloth_islands)
	var shown := 0
	for isl in islands:
		var ids: PackedInt32Array = isl
		if ids.size() < 12:
			continue
		var c := Vector3.ZERO
		var ymin_i := 99.0
		var ymax_i := -99.0
		var bone_hist := {}
		for vi in ids:
			c += verts[vi]
			ymin_i = minf(ymin_i, verts[vi].y)
			ymax_i = maxf(ymax_i, verts[vi].y)
			var best_w := -1.0
			var best_b := 0
			for k in stride:
				var w := weights[vi * stride + k]
				var b := bones[vi * stride + k]
				if w > best_w:
					best_w = w
					best_b = b
			var bn := str(best_b)
			if skin != null and best_b >= 0 and best_b < skin.get_bind_count():
				bn = String(skin.get_bind_name(best_b))
			bone_hist[bn] = int(bone_hist.get(bn, 0)) + 1
		c /= float(ids.size())
		if shown < 24:
			print("  ISL n=", ids.size(), " c=", c, " y=", ymin_i, "..", ymax_i, " bones=", bone_hist)
			shown += 1


func _islands(vcount: int, idx: PackedInt32Array) -> Array:
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(vcount)
	for i in vcount:
		parent[i] = i
	if idx.is_empty():
		idx.resize(vcount)
		for i in vcount:
			idx[i] = i
	var t := 0
	while t + 2 < idx.size():
		_union(parent, idx[t], idx[t + 1])
		_union(parent, idx[t + 1], idx[t + 2])
		t += 3
	var groups := {}
	for i in vcount:
		var r := _find(parent, i)
		if not groups.has(r):
			groups[r] = PackedInt32Array()
		var arr: PackedInt32Array = groups[r]
		arr.append(i)
		groups[r] = arr
	return groups.values()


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


func _dump_mixamo(path: String) -> void:
	if not ResourceLoader.exists(path):
		print("MIXAMO_MISSING ", path)
		return
	var packed := load(path) as PackedScene
	var inst := packed.instantiate()
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	print("MIXAMO ", path.get_file(), " bones=", skel.get_bone_count() if skel else -1, " clips=", anim.get_animation_list() if anim else [])
	if skel != null:
		var names: PackedStringArray = PackedStringArray()
		for i in mini(skel.get_bone_count(), 12):
			names.append(skel.get_bone_name(i))
		print("  SRC_BONES ", names)
	inst.free()


func _dump_board() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	if packed == null:
		print("BOARD_MISSING")
		return
	var inst := packed.instantiate()
	print("BOARD_ROOT ", inst.name)
	_print_tree(inst, 0)
	inst.free()


func _dump_pigeon() -> void:
	var packed := load("res://assets/models/creatures/city_pigeon.glb") as PackedScene
	if packed == null:
		print("PIGEON_MISSING")
		return
	var inst := packed.instantiate()
	var mi := _find_mesh(inst)
	if mi != null and mi.mesh != null:
		var aabb := mi.mesh.get_aabb()
		print("PIGEON_MESH ", mi.name, " aabb=", aabb, " surfaces=", mi.mesh.get_surface_count())
		var mat := mi.get_active_material(0)
		print("PIGEON_MAT ", mat)
	inst.free()


func _print_tree(n: Node, depth: int) -> void:
	if depth > 3:
		return
	var extra := ""
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		extra = " mesh aabb=" + str((n as MeshInstance3D).mesh.get_aabb())
	print("  ".repeat(depth), n.name, extra)
	for c in n.get_children():
		_print_tree(c, depth + 1)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
