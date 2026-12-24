extends SceneTree

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		push_error("load failed")
		quit(1)
		return
	for _i in range(8):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("MI ", mi != null, " SURF ", mi.mesh.get_surface_count() if mi and mi.mesh else -1)
	if mi != null and mi.mesh != null:
		print("FORMAT ", mi.mesh.surface_get_format(0))
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var custom = arrays[Mesh.ARRAY_CUSTOM0]
		print("CUSTOM_TYPE ", typeof(custom), " VERTS ", verts.size())
		if custom is PackedFloat32Array:
			var c: PackedFloat32Array = custom
			print("CUSTOM_FLOATS ", c.size(), " expect ", verts.size() * 3)
			var max_delta := 0.0
			var mismatch := 0
			for i in mini(verts.size(), 12):
				var rest := Vector3(c[i * 3], c[i * 3 + 1], c[i * 3 + 2])
				print("V", i, " vert=", verts[i], " rest=", rest)
			for i in verts.size():
				var rest := Vector3(c[i * 3], c[i * 3 + 1], c[i * 3 + 2])
				var d := rest.distance_to(verts[i])
				max_delta = maxf(max_delta, d)
				if d > 0.0001:
					mismatch += 1
			print("MISMATCH ", mismatch, " MAX_DELTA ", max_delta)
		elif custom is PackedByteArray:
			print("CUSTOM_BYTES ", (custom as PackedByteArray).size())
		else:
			print("CUSTOM_NULL")
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("REST_READY ", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"))
	quit(0)
