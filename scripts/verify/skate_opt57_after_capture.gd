extends SceneTree
## Forward+ acceptance after robe clearance, skeletal tricks, grind contact, ice/snow split.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _freeze_player: WalkerController
var _freeze_skate: SkateStateModule
var _freeze_trick := false
var _freeze_grind := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 42.0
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
	await _cam_look(qa, player.global_position + Vector3(-1.55, 1.05, -1.72), player.global_position + Vector3(0.0, 0.92, 0.0))
	await _save("skate_opt57_walk")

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
	await _save("skate_opt57_3p_game", false)
	if player.get_camera() != null:
		player.get_camera().current = false
	await _cam_look(qa, player.global_position + Vector3(1.95, 0.78, 2.15), player.global_position + Vector3(0.04, 0.28, 0.0))
	await _save("skate_opt57_3p")
	await _cam_look(qa, player.global_position + Vector3(-1.82, 0.72, -1.98), player.global_position + Vector3(0.04, 0.26, 0.0))
	await _save("skate_opt57_3p_front")
	await _cam_look(qa, player.global_position + Vector3(0.72, 1.48, 0.92), player.global_position + Vector3(0.04, 0.10, 0.0))
	await _save("skate_opt57_lookdown")
	await _cam_look(qa, player.global_position + Vector3(1.18, 0.42, 1.22), player.global_position + Vector3(0.04, 0.14, 0.0))
	await _save("skate_opt57_rider_close")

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
		_freeze_trick = true
		_dump(player, skate, "KICKFLIP")
		await _cam_look(qa, player.global_position + Vector3(1.72, 0.52, 1.28), player.global_position + Vector3(0.02, 0.22, 0.0))
		await _save("skate_opt57_kickflip")
		await _cam_look(qa, player.global_position + Vector3(-1.62, 0.48, -1.18), player.global_position + Vector3(0.02, 0.20, 0.0))
		await _save("skate_opt57_kickflip_front")
		if player.get_camera() != null:
			player.get_camera().current = true
		await _save("skate_opt57_kickflip_game", false)
		if player.get_camera() != null:
			player.get_camera().current = false
		_freeze_trick = false

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.global_position = Vector3(9.52, -0.648, -30.4)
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
		skate.set("_grind_top", -0.630)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(24):
		_hold_grind(player, skate)
		await physics_frame
		await process_frame
	_freeze_grind = true
	_dump(player, skate, "GRIND")
	await _cam_look(qa, Vector3(7.55, -0.28, -28.85), Vector3(9.42, -0.58, -30.42))
	await _save("skate_opt57_grind_close")
	await _cam_look(qa, Vector3(8.18, -0.38, -29.55), Vector3(9.48, -0.62, -30.42))
	await _save("skate_opt57_grind_contact")
	await _cam_look(qa, Vector3(7.20, -0.08, -28.10), Vector3(9.40, -0.52, -30.50))
	await _save("skate_opt57_grind_game")
	if player.get_camera() != null:
		player.get_camera().current = false
	_freeze_grind = false

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = false
	await _cam_look(qa, Vector3(8.05, -0.42, -30.95), Vector3(9.52, -0.64, -30.20))
	await _save("skate_opt57_grind_stone")
	await _cam_look(qa, Vector3(9.18, -0.46, -30.72), Vector3(9.52, -0.64, -30.28))
	await _save("skate_opt57_grind_groove")
	await _cam_look(qa, Vector3(3.15, -0.28, -74.6), Vector3(5.35, -1.18, -76.9))
	await _save("skate_opt57_bare_ice")
	await _cam_look(qa, Vector3(5.40, -0.18, -21.6), Vector3(8.55, -1.08, -22.6))
	await _save("skate_opt57_shore_snow")
	await _cam_look(qa, Vector3(4.55, -0.12, -22.8), Vector3(8.35, -1.10, -22.2))
	await _save("skate_opt57_zone_split")
	await _cam_look(qa, Vector3(1.8, -0.22, -78.4), Vector3(5.2, -1.16, -82.6))
	await _save("skate_opt57_open_zone")

	player.visible = true
	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	await _cam_look(qa, bird + Vector3(0.48, 0.20, 0.42), bird + Vector3(0.0, 0.10, 0.0))
	await _save("skate_opt57_pigeon")
	print("SNOW ice ", IceSurface.snow_mask_at(5.0, -76.0), " shore ", IceSurface.snow_mask_at(8.55, -18.9), " split ", IceSurface.snow_mask_at(6.4, -22.4), " open ", IceSurface.snow_mask_at(-8.0, -90.0))
	print("skate_opt57_CAPTURE_DONE")
	quit(0)


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print(tag, " MODE ", skate.mode if skate else -1, " POS ", player.global_position)
	print(tag, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	print(tag, " TRICK ", skate.get("_trick_name") if skate else "", " T ", skate.get("_trick_t") if skate else -1)
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	print(tag, " PLAYER_ANIM ", String(anim.current_animation) if anim != null else "")
	print(tag, " BOARD ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var walk_mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print(tag, " SKATE_MESH ", skate_mi != null and skate_mi.visible, " WALK_MESH ", walk_mi != null and walk_mi.visible)
	var skirt := player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	print(tag, " SKIRT ", skirt != null and skirt.visible, " SKIRT_MESH ", skirt != null and skirt.mesh != null)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		print(tag, " BOARD_POS ", board.global_position)
	var mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	if mi == null or not mi.visible:
		mi = player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone in ["hips", "upper_arm_l", "foot_l", "hand_l", "hem_l", "train"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print(tag, " BONE ", bone, " ", skel.get_bone_global_pose(i).origin)


func _hold_glide(player: WalkerController, skate: SkateStateModule) -> void:
	_hold_xz(player)
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE


func _hold_kickflip(player: WalkerController, skate: SkateStateModule) -> void:
	_hold_xz(player)
	if skate == null:
		return
	skate.mode = SkateStateModule.Mode.TRICK
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_t", 0.34)
	skate.set("_air_used_trick", true)
	skate.set("_hang_left", 0.40)
	player.velocity.y = maxf(player.velocity.y, 1.6)


func _hold_grind(player: WalkerController, skate: SkateStateModule) -> void:
	if skate == null:
		return
	skate.mode = SkateStateModule.Mode.GRIND
	player.global_position = Vector3(9.52, -0.648, -30.4)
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
