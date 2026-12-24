extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	for _i in range(16):
		await process_frame
		await physics_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(16):
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	print("SKATE_VIS ", mi != null and mi.visible)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skin := mi.skin
	var stride := 4 if bones.size() == verts.size() * 4 else 8
	var hist := {}
	var low := 0
	for i in verts.size():
		if verts[i].y >= 0.20:
			continue
		low += 1
		var best_w := -1.0
		var best_b := 0
		for k in stride:
			var w := weights[i * stride + k]
			if w > best_w:
				best_w = w
				best_b = bones[i * stride + k]
		var name := "?"
		if skin != null and best_b >= 0 and best_b < skin.get_bind_count():
			name = String(skin.get_bind_name(best_b))
		hist[name] = int(hist.get(name, 0)) + 1
	print("SKATE_LOW ", low, " ", hist)
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("WALK_SURF ", walk.mesh.get_surface_count() if walk and walk.mesh else -1, " SKATE_SURF ", mi.mesh.get_surface_count())
	print("WALK_ARRAYS ", walk.mesh.surface_get_array_len(0) if walk and walk.mesh else -1, " SKATE_ARRAYS ", mi.mesh.surface_get_array_len(0))
	quit(0)
