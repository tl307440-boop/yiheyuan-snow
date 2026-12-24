extends SceneTree
## Isolate skating robe shred: walk / idle-bones / shader / Mixamo.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _hold := ""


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
	_hold = "walk"
	for _w in range(18):
		await physics_frame
		await process_frame
	_dump("WALK")
	await _shot(qa, Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt77_iso_walk")

	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	_hold = "glide"
	for _j in range(36):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump("GLIDE_FULL")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.86, 0.0), "skate_opt77_iso_glide")
	await _shot(qa, Vector3(0.06, 2.22, -0.04), Vector3(0.02, 0.10, 0.02), "skate_opt77_iso_lookdown")

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	_player._character_model.set_meta("debug_lock_clear", 0.0)
	for _a in range(20):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump("SKIP_CLEAR0")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.86, 0.0), "skate_opt77_iso_skip_clear0")

	_player._character_model.set_meta("debug_lock_clear", 1.0)
	for _b in range(20):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump("SKIP_CLEAR1")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.86, 0.0), "skate_opt77_iso_skip_clear1")
	await _shot(qa, Vector3(0.06, 2.22, -0.04), Vector3(0.02, 0.10, 0.02), "skate_opt77_iso_skip_lookdown")

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = false
	_player._character_model.set_meta("debug_lock_clear", 0.0)
	for _c in range(22):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump("BONES_CLEAR0")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.86, 0.0), "skate_opt77_iso_bones_clear0")

	print("skate_opt77_ISO_DONE")
	quit(0)


func _apply_hold() -> void:
	if _player == null:
		return
	if _hold == "glide":
		if _skate != null and _skate.owns_movement():
			_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
		_player.velocity = Vector3(0.0, 0.0, -0.35)


func _shot(qa: Camera3D, offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	qa.global_position = origin + offset
	qa.look_at(origin + look_off, Vector3.UP)
	qa.current = true
	for _i in range(10):
		if _hold == "glide":
			_apply_hold()
		await physics_frame
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)


func _dump(tag: String) -> void:
	var board := _player.find_child("StreetSkateboard", true, false)
	var fallback := _player.find_child("FallbackDeck", true, false)
	var clip := _player.motion._mixamo_clip if _player.motion else ""
	var src := _player.motion._src_ready if _player.motion else false
	var skip := _player.motion.debug_skip_skate_bones if _player.motion else false
	var clear := float(_player._character_model.get_meta("skate_clear", -1.0)) if _player._character_model else -1.0
	print(tag, " BOARD ", board != null, " FALLBACK ", fallback != null, " CLIP ", clip, " SRC ", src, " SKIP ", skip, " CLEAR ", clear)
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for bone in ["hips", "head", "foot_l", "foot_r", "hand_l", "hand_r"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			print(tag, " BONE ", bone, " ", skel.get_bone_global_pose(i).origin)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
