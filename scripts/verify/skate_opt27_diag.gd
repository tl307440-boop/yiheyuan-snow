extends SceneTree
## Dump nearby meshes for grind / shore / zone cameras and robe hem extents.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
		await process_frame

	_dump_near(main, Vector3(8.7, -0.7, -18.6), 6.0, "ZONE")
	_dump_near(main, Vector3(9.52, -0.7, -30.2), 4.0, "GRIND")
	_dump_near(main, Vector3(8.72, -1.0, -18.5), 3.5, "SHORE")

	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(false)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		var arrays := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var origin := Vector3(0.055756, 0.074443, 0.069935)
		var over := 0
		var over_low := 0
		for v in verts:
			var rel := v - origin
			var along := absf(rel.z)
			var across := absf(rel.x)
			if along < 0.44 and across < 0.20 and v.y < 0.42:
				over += 1
				if v.y < 0.16:
					over_low += 1
		print("HEM_OVER_DECK ", over, " LOW ", over_low)

	print("SKATE_OPT27_DIAG_DONE")
	quit(0)


func _dump_near(main: Node, at: Vector3, radius: float, tag: String) -> void:
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.visible and mi.mesh != null:
				var c := mi.global_transform * mi.mesh.get_aabb().get_center()
				if c.distance_to(at) <= radius:
					var aabb := mi.global_transform * mi.mesh.get_aabb()
					print(tag, " MESH ", mi.get_path(), " center ", c, " aabbY ", aabb.position.y, "..", aabb.position.y + aabb.size.y, " size ", aabb.size)
		elif n is MultiMeshInstance3D:
			var mm := n as MultiMeshInstance3D
			if mm.visible:
				print(tag, " MM ", mm.get_path(), " pos ", mm.global_position)
		for child in n.get_children():
			stack.append(child)
