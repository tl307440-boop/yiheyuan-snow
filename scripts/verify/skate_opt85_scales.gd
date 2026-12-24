extends SceneTree
## Dump bone scales / meshes and capture skate with skip enabled before mount.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _force_rest := false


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
	_hide_ui(main)
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var qa := Camera3D.new()
	qa.fov = 36.0
	main.add_child(qa)

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(false)
	for _w in range(16):
		await physics_frame
		await process_frame
	_dump("IDLE")
	await _shot(qa, "skate_opt85_scale_idle")

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)
	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	for _j in range(28):
		_hold()
		await physics_frame
		await process_frame
	_dump("SKIP_BEFORE_MOUNT")
	await _shot(qa, "skate_opt85_skip_before")

	# Force rest pose on every bone, still skating visually.
	_force_rest = true
	if _player.motion != null and _player.motion.tree != null:
		_player.motion.tree.active = false
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for i in skel.get_bone_count():
			skel.reset_bone_pose(i)
		skel.force_update_all_bone_transforms()
	for _k in range(8):
		_hold()
		await physics_frame
		await process_frame
	_dump("REST_POSE")
	await _shot(qa, "skate_opt85_rest_pose")

	print("OPT85_SCALES_DONE")
	quit(0)


func _hold() -> void:
	if _skate != null and _skate.owns_movement():
		_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity.x = 0.0
	_player.velocity.z = -0.4
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)
	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	if _force_rest:
		if _player.motion != null and _player.motion.tree != null:
			_player.motion.tree.active = false
		var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel != null:
			for i in skel.get_bone_count():
				skel.reset_bone_pose(i)
			skel.force_update_all_bone_transforms()


func _shot(qa: Camera3D, shot: String) -> void:
	var origin := _player.global_position
	qa.global_position = origin + Vector3(-2.15, 1.18, -2.25)
	qa.look_at(origin + Vector3(0.0, 0.55, 0.0), Vector3.UP)
	qa.current = true
	for _i in range(8):
		_hold()
		await physics_frame
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _dump(tag: String) -> void:
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " TREE ", _player.motion.tree.active if _player.motion and _player.motion.tree else false)
	if _player.motion != null and _player.motion._mixamo_player != null:
		print(tag, " ANIM ", _player.motion._mixamo_player.current_animation, " SRC_PLAYER ", _player.motion._src_player.get_path() if _player.motion._src_player else NodePath(), " HOST ", _player.motion._mixamo_player.get_path())
	if skel != null:
		var bad := 0
		for i in skel.get_bone_count():
			var sc := skel.get_bone_pose_scale(i)
			if sc.distance_to(Vector3.ONE) > 0.02:
				bad += 1
				print(tag, " SCALE ", skel.get_bone_name(i), " ", sc)
		print(tag, " BAD_SCALES ", bad, " BONES ", skel.get_bone_count())
		for bone in ["hips", "hem_l", "train", "ribbon_l", "locks", "silk_l"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print(tag, " ", bone, " POS ", skel.get_bone_pose_position(i), " SCALE ", skel.get_bone_pose_scale(i), " ROT ", skel.get_bone_pose_rotation(i))
	_dump_meshes(_player, tag)


func _dump_meshes(node: Node, tag: String) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible:
			print(tag, " MI ", mi.get_path(), " AABB ", mi.get_aabb(), " SKIN ", mi.skin != null)
	for child in node.get_children():
		_dump_meshes(child, tag)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
