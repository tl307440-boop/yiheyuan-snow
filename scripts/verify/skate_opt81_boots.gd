extends SceneTree
## Dump rest-space boot/hem samples and live foot vs deck heights.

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
	for _j in range(24):
		if skate != null and skate.owns_movement():
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if mi != null and mi.mesh != null:
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var custom = arrays[Mesh.ARRAY_CUSTOM0]
		var n := 0
		var bootish := 0
		var low := 0
		var min_boot := Vector3(999, 999, 999)
		var max_boot := Vector3(-999, -999, -999)
		if custom is PackedFloat32Array:
			var i := 0
			while i + 2 < custom.size():
				var p := Vector3(custom[i], custom[i + 1], custom[i + 2])
				n += 1
				if p.y < 0.10:
					low += 1
					var dl := Vector2(p.x + 0.078, p.z + 0.022).length()
					var dr := Vector2(p.x - 0.078, p.z + 0.022).length()
					if minf(dl, dr) < 0.07:
						bootish += 1
						min_boot = Vector3(minf(min_boot.x, p.x), minf(min_boot.y, p.y), minf(min_boot.z, p.z))
						max_boot = Vector3(maxf(max_boot.x, p.x), maxf(max_boot.y, p.y), maxf(max_boot.z, p.z))
				i += 3
		print("REST_VERTS ", n, " LOW ", low, " BOOTISH ", bootish)
		print("BOOT_AABB ", min_boot, " .. ", max_boot)
		var mat := mi.get_surface_override_material(0) as ShaderMaterial
		if mat != null:
			print("CLEAR ", mat.get_shader_parameter("skate_clear"), " ORIGIN ", mat.get_shader_parameter("skate_origin"))

	if skel != null:
		for bone in ["foot_l", "foot_r", "shin_l", "hips"]:
			var bi := skel.find_bone(bone)
			if bi >= 0:
				var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
				print("BONE ", bone, " WORLD ", world, " REL_Y ", world.y - player.global_position.y)

	var board := player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if board != null and board.mesh != null:
		var box: AABB = board.global_transform * board.mesh.get_aabb()
		print("DECK ", box, " TOP ", box.position.y + box.size.y)

	# Sample a few live skinned boot-like vertices via mesh surface is rest; use skeleton.
	print("PLAYER_Y ", player.global_position.y)
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	if root_n != null:
		print("ROOT_Y ", root_n.global_position.y, " LOCAL ", root_n.position)

	if skate != null:
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_top", -0.616)
	player.global_position = Vector3(9.52, -0.634, -30.4)
	for _g in range(8):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
		await physics_frame
		await process_frame
	var space := player.get_world_3d().direct_space_state
	for spec in [["L", 9.426], ["C", 9.52], ["R", 9.613]]:
		var from := Vector3(float(spec[1]), -0.40, -30.40)
		var to := Vector3(float(spec[1]), -0.90, -30.40)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			print("RAY ", spec[0], " MISS")
		else:
			print("RAY ", spec[0], " Y ", hit.position.y, " COL ", hit.collider, " N ", hit.normal)

	print("BOOT_DUMP_DONE")
	quit(0)
