extends SceneTree
## A/B current robe shred while skate pose stays live.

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
	for _j in range(40):
		_hold(player, skate)
		await physics_frame
		await process_frame

	_dump(player, skate, "CURRENT")
	await _shot(qa, player, skate, "skate_opt48_ab_current")

	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _k in range(20):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "CLEAR0")
	await _shot(qa, player, skate, "skate_opt48_ab_clear0")

	player._character_model.set_meta("debug_lock_clear", 1.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _m in range(22):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "SKIPBONES")
	await _shot(qa, player, skate, "skate_opt48_ab_skipbones")

	player._character_model.set_meta("debug_lock_clear", 0.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _n in range(20):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "CLEAR0_SKIP")
	await _shot(qa, player, skate, "skate_opt48_ab_clear0_skipbones")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
		player.motion.debug_identity_retarget = true
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _p in range(22):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "IDENTITY")
	await _shot(qa, player, skate, "skate_opt48_ab_identity")

	print("SKATE_OPT48_AB_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity = Vector3.ZERO
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " SKATING ", skate.is_skating() if skate else false, " MODE ", skate.mode if skate else -1, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SKIP ", player.motion.debug_skip_skate_bones if player.motion else false)
	print(tag, " WALK_VIS ", mi.visible if mi else false, " SKATE_VIS ", skate_mi.visible if skate_mi else false)
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	if skel != null:
		for bone in ["hips", "thigh_l", "foot_l", "foot_r", "hem_l", "train"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print(tag, " BONE ", bone, " ", skel.get_bone_global_pose(i).origin)


func _shot(qa: Camera3D, player: WalkerController, skate: SkateStateModule, shot: String) -> void:
	qa.global_position = player.global_position + Vector3(1.72, 0.78, 1.88)
	qa.look_at(player.global_position + Vector3(0.04, 0.42, 0.0), Vector3.UP)
	qa.current = true
	for _i in range(14):
		_hold(player, skate)
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
	qa.global_position = player.global_position + Vector3(0.18, 2.05, 0.42)
	qa.look_at(player.global_position + Vector3(0.02, 0.10, 0.0), Vector3.UP)
	for _j in range(10):
		_hold(player, skate)
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	img = root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s_down.png" % shot))
	print("CAPTURED ", shot, "_down")
