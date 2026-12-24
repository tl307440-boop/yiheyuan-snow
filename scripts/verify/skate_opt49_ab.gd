extends SceneTree
## Isolate skate robe: Mixamo bones vs shader clearance.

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
	for _i in range(24):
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
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(32):
		_hold(player, skate)
		await physics_frame
		await process_frame

	# Bones on, shader off.
	player._character_model.set_meta("debug_lock_clear", 0.0)
	player.motion.debug_skip_skate_bones = false
	for _a in range(18):
		_hold(player, skate)
		await physics_frame
		await process_frame
	print("BONES_ONLY hips=", _bone(player, "hips"), " arm=", _bone(player, "upper_arm_l"), " foot=", _bone(player, "foot_l"))
	await _shot(qa, player, "skate_opt49_bones_only", Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.78, 0.0))
	await _shot(qa, player, "skate_opt49_bones_only_rear", Vector3(1.72, 0.78, 1.88), Vector3(0.04, 0.42, 0.0))
	await _shot(qa, player, "skate_opt49_bones_only_down", Vector3(0.18, 2.05, 0.42), Vector3(0.02, 0.10, 0.0))

	# Bones off, shader on.
	player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 1.0)
	for _b in range(18):
		_hold(player, skate)
		await physics_frame
		await process_frame
	print("SHADER_ONLY clear locked")
	await _shot(qa, player, "skate_opt49_shader_only", Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.78, 0.0))
	await _shot(qa, player, "skate_opt49_shader_only_rear", Vector3(1.72, 0.78, 1.88), Vector3(0.04, 0.42, 0.0))
	await _shot(qa, player, "skate_opt49_shader_only_down", Vector3(0.18, 2.05, 0.42), Vector3(0.02, 0.10, 0.0))

	# Kickflip with current full pipeline.
	player.motion.debug_skip_skate_bones = false
	player._character_model.set_meta("debug_lock_clear", 1.0)
	skate.mode = SkateStateModule.Mode.GLIDE
	skate.call("_do_ollie")
	for _e in range(8):
		_hold(player, skate)
		await physics_frame
		await process_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_dur", 0.56)
	for _f in range(12):
		_hold(player, skate)
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		await physics_frame
		await process_frame
	print("KICK clip=", player.motion.get("_mixamo_clip"), " foot_l=", _bone(player, "foot_l"), " foot_r=", _bone(player, "foot_r"), " hand_l=", _bone(player, "hand_l"))
	var src: Skeleton3D = player.motion.get("_src_skel")
	if src != null:
		print("KICK SRC_L ", src.get_bone_global_pose(src.find_bone("LeftFoot")).origin, " SRC_R ", src.get_bone_global_pose(src.find_bone("RightFoot")).origin)
		print("KICK SRC_HAND_L ", src.get_bone_global_pose(src.find_bone("LeftHand")).origin)
	await _shot(qa, player, "skate_opt49_kickflip", Vector3(-1.72, 1.08, -1.55), Vector3(0.0, 0.55, 0.0))

	print("SKATE_OPT49_AB_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity = Vector3.ZERO
	if skate.mode != SkateStateModule.Mode.TRICK and skate.mode != SkateStateModule.Mode.JUMP_1:
		skate.mode = SkateStateModule.Mode.GLIDE


func _bone(player: WalkerController, name: String) -> Vector3:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var i := skel.find_bone(name)
	return skel.get_bone_global_pose(i).origin if i >= 0 else Vector3.ZERO


func _shot(qa: Camera3D, player: WalkerController, shot: String, offset: Vector3, look: Vector3) -> void:
	qa.global_position = player.global_position + offset
	qa.look_at(player.global_position + look, Vector3.UP)
	qa.current = true
	for _i in range(12):
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
