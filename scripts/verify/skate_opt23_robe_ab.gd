extends SceneTree
## A/B performer materials: original GLB PBR vs skate shader vs clay.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(14):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(false)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	var qa := Camera3D.new()
	qa.fov = 34.0
	main.add_child(qa)
	var p := player.global_position
	qa.global_position = p + Vector3(1.55, 0.72, 1.35)
	qa.look_at(p + Vector3(0.0, 0.48, 0.0), Vector3.UP)
	qa.current = true
	if player.get_camera() != null:
		player.get_camera().current = false
	await _save("skate_opt23_ab_shader")

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		print("SURFACES ", mi.mesh.get_surface_count() if mi.mesh else 0)
		print("OVERRIDE0 ", mi.get_surface_override_material(0))
		print("MESHMAT0 ", mi.mesh.surface_get_material(0) if mi.mesh else null)
		print("ACTIVE0 ", mi.get_active_material(0))
		var src := mi.mesh.surface_get_material(0) if mi.mesh else null
		if src is BaseMaterial3D:
			var bm := src as BaseMaterial3D
			print("GLB_ALBEDO ", bm.albedo_texture)
			print("GLB_NORMAL ", bm.normal_texture)
			print("GLB_ROUGH ", bm.roughness_texture, " METAL ", bm.metallic_texture)
			print("GLB_METALLIC ", bm.metallic, " ROUGHNESS ", bm.roughness)
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, null)
	await _save("skate_opt23_ab_glb")

	if mi != null:
		var clay := StandardMaterial3D.new()
		clay.albedo_color = Color(0.55, 0.42, 0.62)
		clay.roughness = 0.62
		clay.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = clay
	await _save("skate_opt23_ab_clay")
	print("SKATE_OPT23_AB_DONE")
	quit(0)


func _save(shot: String) -> void:
	for _i in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/%s.png" % shot)
	print("CAPTURED ", shot)
