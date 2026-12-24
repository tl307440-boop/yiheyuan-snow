extends SceneTree
## Dump robe connectivity, cloth weights, board scale, pigeon material facts.


func _initialize() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	print("MESH_NODE ", mi.name if mi else "none")
	if mi != null and mi.mesh is ArrayMesh:
		_dump_robe(mi)
	inst.queue_free()

	var board := (load("res://assets/models/props/street_skateboard.glb") as PackedScene).instantiate() as Node3D
	root.add_child(board)
	var deck := board.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if deck != null:
		print("BOARD_DECK_AABB ", deck.mesh.get_aabb(), " GLOBAL ", deck.global_transform * deck.mesh.get_aabb())
		print("BOARD_SCALE ", board.scale, " DECK_SCALE ", deck.global_transform.basis.get_scale())
	board.queue_free()

	var pigeon := (load("res://assets/models/creatures/city_pigeon.glb") as PackedScene).instantiate()
	var pmi := _find_mesh(pigeon)
	if pmi != null:
		print("PIGEON_AABB ", pmi.mesh.get_aabb())
		var mat := pmi.get_active_material(0)
		print("PIGEON_MAT ", mat)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			print("PIGEON_METAL ", bm.metallic, " ROUGH ", bm.roughness, " SPEC ", bm.metallic_specular)
	pigeon.free()
	quit(0)


func _dump_robe(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	print("VERTS ", verts.size(), " IDX ", indices.size(), " SKIN ", mi.skin != null)
	var bind_names: PackedStringArray = PackedStringArray()
	if mi.skin != null:
		for i in mi.skin.get_bind_count():
			bind_names.append(String(mi.skin.get_bind_name(i)))
		print("BINDS ", bind_names)
	var stride := 8 if bones.size() >= verts.size() * 8 else 4
	var hist := {}
	var low_hist := {}
	for vi in verts.size():
		var best_b := 0
		var best_w := -1.0
		for k in stride:
			var w := float(weights[vi * stride + k])
			if w > best_w:
				best_w = w
				best_b = int(bones[vi * stride + k])
		var name := bind_names[best_b] if best_b >= 0 and best_b < bind_names.size() else str(best_b)
		hist[name] = int(hist.get(name, 0)) + 1
		if verts[vi].y < 0.72:
			low_hist[name] = int(low_hist.get(name, 0)) + 1
	print("DOM_ALL ", hist)
	print("DOM_LOW ", low_hist)

	# Connected components on indexed triangles, restricted to y < 0.85 cloth.
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for i in verts.size():
		parent[i] = i
	var tri_n := indices.size() / 3 if indices.size() > 0 else verts.size() / 3
	for t in tri_n:
		var a: int
		var b: int
		var c: int
		if indices.size() > 0:
			a = indices[t * 3]
			b = indices[t * 3 + 1]
			c = indices[t * 3 + 2]
		else:
			a = t * 3
			b = t * 3 + 1
			c = t * 3 + 2
		_union(parent, a, b)
		_union(parent, b, c)
	var groups := {}
	for i in verts.size():
		if verts[i].y > 0.92:
			continue
		var r := _find(parent, i)
		if not groups.has(r):
			groups[r] = {"n": 0, "ymin": INF, "ymax": -INF, "xmin": INF, "xmax": -INF, "zmin": INF, "zmax": -INF}
		var g: Dictionary = groups[r]
		g.n = int(g.n) + 1
		g.ymin = minf(float(g.ymin), verts[i].y)
		g.ymax = maxf(float(g.ymax), verts[i].y)
		g.xmin = minf(float(g.xmin), verts[i].x)
		g.xmax = maxf(float(g.xmax), verts[i].x)
		g.zmin = minf(float(g.zmin), verts[i].z)
		g.zmax = maxf(float(g.zmax), verts[i].z)
		groups[r] = g
	var sizes: Array = []
	for k in groups.keys():
		sizes.append(groups[k])
	sizes.sort_custom(func(a, b): return int(a.n) > int(b.n))
	print("CLOTH_COMPONENTS ", sizes.size())
	for i in mini(sizes.size(), 18):
		var g: Dictionary = sizes[i]
		print("COMP ", i, " n=", g.n, " y=", g.ymin, "..", g.ymax, " x=", g.xmin, "..", g.xmax, " z=", g.zmin, "..", g.zmax)


func _find(parent: PackedInt32Array, i: int) -> int:
	var x := i
	while parent[x] != x:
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
