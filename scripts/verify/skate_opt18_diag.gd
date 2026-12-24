extends SceneTree
## Dump live skate visual facts after mount.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(10):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		print("NO_PLAYER")
		quit(1)
		return
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		await physics_frame
		await process_frame

	print("POS ", player.global_position, " skating=", skate.owns_movement() if skate else false)
	if player.motion != null:
		print("SRC_READY ", player.motion.get("_src_ready"), " CLIP ", player.motion.get("_mixamo_clip"))
		var src_skel: Skeleton3D = player.motion.get("_src_skel")
		if src_skel != null:
			var hips := src_skel.find_bone("Hips")
			var foot := src_skel.find_bone("LeftFoot")
			print("SRC_BONES ", src_skel.get_bone_count())
			if hips >= 0:
				print("SRC_HIPS ", src_skel.get_bone_global_pose(hips).origin)
			if foot >= 0:
				print("SRC_FOOT ", src_skel.get_bone_global_pose(foot).origin)
		var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
		if rig != null:
			for bone_name in ["hips", "head", "foot_l", "foot_r", "hem_l", "train"]:
				var i := rig.find_bone(bone_name)
				if i >= 0:
					var w := rig.global_transform * rig.get_bone_global_pose(i).origin
					print("DST ", bone_name, " world=", w, " relY=", w.y - player.global_position.y)

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD_NODE ", board)
	if board != null:
		print("BOARD_SCALE ", board.scale, " rot=", board.rotation_degrees, " pos=", board.global_position)
		_dump_meshes(board, "BOARD")
		var aabb := _world_aabb(board)
		print("BOARD_WORLD_AABB ", aabb, " size=", aabb.size)

	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null:
		print("MESH_AABB ", mesh.get_aabb(), " visible=", mesh.visible)
		if mesh.mesh != null:
			for s in mesh.mesh.get_surface_count():
				var mat := mesh.get_surface_override_material(s)
				if mat is ShaderMaterial:
					var sm := mat as ShaderMaterial
					print("CLEAR ", sm.get_shader_parameter("skate_clear"),
						" origin=", sm.get_shader_parameter("skate_origin"),
						" footL=", sm.get_shader_parameter("skate_foot_l"),
						" footR=", sm.get_shader_parameter("skate_foot_r"))

	var wear := main.find_child("CopingGrindWear", true, false) as MeshInstance3D
	if wear != null:
		print("WEAR pos=", wear.global_position, " aabb=", wear.global_transform * wear.get_aabb())
	var coping := main.find_child("CopingBody", true, false) as MeshInstance3D
	if coping != null:
		print("COPING pos=", coping.global_position, " aabb=", coping.global_transform * coping.get_aabb())

	quit(0)


func _dump_meshes(node: Node, tag: String) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var aabb := mi.get_aabb()
		print(tag, " MESH ", mi.name, " local_aabb=", aabb, " vis=", mi.visible)
	for child in node.get_children():
		_dump_meshes(child, tag)


func _world_aabb(node: Node) -> AABB:
	var first := true
	var acc := AABB()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var xa := mi.global_transform * mi.get_aabb()
				if first:
					acc = xa
					first = false
				else:
					acc = acc.merge(xa)
		for c in n.get_children():
			stack.append(c)
	return acc
