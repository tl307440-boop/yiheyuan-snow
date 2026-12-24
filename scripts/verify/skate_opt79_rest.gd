extends SceneTree

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	for _i in range(20):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(16):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("MI_SCALE ", mi.scale, " GLOBAL_SCALE ", mi.global_transform.basis.get_scale())
	print("MESH_AABB ", mi.mesh.get_aabb())
	print("WORLD_AABB ", mi.global_transform * mi.mesh.get_aabb())
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var custom: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var ymin := 999.0
	var ymax := -999.0
	var low := 0
	var hem := 0
	var n := custom.size() / 3
	var min_low := Vector3(999, 999, 999)
	var max_low := Vector3(-999, -999, -999)
	for i in n:
		var y := custom[i * 3 + 1]
		ymin = minf(ymin, y)
		ymax = maxf(ymax, y)
		if y < 0.72:
			hem += 1
		if y < 0.20:
			low += 1
			var p := Vector3(custom[i * 3], y, custom[i * 3 + 2])
			min_low = min_low.min(p)
			max_low = max_low.max(p)
	print("REST_Y ", ymin, " .. ", ymax, " HEM72 ", hem, " LOW20 ", low, " N ", n)
	print("LOW_BOUNDS ", min_low, " .. ", max_low)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD_WORLD ", board.global_position if board else Vector3.ZERO)
	print("MESH_WORLD ", mi.global_position)
	print("BOARD_LOCAL ", mi.to_local(board.global_position) if board else Vector3.ZERO)
	print("DECK_TOP_LOCAL ", mi.to_local(board.global_position + Vector3(0.0, 0.15, 0.0)) if board else Vector3.ZERO)
	print("RESTDIAG_DONE")
	quit(0)
