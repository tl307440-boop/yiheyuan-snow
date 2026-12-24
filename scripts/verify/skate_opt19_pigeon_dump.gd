extends SceneTree


func _init() -> void:
	_dump("CITY", "res://assets/models/creatures/city_pigeon.glb")
	_dump("INNER", "res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb")
	quit(0)


func _dump(tag: String, path: String) -> void:
	print("==== ", tag, " ", path, " exists=", ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		print(tag, " LOAD_FAIL")
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	_walk(inst, tag, 0)
	inst.queue_free()


func _walk(n: Node, tag: String, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var aabb := mi.get_aabb()
		print(tag, pad, mi.name, " aabb=", aabb, " surfaces=", mi.mesh.get_surface_count() if mi.mesh else 0)
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				print(tag, pad, "  mat=", mat, " class=", mat.get_class() if mat else "none")
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					print(tag, pad, "  albedo_tex=", bm.albedo_texture, " nrm=", bm.normal_texture)
	elif n is Node3D:
		print(tag, pad, n.name)
	else:
		print(tag, pad, n.name, " ", n.get_class())
	for c in n.get_children():
		_walk(c, tag, depth + 1)
