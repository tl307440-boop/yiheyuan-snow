extends SceneTree
## Measure truck vs 汉白玉 groove world heights during grind.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_movement_enabled(true)
	player.set_third_person(true)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	for _w in range(12):
		await physics_frame
		await process_frame
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -1.2 + 0.584)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		player.global_position = Vector3(9.52, skate.call("get_grind_ride_y"), -30.4)
	for _g in range(16):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, skate.call("get_grind_ride_y"), -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.4)
		await physics_frame
		await process_frame
	print("PLAYER ", player.global_position, " RIDE ", skate.call("get_grind_ride_y") if skate else -1)
	_dump_named(player, "skateboard_truck")
	_dump_named(player, "skateboard_wheel")
	_dump_named(player, "skateboard_mesh")
	var rails := get_nodes_in_group("ice_grind_rail")
	print("RAILS ", rails.size())
	for rail in rails:
		if rail is Node3D:
			var n := rail as Node3D
			if n.global_position.distance_to(Vector3(9.52, n.global_position.y, -30.4)) < 8.0:
				print("RAIL ", n.name, " gpos=", n.global_position)
				_dump_meshes(n, 0)
	print("skate_opt92_GRIND_DIAG_DONE")
	quit(0)


func _dump_named(root_n: Node, needle: String) -> void:
	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and String(n.name).to_lower().contains(needle):
			var mi := n as MeshInstance3D
			var wa := _world_aabb(mi)
			print("MESH ", mi.name, " gpos=", mi.global_position, " aabb=", wa, " y0=", wa.position.y, " y1=", wa.position.y + wa.size.y)
		for c in n.get_children():
			stack.append(c)


func _dump_meshes(node: Node, depth: int) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var wa := _world_aabb(mi)
		print("  RAILMESH ", mi.name, " aabb=", wa, " y0=", wa.position.y, " y1=", wa.position.y + wa.size.y)
	if depth > 4:
		return
	for c in node.get_children():
		_dump_meshes(c, depth + 1)


func _world_aabb(mi: MeshInstance3D) -> AABB:
	var local := mi.get_aabb()
	var xf := mi.global_transform
	var out := AABB(xf * local.get_endpoint(0), Vector3.ZERO)
	for i in 8:
		out = out.expand(xf * local.get_endpoint(i))
	return out
