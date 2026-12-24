extends SceneTree
## Headless CPU-skin probe: robe vs deck, grind seat, zone split. No window.

const IceQ := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(22):
		await process_frame
		await physics_frame

	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_third_person(true)
	player.set_movement_enabled(true)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	for _w in range(10):
		await physics_frame
		await process_frame
	_dump_mesh_bind(player, "WALK")
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	_dump_mesh_bind(player, "GLIDE")
	_dump_cloth(player, skate, "GLIDE")
	_dump_bones(player, "GLIDE")

	skate.mode = SkateStateModule.Mode.TRICK
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_t", 0.36)
	skate.set("_trick_dur", 0.72)
	player.global_position = Vector3(5.0, -0.58, -74.2)
	for _k in range(12):
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.36)
		skate.set("_trick_dur", 0.72)
		player.global_position = Vector3(5.0, -0.58, -74.2)
		await physics_frame
		await process_frame
	_dump_cloth(player, skate, "KICK")
	_dump_bones(player, "KICK")

	skate.mode = SkateStateModule.Mode.GRIND
	skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
	skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
	skate.set("_grind_top", -1.2 + 0.584)
	skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
	for _g in range(16):
		await physics_frame
		await process_frame
	_dump_cloth(player, skate, "GRIND")
	_dump_grind(player, skate)
	_dump_nearby_meshes(main, Vector3(9.52, -0.7, -30.4), 2.4)

	print("SNOW ice=", IceQ.snow_mask_at(5.0, -76.0), " shore=", IceQ.snow_mask_at(10.4, -24.0), " play=", IceQ.snow_mask_at(5.0, -74.2))
	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	var play := main.find_child("PlayIceDetail", true, false) as MeshInstance3D
	_dump_ice_mat("LAKE", lake)
	_dump_ice_mat("PLAY", play)
	print("skate_headless_probe_DONE")
	quit(0)


func _dump_mesh_bind(player: WalkerController, tag: String) -> void:
	print("==== BIND ", tag, " ====")
	for name in ["WinterWalker", "WinterWalkerSkate", "SkateSkirtShell"]:
		var mi := player.find_child(name, true, false) as MeshInstance3D
		if mi == null:
			print(name, " MISSING")
			continue
		var skel := mi.get_node_or_null(mi.skeleton)
		print(name, " vis=", mi.visible, " skin=", mi.skin != null, " path=", mi.skeleton, " node=", skel, " mesh=", mi.mesh != null)


func _dump_cloth(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print("==== CLOTH ", tag, " ====")
	var mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	if mi == null or not mi.visible:
		mi = player.find_child("WinterWalker", true, false) as MeshInstance3D
	var shell := player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	print("ACTIVE ", mi.name if mi else "none", " SHELL vis=", shell.visible if shell else false)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var deck_top := player.global_position.y + 0.16
	var board_box := AABB()
	if board != null:
		board_box = _world_aabb(board)
		deck_top = board_box.position.y + board_box.size.y
	print("DECK_TOP ", deck_top, " BOARD ", board_box)
	if mi == null or mi.mesh == null:
		print("NO_MESH")
		return
	var skinned := _cpu_skin_world(mi)
	if skinned.is_empty():
		print("SKIN_FAIL using rest verts")
		skinned = _rest_world(mi)
	var ymin := 999.0
	var over_board := 0
	var cover_board := 0
	var hanging := 0
	var xz_min := Vector2(INF, INF)
	var xz_max := Vector2(-INF, -INF)
	for w in skinned:
		ymin = minf(ymin, w.y)
		xz_min.x = minf(xz_min.x, w.x)
		xz_min.y = minf(xz_min.y, w.z)
		xz_max.x = maxf(xz_max.x, w.x)
		xz_max.y = maxf(xz_max.y, w.z)
		if w.y < player.global_position.y + 0.55:
			hanging += 1
		if board != null and _xz_in_aabb(w, board_box, 0.04):
			over_board += 1
			if w.y < deck_top + 0.012:
				cover_board += 1
	print("SKIN_N ", skinned.size(), " YMIN ", ymin, " HANGING ", hanging)
	print("CLOTH_XZ ", xz_min, " .. ", xz_max)
	print("OVER_BOARD ", over_board, " COVER_BOARD ", cover_board, " COVER_RATIO ", float(cover_board) / maxf(float(over_board), 1.0))
	print("HEM_COVERS_BOARD ", ymin < deck_top - 0.01)
	var occl := _board_occlusion(mi, skinned, board_box, deck_top)
	print("BOARD_OCCLUDE tris=", occl.x, " hem_near=", occl.y, " hem_below_deck=", occl.z)
	var gaps := _card_gap_stats(mi, skinned)
	print("CARD_GAP mean=", gaps.x, " p90=", gaps.y, " isolated=", gaps.z)


func _dump_bones(player: WalkerController, tag: String) -> void:
	print("==== BONES ", tag, " ====")
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		return
	for bone in ["hips", "foot_l", "foot_r", "hem_l", "hem_r", "train", "hand_l", "hand_r"]:
		var i := rig.find_bone(bone)
		if i < 0:
			continue
		var world := rig.global_transform * rig.get_bone_global_pose(i).origin
		print("BONE ", bone, " rel=", world - player.global_position)
	if player.motion != null:
		print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))


