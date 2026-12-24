extends SceneTree
## Dump pigeon candidates, board contact, cloth skin, ice/snow masks.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_pigeon("city_pigeon", "res://assets/models/creatures/city_pigeon.glb")
	_dump_pigeon("innerscene", "res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb")
	_dump_pigeon("redownload", "res://assets/models/creatures/_candidates/city_pigeon_redownload.glb")
	_dump_board()
	_dump_cloth()
	await _dump_runtime()
	quit(0)


func _dump_pigeon(tag: String, path: String) -> void:
	print("PIGEON_BEGIN ", tag, " exists=", ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		print("PIGEON_FAIL ", tag)
		return
	var inst := packed.instantiate()
	var meshes: Array = []
	_collect_meshes(inst, meshes)
	print("PIGEON_MESH_COUNT ", tag, " ", meshes.size())
	for mi in meshes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		print("  NODE ", mi.name, " surfaces=", mesh.get_surface_count(), " aabb=", mesh.get_aabb(), " lods=", mesh.get_surface_count())
		for s in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var tris := idx.size() / 3 if idx.size() > 0 else verts.size() / 3
			print("  SURF ", s, " verts=", verts.size(), " tris=", tris, " norms=", norms.size())
	inst.free()


func _dump_board() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	if packed == null:
		print("BOARD_FAIL")
		return
	var inst := packed.instantiate() as Node3D
	var meshes: Array = []
	_collect_meshes(inst, meshes)
	print("BOARD_MESHES ", meshes.size(), " aabb_root")
	var aabb := AABB()
	var first := true
	for mi in meshes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		var a := mesh.get_aabb()
		print("  BOARD ", mi.name, " aabb=", a)
		if first:
			aabb = a
			first = false
		else:
			aabb = aabb.merge(a)
	print("BOARD_UNION ", aabb)
	inst.free()


func _dump_cloth() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	if packed == null:
		print("CLOTH_FAIL performer")
		return
	var inst := packed.instantiate()
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	if mi == null or mi.mesh == null:
		print("CLOTH_FAIL mesh")
		inst.free()
		return
	var mesh := mi.mesh
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	print("CLOTH mesh=", mi.name, " verts=", verts.size(), " bones=", bones.size(), " weights=", weights.size(), " skin=", mi.skin != null)
	if mi.skin != null:
		print("CLOTH binds ", mi.skin.get_bind_count())
		for b in mi.skin.get_bind_count():
			print("  BIND ", b, " ", mi.skin.get_bind_name(b))
	var ymin := INF
	var ymax := -INF
	for v in verts:
		ymin = minf(ymin, v.y)
		ymax = maxf(ymax, v.y)
	print("CLOTH y ", ymin, "..", ymax)
	inst.free()


func _dump_runtime() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	print("MASK bare ", IceQ.snow_mask_at(5.0, -76.0), " shore ", IceQ.snow_mask_at(8.55, -22.6), " split ", IceQ.snow_mask_at(6.4, -22.4), " open ", IceQ.snow_mask_at(-8.0, -90.0), " 3p ", IceQ.snow_mask_at(5.0, -74.2))
	var rail := main.find_child("EastIceCoping", true, false) as Node3D
	if rail != null:
		print("RAIL pos ", rail.global_position, " top ", rail.get_meta("grind_top_y"))
		var coping := rail.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			print("COPING aabb ", coping.mesh.get_aabb(), " gpos ", coping.global_position)
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		var mesh := flock.multimesh.mesh
		var arrays: Array = mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		print("FLOCK mesh verts ", verts.size(), " aabb ", mesh.get_aabb(), " scale_guess")
	var player := main.get_node_or_null("PlayerWalker")
	if player != null:
		var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
		var skate := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
		print("MESH walk ", walk != null, " skate ", skate != null)
		if skate != null and skate.mesh != null:
			var arrays: Array = skate.mesh.surface_get_arrays(0)
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var rigid := 0
			var stride := 4 if bones.size() == (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4 else 8
			for i in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
				if weights[i * stride] > 0.98:
					rigid += 1
			print("SKATE_RIGID_VERTS ", rigid, " / ", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), " stride ", stride)
	print("DIAG_DONE")


func _collect_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node)
	for child in node.get_children():
		_collect_meshes(child, out)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
