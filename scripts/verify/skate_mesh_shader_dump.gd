extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(8):
		await process_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	_dump(player, 0)
	quit(0)


func _dump(n: Node, depth: int) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mat := mi.get_active_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null
		var shader_path := ""
		var clear := "n/a"
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			shader_path = sm.shader.resource_path if sm.shader != null else ""
			clear = str(sm.get_shader_parameter("skate_clear"))
		print("MESH ", mi.get_path(), " vis=", mi.visible, " surf=", mi.mesh.get_surface_count() if mi.mesh else 0, " mat=", mat, " shader=", shader_path, " clear=", clear)
	for c in n.get_children():
		_dump(c, depth + 1)
