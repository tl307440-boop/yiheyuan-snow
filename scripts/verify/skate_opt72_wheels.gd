extends SceneTree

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
	player.global_position = Vector3(9.52, -0.6093, -30.4)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _g in range(12):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
		await physics_frame
		await process_frame
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var stack: Array = [board]
	while board != null and not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var nm := String(mi.name)
			if nm.begins_with("skateboard_wheel_") and nm.ends_with("_mesh"):
				var ymin := 99.0
				var arrays: Array = mi.mesh.surface_get_arrays(0)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for v in verts:
					var w: Vector3 = mi.global_transform * v
					ymin = minf(ymin, w.y)
				print("WHEEL_VERT ", nm, " min_y=", ymin, " aabb_y=", (mi.global_transform * mi.get_aabb()).position.y)
		for c in n.get_children():
			stack.append(c)
	var east := main.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		var coping := east.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			var ymax := -99.0
			var arrays: Array = coping.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var w: Vector3 = coping.global_transform * v
				ymax = maxf(ymax, w.y)
			print("COPING_VERT_TOP ", ymax, " pos=", coping.global_position)
		var cs := east.find_child("CollisionShape3D", true, false) as CollisionShape3D
		if cs != null and cs.shape is BoxShape3D:
			var box := cs.shape as BoxShape3D
			print("COLLISION_TOP ", cs.global_position.y + box.size.y * 0.5, " center=", cs.global_position)
	print("WHEEL_DONE")
	quit(0)
