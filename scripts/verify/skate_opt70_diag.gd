extends SceneTree
## Grind contact, robe rest heights, truck width.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		var ymin := 99.0
		var ymax := -99.0
		var hang := 0
		var total := 0
		for s in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				ymin = minf(ymin, v.y)
				ymax = maxf(ymax, v.y)
				total += 1
				if v.y < 0.55 and Vector2(v.x, v.z).length() > 0.04:
					hang += 1
		print("MESH_REST y=", ymin, "..", ymax, " hang_low=", hang, "/", total)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(16):
		await physics_frame
		await process_frame
	_dump_board(player, "GLIDE")

	player.global_position = Vector3(9.52, -0.614, -30.4)
	player.velocity = Vector3(0.0, 0.0, -2.8)
	if skate != null:
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(12):
		await physics_frame
		await process_frame
	print("GRIND POS ", player.global_position, " MODE ", skate.mode if skate else -1)
	print("GRIND TOP ", skate.get("_grind_top") if skate else -1, " RIDE ", skate.call("get_grind_ride_y") if skate else -1)
	_dump_board(player, "GRIND")
	var east := main.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		var coping := east.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			var aabb := coping.global_transform * coping.mesh.get_aabb()
			print("COPING TOP ", aabb.position.y + aabb.size.y, " AABB ", aabb)
		var wear := east.find_child("GrindWear_L", true, false) as MeshInstance3D
		if wear != null:
			print("WEAR L ", wear.global_position)
	print("skate_opt70_DIAG_DONE")
	quit(0)


func _dump_board(player: WalkerController, tag: String) -> void:
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board == null:
		print(tag, " NO_BOARD")
		return
	print(tag, " BOARD ", board.global_position, " PLAYER ", player.global_position)
	var ymin := 99.0
	var ymax := -99.0
	var truck_y := 99.0
	var wheel_bottom := 99.0
	var stack: Array = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mesh_mi := n as MeshInstance3D
			var aabb := mesh_mi.global_transform * mesh_mi.get_aabb()
			ymin = minf(ymin, aabb.position.y)
			ymax = maxf(ymax, aabb.position.y + aabb.size.y)
			var nm := String(mesh_mi.name).to_lower()
			if nm.contains("wheel") and not nm.contains("fittings"):
				wheel_bottom = minf(wheel_bottom, aabb.position.y)
			if nm.contains("truck") or nm.contains("hanger"):
				truck_y = minf(truck_y, aabb.position.y)
			print(tag, " MESH ", mesh_mi.name, " y=", aabb.position.y, "..", aabb.position.y + aabb.size.y, " xz=", aabb.position.x, ",", aabb.position.z, " size=", aabb.size)
		for c in n.get_children():
			stack.append(c)
	print(tag, " BOARD_Y ", ymin, "..", ymax, " WHEEL_BOTTOM ", wheel_bottom, " TRUCK_Y ", truck_y)
