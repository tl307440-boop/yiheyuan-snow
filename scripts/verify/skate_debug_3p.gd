extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(10):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := main.get_node("PlayerWalker") as WalkerController
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	player.set_look_angles(deg_to_rad(40.0), deg_to_rad(-12.0))
	for _w in range(20):
		await physics_frame
		await process_frame
	await _save("skate_debug_walk_3p")
	var skate := player.get_node("SkateStateModule") as SkateStateModule
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(36):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-16.0))
	for _k in range(12):
		await process_frame
	await _save("skate_debug_3p")
	player.set_look_angles(deg_to_rad(24.0), deg_to_rad(-36.0))
	for _d in range(10):
		await process_frame
	await _save("skate_debug_lookdown")
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for i in skel.get_bone_count():
			var bp := skel.get_bone_global_pose(i)
			print("BONE ", skel.get_bone_name(i), " o=", bp.origin, " scale=", skel.get_bone_pose_scale(i))
		var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
		if mi != null:
			var mat := mi.get_surface_override_material(0)
			if mat is ShaderMaterial:
				print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	print("DEBUG_SAVED")
	quit(0)


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/%s.png" % shot)
	print("CAPTURED ", shot)
