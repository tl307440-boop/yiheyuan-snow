extends SceneTree
## Runtime facts for robe / Mixamo / grind / ice-snow.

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
	for _j in range(24):
		if skate != null and skate.owns_movement():
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame

	print("CLIP ", player.motion._mixamo_clip if player.motion else "", " SRC ", player.motion._src_ready if player.motion else false)
	print("PLAYER ", player.global_position)
	var char_root := player.get_node_or_null("CharacterRoot") as Node3D
	if char_root != null:
		print("CHAR_ROOT ", char_root.global_position, " LOCAL_Y ", char_root.position.y, " ROT_Y ", char_root.rotation.y)
	var mount := player.find_child("SkateboardMount", true, false) as Node3D
	if mount != null:
		print("MOUNT ", mount.global_position, " LOCAL ", mount.position)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD_GLB ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	if board != null:
		print("BOARD_POS ", board.global_position, " ROT ", board.global_rotation)
		_dump_board_aabb(board)
		_dump_wheels(board)

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		var fmt: int = mi.mesh.surface_get_format(0)
		print("HAS_CUSTOM0 ", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, " SURFACES ", mi.mesh.get_surface_count())
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var custom = arrays[Mesh.ARRAY_CUSTOM0]
		print("CUSTOM0_SIZE ", custom.size() if custom != null else -1)
		if custom is PackedFloat32Array and custom.size() >= 6:
			print("CUSTOM0_0 ", custom[0], ",", custom[1], ",", custom[2])
			var ymin := 999.0
			var ymax := -999.0
			var idx := 1
			while idx < custom.size():
				ymin = minf(ymin, custom[idx])
				ymax = maxf(ymax, custom[idx])
				idx += 3
			print("CUSTOM0_Y ", ymin, " .. ", ymax)
		var mat := mi.get_surface_override_material(0) as ShaderMaterial
		if mat != null:
			print("CLEAR ", mat.get_shader_parameter("skate_clear"), " READY ", mat.get_shader_parameter("skate_rest_ready"))
			print("ORIGIN ", mat.get_shader_parameter("skate_origin"), " BODY ", mat.get_shader_parameter("skate_body"))
			print("AXIS ", mat.get_shader_parameter("skate_axis"), " BACK ", mat.get_shader_parameter("skate_back"))
			print("FOOT_L ", mat.get_shader_parameter("skate_foot_l"), " FOOT_R ", mat.get_shader_parameter("skate_foot_r"))
		print("MESH_AABB ", mi.get_aabb())

	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone in ["hips", "thigh_l", "shin_l", "foot_l", "foot_r", "hem_l", "hem_r", "train", "upper_arm_l"]:
			var bi := skel.find_bone(bone)
			if bi < 0:
				print("BONE_MISSING ", bone)
				continue
			var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
			print("BONE ", bone, " REL ", world - player.global_position)

	if skate != null:
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.36)
		skate.set("_trick_dur", 0.72)
	for _k in range(10):
		if skate != null:
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.36)
		player.global_position = Vector3(5.0, -0.58, -74.2)
		await physics_frame
		await process_frame
	print("KICK_PLAYER ", player.global_position)
	if char_root != null:
		print("KICK_ROOT ", char_root.global_position, " LOCAL_Y ", char_root.position.y)
	if mount != null:
		print("KICK_MOUNT ", mount.global_position)
	if board != null:
		print("KICK_BOARD ", board.global_position, " LOCAL_ROT ", board.rotation)
		_dump_board_aabb(board)
	if skel != null:
		var hi := skel.find_bone("hips")
		var fi := skel.find_bone("foot_l")
		var ai := skel.find_bone("upper_arm_l")
		if hi >= 0:
			print("KICK_HIPS ", (skel.global_transform * skel.get_bone_global_pose(hi).origin) - player.global_position)
		if fi >= 0:
			print("KICK_FOOT_L ", (skel.global_transform * skel.get_bone_global_pose(fi).origin) - player.global_position)
		if ai >= 0:
			print("KICK_ARM_L ", (skel.global_transform * skel.get_bone_global_pose(ai).origin) - player.global_position)
	print("KICK_CLIP ", player.motion._mixamo_clip if player.motion else "")

	if skate != null:
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _g in range(12):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
		player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
		player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	print("GRIND_PLAYER ", player.global_position, " RIDE ", skate.call("get_grind_ride_y") if skate else -1)
	if mount != null:
		print("GRIND_MOUNT ", mount.global_position)
	if board != null:
		_dump_board_aabb(board)
		_dump_wheels(board)
	var coping := main.find_child("CopingBody", true, false) as MeshInstance3D
	if coping != null and coping.mesh != null:
		print("COPING_GLOBAL ", coping.global_transform * coping.mesh.get_aabb())
	var sparks := player.find_child("GrindSparks", true, false) as GPUParticles3D
	if sparks != null:
		print("SPARKS emit=", sparks.emitting, " amount=", sparks.amount, " pass=", sparks.draw_pass_1)

	print("OPT80_DIAG_DONE")
	quit(0)


func _dump_board_aabb(board: Node3D) -> void:
	var combined := AABB()
	var any := false
	var stack: Array[Node] = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mesh_i := n as MeshInstance3D
			if mesh_i.mesh != null:
				var box: AABB = mesh_i.global_transform * mesh_i.mesh.get_aabb()
				combined = box if not any else combined.merge(box)
				any = true
				print("BOARD_MESH ", mesh_i.name, " AABB ", box)
		for c in n.get_children():
			stack.append(c)
	if any:
		print("BOARD_COMBINED ", combined, " SIZE ", combined.size)


func _dump_wheels(board: Node3D) -> void:
	var stack: Array[Node] = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var nm := String(n.name).to_lower()
		if n is Node3D and nm.begins_with("skateboard_wheel_") and not nm.ends_with("_mesh") and not nm.ends_with("_fittings"):
			var w := n as Node3D
			print("WHEEL ", w.name, " POS ", w.global_position)
		for c in n.get_children():
			stack.append(c)
