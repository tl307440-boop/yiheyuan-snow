extends SceneTree
## Forward+ capture after board/bird PBR, robe, Mixamo, grind and zone fixes.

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
	_dump_contact("GLIDE")
	await _shot_player(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt83_glide")
	await _shot_player(qa, Vector3(-0.78, 0.38, -0.92), Vector3(0.02, 0.12, 0.0), "skate_opt83_feet")
	await _shot_player(qa, Vector3(-0.55, 1.72, 1.15), Vector3(0.02, 0.10, 0.0), "skate_opt83_lookdown")
	await _shot_player(qa, Vector3(-2.45, 1.22, -2.35), Vector3(0.0, 0.58, 0.0), "skate_opt83_body")
	await _shot_player(qa, Vector3(2.15, 1.12, 2.25), Vector3(0.0, 0.55, 0.0), "skate_opt83_front")
	if _player.get_camera() != null:
		_player.get_camera().current = true
	await _save("skate_opt83_game")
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
	_dump_contact("KICK")
	await _shot_player(qa, Vector3(-2.35, 0.85, -2.25), Vector3(0.02, 0.28, 0.0), "skate_opt83_kickflip")
	await _shot_player(qa, Vector3(2.15, 0.82, 2.20), Vector3(0.0, 0.26, 0.0), "skate_opt83_kickflip_front")

	_hold = "grind"
	for _g in range(22):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	print("GRIND_Y player=", _player.global_position.y, " ride=", _skate.call("get_grind_ride_y") if _skate else -1)
	_dump_grind_contact()
	await _cam_look(qa, Vector3(8.18, -0.18, -29.55), Vector3(9.52, -0.58, -30.40))
	await _save("skate_opt83_grind")
	await _cam_look(qa, Vector3(8.86, -0.54, -30.22), Vector3(9.52, -0.64, -30.40))
	await _save("skate_opt83_grind_close")
	await _cam_look(qa, Vector3(9.52, -0.18, -30.05), Vector3(9.52, -0.64, -30.42))
	await _save("skate_opt83_grind_top")
	await _cam_look(qa, Vector3(8.42, -0.08, -29.62), Vector3(9.52, -0.42, -30.40))
	await _save("skate_opt83_grind_rider")

	_hold = "glide"
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GLIDE
	await _cam_look(qa, Vector3(3.4, -0.42, -72.6), Vector3(5.0, -1.18, -74.4))
	await _save("skate_opt83_bare_ice")
	await _cam_look(qa, Vector3(6.4, -0.28, -70.4), Vector3(8.4, -0.86, -69.4))
	await _save("skate_opt83_shore_snow")
	await _cam_look(qa, Vector3(4.2, -0.18, -72.2), Vector3(8.7, -0.86, -69.6))
	await _save("skate_opt83_zone_split")
	var bird := Vector3(5.0, -1.05, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.2, -74.2))
		if found.is_finite():
			bird = found + Vector3(0.0, 0.12, 0.0)
	await _cam_look(qa, bird + Vector3(0.55, 0.22, 0.62), bird)
	await _save("skate_opt83_pigeon")
	print("SNOW_ICE ", IceSurfaceQuery.snow_mask_at(5.0, -74.2), " SNOW_SHORE ", IceSurfaceQuery.snow_mask_at(8.6, -69.4), " LIVE ", _skate.snow_mask if _skate else -1)
	print("skate_opt83_CAPTURE_DONE")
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


func _dump_contact(tag: String) -> void:
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	var board := _player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if board != null and board.mesh != null:
		var box: AABB = board.global_transform * board.mesh.get_aabb()
		print(tag, " DECK_TOP ", box.position.y + box.size.y)
	if skel == null:
		return
	for bone in ["foot_l", "foot_r", "hips", "head"]:
		var i := skel.find_bone(bone)
		if i < 0:
			continue
		var world := skel.global_transform * skel.get_bone_global_pose(i).origin
		print(tag, " ", bone, " REL ", world - _player.global_position)


func _dump_grind_contact() -> void:
	var truck := _player.find_child("skateboard_truck_F_mesh", true, false) as MeshInstance3D
	var wheel := _player.find_child("skateboard_wheel_FL_mesh", true, false) as MeshInstance3D
	if truck != null and truck.mesh != null:
		var box: AABB = truck.global_transform * truck.mesh.get_aabb()
		print("GRIND_TRUCK_BOTTOM ", box.position.y, " TOP ", box.position.y + box.size.y)
	if wheel != null and wheel.mesh != null:
		var box: AABB = wheel.global_transform * wheel.mesh.get_aabb()
		print("GRIND_WHEEL_BOTTOM ", box.position.y, " TOP ", box.position.y + box.size.y, " CX ", box.position.x + box.size.x * 0.5)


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
