extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	for _i in range(20):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(16):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	for bone in ["foot_l", "foot_r", "shin_l", "shin_r"]:
		var i := skel.find_bone(bone)
		print("REST ", bone, " ", skel.get_bone_global_rest(i).origin)
		print("POSE ", bone, " ", skel.get_bone_global_pose(i).origin)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var custom: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var left_n := 0
	var right_n := 0
	var i := 0
	var lmin := Vector3(999, 999, 999)
	var lmax := Vector3(-999, -999, -999)
	var rmin := lmin
	var rmax := lmax
	while i + 2 < custom.size():
		var p := Vector3(custom[i], custom[i + 1], custom[i + 2])
		if p.y < 0.12:
			if p.x < 0.0:
				left_n += 1
				lmin = Vector3(minf(lmin.x, p.x), minf(lmin.y, p.y), minf(lmin.z, p.z))
				lmax = Vector3(maxf(lmax.x, p.x), maxf(lmax.y, p.y), maxf(lmax.z, p.z))
			else:
				right_n += 1
				rmin = Vector3(minf(rmin.x, p.x), minf(rmin.y, p.y), minf(rmin.z, p.z))
				rmax = Vector3(maxf(rmax.x, p.x), maxf(rmax.y, p.y), maxf(rmax.z, p.z))
		i += 3
	print("LEFT_LOW ", left_n, " ", lmin, " .. ", lmax)
	print("RIGHT_LOW ", right_n, " ", rmin, " .. ", rmax)
	print("MESH_XFORM ", mi.transform)
	quit(0)
