extends SceneTree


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
	var flock := main.find_child("LakeFlock", true, false)
	if flock is Node3D:
		(flock as Node3D).visible = false
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var mat := mi.get_surface_override_material(0) as ShaderMaterial
	print("SHADER ", mat.shader.resource_path if mat and mat.shader else "none")
	print("CLEAR ", mat.get_shader_parameter("skate_clear") if mat else -1)

	var qa := Camera3D.new()
	qa.fov = 32.0
	main.add_child(qa)
	var look := player.global_position + Vector3(0.0, 0.55, 0.0)
	await _cam_look(qa, player.global_position + Vector3(1.35, 0.72, 1.55), look)
	await _save("skate_opt21_close_clear_on")

	# Extreme probe: if vertex stage is live, the rider floats.
	if mat != null:
		mat.set_shader_parameter("skate_clear", 1.0)
	var src := FileAccess.get_file_as_string("res://assets/shaders/winter_performer.gdshader")
	print("SHADER_HAS_LIFT ", src.contains("VERTEX.y +="))

	if player.motion != null:
		print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))
		var src_skel: Skeleton3D = player.motion.get("_src_skel")
		var src_player: AnimationPlayer = player.motion.get("_src_player")
		if src_player != null:
			print("SRC_PLAYING ", src_player.current_animation, " pos=", src_player.current_animation_position)
		if src_skel != null:
			for bone_name in ["Hips", "LeftFoot", "RightFoot", "LeftArm", "LeftHand", "Head"]:
				var bi := src_skel.find_bone(bone_name)
				if bi >= 0:
					print("SRC_POSE ", bone_name, " ", src_skel.get_bone_global_pose(bi).origin)

	print("PROBE_DONE")
	quit(0)


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(10):
		await process_frame


func _save(shot: String) -> void:
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/%s.png" % shot)
	print("CAPTURED ", shot)
