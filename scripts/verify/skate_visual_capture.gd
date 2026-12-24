extends SceneTree
## Forward+ shots for ice stairs, skate pose, pigeons, grind rail, and ice/snow zones.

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
	for _i in range(10):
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
	player.set_movement_enabled(false)
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var skate_pre := player.get_node_or_null("SkateStateModule") as SkateStateModule

	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	await _place(player, Vector3(bird.x + 3.4, -1.12, bird.z + 2.6), bird + Vector3(0.0, 0.12, 0.0), false)
	await _save("skate_v2_pigeons")
	await _place_low(player, Vector3(bird.x + 1.55, -1.12, bird.z + 1.35), bird + Vector3(0.0, 0.10, 0.0))
	await _save("skate_v4_pigeons_close")

	await _place(player, Vector3(8.0, 0.04, -62.4), Vector3(5.0, -1.1, -74.0), false)
	await _save("skate_v1_terrace_gap")

	await _place(player, Vector3(5.0, -1.12, -73.8), Vector3(12.0, 2.0, -120.0), false)
	player.set_movement_enabled(true)
	if skate_pre != null:
		skate_pre.walk_tick_query()
		if not skate_pre.owns_movement():
			skate_pre.try_mount()
	for _ride in range(16):
		await physics_frame
		await process_frame
	player.set_movement_enabled(false)
	await _save("skate_v1_ice_1p")
	if skate_pre != null and skate_pre.owns_movement():
		skate_pre.dismount(true)

	await _place(player, Vector3(5.0, 0.06, -66.4), Vector3(6.2, -0.6, -76.5), false)
	await _save("skate_v1_stairs_down")

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(false)
	player.set_movement_enabled(true)
	if skate_pre != null:
		skate_pre.walk_tick_query()
		skate_pre.try_mount()
	for _look in range(24):
		await physics_frame
		await process_frame
	player.set_third_person(true)
	player.set_look_angles(deg_to_rad(24.0), deg_to_rad(-48.0))
	player.set_movement_enabled(false)
	for _look in range(16):
		await process_frame
	await _save("skate_v1_ice_lookdown")
	await _save("skate_v4_board_lookdown")
	player.set_movement_enabled(true)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_movement_enabled(true)
	player.set_third_person(true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	if skate != null:
		skate.walk_tick_query()
		if not skate.owns_movement():
			skate.try_mount()
	player.velocity = Vector3.ZERO
	player.set_movement_enabled(false)
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-32.0))
	for _j in range(28):
		await process_frame
	await _save("skate_v1_ice_3p")
	player.set_look_angles(deg_to_rad(42.0), deg_to_rad(-28.0))
	for _k in range(12):
		await process_frame
	await _save("skate_v4_board_close")
	player.set_look_angles(deg_to_rad(78.0), deg_to_rad(-16.0))
	for _side in range(10):
		await process_frame
	await _save("skate_v6_board_side")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.set_third_person(false)
	player.set_movement_enabled(false)
	player.visible = false

	var qa_cam := Camera3D.new()
	qa_cam.name = "SkateQaCam"
	qa_cam.fov = 52.0
	qa_cam.current = true
	main.add_child(qa_cam)

	await _cam_look(qa_cam, Vector3(8.55, -0.28, -28.6), Vector3(9.52, -0.64, -30.6))
	await _save("skate_v2_grind_rail")
	await _cam_look(qa_cam, Vector3(9.52, -0.18, -29.85), Vector3(9.52, -0.64, -30.55))
	await _save("skate_v4_grind_close")
	await _cam_look(qa_cam, Vector3(8.42, -0.22, -29.15), Vector3(9.52, -0.64, -30.85))
	await _save("skate_v5_grind_3p")

	await _cam_look(qa_cam, Vector3(5.4, -0.18, -22.8), Vector3(9.6, -1.16, -25.4))
	await _save("skate_v3_shore_snow")
	await _save("skate_v4_shore_snow")

	await _cam_look(qa_cam, Vector3(2.6, 0.02, -74.2), Vector3(5.8, -1.18, -78.6))
	await _save("skate_v3_bare_ice")
	await _save("skate_v4_bare_ice")

	print("SKATE_VISUAL_CAPTURE_DONE")
	quit(0)


func _place(player: WalkerController, feet: Vector3, look: Vector3, third: bool) -> void:
	player.set_third_person(third)
	player.global_position = feet
	player.velocity = Vector3.ZERO
	var delta := look - (feet + Vector3(0.0, 1.55, 0.0))
	var yaw := atan2(-delta.x, -delta.z)
	var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	player.set_look_angles(yaw, pitch)
	for _i in range(18):
		await process_frame


func _place_ice_down(player: WalkerController, feet: Vector3, look: Vector3) -> void:
	player.set_third_person(false)
	player.global_position = feet
	player.velocity = Vector3.ZERO
	var eye := feet + Vector3(0.0, 1.18, 0.0)
	var delta := look - eye
	var yaw := atan2(-delta.x, -delta.z)
	var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	player.set_look_angles(yaw, pitch)
	for _i in range(18):
		await process_frame


func _place_low(player: WalkerController, feet: Vector3, look: Vector3) -> void:
	player.set_third_person(false)
	player.global_position = feet
	player.velocity = Vector3.ZERO
	var eye := feet + Vector3(0.0, 0.42, 0.0)
	var delta := look - eye
	var yaw := atan2(-delta.x, -delta.z)
	var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	player.set_look_angles(yaw, pitch)
	for _i in range(18):
		await process_frame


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
