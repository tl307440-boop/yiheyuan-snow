extends SceneTree
## A/B: skating with shader clear off vs on, plus boot rest stats.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var cam := Camera3D.new()
	cam.fov = 36.0
	main.add_child(cam)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_boot_rest(player)
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _k in range(10):
		_hold(player, skate)
		await physics_frame
		await process_frame
	await _shot(cam, player, skate, out_dir, "skate_opt93_clear0_glide", Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0))
	await _shot(cam, player, skate, out_dir, "skate_opt93_clear0_feet", Vector3(-0.78, 0.38, -0.92), Vector3(0.02, 0.18, 0.0))
	player._character_model.set_meta("debug_lock_clear", 1.0)
	for _m in range(10):
		_hold(player, skate)
		await physics_frame
		await process_frame
	await _shot(cam, player, skate, out_dir, "skate_opt93_clear1_glide", Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0))
	await _shot(cam, player, skate, out_dir, "skate_opt93_clear1_feet", Vector3(-0.78, 0.38, -0.92), Vector3(0.02, 0.18, 0.0))
	print("skate_opt93_CLEAR_AB_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = -0.4


func _shot(cam: Camera3D, player: WalkerController, skate: SkateStateModule, out_dir: String, shot: String, offset: Vector3, look_off: Vector3) -> void:
	cam.global_position = player.global_position + offset
	cam.look_at(player.global_position + look_off, Vector3.UP)
	cam.current = true
	for _i in range(8):
		_hold(player, skate)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s.png" % shot))
	var mat := (player.find_child("WinterWalker", true, false) as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	print("CAPTURED ", shot, " clear=", mat.get_shader_parameter("skate_clear") if mat else -1)


func _dump_boot_rest(player: WalkerController) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	print("CUSTOM0 ", custom != null, " n=", verts.size())
	var boot_n := 0
	var boot_ymin := INF
	var boot_ymax := -INF
	for v in verts:
		var boot_l := Vector2(v.x + 0.075, v.z + 0.025).length()
		var boot_r := Vector2(v.x - 0.075, v.z + 0.025).length()
		if v.y < 0.20 and minf(boot_l, boot_r) < 0.10:
			boot_n += 1
			boot_ymin = minf(boot_ymin, v.y)
			boot_ymax = maxf(boot_ymax, v.y)
	print("BOOT_REST n=", boot_n, " y=", boot_ymin, "..", boot_ymax)
	if custom != null:
		var cmin := INF
		var cmax := -INF
		for i in verts.size():
			var cy := float(custom[i * 3 + 1])
			cmin = minf(cmin, cy)
			cmax = maxf(cmax, cy)
		print("CUSTOM0 y=", cmin, "..", cmax)
