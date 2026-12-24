extends SceneTree
## CUSTOM0 / coping / grind seat diagnosis.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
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
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(20):
		if skate != null and skate.owns_movement():
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		var fmt: int = mi.mesh.surface_get_format(0)
		print("FMT ", fmt)
		print("HAS_CUSTOM0 ", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0)
		print("CUSTOM0_SHIFT ", Mesh.ARRAY_FORMAT_CUSTOM0, " MASK ", Mesh.ARRAY_FORMAT_CUSTOM_MASK)
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var custom: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0] if arrays[Mesh.ARRAY_CUSTOM0] != null else PackedFloat32Array()
		print("CUSTOM0_SIZE ", custom.size())
		if custom.size() >= 9:
			print("CUSTOM0_0 ", custom[0], ",", custom[1], ",", custom[2])
			var mid := int(custom.size() / 2)
			print("CUSTOM0_MID ", custom[mid], ",", custom[mid + 1], ",", custom[mid + 2])
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		print("VERT0 ", verts[0] if verts.size() > 0 else Vector3.ZERO, " NVERTS ", verts.size())
		var mat := mi.get_surface_override_material(0) as ShaderMaterial
		if mat != null:
			print("CLEAR ", mat.get_shader_parameter("skate_clear"), " READY ", mat.get_shader_parameter("skate_rest_ready"))
			print("ORIGIN ", mat.get_shader_parameter("skate_origin"), " BODY ", mat.get_shader_parameter("skate_body"), " AXIS ", mat.get_shader_parameter("skate_axis"))

	var coping := main.find_child("CopingBody", true, false) as MeshInstance3D
	if coping != null and coping.mesh != null:
		print("COPING_AABB ", coping.mesh.get_aabb(), " GLOBAL ", coping.global_transform * coping.mesh.get_aabb())
		print("COPING_POS ", coping.global_position)
	var body := main.find_child("CopingStoneBody", true, false) as MeshInstance3D
	if body != null and body.mesh != null:
		print("BODY_AABB ", body.global_transform * body.mesh.get_aabb())
	print("MESHDIAG_DONE")
	quit(0)
