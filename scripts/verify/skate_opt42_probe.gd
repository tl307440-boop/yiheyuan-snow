extends SceneTree
## Runtime facts for robe, Mixamo, grind rail children, and play ice detail.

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
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		player.global_position = Vector3(5.0, -1.12, -74.2)
		skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame
	print("BOARD_ORIGIN ", skate.call("get_board_visual_origin"))
	print("BOARD_AXIS ", skate.call("get_board_axis"))
	var detail := main.find_child("PlayIceDetail", true, false) as MeshInstance3D
	print("DETAIL ", detail != null)
	if detail != null:
		print("DETAIL_POS ", detail.global_position, " VIS ", detail.visible, " MESH ", detail.mesh)
		if detail.mesh is PlaneMesh:
			var pm := detail.mesh as PlaneMesh
			print("DETAIL_PLANE ", pm.size, " SUB ", pm.subdivide_width, "x", pm.subdivide_depth)
		print("DETAIL_AABB ", detail.get_aabb())
		print("DETAIL_MAT ", detail.material_override)
	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	if lake != null and lake.mesh is PlaneMesh:
		var lp := lake.mesh as PlaneMesh
		print("LAKE_PLANE ", lp.size, " SUB ", lp.subdivide_width, "x", lp.subdivide_depth, " POS ", lake.global_position)
	var rail := main.find_child("EastIceCoping", true, false)
	if rail != null:
		for child in rail.get_children():
			print("RAIL_CHILD ", child.name, " ", child.get_class())
			if child is MeshInstance3D:
				var mi := child as MeshInstance3D
				print("  MESH_POS ", mi.position, " MAT ", mi.material_override)
	skate.call("_do_ollie")
	for _e in range(5):
		await physics_frame
		await process_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	for _f in range(10):
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		await physics_frame
		await process_frame
	print("KICK_ORIGIN ", skate.call("get_board_visual_origin"))
	print("KICK_AXIS ", skate.call("get_board_axis"))
	print("PROBE_DONE")
	quit(0)
