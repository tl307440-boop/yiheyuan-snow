extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(30):
		await process_frame
	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	var detail := main.find_child("PlayIceDetail", true, false) as MeshInstance3D
	print("LAKE ", lake != null, " POS ", lake.global_position if lake else Vector3.ZERO, " VIS ", lake.visible if lake else false)
	if lake != null and lake.mesh is PlaneMesh:
		var pm := lake.mesh as PlaneMesh
		print("LAKE_PLANE ", pm.size, " SUB ", pm.subdivide_width, pm.subdivide_depth)
	if lake != null and lake.get_active_material(0) is ShaderMaterial:
		var sm := lake.get_active_material(0) as ShaderMaterial
		print("LAKE_HOLE ", sm.get_shader_parameter("play_hole"), sm.get_shader_parameter("play_hole_center"), sm.get_shader_parameter("play_hole_half"))
		print("LAKE_MAT ", sm.resource_path, " OVERRIDE ", lake.get_surface_override_material(0) != null)
	print("DETAIL ", detail != null)
	if detail != null:
		print("DETAIL_POS ", detail.global_position, " VIS ", detail.visible, " LAYERS ", detail.layers)
		if detail.mesh is PlaneMesh:
			var dp := detail.mesh as PlaneMesh
			print("DETAIL_PLANE ", dp.size, " SUB ", dp.subdivide_width, dp.subdivide_depth)
		if detail.material_override is ShaderMaterial:
			var dm := detail.material_override as ShaderMaterial
			print("DETAIL_HOLE ", dm.get_shader_parameter("play_hole"), " SHADER ", dm.shader.resource_path if dm.shader else "")
	print("PROBE_DONE")
	quit(0)
