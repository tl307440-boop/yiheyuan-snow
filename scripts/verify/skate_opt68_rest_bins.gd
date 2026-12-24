extends SceneTree
## Rest-space bins so hem gather can spare body and legs.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bins := {}
	for y_key in ["y00_12", "y12_28", "y28_50", "y50_80", "y80_120"]:
		bins[y_key] = {"n": 0, "r08": 0, "r12": 0, "r18": 0, "r28": 0, "xmin": 99.0, "xmax": -99.0, "zmin": 99.0, "zmax": -99.0}
	for v in verts:
		var y_key := ""
		if v.y < 0.12:
			y_key = "y00_12"
		elif v.y < 0.28:
			y_key = "y12_28"
		elif v.y < 0.50:
			y_key = "y28_50"
		elif v.y < 0.80:
			y_key = "y50_80"
		elif v.y < 1.20:
			y_key = "y80_120"
		else:
			continue
		var r := Vector2(v.x, v.z).length()
		bins[y_key]["n"] += 1
		if r < 0.08:
			bins[y_key]["r08"] += 1
		if r < 0.12:
			bins[y_key]["r12"] += 1
		if r < 0.18:
			bins[y_key]["r18"] += 1
		if r < 0.28:
			bins[y_key]["r28"] += 1
		bins[y_key]["xmin"] = minf(float(bins[y_key]["xmin"]), v.x)
		bins[y_key]["xmax"] = maxf(float(bins[y_key]["xmax"]), v.x)
		bins[y_key]["zmin"] = minf(float(bins[y_key]["zmin"]), v.z)
		bins[y_key]["zmax"] = maxf(float(bins[y_key]["zmax"]), v.z)
	print("REST_BINS ", bins)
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
