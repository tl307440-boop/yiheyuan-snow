extends SceneTree
## Diagnose skate pose, board scale, robe clearance, and zone masks.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		print("LOAD_FAIL ", err)
		quit(1)
		return
	for _i in range(8):
		await process_frame
		await physics_frame

	var player := get_first_node_in_group("player_walker") as WalkerController
	if player == null:
		print("NO_PLAYER")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("PLAYER_Y ", player.global_position)
	print("MESH ", mesh, " visible=", mesh.visible if mesh else false)
	if mesh != null:
		print("MESH_AABB_LOCAL ", mesh.get_aabb())
		print("MESH_GLOBAL ", mesh.global_position, " SCALE ", mesh.global_transform.basis.get_scale())
		if mesh.mesh != null:
			print("MESH_SURFACES ", mesh.mesh.get_surface_count())
			var aabb := mesh.mesh.get_aabb()
			print("MESH_BIND_AABB ", aabb)

	_dump_bones("WALK", player, skel)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
		await process_frame
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _k in range(24):
		await physics_frame
		await process_frame

	_dump_bones("SKATE_IDLE", player, skel)
	if skate != null:
		print("MODE ", skate.mode, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "")
		print("BOARD_ORIGIN ", skate.get_board_visual_origin(), " AXIS ", skate.get_board_axis())
		var board := player.find_child("StreetSkateboard", true, false)
		print("BOARD_NODE ", board)
		if board is Node3D:
			print("BOARD_GLOBAL ", (board as Node3D).global_position)
			print("BOARD_AABB ", _world_aabb(board as Node3D))
		var mount := player.get_node_or_null("SkateboardMount") as Node3D
		if mount != null:
			print("MOUNT ", mount.global_position, " ROT ", mount.rotation, " VIS ", mount.visible)
			_print_meshes(mount, 0)
	if mesh != null:
		print("SKATE_MESH_AABB_LOCAL ", mesh.get_aabb())
		print("CLEAR_META ", player.get("_character_model").get_meta("skate_clear", -1) if player.get("_character_model") else -1)
		if mesh.mesh != null:
			for s in mesh.mesh.get_surface_count():
				var mat := mesh.get_surface_override_material(s)
				if mat is ShaderMaterial:
					print("SHADER_CLEAR s", s, " ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"),
						" origin=", (mat as ShaderMaterial).get_shader_parameter("skate_origin"),
						" footL=", (mat as ShaderMaterial).get_shader_parameter("skate_foot_l"),
						" footR=", (mat as ShaderMaterial).get_shader_parameter("skate_foot_r"))
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("CHAR_ROOT pos=", root.position, " rot=", root.rotation_degrees, " scale=", root.scale)

	if skate != null and skate.owns_movement():
		skate.call("_do_ollie")
		await physics_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(12):
			await physics_frame
			await process_frame
		_dump_bones("KICKFLIP", player, skel)
		print("KICK_CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " T ", skate.get("_trick_t"))

	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	print("MASK ice ", IceQ.snow_mask_at(5.0, -76.0), " shore ", IceQ.snow_mask_at(10.4, -24.0), " mid ", IceQ.snow_mask_at(8.0, -40.0))
	quit(0)


func _dump_bones(tag: String, player: Node3D, skel: Skeleton3D) -> void:
	if skel == null:
		print(tag, " NO_SKEL")
		return
	skel.force_update_all_bone_transforms()
	var names := ["hips", "spine", "chest", "neck", "head", "upper_arm_l", "lower_arm_l", "hand_l",
		"upper_arm_r", "hand_r", "thigh_l", "shin_l", "foot_l", "thigh_r", "foot_r", "hem_l", "train"]
	print("==== ", tag, " player=", player.global_position)
	for bone_name in names:
		var i := skel.find_bone(bone_name)
		if i < 0:
			print(tag, " missing ", bone_name)
			continue
		var world := skel.global_transform * skel.get_bone_global_pose(i).origin
		var rel := world - player.global_position
		print(tag, " ", bone_name, " rel=", rel)


func _world_aabb(root_n: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array = [[root_n, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform if node != root_n else (node as Node3D).global_transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var world := xf * (node as MeshInstance3D).get_aabb()
			if first:
				acc = world
				first = false
			else:
				acc = acc.merge(world)
		for child in node.get_children():
			stack.append([child, xf])
	return acc


func _print_meshes(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		print(pad, "MESH ", mi.name, " aabb=", mi.get_aabb() if mi.mesh else "none", " vis=", mi.visible)
	for c in n.get_children():
		_print_meshes(c, depth + 1)
