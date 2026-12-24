extends SceneTree
## Dump rest bounds, Mixamo bones, kickflip pose, board follow, snow masks.

const IceQ := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
		await physics_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		print("NO_PLAYER")
		quit(1)
		return
	_dump_mesh(player)
	_dump_src_bones(player)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame
	_dump_pose(player, skate, "GLIDE")
	if skate != null and skate.owns_movement():
		skate.call("_do_ollie")
		for _e in range(6):
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(12):
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.34)
			await physics_frame
			await process_frame
		_dump_pose(player, skate, "KICKFLIP")
	print("SNOW_QUERY ice=", IceQ.snow_mask_at(5.0, -76.0), " shore=", IceQ.snow_mask_at(8.55, -23.4), " split=", IceQ.snow_mask_at(6.4, -22.4), " open=", IceQ.snow_mask_at(-8.0, -90.0))
	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	if lake != null:
		var mat := lake.get_active_material(0)
		if mat is ShaderMaterial:
			print("LAKE_SNOW_COVERAGE ", (mat as ShaderMaterial).get_shader_parameter("snow_coverage"))
			print("LAKE_SOFT ", (mat as ShaderMaterial).get_shader_parameter("snow_softness"))
			print("LAKE_DEEP ", (mat as ShaderMaterial).get_shader_parameter("deep_ice_color"))
	print("skate_opt66_DIAG_DONE")
	quit(0)


func _dump_mesh(player: Node) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		print("MESH_MISSING")
		return
	print("MESH_AABB ", mi.mesh.get_aabb(), " SURF ", mi.mesh.get_surface_count(), " SKIN ", mi.skin != null)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	print("VERTS ", verts.size(), " CUSTOM ", typeof(custom))
	var ymin := 1e9
	var ymax := -1e9
	var xmin := 1e9
	var xmax := -1e9
	var zmin := 1e9
	var zmax := -1e9
	var hem_n := 0
	var hem_low := 0
	for v in verts:
		ymin = minf(ymin, v.y)
		ymax = maxf(ymax, v.y)
		xmin = minf(xmin, v.x)
		xmax = maxf(xmax, v.x)
		zmin = minf(zmin, v.z)
		zmax = maxf(zmax, v.z)
		if v.y < 0.74:
			hem_n += 1
		if v.y < 0.18:
			hem_low += 1
	print("REST_BOUNDS y=", ymin, "..", ymax, " x=", xmin, "..", xmax, " z=", zmin, "..", zmax, " hem74=", hem_n, " hem18=", hem_low)
	if custom is PackedFloat32Array:
		var c: PackedFloat32Array = custom
		print("CUSTOM_FLOATS ", c.size(), " expect ", verts.size() * 3)
		if c.size() >= 9:
			print("CUSTOM0 ", Vector3(c[0], c[1], c[2]), " VERT0 ", verts[0])
	var mat := mi.get_surface_override_material(0)
	if mat is ShaderMaterial:
		print("SHADER ", (mat as ShaderMaterial).shader.resource_path if (mat as ShaderMaterial).shader else "none")
		print("REST_READY ", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"), " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))


func _dump_src_bones(player: Node) -> void:
	var src := player.find_child("SkateSourceRig", true, false)
	print("SRC_RIG ", src != null)
	if src == null:
		return
	var skel := src.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print("SRC_SKEL_MISSING")
		return
	print("SRC_BONES ", skel.get_bone_count())
	for i in skel.get_bone_count():
		print("SRC_BONE ", i, " ", skel.get_bone_name(i), " rest=", skel.get_bone_global_rest(i).origin)
	var ap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		print("SRC_CLIPS ", ap.get_animation_list())


func _dump_pose(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print(tag, " POS ", player.global_position, " MODE ", skate.mode if skate else -1)
	if player.motion != null:
		print(tag, " CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"), " TRICK ", skate.get("_trick_name") if skate else "")
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print(tag, " BOARD ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	if board != null:
		print(tag, " BOARD_POS ", board.global_position, " BOARD_Y_REL ", board.global_position.y - player.global_position.y)
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print(tag, " ROOT_ROT ", root.rotation, " ROOT_POS ", root.position)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone in ["hips", "spine", "chest", "head", "upper_arm_l", "upper_arm_r", "thigh_l", "shin_l", "foot_l", "foot_r", "hand_l", "hem_l", "train", "ribbon_l"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				var g := skel.get_bone_global_pose(i)
				print(tag, " BONE ", bone, " origin=", g.origin, " yrel=", (skel.global_transform * g.origin).y - player.global_position.y)
	var src_skel: Skeleton3D = player.motion.get("_src_skel") if player.motion != null else null
	if src_skel != null:
		for bone in ["Hips", "LeftFoot", "RightFoot", "LeftHand", "Head"]:
			var i := src_skel.find_bone(bone)
			if i >= 0:
				print(tag, " SRC ", bone, " ", src_skel.get_bone_global_pose(i).origin)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var wmat := mi.get_surface_override_material(0)
		if wmat is ShaderMaterial:
			print(tag, " CLEAR ", (wmat as ShaderMaterial).get_shader_parameter("skate_clear"), " REST ", (wmat as ShaderMaterial).get_shader_parameter("skate_rest_ready"), " ORIGIN ", (wmat as ShaderMaterial).get_shader_parameter("skate_origin"))
