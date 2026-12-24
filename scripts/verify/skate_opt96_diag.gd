extends SceneTree
## Dump visible walker mesh, rest CUSTOM0, shader clear, and mesh AABB vs bones.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(12):
		await physics_frame
		await process_frame
	_dump("IDLE", player, skate)

	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_dump("GLIDE", player, skate)
	print("skate_opt96_DIAG_DONE")
	quit(0)


func _dump(tag: String, player: WalkerController, skate: SkateStateModule) -> void:
	print("==== ", tag, " ====")
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if walk != null:
		print("WALK vis=", walk.visible, " aabb=", walk.global_transform * walk.get_aabb())
		var arrays: Array = walk.mesh.surface_get_arrays(0) if walk.mesh != null else []
		if not arrays.is_empty():
			var custom = arrays[Mesh.ARRAY_CUSTOM0]
			print("WALK custom0=", custom != null, " custom1=", arrays[Mesh.ARRAY_CUSTOM1] != null)
			if custom != null:
				var c: PackedFloat32Array = custom
				var min_y := 99.0
				var max_y := -99.0
				var zeros := 0
				for i in range(0, c.size(), 3):
					min_y = minf(min_y, c[i + 1])
					max_y = maxf(max_y, c[i + 1])
					if absf(c[i]) + absf(c[i + 1]) + absf(c[i + 2]) < 0.0001:
						zeros += 1
				print("WALK REST y=", min_y, "..", max_y, " zeros=", zeros, " n=", c.size() / 3)
		for s in walk.mesh.get_surface_count():
			var mat := walk.get_surface_override_material(s)
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				print("WALK_MAT s=", s, " clear=", sm.get_shader_parameter("skate_clear"), " hide=", sm.get_shader_parameter("skate_hide_cards"), " rest=", sm.get_shader_parameter("skate_rest_ready"), " origin=", sm.get_shader_parameter("skate_origin"))
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["hips", "foot_l", "foot_r"]:
			var i := rig.find_bone(bone)
			if i < 0:
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " world_y=", world.y, " rel_y=", world.y - player.global_position.y)
	if skate != null:
		print("BOARD_ORIGIN ", skate.call("get_board_visual_origin"))
		var mount := player.get_node_or_null("SkateboardMount") as Node3D
		if mount != null:
			var board := mount.get_node_or_null("BoardMesh") as Node3D
			if board != null:
				print("BOARD vis=", mount.visible)
