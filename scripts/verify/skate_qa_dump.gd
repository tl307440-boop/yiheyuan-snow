extends SceneTree
## One-shot runtime facts for robe clearance, flock alarm, grind rails, and zone cameras.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		print("LOAD_FAIL")
		quit(1)
		return
	for _i in range(8):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := current_scene.find_child("LakeFlock", true, false)

	print("CAM0 ", player.get_camera().global_position, " yaw=", player.rotation.y)

	player.set_movement_enabled(false)
	player.global_position = Vector3(8.8, -1.12, -70.2)
	player.set_look_angles(atan2(-(5.05 - 8.8), -(-75.5 + 70.2)), deg_to_rad(-12.0))
	for _a in range(20):
		await process_frame
	_dump_flock("AFTER_PIGEON_FAR", flock, player)
	print("CAM_FAR ", player.get_camera().global_position, " fwd=", -player.get_camera().global_transform.basis.z)

	player.global_position = Vector3(7.55, -1.12, -72.35)
	for _b in range(24):
		await process_frame
	_dump_flock("AFTER_PIGEON_CLOSE", flock, player)
	print("CAM_CLOSE ", player.get_camera().global_position, " fwd=", -player.get_camera().global_transform.basis.z)
	print("PLAYER_CLOSE ", player.global_position)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	player.set_look_angles(deg_to_rad(48.0), deg_to_rad(-34.0))
	skate.walk_tick_query()
	skate.try_mount()
	for _c in range(36):
		await physics_frame
	var cam := player.get_camera()
	print("SKATE_CAM ", cam.global_position, " player=", player.global_position, " 3p=", player.is_third_person)
	print("SPRING ", player.get_node("HeadPivot/SpringArm3D").get("spring_length"))
	print("POSE ", skate.get_pose_state())
	var model := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if model != null:
		var world_aabb := model.global_transform * model.get_aabb()
		print("MODEL_AABB ", world_aabb)
		print("MODEL_VISIBLE ", model.visible, " layers=", model.layers)
		var mat := model.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	var board := player.get_node_or_null("SkateboardMount/BoardMesh/StreetSkateboard") as Node3D
	if board != null:
		print("BOARD ", board.global_position, " vis=", board.visible)
		var stack: Array[Node] = [board]
		var acc := AABB()
		var first := true
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				var box := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
				if first:
					acc = box
					first = false
				else:
					acc = acc.merge(box)
			for ch in n.get_children():
				stack.append(ch)
		print("BOARD_AABB ", acc)

	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone_name in ["hips", "head", "foot_l", "foot_r", "hem_l", "train"]:
			var idx := skel.find_bone(bone_name)
			if idx >= 0:
				var origin := skel.global_transform * skel.get_bone_global_pose(idx).origin
				print("BONE ", bone_name, " ", origin)

	player.set_movement_enabled(false)
	player.set_third_person(false)
	if skate.owns_movement():
		skate.dismount(true)
	player.global_position = Vector3(12.55, -1.12, -24.8)
	for _d in range(16):
		await physics_frame
	print("GRIND_CAM_PLAYER ", player.global_position, " on_floor=", player.is_on_floor())
	var rail := current_scene.find_child("EastIceCoping", true, false) as Node3D
	if rail != null:
		print("RAIL ", rail.global_position, " top=", rail.get_meta("grind_top_y"))

	player.global_position = Vector3(12.15, -1.12, -26.2)
	for _e in range(12):
		await physics_frame
	print("SHORE_CAM_PLAYER ", player.global_position)

	player.global_position = Vector3(8.6, -1.12, -24.8)
	for _f in range(12):
		await physics_frame
	print("ICE_SIDE_PLAYER ", player.global_position)

	quit(0)


func _dump_flock(tag: String, flock: Node, player: Node3D) -> void:
	if flock == null:
		print(tag, " NO_FLOCK")
		return
	var birds: Array = flock.get("birds")
	var grounded := 0
	var flying := 0
	var nearest := 999.0
	var nearest_p := Vector3.ZERO
	for bird in birds:
		var p: Vector3 = bird["p"]
		var dist := Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
		if dist < nearest:
			nearest = dist
			nearest_p = p
		if float(bird["t"]) >= 0.0 or float(bird["go"]) >= 0.0:
			flying += 1
		else:
			grounded += 1
	print(tag, " grounded=", grounded, " flying=", flying, " nearest=", nearest, " at=", nearest_p, " player=", player.global_position)
