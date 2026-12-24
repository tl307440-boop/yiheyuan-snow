extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _j in range(24):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var board := player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	var deck_top := -999.0
	if board != null:
		var box: AABB = board.global_transform * board.mesh.get_aabb()
		deck_top = box.position.y + box.size.y
		print("DECK_TOP ", deck_top)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var custom: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var min_boot := 999.0
	var max_boot := -999.0
	var n := 0
	for i in verts.size():
		var rest := Vector3(custom[i * 3], custom[i * 3 + 1], custom[i * 3 + 2])
		var boot_l := rest.distance_to(Vector3(-0.075, rest.y, -0.025))
		# rest boots around y 0.00-0.16 near feet
		var near_boot := rest.y < 0.16 and (Vector2(rest.x + 0.075, rest.z + 0.025).length() < 0.09 or Vector2(rest.x - 0.075, rest.z + 0.025).length() < 0.09)
		if not near_boot:
			continue
		var world: Vector3 = mi.global_transform * verts[i]
		# skinned verts already in mesh local after skin? ARRAY_VERTEX is rest mesh, not skinned.
		n += 1
		min_boot = minf(min_boot, rest.y)
		max_boot = maxf(max_boot, rest.y)
	print("REST_BOOT_Y ", min_boot, " .. ", max_boot, " N ", n)
	print("MESH_GLOBAL_Y ", mi.global_position.y, " PLAYER_Y ", player.global_position.y)
	for bone in ["foot_l", "foot_r"]:
		var bi := skel.find_bone(bone)
		var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
		print(bone, " Y ", world.y, " ABOVE_DECK ", world.y - deck_top)
	print("SOLE_TARGET ", deck_top)
	print("PIGEON_CANDIDATES")
	for path in [
		"res://assets/models/creatures/city_pigeon.glb",
		"res://assets/models/creatures/_candidates/city_pigeon_redownload.glb",
		"res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb",
		"res://assets/models/creatures/_candidates/carve_slate_pigeon.glb",
	]:
		if not ResourceLoader.exists(path):
			print(" MISSING ", path)
			continue
		var inst := (load(path) as PackedScene).instantiate()
		var pmi := _find_mesh(inst)
		if pmi != null and pmi.mesh != null:
			print(" ", path, " VERTS ", pmi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(), " AABB ", pmi.mesh.get_aabb(), " SURF ", pmi.mesh.get_surface_count())
		inst.free()
	print("SOLES_DONE")
	quit(0)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
