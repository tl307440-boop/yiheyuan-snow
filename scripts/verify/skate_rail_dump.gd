extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(10):
		await process_frame
		await physics_frame
	var rails := get_nodes_in_group("ice_grind_rail")
	print("RAIL_COUNT ", rails.size())
	for rail in rails:
		if not (rail is Node3D):
			continue
		var n := rail as Node3D
		print("RAIL ", n.name, " pos=", n.global_position, " vis=", n.visible, " children=", n.get_child_count())
		_dump_meshes(n, 0)
	var player := get_first_node_in_group("player_walker") as Node3D
	if player != null:
		player.global_position = Vector3(6.35, -1.12, -28.4)
		print("PLAYER_SET ", player.global_position)
		for _j in range(12):
			await physics_frame
			await process_frame
		print("PLAYER_AFTER ", player.global_position)
	quit(0)


func _dump_meshes(n: Node, depth: int) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var aabb := mi.global_transform * mi.get_aabb() if mi.mesh != null else AABB()
		print("  MESH ", mi.name, " vis=", mi.visible, " layers=", mi.layers, " aabb=", aabb, " mat=", mi.material_override)
	if n is CollisionShape3D:
		print("  COL ", n.name)
	for c in n.get_children():
		_dump_meshes(c, depth + 1)
