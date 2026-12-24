extends SceneTree
## Forward+ acceptance shots after skate / robe / rail / zone polish.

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
	for _i in range(14):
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
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 36.0
	main.add_child(qa)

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

	player.get_camera().current = true
	player.set_look_angles(deg_to_rad(38.0), deg_to_rad(-28.0))
	for _a in range(12):
		await process_frame
	await _save("skate_opt20_3p")

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var board_pos := board.global_position if board != null else player.global_position
	print("BOARD_POS ", board_pos, " PLAYER ", player.global_position)
	if player.motion != null:
		print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))

	await _cam_look(qa, player.global_position + Vector3(1.55, 0.95, 1.85), player.global_position + Vector3(0.0, 0.55, 0.0))
	await _save("skate_opt20_rider_close")
	await _cam_look(qa, board_pos + Vector3(0.85, 0.32, 0.72), board_pos + Vector3(0.0, 0.06, 0.0))
	await _save("skate_opt20_board_side")
	_set_rider_visible(player, false)
	await _cam_look(qa, board_pos + Vector3(0.62, 0.22, 0.55), board_pos + Vector3(0.0, 0.05, 0.0))
	await _save("skate_opt20_board_close")
	await _cam_look(qa, board_pos + Vector3(0.06, 0.62, 0.04), board_pos + Vector3(0.0, 0.04, 0.0))
	await _save("skate_opt20_board_top")
	_set_rider_visible(player, true)

	if skate != null and skate.owns_movement():
		player.set_movement_enabled(true)
		skate.call("_do_ollie")
		for _e in range(8):
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(14):
			await physics_frame
			await process_frame
		print("KICKFLIP clip=", player.motion.get("_mixamo_clip") if player.motion else "", " t=", skate.get("_trick_t"), " mode=", skate.mode)
		var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel != null:
			var fl := skel.find_bone("foot_l")
			var hl := skel.find_bone("hand_l")
			print("KICK_FOOT_L ", (skel.global_transform * skel.get_bone_global_pose(fl).origin).y - player.global_position.y)
			print("KICK_HAND_L ", skel.get_bone_global_pose(hl).origin.y)
		await _cam_look(qa, player.global_position + Vector3(1.45, 0.95, 1.35), player.global_position + Vector3(0.0, 0.62, 0.0))
		await _save("skate_opt20_kickflip")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = false

	await _cam_look(qa, Vector3(8.55, -0.28, -29.55), Vector3(9.52, -0.68, -30.15))
	await _save("skate_opt20_grind_close")
	await _cam_look(qa, Vector3(8.95, -0.42, -28.6), Vector3(9.52, -0.70, -31.4))
	await _save("skate_opt20_grind_crest")
	await _cam_look(qa, Vector3(4.15, -0.55, -75.4), Vector3(5.4, -1.18, -77.8))
	await _save("skate_opt20_bare_ice")
	await _cam_look(qa, Vector3(8.85, -0.72, -22.4), Vector3(10.35, -1.16, -24.6))
	await _save("skate_opt20_shore_snow")
	await _cam_look(qa, Vector3(7.15, -0.48, -28.8), Vector3(10.2, -1.14, -23.6))
	await _save("skate_opt20_zone_split")

	player.visible = true
	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	await _cam_look(qa, bird + Vector3(0.48, 0.16, 0.42), bird + Vector3(0.0, 0.08, 0.0))
	await _save("skate_opt20_pigeon")

	print("SKATE_OPT20_AFTER_DONE")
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
