extends SceneTree
## Fast deterministic capture harness for the "颐和园 · 雪" realism pass.
##
## Usage (real Forward+ window, NOT headless):
##   D:\godot\Godot_v4.8-stable_win64_console.exe --path "D:\godot\颐和园" ^
##     --windowed --resolution 1600x900 --script res://scripts/verify/realism_capture.gd -- ^
##     --out-dir="D:/godot/颐和园/screenshots/realism" --tag=baseline --preset=0

const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/realism"
var _tag: String = "shot"
var _preset: int = 0
var _main_scene: Node = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out_dir = arg.substr("--out-dir=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
		elif arg.begins_with("--tag="):
			_tag = arg.substr("--tag=".length()).strip_edges()
		elif arg.begins_with("--preset="):
			_preset = int(arg.substr("--preset=".length()))
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load %s" % MAIN_SCENE_PATH)
		quit(1)
		return
	_main_scene = packed.instantiate()
	root.add_child(_main_scene)
	current_scene = _main_scene
	for _i in range(8):
		await process_frame
	for _i in range(4):
		await physics_frame

	var hud := _main_scene.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	var atmo := _main_scene.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_deterministic_capture_mode"):
		atmo.call("set_deterministic_capture_mode", true)
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", _preset, true)

	var player := _main_scene.get_node_or_null("PlayerWalker")
	if player != null:
		player.set_process_unhandled_input(false)
		if player.has_method("set_movement_enabled"):
			player.call("set_movement_enabled", false)

	# Shot 1: bridgehead view matching the reference photo (lions left, corridor center, hill right)
	var bridge_y := _deck_height(10.6, 27.0)
	await _place_player(player, Vector3(10.6, bridge_y + 0.02, 27.0), Vector3(10.0, 5.5, -40.0))
	await _save("bridge_ref")

	# Shot 2: close-up on the west-side stone lion nearest to the bridgehead
	var lion_pos := _find_bridge_lion_near(Vector3(10.6, bridge_y + 1.5, 24.5))
	if lion_pos != Vector3.INF:
		var eye := lion_pos + Vector3(-1.55, 0.55, 1.35)
		await _place_player(player, eye, lion_pos + Vector3(0.0, 0.25, 0.0))
		await _save("lion_close")

	# Shot 3: wide lake + ice + Longevity Hill panorama from the viewing terrace
	await _place_player(player, Vector3(8.0, 0.02, -62.5), Vector3(175.0, 15.0, -320.0))
	await _save("lake_hill")

	print("REALISM_CAPTURE_DONE tag=%s out=%s" % [_tag, _out_dir])
	quit(0)


func _place_player(player: Node, feet_pos: Vector3, look_target: Vector3) -> void:
	if player == null:
		return
	var p3 := player as Node3D
	p3.global_position = feet_pos
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	var eye := feet_pos + Vector3(0.0, 1.65, 0.0)
	var d := look_target - eye
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	if player.has_method("set_look_angles"):
		player.call("set_look_angles", yaw, pitch)
	for _i in range(4):
		await physics_frame
	for _i in range(6):
		await process_frame


func _deck_height(x: float, z: float) -> float:
	var space := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 5.0, z), Vector3(x, -2.0, z))
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 1.15
	return float((hit["position"] as Vector3).y)


func _find_bridge_lion_near(hint: Vector3) -> Vector3:
	var mmi := _main_scene.find_child("BridgeStoneLions_MM", true, false) as MultiMeshInstance3D
	if mmi == null or mmi.multimesh == null:
		return Vector3.INF
	var best := Vector3.INF
	var best_d := 1e9
	var mm := mmi.multimesh
	for i in range(mm.instance_count):
		var p := mm.get_instance_transform(i).origin
		var d := p.distance_to(hint)
		if d < best_d:
			best_d = d
			best = p
	return best


func _save(shot_name: String) -> void:
	# Let TAA / SSIL / SSAO temporal accumulation settle.
	for _i in range(24):
		await process_frame
	await RenderingServer.frame_post_draw
	var tex := root.get_texture()
	if tex == null:
		push_error("Viewport texture is null")
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		push_error("Captured image empty")
		return
	var path := _out_dir.path_join("%s_%s.png" % [_tag, shot_name])
	img.save_png(path)
	print("CAPTURED %s (%dx%d)" % [path, img.get_width(), img.get_height()])
