extends SceneTree

func _init() -> void:
	print("CUSTOM0_SHIFT ", Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	print("CUSTOM0 bits try")
	for key in ["ARRAY_FORMAT_CUSTOM0", "ARRAY_FORMAT_CUSTOM0_MASK", "ARRAY_CUSTOM_RGB_FLOAT", "ARRAY_FORMAT_CUSTOM_MASK", "ARRAY_FORMAT_CUSTOM_BASE"]:
		print(key, " exists check")
	print("RGB_FLOAT ", Mesh.ARRAY_CUSTOM_RGB_FLOAT)
	print("SHIFT0 ", Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	print("MESH ", mi.name if mi else "none", " surfaces ", mi.mesh.get_surface_count() if mi and mi.mesh else -1)
	if mi != null and mi.mesh != null:
		print("FORMAT ", mi.mesh.surface_get_format(0))
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		print("VERTS ", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		print("BONES ", arrays[Mesh.ARRAY_BONES] != null, " WEIGHTS ", arrays[Mesh.ARRAY_WEIGHTS] != null)
		print("CUSTOM0 ", arrays[Mesh.ARRAY_CUSTOM0] != null)
	quit(0)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
