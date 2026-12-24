extends SceneTree
## A/B Forward+ shots: skate_clear off/on, rider hidden, source Mixamo.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(14):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock is Node3D:
		(flock as Node3D).visible = false
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		await physics_frame
		await process_frame

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var board_aabb := _world_aabb(board)
	print("BOARD_WORLD_AABB ", board_aabb)
	print("BOARD_SIZE ", board_aabb.size)

	var qa := Camera3D.new()
	qa.fov = 34.0
	main.add_child(qa)

	player.get_camera().current = true
	player.set_look_angles(deg_to_rad(42.0), deg_to_rad(-32.0))
	for _a in range(10):
		await process_frame
	await _save("skate_opt21_3p_clear_on")

	var model := player.find_child("winter_performer", true, false) as Node3D
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _b in range(8):
		await process_frame
	await _save("skate_opt21_3p_clear_off")
	if model != null:
		model.set_meta("debug_lock_clear", 1.0)

	if player.motion != null:
		player.motion.set("debug_skip_skate_bones", true)
	for _c in range(10):
		await process_frame
	await _save("skate_opt21_3p_no_bones")
	if player.motion != null:
		player.motion.set("debug_skip_skate_bones", false)

	_set_rider_visible(player, false)
	var mid := board_aabb.get_center()
	await _cam_look(qa, mid + Vector3(0.55, 0.28, 0.62), mid + Vector3(0.0, 0.04, 0.0))
	await _save("skate_opt21_board_only")
	await _cam_look(qa, mid + Vector3(0.04, 0.72, 0.08), mid)
	await _save("skate_opt21_board_top")
	_set_rider_visible(player, true)

	var src_packed := load("res://assets/animations/mixamo/skate_kickflip.glb") as PackedScene
	var src := src_packed.instantiate() as Node3D
	src.position = Vector3(8.5, -1.12, -74.2)
	main.add_child(src)
	var ap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.get_animation_list().size() > 0:
		ap.play(ap.get_animation_list()[0])
		ap.seek(0.42, true)
	await _cam_look(qa, Vector3(10.4, -0.15, -72.4), Vector3(8.5, -0.2, -74.2))
	await _save("skate_opt21_src_kickflip")

	print("OPT21_AB_DONE")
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
	for _i in range(10):
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
