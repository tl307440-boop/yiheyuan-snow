extends SceneTree
## One-off Forward+ (1600x900) capture matching the user's reference telephoto lakeside angle of Longevity Hill.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir: String = "D:/godot/颐和园/screenshots/ref_angle"
var _cam: Camera3D = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out_dir = arg.substr("--out-dir=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load main.tscn")
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	current_scene = scene
	for _i in range(12):
		await physics_frame
	for _i in range(2):
		await process_frame

	var hud := scene.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := scene.get_node_or_null("PlayerWalker")
	if player != null and player.has_method("set_movement_enabled"):
		player.call("set_movement_enabled", false)
		player.set_process_unhandled_input(false)

	var atmo := scene.get_node_or_null("AtmosphereRig")
	var hill := scene.get_node_or_null("LongevityHill") as Node3D
	if hill == null:
		push_error("No LongevityHill node")
		quit(1)
		return

	var hw := hill.global_position
	var fwd := (hill.global_basis * Vector3(0.0, 0.0, 1.0)).normalized()
	var right := (hill.global_basis * Vector3(1.0, 0.0, 0.0)).normalized()

	_cam = Camera3D.new()
	_cam.near = 0.2
	_cam.far = 1600.0
	scene.add_child(_cam)
	_cam.current = true

	# Match the reference photo honestly inside the unmodified game scene:
	# Stand just inside the Seventeen-Arch Bridge (fwd=123m, bridge is behind camera at ~130m),
	# shifted slightly west (-right) so Foxiangge sits at ~62% across and WisdomSea peeks out right.
	# Wide-enough FOV frames the full golden spire with ~20% sky headroom and ~28% lake foreground.
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true) # 16:25 暮雪 (daylight-dusk match)

	_aim(hw + fwd * 123.0 - right * 26.0 + Vector3(0.0, 2.2, 0.0), hw - right * 22.0 + Vector3(0.0, 26.5, 0.0), 62.0)
	await _save("ref_angle_1625_match")

	_aim(hw + fwd * 123.0 - right * 26.0 + Vector3(0.0, 2.2, 0.0), hw - right * 22.0 + Vector3(0.0, 28.0, 0.0), 68.0)
	await _save("ref_angle_1625_match_wide")

	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 2, true) # 19:41 雪夜亮灯 (night companion)
	_aim(hw + fwd * 123.0 - right * 26.0 + Vector3(0.0, 2.2, 0.0), hw - right * 22.0 + Vector3(0.0, 26.5, 0.0), 62.0)
	await _save("ref_angle_1941_match")

	print("REF_ANGLE_DONE")
	quit(0)


func _aim(pos: Vector3, look_pt: Vector3, fov_deg: float) -> void:
	_cam.fov = fov_deg
	_cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look_pt, Vector3.UP)
	_cam.current = true


func _save(shot_name: String) -> void:
	for _i in range(18):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		var p := _out_dir.path_join("%s.png" % shot_name)
		img.save_png(p)
		print("REF_CAPTURED %s (%dx%d)" % [p, img.get_width(), img.get_height()])
