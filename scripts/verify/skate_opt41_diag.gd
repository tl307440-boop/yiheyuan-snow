extends SceneTree
## Runtime facts before opt41 robe / Mixamo / grind / ice fixes.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(18):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("BOARD_GLB ", player.find_child("StreetSkateboard", true, false) != null)
	print("FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_AABB ", flock.multimesh.mesh.get_aabb())
		print("PIGEON_SCALE ", flock.get("_mesh_scale"))
	if player.motion != null:
		print("SRC_READY ", player.motion.get("_src_ready"))
		var src_player: AnimationPlayer = player.motion.get("_src_player")
		if src_player != null:
			print("SRC_CLIPS ", src_player.get_animation_list())
		var src_skel: Skeleton3D = player.motion.get("_src_skel")
		if src_skel != null:
			print("SRC_BONES")
			for i in src_skel.get_bone_count():
				print("  ", src_skel.get_bone_name(i))
	if mi != null and mi.mesh != null:
		print("MESH_AABB ", mi.mesh.get_aabb(), " SURFACES ", mi.mesh.get_surface_count())
		var arrays := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		print("VERT_COUNT ", verts.size())
	if skel != null:
		print("DST_BONES")
		for i in skel.get_bone_count():
			print("  ", skel.get_bone_name(i))

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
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
	_dump_pose(player, skel, mi, "GLIDE")
	if mi != null:
		print("GLIDE_WORLD_AABB ", mi.global_transform * mi.get_aabb())

	if skate != null:
		skate.call("_do_ollie")
		for _e in range(6):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_dur", 0.56)
		var hold_y := player.global_position.y
		for _f in range(12):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			player.global_position.y = maxf(player.global_position.y, hold_y + 0.42)
			player.velocity.y = maxf(player.velocity.y, 1.6)
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			await physics_frame
			await process_frame
		_dump_pose(player, skel, mi, "KICK")
		print("KICK_PLAYER ", player.global_position)
		var board := player.find_child("StreetSkateboard", true, false) as Node3D
		print("KICK_BOARD ", board.global_position if board else Vector3.ZERO)
		if mi != null:
			print("KICK_WORLD_AABB ", mi.global_transform * mi.get_aabb())
		if player.motion != null:
			print("KICK_CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))
			var src_skel2: Skeleton3D = player.motion.get("_src_skel")
			if src_skel2 != null:
				for bone in ["Hips", "LeftFoot", "RightFoot", "LeftArm", "RightArm"]:
					var bi := src_skel2.find_bone(bone)
					if bi >= 0:
						print("KICK_SRC ", bone, " ", src_skel2.get_bone_global_pose(bi).origin)

	print("SNOW ice ", IceSurface.snow_mask_at(5.0, -76.0), " shore ", IceSurface.snow_mask_at(8.55, -18.9), " split ", IceSurface.snow_mask_at(6.4, -22.4), " open ", IceSurface.snow_mask_at(-8.0, -90.0))
	print("OPT41_DIAG_DONE")
	quit(0)


func _dump_pose(player: Node, skel: Skeleton3D, mi: MeshInstance3D, tag: String) -> void:
	if player.get("motion") != null:
		print(tag, " CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))
	if mi != null and mi.mesh != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print(tag, " CLEAR ", sm.get_shader_parameter("skate_clear"), " ORIGIN ", sm.get_shader_parameter("skate_origin"), " BODY ", sm.get_shader_parameter("skate_body"), " FOOTL ", sm.get_shader_parameter("skate_foot_l"), " FOOTR ", sm.get_shader_parameter("skate_foot_r"))
	if skel == null:
		return
	for bone in ["hips", "spine", "chest", "upper_arm_l", "upper_arm_r", "thigh_l", "shin_l", "foot_l", "foot_r", "hem_l", "train"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			var p := skel.get_bone_global_pose(i)
			print(tag, " ", bone, " o=", p.origin, " q=", p.basis.get_rotation_quaternion())
