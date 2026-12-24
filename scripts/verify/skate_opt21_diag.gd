extends SceneTree
## Runtime facts for skate robe / Mixamo / board / pigeon after opt20.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		print("NO_PLAYER")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(30):
		await physics_frame
		await process_frame

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("SKATING ", skate.mode if skate else -1, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "")
	print("SRC_READY ", player.motion.get("_src_ready") if player.motion else false)
	if mi != null:
		print("MI_AABB ", mi.get_aabb())
		print("MI_GLOBAL ", mi.global_transform)
		print("MI_VISIBLE ", mi.visible)
		var arr: Array = mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var minv := Vector3(999, 999, 999)
		var maxv := Vector3(-999, -999, -999)
		for v in verts:
			minv = Vector3(minf(minv.x, v.x), minf(minv.y, v.y), minf(minv.z, v.z))
			maxv = Vector3(maxf(maxv.x, v.x), maxf(maxv.y, v.y), maxf(maxv.z, v.z))
		print("REST_BOUNDS ", minv, " .. ", maxv, " n=", verts.size())
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("CLEAR ", sm.get_shader_parameter("skate_clear"))
			print("ORIGIN ", sm.get_shader_parameter("skate_origin"))
			print("AXIS ", sm.get_shader_parameter("skate_axis"))
			print("FOOT_L ", sm.get_shader_parameter("skate_foot_l"))
			print("FOOT_R ", sm.get_shader_parameter("skate_foot_r"))
	if skel != null:
		for bone_name in ["hips", "spine", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "hem_l", "train"]:
			var bi := skel.find_bone(bone_name)
			if bi < 0:
				print("BONE_MISS ", bone_name)
				continue
			var gp := skel.get_bone_global_pose(bi)
			var world := skel.global_transform * gp.origin
			print("BONE ", bone_name, " world=", world, " local_y=", world.y - player.global_position.y)

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD ", board)
	if board != null:
		print("BOARD_POS ", board.global_position, " scale=", board.scale)
		_dump_meshes(board, "BOARD_MESH")
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_AABB ", flock.multimesh.mesh.get_aabb(), " scale=", flock.get("_mesh_scale"))
		var pmat := flock.multimesh.mesh.surface_get_material(0)
		print("PIGEON_MAT ", pmat)
		if pmat is ShaderMaterial:
			print("PIGEON_ALBEDO ", (pmat as ShaderMaterial).get_shader_parameter("albedo_texture"))

	if skate != null:
		skate.call("_do_ollie")
		for _e in range(8):
			await physics_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(16):
			await physics_frame
			await process_frame
		print("KICK_CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " t=", skate.get("_trick_t"))
		if skel != null:
			for bone_name in ["foot_l", "foot_r", "hand_l", "thigh_l", "upper_arm_l"]:
				var bi := skel.find_bone(bone_name)
				if bi < 0:
					continue
				var world := skel.global_transform * skel.get_bone_global_pose(bi).origin
				print("KICK_BONE ", bone_name, " yrel=", world.y - player.global_position.y)

	var src := load("res://assets/animations/mixamo/skate_kickflip.glb") as PackedScene
	if src != null:
		var inst := src.instantiate()
		var src_skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		print("SRC_BONES ", src_skel.get_bone_count() if src_skel else -1)
		if src_skel != null:
			for i in mini(src_skel.get_bone_count(), 24):
				print("SRC ", src_skel.get_bone_name(i), " rest=", src_skel.get_bone_rest(i).origin)
		if ap != null:
			print("SRC_ANIMS ", ap.get_animation_list())
			if ap.get_animation_list().size() > 0:
				var clip := ap.get_animation(ap.get_animation_list()[0])
				print("SRC_CLIP ", ap.get_animation_list()[0], " len=", clip.length, " tracks=", clip.get_track_count())
		inst.free()
	print("OPT21_DIAG_DONE")
	quit(0)


func _dump_meshes(node: Node, tag: String) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		print(tag, " ", mi.name, " aabb=", mi.get_aabb(), " vis=", mi.visible)
	for child in node.get_children():
		_dump_meshes(child, tag)
