extends SceneTree
## Compare idle front/back vs skating back to see if robe shred is a camera/stance issue.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _qa: Camera3D
var _hold_yaw78 := false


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
	_qa = Camera3D.new()
	_qa.fov = 36.0
	main.add_child(_qa)

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(false)
	for _w in range(16):
		await physics_frame
		await process_frame

	await _shot_off(Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt85_idle_front")
	await _shot_off(Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt85_idle_skatecam")
	await _shot_off(Vector3(1.85, 1.22, 2.05), Vector3(0.0, 0.70, 0.0), "skate_opt85_idle_back")

	_hold_yaw78 = true
	var char_root := _player.get_node_or_null("CharacterRoot") as Node3D
	if char_root != null:
		char_root.rotation.y = deg_to_rad(78.0)
		char_root.position.y = 0.108
	for _r in range(8):
		if char_root != null:
			char_root.rotation.y = deg_to_rad(78.0)
			char_root.position.y = 0.108
		await physics_frame
		await process_frame
	await _shot_off(Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt85_idle_yaw78")
	await _shot_off(Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt85_idle_yaw78_front")

	_hold_yaw78 = false
	if char_root != null:
		char_root.rotation = Vector3.ZERO
		char_root.position = Vector3.ZERO
	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)
	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	for _j in range(24):
		_hold()
		await physics_frame
		await process_frame
	await _shot_off(Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt85_skate_front")
	await _shot_off(Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt85_skate_backish")
	await _shot_off(Vector3(1.85, 1.22, 2.05), Vector3(0.0, 0.70, 0.0), "skate_opt85_skate_other")

	print("OPT85_VIEWS_DONE")
	quit(0)


func _hold() -> void:
	if _skate != null and _skate.owns_movement():
		_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity.x = 0.0
	_player.velocity.z = -0.4
	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)


func _shot_off(offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	_qa.global_position = origin + offset
	_qa.look_at(origin + look_off, Vector3.UP)
	_qa.current = true
	for _i in range(8):
		if _skate != null and _skate.is_skating():
			_hold()
		if _hold_yaw78:
			var char_root := _player.get_node_or_null("CharacterRoot") as Node3D
			if char_root != null:
				char_root.rotation.y = deg_to_rad(78.0)
				char_root.position.y = 0.108
		await physics_frame
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
