extends SceneTree
## Runtime facts + matched-camera A/B for robe shred, Mixamo, board, grind, zones.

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
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 42.0
	main.add_child(qa)

	_dump_mixamo_files()
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(16):
		await physics_frame
		await process_frame
	_dump(player, skate, "WALK")
	await _shot(qa, player, "skate_opt49_walk_front", Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.92, 0.0))
	await _shot(qa, player, "skate_opt49_walk_rear", Vector3(1.72, 0.78, 1.88), Vector3(0.04, 0.42, 0.0))

	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "SKATE")
	await _shot(qa, player, "skate_opt49_skate_front", Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.78, 0.0))
	await _shot(qa, player, "skate_opt49_skate_rear", Vector3(1.72, 0.78, 1.88), Vector3(0.04, 0.42, 0.0))
	await _shot(qa, player, "skate_opt49_skate_down", Vector3(0.18, 2.05, 0.42), Vector3(0.02, 0.10, 0.0))

	player._character_model.set_meta("debug_lock_clear", 0.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
		player.motion.debug_keep_tree = true
	for _k in range(20):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "IDLE_ONLY")
	await _shot(qa, player, "skate_opt49_idle_only", Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.78, 0.0))
	await _shot(qa, player, "skate_opt49_idle_only_rear", Vector3(1.72, 0.78, 1.88), Vector3(0.04, 0.42, 0.0))

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
		if player.motion.tree != null:
			player.motion.tree.active = false
	for _m in range(18):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "TREE_OFF")
	await _shot(qa, player, "skate_opt49_tree_off", Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.78, 0.0))

	print("SKATE_OPT49_DIAG_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity = Vector3.ZERO
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE


func _dump_mixamo_files() -> void:
	for path in [
		"res://assets/animations/mixamo/skate_idle.glb",
		"res://assets/animations/mixamo/skate_kickflip.glb",
		"res://assets/animations/mixamo/skate_ollie.glb"
	]:
		print("MIXAMO_EXISTS ", path, " ", ResourceLoader.exists(path))
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			print("MIXAMO_LOAD_FAIL ", path)
			continue
		var inst := packed.instantiate()
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		print("MIXAMO_SKEL ", path, " bones=", skel.get_bone_count() if skel else -1, " anims=", ap.get_animation_list() if ap else [])
		if skel != null:
			var names: PackedStringArray = PackedStringArray()
			for i in mini(skel.get_bone_count(), 12):
				names.append(skel.get_bone_name(i))
			print("MIXAMO_BONES ", names)
		if ap != null:
			for anim_name in ap.get_animation_list():
				var anim := ap.get_animation(anim_name)
				print("MIXAMO_CLIP ", anim_name, " len=", anim.length if anim else -1, " tracks=", anim.get_track_count() if anim else -1)
		inst.free()


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	var motion = player.motion
	var tree = motion.tree if motion != null else null
	var ap: AnimationPlayer = motion.get("_mixamo_player") if motion != null else null
	print(tag, " SKATING ", skate.is_skating() if skate else false, " MODE ", skate.mode if skate else -1)
	print(tag, " CLIP ", motion.get("_mixamo_clip") if motion else "", " SRC ", motion.get("_src_ready") if motion else false, " SKIP ", motion.debug_skip_skate_bones if motion else false)
	print(tag, " TREE_ACTIVE ", tree.active if tree else false, " PLAYER_ANIM ", ap.current_animation if ap else "", " PLAYING ", ap.is_playing() if ap else false)
	print(tag, " BOARD ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print(tag, " MESH_VIS ", mi.visible if mi else false, " AABB ", mi.get_aabb() if mi else AABB())
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone in ["hips", "spine", "upper_arm_l", "thigh_l", "foot_l", "hem_l", "train", "silk_l", "ribbon_l"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print(tag, " BONE ", bone, " ", skel.get_bone_global_pose(i).origin, " rot=", skel.get_bone_pose_rotation(i))
	var src: Skeleton3D = motion.get("_src_skel") if motion else null
	if src != null:
		var lf := src.find_bone("LeftFoot")
		if lf >= 0:
			print(tag, " SRC_FOOT_L ", src.get_bone_global_pose(lf).origin)


func _shot(qa: Camera3D, player: WalkerController, shot: String, offset: Vector3, look: Vector3) -> void:
	qa.global_position = player.global_position + offset
	qa.look_at(player.global_position + look, Vector3.UP)
	qa.current = true
	for _i in range(12):
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
