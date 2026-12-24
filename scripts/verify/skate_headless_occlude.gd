extends SceneTree
## Count remaining skate-mesh / shell triangles that hit the board volume.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
		await physics_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_third_person(true)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	for _w in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(22):
		await physics_frame
		await process_frame
	_dump(player, "GLIDE")
	print("skate_headless_occlude_DONE")
	quit(0)


func _dump(player: WalkerController, tag: String) -> void:
	var mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var shell := player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var board_box := _aabb(board)
	var deck_top := board_box.position.y + board_box.size.y
	var expanded := board_box.grow(0.03)
	expanded.position.y = board_box.position.y - 0.02
	expanded.size.y = (deck_top + 0.10) - expanded.position.y
	print(tag, " DECK ", deck_top, " BOARD ", board_box)
	print("HIDE ", (mi.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("skate_hide_cards") if mi else -1)
	var world := _skin(mi)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var hide = arrays[Mesh.ARRAY_CUSTOM1]
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var hit := 0
	var hidden_hit := 0
	var kept_hit := 0
	var kept_ymin := 999.0
	var hide_n := 0
	if hide != null:
		for i in rest.size():
			if float((hide as PackedFloat32Array)[i * 3]) > 0.5:
				hide_n += 1
	print("HIDE_VERTS ", hide_n, " / ", rest.size())
	for t in range(0, idx.size() - 2, 3):
		var ia := idx[t]
		var ib := idx[t + 1]
		var ic := idx[t + 2]
		var tri := AABB(world[ia], Vector3.ZERO).expand(world[ib]).expand(world[ic])
		if not tri.intersects(expanded):
			continue
		hit += 1
		var h0 := float((hide as PackedFloat32Array)[ia * 3]) if hide != null else 0.0
		var h1 := float((hide as PackedFloat32Array)[ib * 3]) if hide != null else 0.0
		var h2 := float((hide as PackedFloat32Array)[ic * 3]) if hide != null else 0.0
		if h0 > 0.5 and h1 > 0.5 and h2 > 0.5:
			hidden_hit += 1
		else:
			kept_hit += 1
			kept_ymin = minf(kept_ymin, minf(world[ia].y, minf(world[ib].y, world[ic].y)))
			if kept_hit <= 12:
				print("KEEP tri y=", world[ia].y, ",", world[ib].y, ",", world[ic].y, " rest=", rest[ia], rest[ib], rest[ic], " hide=", h0, ",", h1, ",", h2)
	print("MESH hit=", hit, " hidden_hit=", hidden_hit, " kept_hit=", kept_hit, " kept_ymin=", kept_ymin)
	if shell != null and shell.mesh != null:
		var sw := _skin(shell)
		var sarr: Array = shell.mesh.surface_get_arrays(0)
		var sidx: PackedInt32Array = sarr[Mesh.ARRAY_INDEX] if sarr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var shit := 0
		var symin := 999.0
		for v in sw:
			symin = minf(symin, v.y)
		if sidx.size() >= 3:
			for t in range(0, sidx.size() - 2, 3):
				var tri := AABB(sw[sidx[t]], Vector3.ZERO).expand(sw[sidx[t + 1]]).expand(sw[sidx[t + 2]])
				if tri.intersects(expanded):
					shit += 1
		print("SHELL vis=", shell.visible, " ymin=", symin, " hit=", shit, " n=", sw.size())


func _skin(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	skel.force_update_all_bone_transforms()
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var fmt: int = mi.mesh.surface_get_format(0)
	var stride := 8 if (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	for i in verts.size():
		var acc := Vector3.ZERO
		var wsum := 0.0
		if bones != null and weights != null:
			for k in stride:
				var idx := i * stride + k
				if idx >= bones.size() or idx >= weights.size():
					break
				var w := float(weights[idx])
				if w <= 0.0001:
					continue
				var bind := int(bones[idx])
				if bind < 0 or bind >= mi.skin.get_bind_count():
					continue
				var bone_i := mi.skin.get_bind_bone(bind)
				if bone_i < 0:
					bone_i = skel.find_bone(String(mi.skin.get_bind_name(bind)))
				if bone_i < 0:
					continue
				var xf := skel.global_transform * skel.get_bone_global_pose(bone_i) * mi.skin.get_bind_pose(bind)
				acc += xf * verts[i] * w
				wsum += w
		out.append(acc / wsum if wsum > 0.0001 else mi.global_transform * verts[i])
	return out


func _aabb(node: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var box := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).mesh.get_aabb()
			if first:
				acc = box
				first = false
			else:
				acc = acc.merge(box)
		for c in n.get_children():
			stack.append(c)
	return acc
