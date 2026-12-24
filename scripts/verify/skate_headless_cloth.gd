extends SceneTree
## Measure skate cloth rest/skin without relying on bake_mesh.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(18):
		await process_frame
		await physics_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_third_person(true)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	for _w in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame

	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var smi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("WALK skel=", walk.skeleton if walk else "", " skin=", walk.skin != null if walk else false)
	print("SKATE skel=", smi.skeleton if smi else "", " skin=", smi.skin != null if smi else false, " mesh=", smi.mesh != null if smi else false)
	if smi != null:
		var skel_node := smi.get_node_or_null(smi.skeleton)
		print("SKATE_SKEL_NODE ", skel_node, " is_skel=", skel_node is Skeleton3D)
		print("SKATE_PARENT ", smi.get_parent().name if smi.get_parent() else "")
		var mat := smi.get_surface_override_material(0)
		print("SKATE_MAT ", mat, " shader=", (mat as ShaderMaterial).shader.resource_path if mat is ShaderMaterial else "")
		if mat is ShaderMaterial:
			print("SKATE_CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
		_dump_mesh_y("SKATE_REST", smi, false)
		_dump_custom(smi)
	if walk != null:
		_dump_mesh_y("WALK_REST", walk, false)
	if rig != null:
		print("HIP_REST ", rig.get_bone_rest(rig.find_bone("hips")).origin, " HIP_POSE ", rig.get_bone_pose_position(rig.find_bone("hips")))
		print("FOOT_L_REST ", rig.get_bone_global_rest(rig.find_bone("foot_l")).origin)
		print("FOOT_L_POSE ", rig.get_bone_global_pose(rig.find_bone("foot_l")).origin)
		print("RIG_SCALE ", rig.global_transform.basis.get_scale(), " MODEL_SCALE ", (player.find_child("WinterWalker", true, false) as Node3D).get_parent().scale if walk else Vector3.ZERO)

	print("BOARD_ORIGIN ", skate.get_board_visual_origin(), " DECK_FOOT_TARGET would use origin")
	print("skate_headless_cloth_DONE")
	quit(0)


func _dump_mesh_y(tag: String, mi: MeshInstance3D, _skinned: bool) -> void:
	if mi.mesh == null:
		return
	var ymin := 999.0
	var ymax := -999.0
	var n := 0
	for s in mi.mesh.get_surface_count():
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for v in verts:
			ymin = minf(ymin, v.y)
			ymax = maxf(ymax, v.y)
			n += 1
	print(tag, " local_ymin=", ymin, " local_ymax=", ymax, " verts=", n, " gpos=", mi.global_position)


func _dump_custom(mi: MeshInstance3D) -> void:
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if custom == null:
		print("NO_CUSTOM0")
		return
	var c: PackedFloat32Array = custom
	var cmin := 999.0
	var cmax := -999.0
	var mismatch := 0
	for i in verts.size():
		cmin = minf(cmin, c[i * 3 + 1])
		cmax = maxf(cmax, c[i * 3 + 1])
		if absf(c[i * 3 + 1] - verts[i].y) > 0.002:
			mismatch += 1
	print("CUSTOM0 y=", cmin, "..", cmax, " mismatch=", mismatch, " count=", verts.size(), " custom_len=", c.size())
	var fmt: int = mi.mesh.surface_get_format(0)
	print("FORMAT custom0=", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, " skin_flag bones=", arrays[Mesh.ARRAY_BONES] != null)
