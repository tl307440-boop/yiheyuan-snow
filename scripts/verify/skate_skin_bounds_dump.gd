extends SceneTree
## Skin the performer mesh on CPU and report deformed bounds while skating.

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(8):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
	_dump(player, "WALK")
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(2):
		await physics_frame
		await process_frame
	_dump(player, "SKATE_2")
	for _n in range(28):
		await physics_frame
		await process_frame
	_dump(player, "SKATE_30")
	player.set_movement_enabled(false)
	for _m in range(16):
		await process_frame
		await physics_frame
	_dump(player, "SKATE_FROZEN")
	quit(0)


func _dump(player: WalkerController, tag: String) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if mi == null or skel == null or mi.mesh == null or mi.skin == null:
		print(tag, " MISSING mesh/skin")
		return
	var bounds := _skinned_aabb(mi, skel)
	print(tag, " SKINNED_AABB pos=", bounds.position, " size=", bounds.size)
	print(tag, " HEAD ", _bone(skel, "head"), " FOOT_L ", _bone(skel, "foot_l"), " HEM_L ", _bone(skel, "hem_l"), " TRAIN ", _bone(skel, "train"))
	print(tag, " THIGH_L rot=", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")))
	var board := player.get_node_or_null("SkateboardMount") as Node3D
	if board != null:
		print(tag, " BOARD vis=", board.visible, " pos=", board.global_position)


func _bone(skel: Skeleton3D, name: String) -> Vector3:
	var i := skel.find_bone(name)
	if i < 0:
		return Vector3.INF
	return skel.get_bone_global_pose(i).origin


func _skinned_aabb(mi: MeshInstance3D, skel: Skeleton3D) -> AABB:
	var mesh := mi.mesh
	var skin := mi.skin
	var acc := AABB()
	var first := true
	var bind_xforms: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone_i := skin.get_bind_bone(b)
		if bone_i < 0:
			bone_i = skel.find_bone(skin.get_bind_name(b))
		var pose := skel.get_bone_global_pose(bone_i) if bone_i >= 0 else Transform3D.IDENTITY
		bind_xforms.append(pose * skin.get_bind_pose(b))
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if bones == null or weights == null:
			continue
		var stride := 4
		if bones.size() == verts.size() * 8:
			stride = 8
		for vi in verts.size():
			var p := Vector3.ZERO
			var wsum := 0.0
			for k in stride:
				var w := float(weights[vi * stride + k])
				if w <= 0.0001:
					continue
				var bi := int(bones[vi * stride + k])
				if bi < 0 or bi >= bind_xforms.size():
					continue
				p += (bind_xforms[bi] * verts[vi]) * w
				wsum += w
			if wsum > 0.0001:
				p /= wsum
			if first:
				acc = AABB(p, Vector3.ZERO)
				first = false
			else:
				acc = acc.expand(p)
	return acc
