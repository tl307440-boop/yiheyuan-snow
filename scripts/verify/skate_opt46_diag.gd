extends SceneTree
## Dump skate rider/board alignment, nearby meshes, and robe AB.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(10):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame

	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("PLAYER ", player.global_position, " yaw ", player.rotation.y)
	if root_n != null:
		print("CHAR_ROOT pos ", root_n.global_position, " rot ", root_n.rotation, " scale ", root_n.scale)
	if mi != null:
		print("MESH pos ", mi.global_position, " aabb ", mi.get_aabb(), " visible ", mi.visible)
		print("MESH_GLOBAL_AABB ", mi.global_transform * mi.get_aabb())
	if board != null:
		print("BOARD pos ", board.global_position, " rot ", board.global_rotation)
	if skel != null:
		for bone in ["hips", "foot_l", "foot_r", "head", "hem_l", "train"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				var wp := skel.global_transform * skel.get_bone_global_pose(i).origin
				print("BONE ", bone, " ", wp, " rel_y ", wp.y - player.global_position.y)

	print("--- NEAR MESHES ---")
	_dump_meshes(main, player.global_position, 8.0)

	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	if lake != null:
		print("LAKE_MAT ", lake.get_active_material(0))
		if lake.get_active_material(0) is ShaderMaterial:
			var lm := lake.get_active_material(0) as ShaderMaterial
			print("LAKE deep ", lm.get_shader_parameter("deep_ice_color"), " shallow ", lm.get_shader_parameter("shallow_ice_color"), " coverage ", lm.get_shader_parameter("snow_coverage"))

	# AB: lock shader clear to 0 while skating
	if player._character_model != null:
		player._character_model.set_meta("debug_lock_clear", 0.0)
	for _k in range(12):
		await process_frame
	print("CLEAR_LOCKED ", (mi.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("skate_clear") if mi != null else "none")
	print("DIAG_DONE")
	quit(0)


func _dump_meshes(node: Node, origin: Vector3, radius: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null:
			var aabb := mi.global_transform * mi.get_aabb()
			var c := aabb.get_center()
			if Vector2(c.x - origin.x, c.z - origin.z).length() < radius or aabb.grow(0.2).has_point(origin):
				print("MESH ", mi.get_path(), " center ", c, " size ", aabb.size, " vis ", mi.visible)
	for child in node.get_children():
		_dump_meshes(child, origin, radius)
