extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(20):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("MI ", mi)
	if mi != null:
		print("VISIBLE ", mi.visible, " SKIN ", mi.skin != null)
		var mat := mi.get_active_material(0)
		print("ACTIVE ", mat)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("SHADER ", sm.shader.resource_path if sm.shader else "none")
			print("CLEAR ", sm.get_shader_parameter("skate_clear"))
			print("BODY ", sm.get_shader_parameter("skate_body"))
			print("HANDL ", sm.get_shader_parameter("skate_hand_l"))
			print("HEAD ", sm.get_shader_parameter("skate_head"))
		var over := mi.get_surface_override_material(0)
		print("OVERRIDE ", over)
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	print("SKATE_MI ", skate_mi, " vis ", skate_mi.visible if skate_mi else false)
	var shell := player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	print("SHELL ", shell, " vis ", shell.visible if shell else false)
	# Force an unmistakable collapse so we can see whether the vertex shader owns the rendered mesh.
	if mi != null:
		var mat2 := mi.get_surface_override_material(0)
		if mat2 is ShaderMaterial:
			(mat2 as ShaderMaterial).set_shader_parameter("skate_clear", 1.0)
	player.set_movement_enabled(false)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = player.global_position + Vector3(1.62, 0.70, 1.78)
	cam.look_at(player.global_position + Vector3(0.04, 0.38, 0.0), Vector3.UP)
	cam.current = true
	for _k in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://screenshots/realism/skate_opt41_probe.png"))
	print("PROBE_DONE")
	quit(0)
