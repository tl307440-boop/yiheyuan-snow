extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	await process_frame
	await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	for _i in range(6):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame
	_walk(player, 0)
	quit(0)


func _walk(n: Node, depth: int) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mat := mi.get_active_material(0)
		var shader_name := ""
		var clear := -1.0
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			shader_name = String(sm.shader.resource_path) if sm.shader else "null"
			var p: Variant = sm.get_shader_parameter("skate_clear")
			if p != null:
				clear = float(p)
		print("MESH ", mi.get_path(), " vis=", mi.visible, " layers=", mi.layers, " aabb=", mi.global_transform * mi.get_aabb(), " mat=", mat, " shader=", shader_name, " clear=", clear)
	for c in n.get_children():
		_walk(c, depth + 1)
