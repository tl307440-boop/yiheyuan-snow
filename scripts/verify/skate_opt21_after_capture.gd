extends SceneTree
## Forward+ acceptance shots after skate / robe / Mixamo / rail / zone polish.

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
	for _i in range(16):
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
		(flock as Node3D).visible = false
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 34.0
	main.add_child(qa)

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

	player.get_camera().current = true
	player.set_look_angles(deg_to_rad(22.0), deg_to_rad(-54.0))
	for _a in range(14):
		await process_frame
	await _save("skate_opt21_after_3p")

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var fallback := player.find_child("FallbackDeck", true, false)
	print("BOARD_GLB ", board != null, " FALLBACK ", fallback != null)
	print("CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	var board_aabb := _world_aabb(board) if board != null else AABB(player.global_position, Vector3(0.3, 0.1, 0.9))
	print("BOARD_AABB ", board_aabb, " SIZE ", board_aabb.size)
	var mid := board_aabb.get_center()

	await _cam_look(qa, player.global_position + Vector3(1.35, 0.72, 1.55), player.global_position + Vector3(0.0, 0.28, 0.0))
	await _save("skate_opt21_after_rider_close")
	await _cam_look(qa, mid + Vector3(0.95, 0.28, 0.18), mid + Vector3(0.0, 0.02, 0.0))
	await _save("skate_opt21_after_board_side")
	_set_rider_visible(player, false)
	await _cam_look(qa, mid + Vector3(0.72, 0.20, 0.22), mid + Vector3(0.0, 0.02, 0.0))
	await _save("skate_opt21_after_board_close")
	await _cam_look(qa, mid + Vector3(0.18, 0.78, 0.22), mid + Vector3(0.0, 0.02, 0.0))
	await _save("skate_opt21_after_board_top")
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
		for _f in range(12):
			await physics_frame
			await process_frame
		print("KICKFLIP clip=", player.motion.get("_mixamo_clip") if player.motion else "", " t=", skate.get("_trick_t"), " mode=", skate.mode)
		var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel != null:
			var fl := skel.find_bone("foot_l")
			var fr := skel.find_bone("foot_r")
			var hl := skel.find_bone("hand_l")
			print("KICK_FOOT_L ", (skel.global_transform * skel.get_bone_global_pose(fl).origin).y - player.global_position.y)
			print("KICK_FOOT_R ", (skel.global_transform * skel.get_bone_global_pose(fr).origin).y - player.global_position.y)
			print("KICK_HAND_L ", skel.get_bone_global_pose(hl).origin.y)
		await _cam_look(qa, player.global_position + Vector3(1.55, 0.62, 1.15), player.global_position + Vector3(0.0, 0.42, 0.0))
		await _save("skate_opt21_after_kickflip")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.visible = false

	await _cam_look(qa, Vector3(8.55, -0.18, -29.4), Vector3(9.52, -0.66, -30.2))
	await _save("skate_opt21_after_grind_close")
	await _cam_look(qa, Vector3(9.18, 0.12, -29.55), Vector3(9.52, -0.67, -30.35))
	await _save("skate_opt21_after_grind_crest")
	await _cam_look(qa, Vector3(3.6, -0.38, -76.8), Vector3(5.2, -1.18, -79.4))
	await _save("skate_opt21_after_bare_ice")
	await _cam_look(qa, Vector3(7.35, -0.42, -16.4), Vector3(11.15, -1.08, -18.6))
	await _save("skate_opt21_after_shore_snow")
	await _cam_look(qa, Vector3(5.4, -0.28, -21.8), Vector3(10.8, -1.12, -18.4))
	await _save("skate_opt21_after_zone_split")

	if flock != null:
		(flock as Node3D).visible = true
	player.visible = true
	var bird := Vector3(5.0, -1.20, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.12, -74.0))
		if found.is_finite():
			bird = found
	print("BIRD ", bird)
	await _cam_look(qa, bird + Vector3(0.42, 0.18, 0.38), bird + Vector3(0.0, 0.09, 0.0))
	await _save("skate_opt21_after_pigeon")

	print("SKATE_OPT21_AFTER_DONE")
	quit(0)


func _world_aabb(node: Node) -> AABB:
	var acc := AABB()
	var started := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var local := mi.get_aabb()
				var xf := mi.global_transform
				var pts: Array[Vector3] = [
					xf * local.position,
					xf * (local.position + Vector3(local.size.x, 0, 0)),
					xf * (local.position + Vector3(0, local.size.y, 0)),
					xf * (local.position + Vector3(0, 0, local.size.z)),
					xf * (local.position + Vector3(local.size.x, local.size.y, 0)),
					xf * (local.position + Vector3(local.size.x, 0, local.size.z)),
					xf * (local.position + Vector3(0, local.size.y, local.size.z)),
					xf * (local.position + local.size),
				]
				for p in pts:
					if not started:
						acc = AABB(p, Vector3.ZERO)
						started = true
					else:
						acc = acc.expand(p)
		for child in n.get_children():
			stack.append(child)
	return acc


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
