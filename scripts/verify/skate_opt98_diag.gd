extends SceneTree
## Measure plant, robe AABB, Mixamo clip, grind contact, board/pigeon assets.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(36):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(12):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "GLIDE")

	skate.mode = SkateStateModule.Mode.TRICK
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_t", 0.36)
	skate.set("_trick_dur", 0.72)
	player.global_position = Vector3(5.0, -0.58, -74.2)
	player.velocity = Vector3.ZERO
	for _k in range(12):
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.36)
		player.global_position = Vector3(5.0, -0.58, -74.2)
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "KICK")

	skate.mode = SkateStateModule.Mode.GRIND
	skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
	skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
	skate.set("_grind_top", -1.2 + 0.584)
	skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
	player.velocity = Vector3(0.0, 0.0, -2.4)
	for _g in range(18):
		skate.mode = SkateStateModule.Mode.GRIND
		player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "GRIND")
	_dump_grind_contact(player, skate)
	print("skate_opt98_DIAG_DONE")
	quit(0)


func _dump_rider(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print("==== ", tag, " ====")
	print("PLAYER ", player.global_position, " MODE ", skate.mode)
	print("BOARD_GLB ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	print("PIGEON_GLB ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	print("WALK_VIS ", walk.visible if walk else false, " SKATE_VIS ", skate_mi.visible if skate_mi else false)
	var shown := skate_mi if skate_mi != null and skate_mi.visible else walk
	if shown != null and shown.mesh != null:
		var arrays: Array = shown.mesh.surface_get_arrays(0)
		print("CUSTOM0 ", arrays[Mesh.ARRAY_CUSTOM0] != null, " BONES ", arrays[Mesh.ARRAY_BONES] != null)
		var mat := shown.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("CLEAR ", sm.get_shader_parameter("skate_clear"), " HIDE ", sm.get_shader_parameter("skate_hide_cards"), " REST ", sm.get_shader_parameter("skate_rest_ready"))
		print("SHOWN_AABB ", shown.global_transform * shown.get_aabb())
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT pos=", root.position, " yaw=", rad_to_deg(root.rotation.y))
	var mount := player.get_node_or_null("SkateboardMount") as Node3D
	if mount != null:
		print("MOUNT pos=", mount.position, " yaw=", rad_to_deg(mount.rotation.y), " axis=", skate.get_board_axis())
	if player.motion != null:
		print("CLIP ", player.motion._mixamo_clip, " SRC ", player.motion._src_ready)
	var board_aabb := _mesh_aabb(player.find_child("BoardMesh", true, false))
	print("BOARD_AABB ", board_aabb)
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["hips", "foot_l", "foot_r", "hem_l", "hem_r", "train", "hand_l", "hand_r"]:
			var i := rig.find_bone(bone)
			if i < 0:
				print("MISSING ", bone)
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " world=", world, " rel_y=", world.y - player.global_position.y)
		if board_aabb.size != Vector3.ZERO:
			var deck_top := board_aabb.position.y + board_aabb.size.y
			print("DECK_TOP ", deck_top, " FOOT_L_GAP ", _bone_y(rig, "foot_l") - deck_top, " FOOT_R_GAP ", _bone_y(rig, "foot_r") - deck_top)


func _dump_grind_contact(player: WalkerController, skate: SkateStateModule) -> void:
	var ride := skate.get_grind_ride_y()
	var top := float(skate.get("_grind_top"))
	print("GRIND ride=", ride, " top=", top, " player_y=", player.global_position.y)
	var wheels: Array[Node] = []
	_collect_named(player, "skateboard_wheel_", wheels)
	var trucks: Array[Node] = []
	_collect_named(player, "truck", trucks)
	print("WHEEL_NODES ", wheels.size(), " TRUCK_NODES ", trucks.size())
	for n in wheels:
		if n is Node3D:
			var p := (n as Node3D).global_position
			print("WHEEL ", n.name, " ", p, " dy_vs_top=", p.y - top)
	for n in trucks:
		if n is Node3D:
			var p := (n as Node3D).global_position
			print("TRUCK ", n.name, " ", p, " dy_vs_top=", p.y - top)
	var coping := player.get_tree().get_first_node_in_group("ice_grind_rail") as Node3D
	if coping != null:
		print("RAIL ", coping.name, " pos=", coping.global_position, " top_meta=", coping.get_meta("grind_top_y"))


func _bone_y(rig: Skeleton3D, bone: String) -> float:
	var i := rig.find_bone(bone)
	if i < 0:
		return NAN
	return (rig.global_transform * rig.get_bone_global_pose(i).origin).y


func _mesh_aabb(node: Node) -> AABB:
	var aabb := AABB()
	var any := false
	if node == null:
		return aabb
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var box := mi.global_transform * mi.mesh.get_aabb()
			aabb = box if not any else aabb.merge(box)
			any = true
		for c in n.get_children():
			stack.append(c)
	return aabb


func _collect_named(node: Node, needle: String, out: Array[Node]) -> void:
	if String(node.name).to_lower().contains(needle):
		out.append(node)
	for c in node.get_children():
		_collect_named(c, needle, out)
