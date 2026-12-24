extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	await process_frame
	await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	for _i in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("MI_PATH ", mi.get_path())
	print("MI_XFORM ", mi.transform)
	print("MI_GLOBAL ", mi.global_transform)
	print("MI_AABB ", mi.get_aabb())
	print("PARENT ", mi.get_parent().name, " ", (mi.get_parent() as Node3D).transform)
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var min_y := 99.0
	var max_y := -99.0
	var low := 0
	var low_center := 0
	var low_wide := 0
	for v in verts:
		min_y = minf(min_y, v.y)
		max_y = maxf(max_y, v.y)
		if v.y < 0.35:
			low += 1
			if Vector2(v.x, v.z).length() < 0.16:
				low_center += 1
			else:
				low_wide += 1
	print("REST_Y ", min_y, " .. ", max_y, " n=", verts.size())
	print("LOW y<0.35 ", low, " center=", low_center, " wide=", low_wide)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("SKEL_GLOBAL ", skel.global_transform)
	print("MODEL ", player.find_child("winter_performer", true, false))
	var model := player.get_node_or_null("CharacterRoot")
	if model != null:
		print("CHAR_ROOT ", (model as Node3D).transform)
		for c in model.get_children():
			if c is Node3D:
				print("CHAR_CHILD ", c.name, " ", (c as Node3D).transform, " scale=", (c as Node3D).scale)
	quit(0)
