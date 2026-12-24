extends SceneTree

func _init() -> void:
	var path := "res://assets/models/creatures/_candidates/city_pigeon_redownload.glb"
	print("exists=", ResourceLoader.exists(path))
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		print("packed=", packed != null)
		if packed != null:
			var inst := packed.instantiate()
			_walk(inst, 0)
			inst.free()
	quit(0)

func _walk(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		print(pad, mi.name, " aabb=", mi.get_aabb(), " surf=", mi.mesh.get_surface_count() if mi.mesh else 0)
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					print(pad, " albedo=", bm.albedo_texture, " nrm=", bm.normal_texture, " rough=", bm.roughness_texture)
	else:
		print(pad, n.name, " ", n.get_class())
	for c in n.get_children():
		_walk(c, depth + 1)
