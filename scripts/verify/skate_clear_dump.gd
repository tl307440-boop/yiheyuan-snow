extends SceneTree
## Dump skate robe-clearance shader params after mounting.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(8):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var mat := mesh.get_surface_override_material(0) as ShaderMaterial if mesh != null else null
	print("SKATING ", skate.owns_movement())
	print("MESH ", mesh)
	print("AABB ", mesh.get_aabb() if mesh != null else AABB())
	print("MESH_XF ", mesh.global_transform if mesh != null else Transform3D.IDENTITY)
	print("BOARD_ORIGIN_W ", skate.get_board_visual_origin())
	print("BOARD_AXIS_W ", skate.get_board_axis())
	if mat != null:
		print("CLEAR ", mat.get_shader_parameter("skate_clear"))
		print("ORIGIN_LOCAL ", mat.get_shader_parameter("skate_origin"))
		print("AXIS_LOCAL ", mat.get_shader_parameter("skate_axis"))
		print("FOOT_L ", mat.get_shader_parameter("skate_foot_l"))
		print("FOOT_R ", mat.get_shader_parameter("skate_foot_r"))
	print("CLEAR_DUMP_DONE")
	quit(0)
