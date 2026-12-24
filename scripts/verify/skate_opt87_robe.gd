extends SceneTree
## Isolate robe clearance vs planted boots.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var mat := mesh.get_surface_override_material(0) as ShaderMaterial
	print("ORIGIN ", mat.get_shader_parameter("skate_origin"), " AXIS ", mat.get_shader_parameter("skate_axis"), " BACK ", mat.get_shader_parameter("skate_back"), " CLEAR ", mat.get_shader_parameter("skate_clear"))
	print("FOOT_L ", mat.get_shader_parameter("skate_foot_l"), " FOOT_R ", mat.get_shader_parameter("skate_foot_r"))
	var arrays: Array = mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	var over := 0
	var min_xz := Vector2(INF, INF)
	var max_xz := Vector2(-INF, -INF)
	if custom != null:
		for i in verts.size():
			var rx: float = custom[i * 3 + 0]
			var ry: float = custom[i * 3 + 1]
			var rz: float = custom[i * 3 + 2]
			min_xz.x = minf(min_xz.x, rx)
			min_xz.y = minf(min_xz.y, rz)
			max_xz.x = maxf(max_xz.x, rx)
			max_xz.y = maxf(max_xz.y, rz)
			if ry < 0.55 and absf(rx) < 0.22 and absf(rz) < 0.46:
				over += 1
	print("REST_XZ ", min_xz, " .. ", max_xz, " OVER_DECK_VERTS ", over, " / ", verts.size())
	var cam := Camera3D.new()
	cam.fov = 36.0
	main.add_child(cam)
	cam.current = true
	var origin := player.global_position
	await _shot(cam, origin + Vector3(-0.62, 0.28, -0.78), origin + Vector3(0.02, 0.14, 0.0), out_dir, "skate_opt87_robe_clear1")
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _k in range(16):
		await physics_frame
		await process_frame
	print("CLEAR0 ", mat.get_shader_parameter("skate_clear"))
	await _shot(cam, origin + Vector3(-0.62, 0.28, -0.78), origin + Vector3(0.02, 0.14, 0.0), out_dir, "skate_opt87_robe_clear0")
	mesh.visible = false
	await _shot(cam, origin + Vector3(-0.62, 0.28, -0.78), origin + Vector3(0.02, 0.14, 0.0), out_dir, "skate_opt87_robe_hidden")
	mesh.visible = true
	player._character_model.set_meta("debug_lock_clear", 1.0)
	print("skate_opt87_ROBE_DONE")
	quit(0)


func _shot(cam: Camera3D, from: Vector3, to: Vector3, out_dir: String, name: String) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	for _i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s.png" % name))
	print("CAPTURED ", name)
