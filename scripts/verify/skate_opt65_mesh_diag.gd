extends SceneTree
## Dump walker rest bounds, pigeon mesh, board surfaces.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_walker()
	_dump_pigeon()
	_dump_board()
	quit(0)


func _dump_walker() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	if packed == null:
		packed = load("res://assets/models/characters/winter_walker.glb") as PackedScene
	if packed == null:
		print("WALKER_MISSING")
		return
	var inst := packed.instantiate()
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	if mi == null or mi.mesh == null:
		print("WALKER_MESH_MISSING")
		inst.free()
		return
	print("WALKER_MESH ", mi.name, " surfaces=", mi.mesh.get_surface_count(), " aabb=", mi.mesh.get_aabb())
	for s in mi.mesh.get_surface_count():
		var arrays: Array = mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var ymin := 1e9
		var ymax := -1e9
		var xmin := 1e9
		var xmax := -1e9
		var zmin := 1e9
		var zmax := -1e9
		var low := 0
		var mid := 0
		var far := 0
		for v in verts:
			ymin = minf(ymin, v.y)
			ymax = maxf(ymax, v.y)
			xmin = minf(xmin, v.x)
			xmax = maxf(xmax, v.x)
			zmin = minf(zmin, v.z)
			zmax = maxf(zmax, v.z)
			if v.y < 0.64:
				low += 1
			elif v.y < 1.20:
				mid += 1
			if Vector2(v.x, v.z).length() > 0.18 and v.y > 0.28 and v.y < 1.25:
				far += 1
		print("WALKER_SURF ", s, " verts=", verts.size(), " y=", ymin, "..", ymax, " x=", xmin, "..", xmax, " z=", zmin, "..", zmax, " low=", low, " mid=", mid, " far_cards=", far, " bones=", bones != null, " weights=", weights != null, " fmt=", mi.mesh.surface_get_format(s))
	inst.free()


func _dump_pigeon() -> void:
	var packed := load("res://assets/models/creatures/city_pigeon.glb") as PackedScene
	if packed == null:
		print("PIGEON_MISSING")
		return
	var inst := packed.instantiate()
	var mi := _find_mesh(inst)
	if mi == null or mi.mesh == null:
		print("PIGEON_MESH_MISSING")
		inst.free()
		return
	print("PIGEON_MESH ", mi.name, " aabb=", mi.mesh.get_aabb(), " surfaces=", mi.mesh.get_surface_count())
	var mat := mi.get_active_material(0)
	print("PIGEON_MAT ", mat)
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		print("PIGEON_ALBEDO ", bm.albedo_texture, " NOR ", bm.normal_texture, " RGH ", bm.roughness_texture, " METAL ", bm.metallic, " METTEX ", bm.metallic_texture)
		if bm.albedo_texture != null:
			var img := bm.albedo_texture.get_image()
			if img != null:
				print("PIGEON_ALBEDO_IMG ", img.get_width(), "x", img.get_height(), " fmt=", img.get_format())
	inst.free()


func _dump_board() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	if packed == null:
		print("BOARD_MISSING")
		return
	var inst := packed.instantiate()
	_dump_meshes(inst, "BOARD")
	inst.free()


func _dump_meshes(n: Node, tag: String) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		print(tag, " ", mi.name, " aabb=", mi.mesh.get_aabb(), " mat=", mi.get_active_material(0))
	for c in n.get_children():
		_dump_meshes(c, tag)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
