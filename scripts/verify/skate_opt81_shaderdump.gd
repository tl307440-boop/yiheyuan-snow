extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("MESH ", mi)
	if mi != null:
		print("SURFACES ", mi.mesh.get_surface_count() if mi.mesh else -1)
		print("OVERRIDE0 ", mi.get_surface_override_material(0))
		print("ACTIVE0 ", mi.get_active_material(0))
		var mat := mi.get_active_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("SHADER ", sm.shader.resource_path if sm.shader else "none")
			print("CLEAR ", sm.get_shader_parameter("skate_clear"))
			print("READY ", sm.get_shader_parameter("skate_rest_ready"))
			print("ORIGIN ", sm.get_shader_parameter("skate_origin"))
			print("FOOT_L ", sm.get_shader_parameter("skate_foot_l"))
			print("FOOT_R ", sm.get_shader_parameter("skate_foot_r"))
			print("BODY ", sm.get_shader_parameter("skate_body"))
			print("BACK ", sm.get_shader_parameter("skate_back"))
			print("AXIS ", sm.get_shader_parameter("skate_axis"))
		var fmt: int = mi.mesh.surface_get_format(0)
		print("CUSTOM0 ", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0)
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	print("ROOT_Y ", root_n.position.y if root_n else -1)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null and mi != null:
		for bone in ["foot_l", "foot_r"]:
			var i := skel.find_bone(bone)
			var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(i).origin
			print(bone, " WORLD ", world, " MESH_LOCAL ", mi.to_local(world), " REL_Y ", world.y - player.global_position.y)
	var board := player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if board != null:
		var box: AABB = board.global_transform * board.mesh.get_aabb()
		print("DECK_TOP ", box.position.y + box.size.y, " PLAYER ", player.global_position.y)
	print("SHADERDUMP_DONE")
	quit(0)
