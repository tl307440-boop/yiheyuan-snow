extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	for _i in range(14):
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
	for _k in range(12):
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skin := mi.skin
	var stride := 4 if bones.size() == verts.size() * 4 else 8
	var hist := {}
	for i in verts.size():
		if verts[i].y < 0.70 or verts[i].y > 1.25:
			continue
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
	print("TORSO ", hist)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	for bone in ["spine", "chest", "head", "upper_arm_l", "upper_arm_r", "hand_l"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			print("BONE ", bone, " ", skel.get_bone_global_pose(i).origin)
	quit(0)
