extends SceneTree
## Dump skate-mesh AABB vs board/boots after rebound robe.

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
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	print("WALK vis=", walk.visible if walk else false, " SKATE vis=", skate_mi.visible if skate_mi else false)
	if walk != null:
		print("WALK_AABB ", walk.global_transform * walk.get_aabb())
	if skate_mi != null:
		print("SKATE_AABB ", skate_mi.global_transform * skate_mi.get_aabb())
		if skate_mi.mesh != null:
			var arrays: Array = skate_mi.mesh.surface_get_arrays(0)
			print("SKATE custom0=", arrays[Mesh.ARRAY_CUSTOM0] != null, " bones=", arrays[Mesh.ARRAY_BONES] != null)
			var mat := skate_mi.get_surface_override_material(0)
			if mat is ShaderMaterial:
				print("SKATE clear=", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " rest=", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"))
	var mount := player.get_node_or_null("SkateboardMount") as Node3D
	if mount != null:
		var board := mount.get_node_or_null("BoardMesh") as Node3D
		if board != null:
			var aabb := AABB()
			var any := false
			var stack: Array[Node] = [board]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
					var mi := n as MeshInstance3D
					var box := mi.global_transform * mi.mesh.get_aabb()
					aabb = box if not any else aabb.merge(box)
					any = true
				for c in n.get_children():
					stack.append(c)
			if any:
				print("BOARD_AABB min=", aabb.position, " max=", aabb.position + aabb.size)
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["hips", "hem_l", "hem_r", "train", "foot_l", "foot_r"]:
			var i := rig.find_bone(bone)
			if i < 0:
				print("MISSING ", bone)
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " world=", world, " rel_y=", world.y - player.global_position.y)
	print("PLAYER ", player.global_position)
	print("skate_opt97_DIAG_DONE")
	quit(0)
