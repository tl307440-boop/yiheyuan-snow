extends SceneTree
## Isolate whether the board is rendered, occluded, or camera-missed.


func _initialize() -> void:
	DisplayServer.window_set_position(Vector2i(-3600, -200))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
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
	_hide_ui(main)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var tp := player.get_node_or_null("ThirdPersonRig/SpringArm3D/ThirdPersonCamera") as Camera3D
	var qa := Camera3D.new()
	qa.fov = 34.0
	main.add_child(qa)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(10):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		player.velocity = Vector3.ZERO
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame

	var mount := player.find_child("SkateboardMount", true, false) as Node3D
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var smi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	print("ISO mount_tree=", mount.is_visible_in_tree() if mount else false, " board_tree=", board.is_visible_in_tree() if board else false)
	print("ISO walk=", walk.visible if walk else false, " skate_mesh=", smi.visible if smi else false)
	if smi != null:
		var mat := smi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("ISO clear=", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " shader=", (mat as ShaderMaterial).shader.resource_path)

	await _shot(player, tp, qa, Vector3(-1.15, 0.28, -1.22), Vector3(0.04, 0.12, 0.0), out_dir.path_join("skate_opt100_iso_full.png"))

	if walk != null:
		walk.visible = false
	if smi != null:
		smi.visible = false
	var model := player.get("_character_model") as Node3D
	if model != null:
		model.visible = false
	await _shot(player, tp, qa, Vector3(-1.15, 0.28, -1.22), Vector3(0.04, 0.12, 0.0), out_dir.path_join("skate_opt100_iso_board.png"))
	await _shot(player, tp, qa, Vector3(-2.05, 0.92, -2.15), Vector3(0.0, 0.28, 0.0), out_dir.path_join("skate_opt100_iso_board_wide.png"))
	print("skate_opt100_ISO_DONE")
	quit(0)


func _shot(player: WalkerController, tp: Camera3D, qa: Camera3D, offset: Vector3, look_off: Vector3, path: String) -> void:
	if player.get_camera() != null:
		player.get_camera().current = false
	if tp != null:
		tp.current = false
	qa.global_position = player.global_position + offset
	qa.look_at(player.global_position + look_off, Vector3.UP)
	qa.current = true
	for _i in range(8):
		if player.get_camera() != null:
			player.get_camera().current = false
		if tp != null:
			tp.current = false
		qa.current = true
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("ISO_CAPTURED ", path)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	elif node is Control:
		(node as Control).visible = false
	for child in node.get_children():
		_hide_ui(child)