func _dump_grind(player: WalkerController, skate: SkateStateModule) -> void:
	var top := float(skate.get("_grind_top"))
	print("==== GRIND ====")
	print("RIDE ", skate.get_grind_ride_y(), " TOP ", top, " PLAYER ", player.global_position)
	var rail := current_scene.find_child("EastIceCoping", true, false) as Node3D
	if rail != null:
		print("RAIL pos=", rail.global_position, " top_meta=", rail.get_meta("grind_top_y"))
		var coping := rail.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			var box := coping.global_transform * coping.mesh.get_aabb()
			print("COPING_AABB ", box, " crest=", box.position.y + box.size.y)
	for needle in ["skateboard_truck_F_mesh", "skateboard_truck_R_mesh", "skateboard_wheel_FL_mesh", "skateboard_wheel_FR_mesh"]:
		var n := player.find_child(needle, true, false) as MeshInstance3D
		if n == null or n.mesh == null:
			print("MISS ", needle)
			continue
		var box := n.global_transform * n.mesh.get_aabb()
		print(needle, " min_y=", box.position.y, " dy_top=", box.position.y - top, " x=", box.position.x + box.size.x * 0.5)


func _dump_nearby_meshes(main: Node, origin: Vector3, radius: float) -> void:
	print("==== NEAR GRIND MESHES ====")
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.visible and mi.mesh != null:
				var box := mi.global_transform * mi.mesh.get_aabb()
				var closest := Vector3(
					clampf(origin.x, box.position.x, box.position.x + box.size.x),
					clampf(origin.y, box.position.y, box.position.y + box.size.y),
					clampf(origin.z, box.position.z, box.position.z + box.size.z)
				)
				if closest.distance_to(origin) <= radius:
					print("NEAR ", mi.get_path(), " aabb=", box)
		for c in n.get_children():
			stack.append(c)


