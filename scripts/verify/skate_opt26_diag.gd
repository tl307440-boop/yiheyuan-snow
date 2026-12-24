extends SceneTree
## One-shot facts for robe clearance, camera framing, pigeon maps, and zone cameras.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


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
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame

	var cam := player.get_camera()
	print("CAM ", cam.global_position if cam else Vector3.INF, " LOOK ", -cam.global_transform.basis.z if cam else Vector3.ZERO)
	print("PLAYER ", player.global_position, " YAW ", player.rotation.y)
	print("BODY_YAW ", player.get("_body_yaw"), " PITCH ", player.get("_current_pitch"))
	var spring := player.get_node_or_null("HeadPivot/SpringArm3D") as SpringArm3D
	print("SPRING ", spring.spring_length if spring else -1.0, " POS ", spring.position if spring else Vector3.ZERO)
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	print("CHAR_ROOT rot ", root_n.rotation if root_n else Vector3.ZERO, " pos ", root_n.position if root_n else Vector3.ZERO)

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		print("MESH aabb ", mi.get_aabb(), " vis ", mi.visible, " xf ", mi.global_transform)
		var mat := mi.get_surface_override_material(0) as ShaderMaterial
		if mat != null:
			print("CLEAR ", mat.get_shader_parameter("skate_clear"))
			print("ORIGIN ", mat.get_shader_parameter("skate_origin"))
			print("AXIS ", mat.get_shader_parameter("skate_axis"))
			print("BACK ", mat.get_shader_parameter("skate_back"))
			print("FOOT_L ", mat.get_shader_parameter("skate_foot_l"), " FOOT_R ", mat.get_shader_parameter("skate_foot_r"))
		_dump_hem_samples(mi)

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD ", board != null, " fallback ", player.find_child("FallbackDeck", true, false) != null)
	if board != null:
		print("BOARD_XF ", board.global_transform)
	if skate != null:
		print("BOARD_ORIGIN ", skate.get_board_visual_origin(), " AXIS ", skate.get_board_axis())

	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone_name in ["hips", "head", "foot_l", "foot_r", "hand_l", "hand_r", "hem_l", "train"]:
			var i := skel.find_bone(bone_name)
			if i >= 0:
				var wp := skel.global_transform * skel.get_bone_global_pose(i).origin
				print("BONE ", bone_name, " world ", wp, " relY ", wp.y - player.global_position.y)

	if player.motion != null:
		print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))

	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	for p in [Vector3(5.0, 0, -76.0), Vector3(10.4, 0, -24.0), Vector3(8.72, 0, -18.5), Vector3(5.1, 0, -78.6)]:
		print("MASK ", p, " ", IceQ.snow_mask_at(p.x, p.z))

	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		var mesh := flock.multimesh.mesh
		print("PIGEON_AABB ", mesh.get_aabb(), " SURF ", mesh.get_surface_count())
		var pmat := mesh.surface_get_material(0)
		if pmat is ShaderMaterial:
			var sm := pmat as ShaderMaterial
			print("PIGEON_ALBEDO ", sm.get_shader_parameter("albedo_texture"))
			print("PIGEON_NORMAL ", sm.get_shader_parameter("normal_texture"))
			print("PIGEON_ROUGH ", sm.get_shader_parameter("roughness_texture"))

	print("SKATE_OPT26_DIAG_DONE")
	quit(0)


func _dump_hem_samples(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var min_y := 99.0
	var max_y := -99.0
	var low := 0
	var below_board := 0
	for v in verts:
		min_y = minf(min_y, v.y)
		max_y = maxf(max_y, v.y)
		if v.y < 0.35:
			low += 1
		if v.y < 0.16:
			below_board += 1
	print("VERT n=", verts.size(), " minY=", min_y, " maxY=", max_y, " y<0.35=", low, " y<0.16=", below_board)
