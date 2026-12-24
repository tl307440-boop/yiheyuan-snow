extends SceneTree
## A/B: game camera vs close camera, skate_clear lock, skate bones.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 40.0
	main.add_child(qa)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		_hold(player, skate)
		await physics_frame
		await process_frame

	_dump(player, "DEFAULT")
	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt67_ab_game")
	await _shot_close(qa, player, "skate_opt67_ab_close")

	_lock_clear(player, 0.0)
	for _a in range(10):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, "CLEAR0")
	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt67_ab_game_clear0")
	await _shot_close(qa, player, "skate_opt67_ab_close_clear0")

	_lock_clear(player, 1.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _b in range(10):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, "NOBONES_CLEAR1")
	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt67_ab_game_nobones")
	await _shot_close(qa, player, "skate_opt67_ab_close_nobones")
	print("skate_opt67_AB_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = 0.0


func _model(player: WalkerController) -> Node:
	var root := player.get_node_or_null("CharacterRoot")
	if root == null:
		return null
	if root.get_child_count() > 0:
		return root.get_child(0)
	return root


func _lock_clear(player: WalkerController, value: float) -> void:
	var model := _model(player)
	if model != null:
		model.set_meta("debug_lock_clear", value)
		model.set_meta("skate_clear", value)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_surface_override_material(s)
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("skate_clear", value)


func _dump(player: WalkerController, tag: String) -> void:
	var model := _model(player)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	print(tag, " PLAYER ", player.global_position, " ROOT ", root.global_position if root else Vector3.ZERO, " ROOT_ROT ", root.rotation if root else Vector3.ZERO)
	if model != null:
		print(tag, " MODEL ", (model as Node3D).global_position, " SCALE ", (model as Node3D).scale, " CLEAR_META ", model.get_meta("skate_clear", -1), " LOCK ", model.get_meta("debug_lock_clear", "none"))
	if mi != null:
		print(tag, " MI ", mi.global_position, " VIS ", mi.visible, " AABB ", mi.get_aabb(), " CULL ", mi.extra_cull_margin)
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " SHADER_CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " REST ", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"), " HIP ", (mat as ShaderMaterial).get_shader_parameter("skate_body"), " HIPREST ", (mat as ShaderMaterial).get_shader_parameter("skate_hip_rest"))
	var cam := player.get_camera()
	if cam != null:
		print(tag, " GAMECAM ", cam.global_position, " CURRENT ", cam.current)


func _shot_close(cam: Camera3D, player: Node3D, tag: String) -> void:
	cam.global_position = player.global_position + Vector3(1.85, 0.78, 1.95)
	cam.look_at(player.global_position + Vector3(0.02, 0.32, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag, " CAM ", cam.global_position)


func _save(tag: String) -> void:
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag)
