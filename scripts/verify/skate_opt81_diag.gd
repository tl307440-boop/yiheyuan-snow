extends SceneTree
## Close visual + numeric facts before opt81 fixes.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule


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
	_hide_ui(main)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	for _j in range(28):
		_hold_glide()
		await physics_frame
		await process_frame
		_hold_glide()

	var qa := Camera3D.new()
	qa.fov = 34.0
	main.add_child(qa)
	var origin := _player.global_position
	await _cam_look(qa, origin + Vector3(-0.55, 0.28, -0.72), origin + Vector3(0.04, 0.10, 0.0), true)
	await _save("skate_opt81_pre_feet")
	await _cam_look(qa, origin + Vector3(0.12, 1.85, 0.18), origin + Vector3(0.04, 0.12, 0.0), true)
	await _save("skate_opt81_pre_lookdown")

	var mesh := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null:
		print("SKINNED_AABB ", mesh.global_transform * mesh.get_aabb())
		print("MESH_GLOBAL ", mesh.global_position, " SCALE ", mesh.global_transform.basis.get_scale())
	var model := _player.get_node_or_null("CharacterRoot")
	if model != null and model.get_child_count() > 0:
		var root_model := model.get_child(0) as Node3D
		if root_model != null:
			print("MODEL_POS ", root_model.position, " SCALE ", root_model.scale)

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	for _k in range(12):
		_hold_kick()
		await physics_frame
		await process_frame
		_hold_kick()
	var board_mesh := _player.find_child("BoardMesh", true, false) as Node3D
	print("KICK_BOARDMESH_ROT ", board_mesh.rotation if board_mesh else Vector3.ZERO)
	print("KICK_PLAYER ", _player.global_position)
	origin = _player.global_position
	await _cam_look(qa, origin + Vector3(-1.15, 0.55, -1.25), origin + Vector3(0.0, 0.42, 0.0), false)
	await _save("skate_opt81_pre_kick")

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		_skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		_skate.set("_grind_top", -0.616)
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _g in range(14):
		_hold_grind()
		await physics_frame
		await process_frame
		_hold_grind()
	_dump_rail_meshes(main)
	await _cam_look(qa, Vector3(8.92, -0.48, -30.05), Vector3(9.52, -0.62, -30.40), false)
	await _save("skate_opt81_pre_grind")
	print("OPT81_PRE_DONE")
	quit(0)


func _hold_glide() -> void:
	if _skate != null and _skate.owns_movement():
		_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity = Vector3(0.0, 0.0, -0.4)


func _hold_kick() -> void:
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	_player.global_position = Vector3(5.0, -0.58, -74.2)
	_player.velocity = Vector3.ZERO


func _hold_grind() -> void:
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GRIND
	_player.global_position = Vector3(9.52, float(_skate.call("get_grind_ride_y")), -30.4)
	_player.velocity = Vector3(0.0, 0.0, -2.8)


func _cam_look(qa: Camera3D, from: Vector3, to: Vector3, hold_glide: bool) -> void:
	qa.global_position = from
	qa.look_at(to, Vector3.UP)
	qa.current = true
	for _i in range(8):
		if hold_glide:
			_hold_glide()
		await physics_frame
		await process_frame
		if hold_glide:
			_hold_glide()


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)


func _dump_rail_meshes(main: Node) -> void:
	var rail := main.find_child("EastIceCoping", true, false)
	if rail == null:
		print("NO_EAST_RAIL")
		return
	var stack: Array[Node] = [rail]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				print("RAIL_MESH ", mi.name, " ", mi.global_transform * mi.mesh.get_aabb())
		for c in n.get_children():
			stack.append(c)
