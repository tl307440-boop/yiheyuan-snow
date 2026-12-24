extends SceneTree
## Runtime facts for robe clearance, grind materials, and snow shader params.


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
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	var model := player.find_child("winter_performer", true, false)
	print("SKATE_CLEAR ", model.get_meta("skate_clear") if model != null else -1.0)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("SHADER_CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("SHADER_ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))
			print("SHADER_FOOT_L ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_l"))
		print("MESH_AABB ", mi.get_aabb())
		print("MESH_VISIBLE ", mi.visible)
	var cam := player.get_camera()
	print("CAM ", cam.global_position if cam else Vector3.ZERO, " PITCH ", player.get("_current_pitch"))
	var lake := main.find_child("KunmingLake", true, false)
	if lake == null:
		lake = main.find_child("LakeSurface", true, false)
	print("LAKE_NODE ", lake)
	var lake_mi: MeshInstance3D = null
	if lake != null:
		lake_mi = lake as MeshInstance3D
		if lake_mi == null:
			lake_mi = lake.find_child("LakeSurface", true, false) as MeshInstance3D
	if lake_mi == null:
		for n in main.find_children("*", "MeshInstance3D", true, false):
			var m := n as MeshInstance3D
			if m.mesh != null and m.get_aabb().size.x > 40.0:
				lake_mi = m
				print("LAKE_CANDIDATE ", m.get_path(), " AABB ", m.get_aabb(), " MESH ", m.mesh)
				break
	if lake_mi != null and lake_mi.mesh != null:
		print("LAKE_AABB ", lake_mi.get_aabb(), " SURFACES ", lake_mi.mesh.get_surface_count())
		if lake_mi.mesh is PlaneMesh:
			var pm := lake_mi.mesh as PlaneMesh
			print("PLANE ", pm.size, " SUB ", pm.subdivide_width, pm.subdivide_depth)
		var lmat := lake_mi.get_active_material(0)
		if lmat is ShaderMaterial:
			print("LAKE_SNOW_SOFT ", (lmat as ShaderMaterial).get_shader_parameter("snow_softness"))
			print("LAKE_SNOW_ROUGH ", (lmat as ShaderMaterial).get_shader_parameter("snow_roughness"))
			print("LAKE_ICE_ROUGH ", (lmat as ShaderMaterial).get_shader_parameter("ice_roughness"))
	var rail := main.find_child("EastIceCoping", true, false) as Node3D
	if rail != null:
		var coping := rail.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null:
			print("COPING_MAT ", coping.material_override)
			print("COPING_AABB ", coping.get_aabb(), " POS ", coping.global_position)
		var wear := rail.find_child("GrindWear_L", true, false) as MeshInstance3D
		if wear != null:
			print("WEAR_POS ", wear.global_position, " MAT ", wear.material_override)
	print("DIAG_DONE")
	quit(0)
