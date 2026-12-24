extends SceneTree
## Forward+ capture: robe clearance, Mixamo crouch/kickflip, grind seat, ice/snow.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _hold := ""
var _player: WalkerController
var _skate: SkateStateModule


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
	_hide_weather_snow(main)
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
	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	_hold = "glide"
	for _j in range(42):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	print("CLIP ", _player.motion._mixamo_clip if _player.motion else "", " SRC ", _player.motion._src_ready if _player.motion else false)
	print("BOARD ", _player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", _player.find_child("FallbackDeck", true, false) != null)
	_dump_bones("GLIDE")
	await _shot_player(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.72, 0.0), "skate_opt80_glide")
	await _shot_player(qa, Vector3(0.18, 2.05, 0.92), Vector3(0.04, 0.10, 0.02), "skate_opt80_lookdown")
	await _shot_player(qa, Vector3(-2.45, 1.22, -2.35), Vector3(0.0, 0.70, 0.0), "skate_opt80_body")
	await _shot_player(qa, Vector3(2.15, 1.12, 2.25), Vector3(0.0, 0.68, 0.0), "skate_opt80_front")
	if _player.get_camera() != null:
		_player.get_camera().current = true
	await _save("skate_opt80_game")
	qa.current = true

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GLIDE
		_skate.call("_do_ollie")
		for _e in range(8):
			_player.global_position.x = 5.0
			_player.global_position.z = -74.2
			await physics_frame
			await process_frame
		_skate.set("_air_used_trick", false)
		_skate.call("_begin_trick")
		_skate.set("_trick_name", "kickflip")
	_hold = "kickflip"
	for _f in range(16):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	print("KICK CLIP ", _player.motion._mixamo_clip if _player.motion else "", " Y ", _player.global_position.y)
	var board_mesh := _player.find_child("BoardMesh", true, false) as Node3D
	var board := _player.find_child("StreetSkateboard", true, false) as Node3D
	print("KICK_BOARD_Y ", board.global_position.y if board else -1, " SPIN ", board_mesh.rotation if board_mesh else Vector3.ZERO)
	_dump_bones("KICK")
	await _shot_player(qa, Vector3(-2.05, 1.18, -2.05), Vector3(0.02, 0.70, 0.0), "skate_opt80_kickflip")
	await _shot_player(qa, Vector3(2.05, 1.12, 2.10), Vector3(0.0, 0.66, 0.0), "skate_opt80_kickflip_front")

	_hold = "grind"
	for _g in range(22):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	print("GRIND_Y player=", _player.global_position.y, " ride=", _skate.call("get_grind_ride_y") if _skate else -1, " board=", board.global_position if board else Vector3.ZERO)
	_dump_grind_contact()
	await _cam_look(qa, Vector3(8.18, -0.18, -29.55), Vector3(9.52, -0.58, -30.40))
	await _save("skate_opt80_grind")
	await _cam_look(qa, Vector3(8.78, -0.52, -30.18), Vector3(9.52, -0.64, -30.40))
	await _save("skate_opt80_grind_close")
	await _cam_look(qa, Vector3(9.18, -0.28, -30.05), Vector3(9.52, -0.62, -30.42))
	await _save("skate_opt80_grind_top")
	await _cam_look(qa, Vector3(8.35, -0.05, -29.55), Vector3(9.52, -0.42, -30.40))
	await _save("skate_opt80_grind_rider")

	_hold = "glide"
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GLIDE
	await _cam_look(qa, Vector3(3.4, -0.42, -72.6), Vector3(5.0, -1.18, -74.4))
	await _save("skate_opt80_bare_ice")
	await _cam_look(qa, Vector3(6.4, -0.28, -70.4), Vector3(8.4, -0.86, -69.4))
	await _save("skate_opt80_shore_snow")
	await _cam_look(qa, Vector3(4.2, -0.18, -72.2), Vector3(8.7, -0.86, -69.6))
	await _save("skate_opt80_zone_split")
	var bird := Vector3(5.0, -1.05, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.2, -74.2))
		if found.is_finite():
			bird = found + Vector3(0.0, 0.12, 0.0)
	await _cam_look(qa, bird + Vector3(0.55, 0.22, 0.62), bird)
	await _save("skate_opt80_pigeon")

	print("skate_opt80_CAPTURE_DONE")
	quit(0)


func _apply_hold() -> void:
	if _player == null:
		return
	if _hold == "glide":
		if _skate != null and _skate.owns_movement():
			_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
		_player.velocity.x = 0.0
		_player.velocity.z = -0.4
	elif _hold == "kickflip" and _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
		_player.global_position = Vector3(5.0, -0.58, -74.2)
		_player.velocity = Vector3.ZERO
	elif _hold == "grind" and _skate != null:
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		_skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		_skate.set("_grind_top", -0.616)
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		_player.global_position = Vector3(9.52, float(_skate.call("get_grind_ride_y")), -30.4)
		_player.velocity = Vector3(0.0, 0.0, -2.8)


func _shot_player(qa: Camera3D, offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	await _cam_look(qa, origin + offset, origin + look_off)
	await _save(shot)


func _cam_look(qa: Camera3D, from: Vector3, to: Vector3) -> void:
	qa.global_position = from
	qa.look_at(to, Vector3.UP)
	qa.current = true
	for _i in range(8):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()


func _save(shot: String) -> void:
	for _i in range(6):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)


func _hide_weather_snow(node: Node) -> void:
	if node is GPUParticles3D:
		var n := String(node.name)
		if n.contains("Snow") or n.contains("Foreground") or n.contains("Background"):
			(node as GPUParticles3D).emitting = false
			(node as GPUParticles3D).visible = false
	for child in node.get_children():
		_hide_weather_snow(child)


func _dump_bones(tag: String) -> void:
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for bone in ["hips", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "head"]:
		var i := skel.find_bone(bone)
		if i < 0:
			continue
		var world := skel.global_transform * skel.get_bone_global_pose(i).origin
		print(tag, " ", bone, " REL ", world - _player.global_position)


func _dump_grind_contact() -> void:
	var board := _player.find_child("StreetSkateboard", true, false) as Node3D
	if board == null:
		return
	var stack: Array[Node] = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var nm := String(n.name).to_lower()
		if n is MeshInstance3D and (nm.contains("wheel") and nm.ends_with("_mesh") or nm.contains("truck") and nm.ends_with("_mesh")):
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var box: AABB = mi.global_transform * mi.mesh.get_aabb()
				print("GRIND_MESH ", mi.name, " Y ", box.position.y, "..", box.position.y + box.size.y, " X ", box.position.x, "..", box.position.x + box.size.x)
		for c in n.get_children():
			stack.append(c)
	var coping := current_scene.find_child("CopingBody", true, false) as MeshInstance3D
	if coping != null and coping.mesh != null:
		print("COPING ", coping.global_transform * coping.mesh.get_aabb())
