extends SceneTree
## Dump robe bind histogram, cloth-bone parents, idle vs skate hem height.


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
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("BONE_COUNT ", skel.get_bone_count())
	for i in skel.get_bone_count():
		var parent := skel.get_bone_parent(i)
		var pname := skel.get_bone_name(parent) if parent >= 0 else "-"
		print("BONE ", i, " ", skel.get_bone_name(i), " parent=", pname, " rest=", skel.get_bone_rest(i).origin)

	_dump_mesh(player.find_child("WinterWalker", true, false) as MeshInstance3D, "WALK")
	skate.try_mount()
	for _k in range(16):
		await physics_frame
		await process_frame
	_dump_mesh(player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D, "SKATE")
	for bone in ["hips", "spine", "chest", "hem_l", "hem_r", "train", "silk_l", "silk_r", "ribbon_l", "locks"]:
		var bi := skel.find_bone(bone)
		if bi >= 0:
			print("SKATE_POSE ", bone, " g=", skel.get_bone_global_pose(bi).origin, " p=", skel.get_bone_pose_position(bi), " s=", skel.get_bone_pose_scale(bi))
	print("OPT62_DIAG_DONE")
	quit(0)


func _dump_mesh(mi: MeshInstance3D, tag: String) -> void:
	if mi == null or mi.mesh == null:
		print(tag, " MESH missing")
		return
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skin := mi.skin
	var stride := 4 if bones.size() == verts.size() * 4 else 8
	print(tag, " VERTS ", verts.size(), " STRIDE ", stride, " SKIN ", skin.get_bind_count() if skin else -1)
	var hist := {}
	var mixed := 0
	var y_hist := {"y<0.2": 0, "y<0.62": 0, "y<1.30": 0, "y>=1.30": 0}
	for i in verts.size():
		var p := verts[i]
		if p.y < 0.20:
			y_hist["y<0.2"] = int(y_hist["y<0.2"]) + 1
		elif p.y < 0.62:
			y_hist["y<0.62"] = int(y_hist["y<0.62"]) + 1
		elif p.y < 1.30:
			y_hist["y<1.30"] = int(y_hist["y<1.30"]) + 1
		else:
			y_hist["y>=1.30"] = int(y_hist["y>=1.30"]) + 1
		var best_w := -1.0
		var best_b := 0
		var used := 0
		for k in stride:
			var w := weights[i * stride + k]
			if w > 0.02:
				used += 1
			if w > best_w:
				best_w = w
				best_b = bones[i * stride + k]
		if used > 1:
			mixed += 1
		var name := "?"
		if skin != null and best_b >= 0 and best_b < skin.get_bind_count():
			name = String(skin.get_bind_name(best_b))
		hist[name] = int(hist.get(name, 0)) + 1
	print(tag, " MIXED ", mixed, " Y ", y_hist)
	var keys: Array = hist.keys()
	keys.sort()
	for key in keys:
		print(tag, " BIND ", key, " ", hist[key])
