extends SceneTree
## Forward+ acceptance: intact robe, Mixamo tricks, grind contact, ice/snow split.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _freeze_player: WalkerController
var _freeze_skate: SkateStateModule
var _freeze_trick := false
var _freeze_grind := false
var _kick_y := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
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
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 38.0
	main.add_child(qa)
	_freeze_player = player
	_freeze_skate = skate

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(18):
		await physics_frame
		await process_frame
	await _cam_look_player(qa, player, Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.86, 0.0))
	await _save("skate_opt68_walk")

	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(42):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "GLIDE")
	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt68_3p_game", false)
	if player.get_camera() != null:
		player.get_camera().current = false
	await _cam_look_player(qa, player, Vector3(-1.62, 1.02, -1.78), Vector3(0.0, 0.78, 0.0))
	await _save("skate_opt68_3p")
	await _cam_look_player(qa, player, Vector3(1.72, 0.96, 1.68), Vector3(0.0, 0.72, 0.0))
	await _save("skate_opt68_3p_front")
	await _cam_look_player(qa, player, Vector3(0.42, 1.18, 0.58), Vector3(0.04, 0.16, 0.02))
	await _save("skate_opt68_lookdown")
	await _cam_look_player(qa, player, Vector3(0.92, 0.38, 0.86), Vector3(0.04, 0.12, 0.02))
	await _save("skate_opt68_deck")
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		await _cam_look(qa, board.global_position + Vector3(0.62, 0.28, 0.54), board.global_position + Vector3(0.0, 0.06, 0.0))
		await _save("skate_opt68_board")

	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(8):
			_hold_xz(player)
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(16):
			_hold_kickflip(player, skate)
			await physics_frame
			await process_frame
		_kick_y = player.global_position.y
		_freeze_trick = true
		_dump(player, skate, "KICKFLIP")
		await _cam_look_player(qa, player, Vector3(-1.85, 0.92, -1.72), Vector3(0.0, 0.62, 0.0))
		await _save("skate_opt68_kickflip")
		await _cam_look_player(qa, player, Vector3(1.92, 0.88, 1.64), Vector3(0.0, 0.58, 0.0))
		await _save("skate_opt68_kickflip_front")
		if player.get_camera() != null:
			player.get_camera().current = true
		await _save("skate_opt68_kickflip_game", false)
		if player.get_camera() != null:
			player.get_camera().current = false
		_freeze_trick = false

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.global_position = Vector3(9.52, -0.580, -30.4)
	player.velocity = Vector3(0.0, 0.0, -3.4)
	player.set_look_angles(PI, deg_to_rad(-24.0))
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		if not skate.owns_movement():
			skate.try_mount()
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.662)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(24):
		_hold_grind(player, skate)
		await physics_frame
		await process_frame
	_freeze_grind = true
	_dump(player, skate, "GRIND")
	await _cam_look_player(qa, player, Vector3(-1.55, 1.05, -1.35), Vector3(0.0, 0.62, 0.0))
	await _save("skate_opt68_grind_rider")
	await _cam_look(qa, Vector3(8.18, -0.28, -29.55), Vector3(9.50, -0.62, -30.42))
	await _save("skate_opt68_grind_close")
	await _cam_look(qa, Vector3(8.72, -0.48, -30.18), Vector3(9.50, -0.64, -30.46))
	await _save("skate_opt68_grind_contact")
	if player.get_camera() != null:
		player.set_look_angles(PI, deg_to_rad(-16.0))
		player.get_camera().current = true
	await _save("skate_opt68_grind_game", false)
	if player.get_camera() != null:
		player.get_camera().current = false
	_freeze_grind = false

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = false
	await _cam_look(qa, Vector3(8.42, -0.28, -29.85), Vector3(9.52, -0.64, -30.42))
	await _save("skate_opt68_grind_stone")
	await _cam_look(qa, Vector3(9.18, -0.46, -30.05), Vector3(9.52, -0.66, -30.72))
	await _save("skate_opt68_grind_groove")
	await _cam_look(qa, Vector3(3.15, -0.18, -75.6), Vector3(5.15, -1.18, -77.2))
	await _save("skate_opt68_bare_ice")
	await _cam_look(qa, Vector3(6.35, -0.28, -25.4), Vector3(8.55, -1.02, -22.6))
	await _save("skate_opt68_shore_snow")
	await _cam_look(qa, Vector3(4.15, -0.22, -28.8), Vector3(8.75, -1.08, -23.2))
	await _save("skate_opt68_zone_split")
	await _cam_look(qa, Vector3(1.6, 0.05, -79.2), Vector3(5.0, -1.16, -83.0))
	await _save("skate_opt68_open_zone")

	player.visible = true
	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	await _cam_look(qa, bird + Vector3(0.78, 0.26, 0.68), bird + Vector3(0.0, 0.12, 0.0))
	await _save("skate_opt68_pigeon")
	print("SNOW ice ", IceSurface.snow_mask_at(5.0, -76.0), " shore ", IceSurface.snow_mask_at(8.55, -23.4), " split ", IceSurface.snow_mask_at(6.4, -22.4), " open ", IceSurface.snow_mask_at(-8.0, -90.0))
	print("skate_opt68_CAPTURE_DONE")
	quit(0)


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print(tag, " MODE ", skate.mode if skate else -1, " POS ", player.global_position)
	print(tag, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	print(tag, " TRICK ", skate.get("_trick_name") if skate else "", " T ", skate.get("_trick_t") if skate else -1)
	print(tag, " BOARD ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var walk_mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if walk_mi != null:
		var wmat := walk_mi.get_surface_override_material(0)
		if wmat is ShaderMaterial:
			print(tag, " CLEAR ", (wmat as ShaderMaterial).get_shader_parameter("skate_clear"))
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		print(tag, " BOARD_POS ", board.global_position)
	if skate != null:
		print(tag, " GRIND_TOP ", skate.get("_grind_top"), " RIDE ", skate.call("get_grind_ride_y") if skate.has_method("get_grind_ride_y") else -1)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone in ["hips", "head", "upper_arm_l", "foot_l", "hand_l"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print(tag, " BONE ", bone, " ", skel.get_bone_global_pose(i).origin)


func _hold_glide(player: WalkerController, skate: SkateStateModule) -> void:
	_hold_xz(player)
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE


func _hold_kickflip(player: WalkerController, skate: SkateStateModule) -> void:
	_hold_xz(player)
	if _freeze_trick:
		player.global_position.y = _kick_y
	if skate == null:
		return
	skate.mode = SkateStateModule.Mode.TRICK
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_t", 0.34)
	skate.set("_air_used_trick", true)
	skate.set("_hang_left", 0.40)
	player.velocity.y = 0.0 if _freeze_trick else maxf(player.velocity.y, 1.6)


func _hold_grind(player: WalkerController, skate: SkateStateModule) -> void:
	if skate == null:
		return
	skate.mode = SkateStateModule.Mode.GRIND
	var ride_y := -0.660
	if skate.has_method("get_grind_ride_y"):
		ride_y = float(skate.call("get_grind_ride_y"))
	player.global_position = Vector3(9.52, ride_y, -30.4)
	player.velocity = Vector3(0.0, 0.0, -2.8)


func _hold_xz(player: WalkerController) -> void:
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = 0.0


func _apply_freeze() -> void:
	if _freeze_trick:
		_hold_kickflip(_freeze_player, _freeze_skate)
	elif _freeze_grind:
		_hold_grind(_freeze_player, _freeze_skate)


func _cam_look_player(cam: Camera3D, player: Node3D, offset: Vector3, look_off: Vector3) -> void:
	cam.global_position = player.global_position + offset
	cam.look_at(player.global_position + look_off, Vector3.UP)
	cam.current = true
	for _i in range(12):
		_apply_freeze()
		cam.global_position = player.global_position + offset
		cam.look_at(player.global_position + look_off, Vector3.UP)
		cam.current = true
		await process_frame


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(12):
		_apply_freeze()
		cam.current = true
		await process_frame


func _save(shot: String, use_qa: bool = true) -> void:
	print("CAPTURING ", shot)
	var qa := current_scene.get_node_or_null("SkateQaCam") as Camera3D if current_scene != null else null
	for _i in range(10):
		_apply_freeze()
		if use_qa and qa != null:
			qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