func _dump_ice_mat(tag: String, mi: MeshInstance3D) -> void:
	if mi == null:
		print(tag, " MISSING")
		return
	var mat := mi.get_active_material(0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		print(tag, " contrast=", sm.get_shader_parameter("ice_contrast"), " snow_soft=", sm.get_shader_parameter("snow_softness"), " ice_rgh=", sm.get_shader_parameter("ice_roughness"), " snow_rgh=", sm.get_shader_parameter("snow_roughness"), " deep=", sm.get_shader_parameter("deep_ice_color"))


func _cpu_skin_world(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi.mesh == null or mi.skin == null:
		return out
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skel == null:
		return out
	skel.force_update_all_bone_transforms()
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	if bones == null or weights == null:
		return out
	var fmt: int = mi.mesh.surface_get_format(0)
	var stride := 8 if (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	var bind_count := mi.skin.get_bind_count()
	for i in verts.size():
		var acc := Vector3.ZERO
		var wsum := 0.0
		for k in stride:
			var idx := i * stride + k
			if idx >= bones.size() or idx >= weights.size():
				break
			var w := float(weights[idx])
			if w <= 0.0001:
				continue
			var bind := int(bones[idx])
			if bind < 0 or bind >= bind_count:
				continue
			var bone_i := mi.skin.get_bind_bone(bind)
			if bone_i < 0:
				var bname := String(mi.skin.get_bind_name(bind))
				bone_i = skel.find_bone(bname)
			if bone_i < 0:
				continue
			var xf := skel.global_transform * skel.get_bone_global_pose(bone_i) * mi.skin.get_bind_pose(bind)
			acc += xf * verts[i] * w
			wsum += w
		if wsum > 0.0001:
			out.append(acc / wsum)
		else:
			out.append(mi.global_transform * verts[i])
	return out


func _rest_world(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in verts:
		out.append(mi.global_transform * v)
	return out


func _board_occlusion(mi: MeshInstance3D, world: PackedVector3Array, board_box: AABB, deck_top: float) -> Vector3:
	if mi.mesh == null or world.is_empty() or board_box.size.length() < 0.01:
		return Vector3.ZERO
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var expanded := board_box.grow(0.03)
	expanded.position.y = board_box.position.y - 0.02
	expanded.size.y = (deck_top + 0.10) - expanded.position.y
	var tris := 0
	if idx.size() >= 3:
		for t in range(0, idx.size() - 2, 3):
			var a: Vector3 = world[idx[t]]
			var b: Vector3 = world[idx[t + 1]]
			var c: Vector3 = world[idx[t + 2]]
			var tri := AABB(a, Vector3.ZERO).expand(b).expand(c)
			if tri.intersects(expanded):
				tris += 1
	var hem_near := 0
	var hem_below := 0
	var cx := board_box.position.x + board_box.size.x * 0.5
	var cz := board_box.position.z + board_box.size.z * 0.5
	for w in world:
		var d := Vector2(w.x - cx, w.z - cz).length()
		if d > 0.62:
			continue
		if w.y < deck_top + 0.14:
			hem_near += 1
			if w.y < deck_top - 0.005:
				hem_below += 1
	return Vector3(float(tris), float(hem_near), float(hem_below))


func _card_gap_stats(mi: MeshInstance3D, world: PackedVector3Array) -> Vector3:
	if mi.mesh == null or world.is_empty():
		return Vector3.ZERO
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var custom = arrays[Mesh.ARRAY_CUSTOM1]
	var hem: PackedInt32Array = PackedInt32Array()
	for i in world.size():
		var is_hem := world[i].y < 0.0
		if custom != null and i * 3 < (custom as PackedFloat32Array).size():
			is_hem = float((custom as PackedFloat32Array)[i * 3]) > 0.5
		if is_hem:
			hem.append(i)
	if hem.size() < 8:
		return Vector3.ZERO
	var adj := {}
	if idx.size() >= 3:
		for t in range(0, idx.size() - 2, 3):
			_link(adj, idx[t], idx[t + 1])
			_link(adj, idx[t + 1], idx[t + 2])
			_link(adj, idx[t + 2], idx[t])
	var gaps: Array[float] = []
	var isolated := 0
	var sample_n := mini(hem.size(), 400)
	for s in sample_n:
		var i: int = hem[int(float(s) * float(hem.size()) / float(sample_n))]
		var nearest := 999.0
		var neighbors: Array = adj.get(i, [])
		if neighbors.is_empty():
			isolated += 1
			continue
		for nb in neighbors:
			nearest = minf(nearest, world[i].distance_to(world[int(nb)]))
		gaps.append(nearest)
	if gaps.is_empty():
		return Vector3(0.0, 0.0, float(isolated))
	gaps.sort()
	var mean := 0.0
	for g in gaps:
		mean += g
	mean /= float(gaps.size())
	var p90 := gaps[int(clampf(float(gaps.size() - 1) * 0.9, 0.0, float(gaps.size() - 1)))]
	return Vector3(mean, p90, float(isolated))


func _link(adj: Dictionary, a: int, b: int) -> void:
	if not adj.has(a):
		adj[a] = []
	(adj[a] as Array).append(b)


func _xz_in_aabb(p: Vector3, box: AABB, pad: float) -> bool:
	return p.x >= box.position.x - pad and p.x <= box.position.x + box.size.x + pad and p.z >= box.position.z - pad and p.z <= box.position.z + box.size.z + pad


func _world_aabb(node: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var box := mi.global_transform * mi.mesh.get_aabb()
				if first:
					acc = box
					first = false
				else:
					acc = acc.merge(box)
		for c in n.get_children():
			stack.append(c)
	return acc
