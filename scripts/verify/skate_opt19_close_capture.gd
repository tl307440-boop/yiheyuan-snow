extends SceneTree
## Close-up Forward+ shots of the current skate visuals before another pass.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(12):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		quit(1)
		return
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule

	var qa_cam := Camera3D.new()
	qa_cam.name = "SkateQaCam"
	qa_cam.fov = 38.0
	main.add_child(qa_cam)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		await physics_frame
		await process_frame

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var board_pos := board.global_position if board != null else player.global_position
	print("BOARD_POS ", board_pos, " PLAYER ", player.global_position)
	if player.motion != null:
		print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))

	player.get_camera().current = true
	player.set_look_angles(deg_to_rad(38.0), deg_to_rad(-28.0))
	for _a in range(10):
		await process_frame
	await _save("skate_opt19_pre_3p")

	await _cam_look(qa_cam, board_pos + Vector3(1.15, 0.42, 1.05), board_pos + Vector3(0.0, 0.08, 0.0))
	await _save("skate_opt19_pre_rider_close")

	_set_rider_visible(player, false)
	await _cam_look(qa_cam, board_pos + Vector3(0.72, 0.28, 0.62), board_pos + Vector3(0.0, 0.06, 0.0))
	await _save("skate_opt19_pre_board_close")
	await _cam_look(qa_cam, board_pos + Vector3(0.08, 0.55, 0.02), board_pos + Vector3(0.0, 0.04, 0.0))
	await _save("skate_opt19_pre_board_top")
	_set_rider_visible(player, true)

	if skate != null and skate.owns_movement():
		player.set_movement_enabled(true)
		skate.call("_do_ollie")
		for _e in range(6):
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(12):
			await physics_frame
			await process_frame
		board_pos = board.global_position if board != null else player.global_position
		await _cam_look(qa_cam, player.global_position + Vector3(1.35, 0.72, 1.15), player.global_position + Vector3(0.0, 0.55, 0.0))
		await _save("skate_opt19_pre_kickflip")
		print("KICKFLIP clip=", player.motion.get("_mixamo_clip") if player.motion else "", " t=", skate.get("_trick_t"))

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = false

	await _cam_look(qa_cam, Vector3(8.92, -0.52, -29.85), Vector3(9.52, -0.70, -30.35))
	await _save("skate_opt19_pre_grind_close")
	await _cam_look(qa_cam, Vector3(4.15, -0.55, -75.4), Vector3(5.4, -1.18, -77.8))
	await _save("skate_opt19_pre_bare_ice")
	await _cam_look(qa_cam, Vector3(8.85, -0.72, -22.4), Vector3(10.35, -1.16, -24.6))
	await _save("skate_opt19_pre_shore_snow")
	await _cam_look(qa_cam, Vector3(7.15, -0.48, -28.8), Vector3(10.2, -1.14, -23.6))
	await _save("skate_opt19_pre_zone_split")

	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	await _cam_look(qa_cam, bird + Vector3(0.62, 0.18, 0.55), bird + Vector3(0.0, 0.08, 0.0))
	await _save("skate_opt19_pre_pigeon")

	print("SKATE_OPT19_PRE_DONE")
	quit(0)


func _set_rider_visible(player: Node, vis: bool) -> void:
	for mesh_name in ["WinterWalker", "WinterWalkerSkate"]:
		var mi := player.find_child(mesh_name, true, false) as MeshInstance3D
		if mi != null:
			mi.visible = vis
	var model := player.find_child("winter_performer", true, false)
	if model is Node3D:
		(model as Node3D).visible = vis


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(12):
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	for _i in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
