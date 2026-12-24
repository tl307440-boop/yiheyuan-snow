extends SceneTree
## CPU twin of winter_performer skate gather, plus grind wheel seating.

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
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_sim_gather(player, skate)
	await _dump_board_wheels(player, skate)
	print("GATHER76_DONE")
	quit(0)


func _sim_gather(player: WalkerController, skate: SkateStateModule) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if mi == null or skel == null:
		print("NO_MESH")
		return
	var origin: Vector3 = mi.to_local(skate.call("get_board_visual_origin"))
	var axis: Vector3 = mi.global_transform.basis.inverse() * skate.call("get_board_axis")
	axis.y = 0.0
	axis = axis.normalized() if axis.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	var side := Vector3.UP.cross(axis).normalized()
	print("GATHER_ORIGIN ", origin, " AXIS ", axis, " SIDE ", side)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	var bone_xforms: Array[Transform3D] = []
	for i in skel.get_bone_count():
		bone_xforms.append(skel.get_bone_global_pose(i) * skel.get_bone_global_rest(i).affine_inverse())
	var stride := 4
	if bones is PackedInt32Array and verts.size() > 0:
		stride = int((bones as PackedInt32Array).size() / verts.size())
	var over := 0
	var over_after := 0
	var cover_high := 0
	var deck_clear := origin.y + 0.118
	for i in verts.size():
		var rest: Vector3 = verts[i]
		if custom is PackedFloat32Array and (custom as PackedFloat32Array).size() > i * 3 + 2:
			rest = Vector3(custom[i * 3], custom[i * 3 + 1], custom[i * 3 + 2])
		var skinned := Vector3.ZERO
		var wsum := 0.0
		for k in stride:
			var bi := (bones as PackedInt32Array)[i * stride + k]
			var wt := (weights as PackedFloat32Array)[i * stride + k]
			if wt <= 0.0001 or bi < 0 or bi >= bone_xforms.size():
				continue
			skinned += (bone_xforms[bi] * verts[i]) * wt
			wsum += wt
		if wsum > 0.0001:
			skinned /= wsum
		else:
			skinned = verts[i]
		var gathered := _gather(skinned, rest, origin, axis, side, deck_clear)
		var d0 := skinned - origin
		var d1 := gathered - origin
		if absf(d0.dot(axis)) < 0.42 and absf(d0.dot(side)) < 0.18 and rest.y < 1.18:
			over += 1
			if skinned.y > deck_clear + 0.50:
				cover_high += 1
		if absf(d1.dot(axis)) < 0.42 and absf(d1.dot(side)) < 0.12 and rest.y < 1.18 and gathered.y < deck_clear + 0.55:
			over_after += 1
	print("GATHER_OVER_BEFORE ", over, " HIGH ", cover_high, " AFTER_CORE ", over_after)


func _gather(skinned: Vector3, rest: Vector3, origin: Vector3, axis: Vector3, side: Vector3, deck_clear: float) -> Vector3:
	var v := skinned
	var radial := Vector2(rest.x, rest.z).length()
	var boot_d := minf(Vector2(rest.x + 0.078, rest.z + 0.022).length(), Vector2(rest.x - 0.078, rest.z + 0.022).length())
	var boots := (1.0 - _smooth(0.018, 0.128, rest.y)) * (1.0 - _smooth(0.028, 0.096, boot_d))
	var legs := (1.0 - _smooth(0.050, 0.128, boot_d)) * (1.0 - _smooth(0.42, 0.78, rest.y))
	var torso := (1.0 - _smooth(0.10, 0.24, radial)) * _smooth(0.56, 0.82, rest.y)
	var sleeve := _smooth(0.94, 1.14, rest.y) * _smooth(0.18, 0.34, absf(rest.x))
	var hair := _smooth(1.34, 1.50, rest.y)
	var protect := clampf(maxf(maxf(boots, legs), maxf(torso, maxf(sleeve, hair))), 0.0, 1.0)
	var hem := 1.0 - _smooth(0.04, 0.72, rest.y)
	var train := _smooth(0.02, 0.22, rest.z) * (1.0 - _smooth(0.16, 1.04, rest.y))
	var cloth := clampf(maxf(hem, train * 0.96), 0.0, 1.0) * (1.0 - protect)
	var back := Vector3(0.0, 0.0, 1.0)
	v.y += cloth * 0.16
	v += back * cloth * 0.058
	v.y += train * (1.0 - protect) * 0.05
	v.y += maxf(deck_clear - v.y, 0.0) * cloth
	var delta := v - origin
	var along := delta.dot(axis)
	var across := delta.dot(side)
	var canopy := (1.0 - protect) * (1.0 - _smooth(0.46, 0.74, absf(along))) * (1.0 - _smooth(0.05, 0.28, absf(across))) * (1.0 - _smooth(1.06, 1.30, rest.y)) * _smooth(0.02, 0.14, rest.y)
	var side_sign := 1.0 if across >= 0.0 else -1.0
	if absf(across) < 0.012:
		side_sign = 1.0 if rest.x >= 0.0 else -1.0
	v += side * side_sign * canopy * 0.24
	v += back * canopy * 0.078
	v.y += canopy * 0.034
	v.y += maxf(deck_clear - v.y, 0.0) * maxf(cloth, canopy)
	return v


func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / maxf(b - a, 0.00001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _dump_board_wheels(player: WalkerController, skate: SkateStateModule) -> void:
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board == null:
		print("NO_BOARD")
		return
	print("BOARD_AABB ", _aabb_of(board))
	_walk_wheels(board)
	if skate != null:
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
		for _g in range(8):
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
			await physics_frame
			await process_frame
		print("GRIND_BOARD ", _aabb_of(board))
		_walk_wheels(board)
	print("GRIND_POS ", player.global_position, " RIDE ", skate.call("get_grind_ride_y") if skate else -1)


func _walk_wheels(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var nm := String(mi.name).to_lower()
		if nm.contains("wheel") or nm.contains("truck"):
			print("PART ", mi.name, " pos=", mi.global_position, " aabb=", mi.get_aabb())
	for c in n.get_children():
		_walk_wheels(c)


func _aabb_of(n: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var box := mi.global_transform * mi.get_aabb()
			if first:
				acc = box
				first = false
			else:
				acc = acc.merge(box)
		for c in cur.get_children():
			stack.append(c)
	return acc
