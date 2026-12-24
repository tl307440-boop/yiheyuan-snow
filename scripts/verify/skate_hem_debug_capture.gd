extends SceneTree
## Force an extreme hem lift so we can see whether the performer shader runs.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(12):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	var model := player.get("_character_model") as Node3D
	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null and mesh.mesh != null:
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_surface_override_material(s)
			print("MAT ", s, " ", mat)
			if mat is ShaderMaterial:
				(mat as ShaderMaterial).set_shader_parameter("skate_clear", 1.0)
				print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
				print("ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))
	player.set_look_angles(deg_to_rad(42.0), deg_to_rad(-22.0))
	for _a in range(16):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/skate_opt16_hem_debug.png")
	print("HEM_DEBUG_DONE")
	quit(0)
