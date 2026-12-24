extends SceneTree
## Measure board/wheel contact, kickflip rider-board alignment, performer mesh parts.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(14):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame

	print("IDLE player=", player.global_position)
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	print("IDLE root=", root_n.global_position if root_n else Vector3.ZERO, " local=", root_n.position if root_n else Vector3.ZERO)
	_dump_board(player, "IDLE")
	_dump_mesh_parts(player)

	skate.call("_do_ollie")
	await physics_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	var hold_y := player.global_position.y
	for _f in range(16):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.global_position.y = maxf(player.global_position.y, hold_y + 0.42)
		player.velocity.y = maxf(player.velocity.y, 1.6)
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		await physics_frame
		await process_frame
	print("KICK player=", player.global_position, " mode=", skate.mode, " t=", skate.get("_trick_t"))
	print("KICK root=", root_n.global_position if root_n else Vector3.ZERO, " local=", root_n.position if root_n else Vector3.ZERO, " rot=", root_n.rotation if root_n else Vector3.ZERO)
	_dump_board(player, "KICK")

	skate.dismount(true)
	player.global_position = Vector3(9.52, -0.650, -30.4)
	skate.walk_tick_query()
	if not skate.owns_movement():
		skate.try_mount()
	skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
	skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
	skate.set("_grind_top", -0.658)
	skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(12):
		skate.mode = SkateStateModule.Mode.GRIND
		player.global_position = Vector3(9.52, -0.650, -30.4)
		await physics_frame
		await process_frame
	print("GRIND player=", player.global_position, " top=", skate.get("_grind_top"))
	print("GRIND root=", root_n.global_position if root_n else Vector3.ZERO, " local=", root_n.position if root_n else Vector3.ZERO)
	_dump_board(player, "GRIND")
	print("CONTACT_DUMP_DONE")
	quit(0)


func _dump_board(player: Node, tag: String) -> void:
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board == null:
		print(tag, " NO_BOARD")
		return
	var aabb := AABB()
	var first := true
	var stack: Array[Node] = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var a: AABB = mi.global_transform * mi.get_aabb()
			if first:
				aabb = a
				first = false
			else:
				aabb = aabb.merge(a)
			if String(mi.name).to_lower().contains("wheel") and not String(mi.name).to_lower().contains("fitting"):
				print(tag, " WHEEL ", mi.name, " y=", mi.global_position.y, " aabb_bottom=", a.position.y)
		for c in n.get_children():
			stack.append(c)
	print(tag, " BOARD_POS ", board.global_position, " AABB ", aabb, " bottom=", aabb.position.y)


func _dump_mesh_parts(player: Node) -> void:
	var model := player.find_child("winter_performer", true, false)
	if model == null:
		print("NO_MODEL")
		return
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			print("MESH ", mi.name, " vis=", mi.visible, " surf=", mi.mesh.get_surface_count() if mi.mesh else 0, " aabb=", mi.mesh.get_aabb() if mi.mesh else AABB())
		for c in n.get_children():
			stack.append(c)
