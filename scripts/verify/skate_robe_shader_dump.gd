extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(10):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(36):
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var mat := mi.get_surface_override_material(0) as ShaderMaterial
	print("CLEAR ", mat.get_shader_parameter("skate_clear"))
	print("ORIGIN ", mat.get_shader_parameter("skate_origin"))
	print("AXIS ", mat.get_shader_parameter("skate_axis"))
	print("FOOT_L ", mat.get_shader_parameter("skate_foot_l"))
	print("FOOT_R ", mat.get_shader_parameter("skate_foot_r"))
	print("MI_TO_LOCAL_L ", mi.to_local(skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin))
	print("SHADER ", mat.shader.resource_path)
	print("CODE_HAS_INVERSE ", mat.shader.code.contains("inverse(MODEL_MATRIX)"))
	print("CODE_HAS_SCISSOR ", mat.shader.code.contains("ALPHA_SCISSOR"))
	print("FOOT_BONE_L ", skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin)
	print("FOOT_BONE_R ", skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_r")).origin)
	print("AABB ", mi.get_aabb())
	quit(0)
