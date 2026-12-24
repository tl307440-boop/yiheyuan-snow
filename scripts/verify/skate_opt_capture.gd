extends SceneTree
## Forward+ acceptance shots after skate visual optimization.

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

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(32):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(42.0), deg_to_rad(-32.0))
	for _a in range(16):
		await process_frame
	await _save("skate_opt18_3p")

	player.set_look_angles(deg_to_rad(88.0), deg_to_rad(-12.0))
	for _b in range(12):
		await process_frame
	await _save("skate_opt18_side")

	player.set_look_angles(deg_to_rad(42.0), deg_to_rad(-42.0))
	for _c in range(12):
		await process_frame
	await _save("skate_opt18_lookdown")

	player.set_look_angles(deg_to_rad(128.0), deg_to_rad(-22.0))
	for _d in range(12):
		await process_frame
	await _save("skate_opt18_board")

	_set_rider_visible(player, false)
	player.set_look_angles(deg_to_rad(128.0), deg_to_rad(-28.0))
	for _hide in range(10):
		await process_frame
	await _save("skate_opt18_board_only")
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
		for _f in range(14):
			await physics_frame
			await process_frame
		player.set_movement_enabled(false)
		player.set_look_angles(deg_to_rad(118.0), deg_to_rad(-28.0))
		for _g in range(8):
			await process_frame
		await _save("skate_opt18_kickflip")
		print("KICKFLIP mode=", skate.mode, " trick=", skate.get("_trick_name"), " t=", skate.get("_trick_t"), " clip=", player.motion.get("_mixamo_clip") if player.motion else "")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.set_third_person(false)
	player.visible = false

	var qa_cam := Camera3D.new()
	qa_cam.name = "SkateQaCam"
	qa_cam.fov = 42.0
	qa_cam.current = true
	main.add_child(qa_cam)

	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	await _cam_look(qa_cam, bird + Vector3(1.15, 0.22, 0.95), bird + Vector3(0.0, 0.10, 0.0))
	await _save("skate_opt18_pigeon")

	await _cam_look(qa_cam, Vector3(9.18, -0.42, -29.55), Vector3(9.52, -0.67, -30.05))
	await _save("skate_opt18_grind")
	await _cam_look(qa_cam, Vector3(8.35, -0.28, -32.6), Vector3(9.52, -0.68, -30.2))
	await _save("skate_opt18_grind_wide")

	player.visible = true
	player.set_third_person(true)
	player.global_position = Vector3(9.52, -0.68, -31.2)
	player.velocity = Vector3(0.0, 0.0, -3.2)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		if not skate.owns_movement():
			skate.try_mount()
		skate.set("mode", SkateStateModule.Mode.GRIND)
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.70)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _grind in range(18):
		await physics_frame
		await process_frame
	await _cam_look(qa_cam, Vector3(8.22, -0.22, -30.15), Vector3(9.52, -0.48, -31.25))
	await _save("skate_opt18_grind_rider")
	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.set_third_person(false)
	player.visible = false

	await _cam_look(qa_cam, Vector3(3.6, -0.38, -73.2), Vector3(5.1, -1.18, -77.6))
	await _save("skate_opt18_bare_ice")
	await _cam_look(qa_cam, Vector3(8.4, -0.42, -21.6), Vector3(11.15, -1.08, -23.8))
	await _save("skate_opt18_shore_snow")
	await _cam_look(qa_cam, Vector3(6.4, -0.22, -31.4), Vector3(10.9, -1.12, -24.6))
	await _save("skate_opt18_zone_split")
	await _cam_look(qa_cam, Vector3(-8.4, -0.35, -86.8), Vector3(-4.2, -1.16, -92.2))
	await _save("skate_opt18_lake_drift")

	print("SKATE_OPT_CAPTURE_DONE")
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
	for _i in range(14):
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	for _i in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
