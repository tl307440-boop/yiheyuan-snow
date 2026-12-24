extends SceneTree
## Off-screen Forward+ capture: planted rider, hem clearance, grind seat, ice/snow.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _qa: Camera3D
var _tp: Camera3D
var _hold := "glide"


func _initialize() -> void:
	DisplayServer.window_set_position(Vector2i(-3600, -200))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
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
	_tp = _player.get_node_or_null("ThirdPersonRig/SpringArm3D/ThirdPersonCamera") as Camera3D
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	_qa = Camera3D.new()
	_qa.fov = 34.0
	main.add_child(_qa)

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(false)
	for _w in range(16):
		await physics_frame
		await process_frame
	await _shot_player(Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt100_idle")

	_player.set_movement_enabled(true)
	_skate.walk_tick_query()
	_skate.try_mount()
	_hold = "glide"
	for _j in range(28):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump("GLIDE")
	await _shot_player(Vector3(-2.05, 0.92, -2.15), Vector3(0.0, 0.28, 0.0), "skate_opt100_glide")
	await _shot_player(Vector3(-1.15, 0.28, -1.22), Vector3(0.04, 0.12, 0.0), "skate_opt100_feet")
	await _shot_player(Vector3(-0.42, 1.55, 0.72), Vector3(0.02, 0.16, 0.0), "skate_opt100_lookdown")
	await _shot_player(Vector3(2.05, 0.88, 2.15), Vector3(0.0, 0.26, 0.0), "skate_opt100_front")

	_hold = "kickflip"
	for _f in range(16):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump("KICK")
	await _shot_player(Vector3(-2.85, 0.95, -2.55), Vector3(0.02, 0.32, 0.0), "skate_opt100_kickflip")
	await _shot_player(Vector3(2.75, 0.92, 2.45), Vector3(0.0, 0.30, 0.0), "skate_opt100_kickflip_front")

	_hold = "grind"
	for _g in range(18):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump("GRIND")
	_dump_grind()
	await _cam_look(Vector3(8.15, -0.22, -29.35), Vector3(9.52, -0.58, -30.40), "skate_opt100_grind")
	await _cam_look(Vector3(8.55, -0.48, -30.15), Vector3(9.52, -0.64, -30.40), "skate_opt100_grind_close")
	await _cam_look(Vector3(9.22, -0.42, -29.95), Vector3(9.52, -0.66, -30.40), "skate_opt100_grind_groove")
	await _cam_look(Vector3(7.85, 0.18, -28.95), Vector3(9.52, -0.28, -30.40), "skate_opt100_grind_rider")

	_hold = "glide"
	for _h in range(10):
		_apply_hold()
		await physics_frame
		await process_frame
	await _cam_look(Vector3(2.6, -0.55, -76.8), Vector3(4.4, -1.16, -78.6), "skate_opt100_bare_ice")
	await _cam_look(Vector3(6.6, -0.18, -70.4), Vector3(9.4, -0.88, -68.8), "skate_opt100_shore_snow")
	await _cam_look(Vector3(4.6, -0.22, -73.4), Vector3(8.8, -0.90, -70.2), "skate_opt100_zone_split")
	var bird := Vector3(5.0, -1.05, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.2, -74.2))
		if found.is_finite():
			bird = found + Vector3(0.0, 0.12, 0.0)
	await _cam_look(bird + Vector3(0.55, 0.22, 0.62), bird, "skate_opt100_pigeon")
	print("SNOW_ICE ", IceSurfaceQuery.snow_mask_at(5.0, -74.2), " SNOW_SHORE ", IceSurfaceQuery.snow_mask_at(8.6, -69.4))
	print("skate_opt100_CAPTURE_DONE")
	quit(0)


func _dump(tag: String) -> void:
	print("==== ", tag, " ====")
	print("BOARD ", _player.find_child("StreetSkateboard", true, false) != null)
	print("CLIP ", _player.motion._mixamo_clip if _player.motion else "", " SRC ", _player.motion._src_ready if _player.motion else false)
	var root := _player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("CHAR_Y ", root.position.y)
	var rig := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		print("HIP_POSE ", rig.get_bone_pose_position(rig.find_bone("hips")))
		for bone in ["foot_l", "foot_r"]:
			var i := rig.find_bone(bone)
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " rel_y=", world.y - _player.global_position.y)
	var board := _player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		var deck := board.find_child("skateboard_mesh", true, false) as MeshInstance3D
		if deck != null and deck.mesh != null:
			var box := deck.global_transform * deck.mesh.get_aabb()
			print("DECK_TOP ", box.position.y + box.size.y, " BOARD_VIS ", board.is_visible_in_tree())


func _dump_grind() -> void:
	var top := float(_skate.get("_grind_top"))
	print("GRIND ride=", _skate.get_grind_ride_y(), " top=", top)
	for needle in ["skateboard_truck_F_mesh", "skateboard_truck_R_mesh", "skateboard_wheel_FL_mesh", "skateboard_wheel_FR_mesh"]:
		var n := _player.find_child(needle, true, false) as MeshInstance3D
		if n == null or n.mesh == null:
			continue
		var box := n.global_transform * n.mesh.get_aabb()
		print("AABB ", needle, " min_y=", box.position.y, " dy_top=", box.position.y - top)


func _apply_hold() -> void:
	_player.velocity = Vector3.ZERO
	if _hold == "glide":
		_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
	elif _hold == "kickflip":
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
		_player.global_position = Vector3(5.0, -0.58, -74.2)
	elif _hold == "grind":
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		_skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		_skate.set("_grind_top", -1.2 + 0.584)
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		_player.global_position = Vector3(9.52, _skate.get_grind_ride_y(), -30.4)


func _shot_player(offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	await _cam_look(origin + offset, origin + look_off, shot)


func _cam_look(from: Vector3, to: Vector3, shot: String) -> void:
	if _player.get_camera() != null:
		_player.get_camera().current = false
	if _tp != null:
		_tp.current = false
	_qa.global_position = from
	_qa.look_at(to, Vector3.UP)
	_qa.current = true
	for _i in range(10):
		_apply_hold()
		if _player.get_camera() != null:
			_player.get_camera().current = false
		if _tp != null:
			_tp.current = false
		_qa.current = true
		_hide_ui(current_scene)
		await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		print("CAPTURE_FAIL ", shot)
		return
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot, " player=", _player.global_position)


func _hide_ui(node: Node) -> void:
	if node == null:
		return
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	elif node is Control:
		(node as Control).visible = false
	for child in node.get_children():
		_hide_ui(child)
