extends SceneTree
## Forward+ capture: full-body robe/deck, Mixamo kickflip, grind contact, ice/snow.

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
	for _i in range(28):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var qa := Camera3D.new()
	qa.fov = 38.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(42):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	print("CLIP ", player.motion._mixamo_clip if player.motion else "", " SRC ", player.motion._src_ready if player.motion else false)
	await _shot_player(qa, player, Vector3(-2.35, 1.18, -2.55), Vector3(0.0, 0.78, 0.0), "skate_opt75_glide")
	await _shot_player(qa, player, Vector3(0.18, 2.12, 0.42), Vector3(0.02, 0.12, 0.02), "skate_opt75_lookdown")
	await _shot_player(qa, player, Vector3(-2.55, 1.42, -2.45), Vector3(0.0, 0.92, 0.0), "skate_opt75_body")
	await _shot_player(qa, player, Vector3(2.20, 1.22, 2.35), Vector3(0.0, 0.78, 0.0), "skate_opt75_front")
	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt75_game")
	qa.current = true

	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(8):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
	for _f in range(16):
		_hold_kickflip(player, skate)
		await physics_frame
		await process_frame
	print("KICK CLIP ", player.motion._mixamo_clip if player.motion else "", " Y ", player.global_position.y)
	await _shot_player(qa, player, Vector3(-2.15, 1.22, -2.05), Vector3(0.02, 0.82, 0.0), "skate_opt75_kickflip")
	await _shot_player(qa, player, Vector3(2.05, 1.12, 2.10), Vector3(0.0, 0.78, 0.0), "skate_opt75_kickflip_front")

	if skate != null:
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _g in range(22):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	await _cam_look(qa, Vector3(7.85, -0.18, -29.15), Vector3(9.52, -0.58, -30.40))
	await _save("skate_opt75_grind")
	await _cam_look(qa, Vector3(8.92, -0.48, -30.05), Vector3(9.52, -0.62, -30.40))
	await _save("skate_opt75_grind_close")
	await _cam_look(qa, Vector3(9.52, 0.22, -29.55), Vector3(9.52, -0.62, -30.40))
	await _save("skate_opt75_grind_top")
	await _shot_player(qa, player, Vector3(-2.20, 1.20, -1.85), Vector3(0.0, 0.78, 0.0), "skate_opt75_grind_rider")

	player.global_position = Vector3(5.0, -1.12, -74.2)
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
	await _cam_look(qa, Vector3(3.4, -0.42, -72.6), Vector3(5.0, -1.18, -74.4))
	await _save("skate_opt75_bare_ice")
	await _cam_look(qa, Vector3(6.4, -0.35, -62.5), Vector3(8.6, -1.05, -66.5))
	await _save("skate_opt75_shore_snow")
	await _cam_look(qa, Vector3(4.1, -0.48, -72.4), Vector3(8.7, -1.12, -69.6))
	await _save("skate_opt75_zone_split")
	var bird := Vector3(5.0, -1.05, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.2, -74.2))
		if found.is_finite():
			bird = found + Vector3(0.0, 0.12, 0.0)
	await _cam_look(qa, bird + Vector3(0.55, 0.22, 0.62), bird)
	await _save("skate_opt75_pigeon")

	print("skate_opt75_CAPTURE_DONE")
	quit(0)


func _hold_glide(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = -0.4


func _hold_kickflip(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null:
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.38)
		skate.set("_trick_dur", 0.72)
	player.global_position = Vector3(5.0, -0.58, -74.2)
	player.velocity = Vector3.ZERO


func _shot_player(qa: Camera3D, player: WalkerController, offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := player.global_position
	await _cam_look(qa, origin + offset, origin + look_off)
	await _save(shot)


func _cam_look(qa: Camera3D, from: Vector3, to: Vector3) -> void:
	qa.global_position = from
	qa.look_at(to, Vector3.UP)
	qa.current = true
	for _i in range(8):
		await process_frame


func _save(shot: String) -> void:
	for _i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
