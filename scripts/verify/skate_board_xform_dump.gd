extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	_dump(inst, 0)
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	await process_frame
	await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var board := player.get_node_or_null("SkateboardMount/BoardMesh/StreetSkateboard") as Node3D
	print("==== LIVE BOARD ====")
	if board != null:
		_dump(board, 0)
		_dump_mats(board)
	quit(0)


func _dump(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if n is Node3D:
		var n3 := n as Node3D
		print(pad, n.name, " pos=", n3.position, " rot=", n3.rotation_degrees, " scale=", n3.scale, " vis=", n3.visible)
	else:
		print(pad, n.name)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		print(pad, "  mesh_aabb=", mi.get_aabb(), " global=", mi.global_transform.origin)
	for c in n.get_children():
		_dump(c, depth + 1)


func _dump_mats(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					print("MAT ", mi.name, " albedo=", bm.albedo_color, " metal=", bm.metallic, " rough=", bm.roughness, " tex=", bm.albedo_texture, " triplanar=", bm.uv1_triplanar)
	for c in n.get_children():
		_dump_mats(c)
