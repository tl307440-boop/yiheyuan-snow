extends SceneTree
## Working Forward+ views plus truck/wheel AABB for 50-50 grind.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _qa: Camera3D
var _hold := "glide"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(32):
		await process_frame
	_hide_ui(main)
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	_qa = Camera3D.new()
	_qa.fov = 36.0
	main.add_child(_qa)
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(true)
	for _w in range(14):
		await physics_frame
		await process_frame
	_skate.walk_tick_query()
	_skate.try_mount()
	_hold = "glide"
	for _j in range(28):
		_apply_hold()
		await physics_frame
		await process_frame
	print("VIEW player=", _player.global_position, " cam=", _player.get_camera())
	await _shot_player(Vector3(-2.25, 1.22, -2.35), Vector3(0.0, 0.58, 0.0), "skate_opt98_glide")
	await _shot_player(Vector3(-1.05, 0.38, -1.12), Vector3(0.02, 0.16, 0.0), "skate_opt98_feet")
	await _shot_player(Vector3(-0.42, 1.62, 0.92), Vector3(0.02, 0.14, 0.0), "skate_opt98_lookdown")

	var model := _player.get("_character_model") as Node3D
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _a in range(6):
		_apply_hold()
		await process_frame
	await _shot_player(Vector3(-2.25, 1.22, -2.35), Vector3(0.0, 0.58, 0.0), "skate_opt98_clear0")
	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	for _b in range(6):
		_apply_hold()
		await process_frame
	await _shot_player(Vector3(-2.25, 1.22, -2.35), Vector3(0.0, 0.58, 0.0), "skate_opt98_clear1")

	_hold = "grind"
	for _g in range(20):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_grind_aabb()
	await _cam_look(Vector3(8.15, -0.22, -29.55), Vector3(9.52, -0.52, -30.40), "skate_opt98_grind")
	await _cam_look(Vector3(8.35, -0.42, -30.05), Vector3(9.52, -0.60, -30.40), "skate_opt98_grind_close")
	await _cam_look(Vector3(9.52, 0.22, -29.55), Vector3(9.52, -0.58, -30.40), "skate_opt98_grind_groove")
	print("skate_opt98_VIEW_DONE")
	quit(0)


func _dump_grind_aabb() -> void:
	var top := float(_skate.get("_grind_top"))
	print("GRIND_TOP ", top, " RIDE ", _skate.get_grind_ride_y(), " PLAYER ", _player.global_position)
	var mount := _player.get_node_or_null("SkateboardMount")
	print("MOUNT yaw=", rad_to_deg((mount as Node3D).rotation.y) if mount else -1)
	for needle in ["skateboard_truck_F_mesh", "skateboard_truck_R_mesh", "skateboard_wheel_FL_mesh", "skateboard_wheel_FR_mesh", "skateboard_truck_F", "skateboard_truck_R"]:
		var n := _player.find_child(needle, true, false) as MeshInstance3D
		if n == null or n.mesh == null:
			print("MISS ", needle)
			continue
		var box := n.global_transform * n.mesh.get_aabb()
		print("AABB ", needle, " min=", box.position, " max=", box.position + box.size, " min_dy_top=", box.position.y - top)


func _apply_hold() -> void:
	if _hold == "glide":
		_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
		_player.velocity.x = 0.0
		_player.velocity.z = -0.4
	elif _hold == "grind":
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		_skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		_skate.set("_grind_top", -1.2 + 0.584)
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		_player.global_position = Vector3(9.52, _skate.get_grind_ride_y(), -30.4)
		_player.velocity = Vector3(0.0, 0.0, -2.4)


func _shot_player(offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	await _cam_look(origin + offset, origin + look_off, shot)


func _cam_look(from: Vector3, to: Vector3, shot: String) -> void:
	var pc := _player.get_camera()
	if pc != null:
		pc.current = false
	_qa.global_position = from
	_qa.look_at(to, Vector3.UP)
	_qa.current = true
	for _i in range(8):
		_apply_hold()
		if pc != null:
			pc.current = false
		_qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot, " player=", _player.global_position, " qa=", _qa.global_position)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer or node is CanvasItem:
		(node as CanvasItem).visible = false
	for child in node.get_children():
		_hide_ui(child)
