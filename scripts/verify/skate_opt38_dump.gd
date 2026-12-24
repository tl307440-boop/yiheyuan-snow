extends SceneTree
## Runtime facts: robe clearance, board asset, Mixamo clip, grind rail, snow zones.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	player.velocity = Vector3.ZERO
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var fallback := player.find_child("FallbackDeck", true, false)
	print("BOARD_GLB ", board != null, " FALLBACK ", fallback != null)
	if board != null:
		print("BOARD_AABB ", _world_aabb(board))
	if mi != null:
		print("MESH_AABB_LOCAL ", mi.mesh.get_aabb() if mi.mesh else AABB())
		print("MESH_AABB_WORLD ", _world_aabb(mi))
		print("SKATE_CLEAR_META ", player.get_node_or_null("CharacterRoot"))
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("SHADER_CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("SHADER_ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))
			print("SHADER_AXIS ", (mat as ShaderMaterial).get_shader_parameter("skate_axis"))
			print("SHADER_BACK ", (mat as ShaderMaterial).get_shader_parameter("skate_back"))
			print("SHADER_FOOT_L ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_l"))
			print("SHADER_FOOT_R ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_r"))
	if player.motion != null:
		print("MIXAMO_CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))
		var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
		if rig != null:
			for bone in ["hips", "thigh_l", "shin_l", "foot_l", "upper_arm_l", "upper_arm_r"]:
				var i := rig.find_bone(bone)
				if i >= 0:
					print("BONE ", bone, " ", rig.get_bone_global_pose(i).origin)

	print("SNOW_SPAWN ", IceSurface.snow_mask_at(5.0, -74.2))
	print("SNOW_SHORE ", IceSurface.snow_mask_at(9.6, -25.4))
	print("SNOW_MID ", IceSurface.snow_mask_at(2.6, -74.2))
	if skate != null:
		print("SKATE_SNOW_MASK ", skate.snow_mask, " ICE_DRAG ", skate.ice_drag, " SNOW_DRAG ", skate.snow_drag)

	var rails := player.get_tree().get_nodes_in_group("ice_grind_rail")
	print("GRIND_RAILS ", rails.size())
	for rail in rails:
		print("RAIL ", rail.name, " top ", rail.get_meta("grind_top_y"), " a ", rail.get_meta("grind_a"))
		var coping := rail.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null:
			print("  COPING_AABB ", _world_aabb(coping))
		var wear := rail.find_child("GrindWear_L", true, false) as MeshInstance3D
		if wear != null:
			print("  WEAR_L ", wear.global_position, " AABB ", _world_aabb(wear))

	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_MESH ", flock.multimesh.mesh.get_aabb(), " SURF ", flock.multimesh.mesh.get_surface_count())
		var pmat := flock.multimesh.mesh.surface_get_material(0)
		print("PIGEON_MAT ", pmat)

	print("DUMP_DONE")
	quit(0)


func _world_aabb(node: Node) -> AABB:
	var combined := AABB()
	var has := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var box := mi.global_transform * mi.mesh.get_aabb()
				if not has:
					combined = box
					has = true
				else:
					combined = combined.merge(box)
		for c in n.get_children():
			stack.append(c)
	return combined
