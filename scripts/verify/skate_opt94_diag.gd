extends SceneTree
## Dump rider / board / grind contact numbers before the next visual pass.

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

	skate.mode = SkateStateModule.Mode.TRICK
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_t", 0.36)
	skate.set("_trick_dur", 0.72)
	player.global_position = Vector3(5.0, -0.58, -74.2)
	for _k in range(10):
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.36)
		player.global_position = Vector3(5.0, -0.58, -74.2)
		await physics_frame
		await process_frame
	_dump("KICK", player, skate)

	skate.mode = SkateStateModule.Mode.GRIND
	skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
	skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
	skate.set("_grind_top", -1.2 + 0.584)
	skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	player.global_position = Vector3(9.52, skate.call("get_grind_ride_y"), -30.4)
	for _g in range(12):
		skate.mode = SkateStateModule.Mode.GRIND
		player.global_position = Vector3(9.52, skate.call("get_grind_ride_y"), -30.4)
		await physics_frame
		await process_frame
	_dump("GRIND", player, skate)
	print("skate_opt94_DIAG_DONE")
	quit(0)


func _dump(tag: String, player: WalkerController, skate: SkateStateModule) -> void:
	print("==== ", tag, " ====")
	print("PLAYER ", player.global_position)
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT y=", root.position.y, " yaw=", rad_to_deg(root.rotation.y), " scale=", root.scale)
	var model := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if player.get("_character_model") != null:
		var cm: Node3D = player.get("_character_model")
		print("MODEL scale=", cm.scale, " pos=", cm.position)
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var shell := player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	print("VIS walk=", walk.visible if walk else false, " skate=", skate_mi.visible if skate_mi else false, " shell=", shell.visible if shell else false)
	if skate_mi != null and skate_mi.mesh != null:
		var arrays: Array = skate_mi.mesh.surface_get_arrays(0)
		print("SKATE_MESH custom0=", arrays[Mesh.ARRAY_CUSTOM0] != null, " custom1=", arrays[Mesh.ARRAY_CUSTOM1] != null, " fmt=", skate_mi.mesh.surface_get_format(0))
		var mat := skate_mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("SKATE_MAT clear=", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " hide=", (mat as ShaderMaterial).get_shader_parameter("skate_hide_cards"), " rest=", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"))
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["hips", "foot_l", "foot_r", "hand_l", "hand_r"]:
			var i := rig.find_bone(bone)
			if i < 0:
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " world=", world, " rel=", world - player.global_position)
	var mount := player.get_node_or_null("SkateboardMount") as Node3D
	if mount != null:
		print("MOUNT ", mount.global_position, " vis=", mount.visible)
		var board := mount.get_node_or_null("BoardMesh") as Node3D
		if board != null:
			print("BOARD local_rot=", board.rotation, " pos=", board.position)
			_dump_board_aabb(board)
	if skate != null:
		print("MODE ", skate.mode, " RIDE ", skate.call("get_grind_ride_y") if skate.has_method("get_grind_ride_y") else -1, " TOP ", skate.get("_grind_top"))
	if tag == "GRIND":
		var rail := player.get_tree().get_first_node_in_group("ice_grind_rail") as Node3D
		print("RAIL ", rail.global_position if rail else Vector3.INF)
		_dump_named_mesh(player.get_tree().root, "CopingBody")
		_dump_wheels(mount)


func _dump_board_aabb(board: Node3D) -> void:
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
		print("BOARD_AABB min=", aabb.position, " max=", aabb.position + aabb.size, " size=", aabb.size)


func _dump_named_mesh(node: Node, want: String) -> void:
	if node is MeshInstance3D and String(node.name) == want:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var box := mi.global_transform * mi.mesh.get_aabb()
			print("MESH ", want, " min=", box.position, " max=", box.position + box.size)
	for c in node.get_children():
		_dump_named_mesh(c, want)


func _dump_wheels(mount: Node3D) -> void:
	if mount == null:
		return
	var stack: Array[Node] = [mount]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var nm := String(n.name).to_lower()
		if n is Node3D and nm.begins_with("skateboard_wheel_") and not nm.ends_with("_mesh") and not nm.ends_with("_fittings"):
			print("WHEEL ", n.name, " ", (n as Node3D).global_position)
		if n is MeshInstance3D and (nm.contains("truck") or nm.contains("hanger")):
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var box := mi.global_transform * mi.mesh.get_aabb()
				print("TRUCK ", n.name, " min_y=", box.position.y, " max_y=", box.position.y + box.size.y, " center=", box.get_center())
		for c in n.get_children():
			stack.append(c)
