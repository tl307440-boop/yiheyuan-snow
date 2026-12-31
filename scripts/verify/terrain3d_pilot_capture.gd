extends SceneTree
## Route-A pilot visual regression: 3 presets x 3 cameras + west-facing views.
## Usage (real Forward+ window):
##   Godot_v4.7.2-stable_win64_console.exe --path "D:\godot\颐和园" --windowed
##     --resolution 1600x900 --script res://scripts/verify/terrain3d_pilot_capture.gd
##     -- --out-dir="D:/godot/颐和园/screenshots/terrain3d_pilot" --tag=pilot [--baseline]
## --baseline hides the DistantWesternHills node (everything else identical).

const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/terrain3d_pilot"
var _tag: String = "pilot"
var _baseline := false
var _main: Node = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out_dir = arg.substr("--out-dir=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
		elif arg.begins_with("--tag="):
			_tag = arg.substr("--tag=".length()).strip_edges()
		elif arg == "--baseline":
			_baseline = true
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	_main = packed.instantiate()
	root.add_child(_main)
	current_scene = _main
	for _i in range(10):
		await process_frame
	for _i in range(4):
		await physics_frame

	var hills := _main.get_node_or_null("DistantWesternHills")
	if hills == null:
		push_error("PILOT DistantWesternHills node missing")
		quit(1)
		return
	if _baseline and hills.has_method("set_enabled"):
		hills.call("set_enabled", false)
	var t3d := hills.find_child("WesternHillsTerrain3D", true, false) as Terrain3D
	if t3d != null:
		print("PILOT terrain visible=", t3d.visible, " regions=", t3d.data.get_region_count(),
			" collision_mode=", t3d.collision_mode, " spacing=", t3d.vertex_spacing,
			" lods=", t3d.mesh_lods, " tess=", t3d.tessellation_level)
		# Zero-physics assertion 1: no CollisionObject nodes under the subtree.
		var bodies := 0
		var stack: Array[Node] = [hills]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is PhysicsBody3D or n is CollisionShape3D or n is CollisionObject3D:
				bodies += 1
			for c in n.get_children():
				stack.append(c)
		print("PILOT physics_nodes_under_hills=", bodies)
		# Zero-physics assertion 2: rays toward the hills must NOT hit anything
		# at hill distances (lake plane at y=-1.2 is the only allowed hit).
		var space := root.world_3d.direct_space_state
		var ray_hits := 0
		for target in [Vector3(-620.0, 60.0, -190.0), Vector3(-450.0, 70.0, -520.0), Vector3(110.0, 80.0, -900.0)]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(-40.0, 2.0, -120.0), target)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var hp: Vector3 = hit["position"]
				# Hits on the lake box (y ~ -1.2) are fine; anything elevated = terrain collision leak.
				if hp.y > 0.5:
					ray_hits += 1
					print("PILOT RAY_LEAK pos=", hp, " collider=", hit.get("collider"))
		print("PILOT elevated_ray_hits=", ray_hits)

	var hud := _main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := _main.get_node_or_null("PlayerWalker")
	if player != null:
		player.set_process_unhandled_input(false)
		if player.has_method("set_movement_enabled"):
			player.call("set_movement_enabled", false)
	var atmo := _main.get_node_or_null("AtmosphereRig")

	for preset in range(3):
		if atmo != null and atmo.has_method("set_preset"):
			atmo.call("set_preset", preset, true)
		for _i in range(20):
			await process_frame

		# Shot A: bridgehead reference (same as realism_capture bridge_ref)
		var bridge_y := _deck_height(10.6, 27.0)
		await _place(player, Vector3(10.6, bridge_y + 0.02, 27.0), Vector3(10.0, 5.5, -40.0))
		await _save("p%d_bridge_ref" % preset)

		# Shot B: lion close-up (same as realism_capture lion_close)
		var lion := _find_lion(Vector3(10.6, bridge_y + 1.5, 24.5))
		if lion != Vector3.INF:
			await _place(player, lion + Vector3(-1.55, 0.55, 1.35), lion + Vector3(0.0, 0.25, 0.0))
			await _save("p%d_lion_close" % preset)

		# Shot C: lake + hill panorama (same as realism_capture lake_hill)
		await _place(player, Vector3(8.0, 0.02, -62.5), Vector3(175.0, 15.0, -320.0))
		await _save("p%d_lake_hill" % preset)

		# Shot D: west-facing from mid-lake ice — the new hills' key view
		await _place(player, Vector3(-40.0, 0.02, -120.0), Vector3(-620.0, 60.0, -190.0))
		await _save("p%d_west_ice" % preset)

		# Shot E: NW panorama from viewing terrace toward the new arc
		await _place(player, Vector3(8.0, 0.02, -62.5), Vector3(-450.0, 70.0, -520.0))
		await _save("p%d_nw_terrace" % preset)

	print("PILOT_CAPTURE_DONE tag=%s baseline=%s" % [_tag, _baseline])
	quit(0)


func _place(player: Node, feet: Vector3, target: Vector3) -> void:
	if player == null:
		return
	var p3 := player as Node3D
	p3.global_position = feet
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	var eye := feet + Vector3(0.0, 1.65, 0.0)
	var d := target - eye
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


func _find_lion(hint: Vector3) -> Vector3:
	var mmi := _main.find_child("BridgeStoneLions_MM", true, false) as MultiMeshInstance3D
	if mmi == null or mmi.multimesh == null:
		return Vector3.INF
	var best := Vector3.INF
	var best_d := 1e9
	for i in range(mmi.multimesh.instance_count):
		var p := mmi.multimesh.get_instance_transform(i).origin
		var d := p.distance_to(hint)
		if d < best_d:
			best_d = d
			best = p
	return best


func _save(shot_name: String) -> void:
	for _i in range(24):
		await process_frame
	await RenderingServer.frame_post_draw
	var tex := root.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		return
	var path := _out_dir.path_join("%s_%s.png" % [_tag, shot_name])
	img.save_png(path)
	print("CAPTURED %s" % path)