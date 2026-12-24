extends SceneTree
## A/B: robe shred source — shader vs Mixamo vs intact walk mesh.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 46.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame

	player.set_movement_enabled(false)
	_dump(player, "CURRENT")
	await _cam_look(qa, player.global_position + Vector3(1.72, 0.78, 1.88), player.global_position + Vector3(0.04, 0.42, 0.0))
	await _save("skate_opt43_ab_current")

	if player._character_model != null:
		player._character_model.set_meta("debug_lock_clear", 0.0)
	for _k in range(16):
		await process_frame
	_dump(player, "CLEAR0")
	await _cam_look(qa, player.global_position + Vector3(1.72, 0.78, 1.88), player.global_position + Vector3(0.04, 0.42, 0.0))
	await _save("skate_opt43_ab_clear0")

	if player._character_model != null:
		player._character_model.set_meta("debug_lock_clear", 1.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _m in range(20):
		await process_frame
	_dump(player, "SKIPBONES")
	await _cam_look(qa, player.global_position + Vector3(1.72, 0.78, 1.88), player.global_position + Vector3(0.04, 0.42, 0.0))
	await _save("skate_opt43_ab_skipbones")

	if player._character_model != null:
		player._character_model.set_meta("debug_lock_clear", 0.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _n in range(16):
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.72, 0.78, 1.88), player.global_position + Vector3(0.04, 0.42, 0.0))
	await _save("skate_opt43_ab_clear0_skipbones")

	print("SKATE_OPT43_AB_DONE")
	quit(0)


func _dump(player: WalkerController, tag: String) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " MOTION_CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false, " SKIP ", player.motion.debug_skip_skate_bones if player.motion else false)
	if mi != null:
		print(tag, " MESH_AABB ", mi.get_aabb(), " VIS ", mi.visible, " SURF ", mi.mesh.get_surface_count() if mi.mesh else 0)
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print(tag, " CLEAR ", sm.get_shader_parameter("skate_clear"), " ORIGIN ", sm.get_shader_parameter("skate_origin"), " BODY ", sm.get_shader_parameter("skate_body"), " HEAD ", sm.get_shader_parameter("skate_head"), " FOOTL ", sm.get_shader_parameter("skate_foot_l"), " FOOTR ", sm.get_shader_parameter("skate_foot_r"))
	if skel != null:
		for bone in ["hips", "head", "foot_l", "foot_r", "hem_l", "hem_r", "train", "silk_l", "ribbon_l"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print(tag, " BONE ", bone, " ", skel.get_bone_global_pose(i).origin)
	var board := player.find_child("StreetSkateboard", true, false)
	print(tag, " BOARD ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	print(tag, " PLAY_ICE ", current_scene.find_child("PlayIceDetail", true, false) != null)


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(12):
		cam.current = true
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	var qa := current_scene.get_node_or_null("SkateQaCam") as Camera3D if current_scene != null else null
	for _i in range(10):
		if qa != null:
			qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
