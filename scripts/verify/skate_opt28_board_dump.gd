extends SceneTree
## Dump skateboard deck normals / UVs and pigeon material facts.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	print("DECK ", mi.name if mi else "NONE")
	if mi != null and mi.mesh != null:
		print("SURFACES ", mi.mesh.get_surface_count())
		var arrays := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var aabb := mi.mesh.get_aabb()
		print("AABB ", aabb)
		var up := 0
		var down := 0
		var side := 0
		for n in norms:
			if n.y > 0.55:
				up += 1
			elif n.y < -0.55:
				down += 1
			else:
				side += 1
		print("NORMAL up=", up, " down=", down, " side=", side, " total=", norms.size())
		if uvs.size() > 0:
			var umin := uvs[0]
			var umax := uvs[0]
			for uv in uvs:
				umin.x = minf(umin.x, uv.x)
				umin.y = minf(umin.y, uv.y)
				umax.x = maxf(umax.x, uv.x)
				umax.y = maxf(umax.y, uv.y)
			print("UV ", umin, " -> ", umax)
		print("VERTS ", verts.size())
	var pigeon := load("res://assets/models/creatures/city_pigeon.glb") as PackedScene
	var bird := pigeon.instantiate()
	root.add_child(bird)
	var bmi := _find_mesh(bird)
	print("PIGEON ", bmi.name if bmi else "NONE")
	if bmi != null and bmi.mesh != null:
		print("PIGEON_AABB ", bmi.mesh.get_aabb(), " SURF ", bmi.mesh.get_surface_count())
		var mat := bmi.get_active_material(0)
		print("PIGEON_MAT ", mat)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			print("ALBEDO ", bm.albedo_texture.resource_path if bm.albedo_texture else "none")
			print("METAL ", bm.metallic, " ROUGH ", bm.roughness)
	quit(0)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
