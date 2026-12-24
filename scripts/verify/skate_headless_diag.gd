extends SceneTree
## Headless facts: board visibility, robe occlusion, grind seat, ice/snow split.

const IceQ := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
		await physics_frame

	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		print("NO_PLAYER")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_third_person(true)
	player.set_movement_enabled(true)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	for _w in range(10):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	print("ON_ICE ", skate.on_ice)
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame

	_dump_board(player, skate, "GLIDE")
	_dump_robe(player, "GLIDE")
	_dump_bones(player, "GLIDE")

	skate.mode = SkateStateModule.Mode.TRICK
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_t", 0.36)
	skate.set("_trick_dur", 0.72)
	player.global_position = Vector3(5.0, -0.58, -74.2)
	for _k in range(12):
		await physics_frame
		await process_frame
	_dump_board(player, skate, "KICK")
	_dump_robe(player, "KICK")
	_dump_bones(player, "KICK")

	skate.mode = SkateStateModule.Mode.GRIND
	skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
	skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
	skate.set("_grind_top", -1.2 + 0.584)
	skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
	for _g in range(16):
		await physics_frame
		await process_frame
	_dump_board(player, skate, "GRIND")
	_dump_robe(player, "GRIND")
	_dump_grind(player, skate)

	print("SNOW ice=", IceQ.snow_mask_at(5.0, -76.0), " shore=", IceQ.snow_mask_at(10.4, -24.0), " play=", IceQ.snow_mask_at(5.0, -74.2))
	print("skate_headless_diag_DONE")
	quit(0)


func _dump_board(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	var mount := player.get_node_or_null("SkateboardMount") as Node3D
	if mount == null:
		mount = player.find_child("SkateboardMount", true, false) as Node3D
	print("==== BOARD ", tag, " ====")
	print("MODE ", skate.mode, " MOUNT ", mount != null)
	if mount != null:
		print("MOUNT vis=", mount.visible, " vis_tree=", mount.is_visible_in_tree(), " pos=", mount.global_position, " rot_y=", mount.rotation.y, " scale=", mount.scale)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var fallback := player.find_child("FallbackDeck", true, false)
	print("STREET ", board != null, " FALLBACK ", fallback != null)
	if board != null:
		print("BOARD vis=", board.visible, " vis_tree=", board.is_visible_in_tree(), " pos=", board.global_position, " scale=", board.scale)
		var box := _world_aabb(board)
		print("BOARD_AABB min=", box.position, " size=", box.size, " max_y=", box.position.y + box.size.y)
		print("BOARD_REL_PLAYER y0=", box.position.y - player.global_position.y, " y1=", box.position.y + box.size.y - player.global_position.y)
	var deck := player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if deck != null:
		print("DECK vis=", deck.visible, " vis_tree=", deck.is_visible_in_tree(), " layers=", deck.layers, " mat=", deck.get_active_material(0))
		if deck.mesh != null:
			var dbox := deck.global_transform * deck.mesh.get_aabb()
			print("DECK_AABB ", dbox)
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("CHAR_ROOT y=", root.position.y, " rot_y=", root.rotation.y, " vis=", root.visible)
	print("PLAYER ", player.global_position, " ICE_Y_DELTA ", player.global_position.y + 1.2)


func _dump_robe(player: WalkerController, tag: String) -> void:
	print("==== ROBE ", tag, " ====")
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	print("WALK vis=", walk.visible if walk else false, " SKATE_MESH vis=", skate_mi.visible if skate_mi else false, " baked=", skate_mi != null)
	var mi := skate_mi if skate_mi != null and skate_mi.visible else walk
	if mi == null or mi.mesh == null:
		print("NO_ROBE_MESH")
		return
	var mat := mi.get_surface_override_material(0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		print("CLEAR ", sm.get_shader_parameter("skate_clear"), " REST ", sm.get_shader_parameter("skate_rest_ready"), " HIDE ", sm.get_shader_parameter("skate_hide_cards"))
	var baked := mi.bake_mesh_from_current_skeleton_pose()
	if baked == null:
		print("BAKE_FAIL")
		return
	var verts: PackedVector3Array = baked.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ymin := 999.0
	var ymax := -999.0
	var under_deck := 0
	var over_deck := 0
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var deck_top := player.global_position.y + 0.12
	if board != null:
		var box := _world_aabb(board)
		deck_top = box.position.y + box.size.y
	for v in verts:
		var w: Vector3 = mi.global_transform * v
		ymin = minf(ymin, w.y)
		ymax = maxf(ymax, w.y)
		if w.y < deck_top + 0.01:
			under_deck += 1
		else:
			over_deck += 1
	print("SKIN_YMIN ", ymin, " SKIN_YMAX ", ymax, " DECK_TOP ", deck_top, " VERTS_BELOW_DECKTOP ", under_deck, " ABOVE ", over_deck)
	print("HEM_COVERS_BOARD ", ymin < deck_top - 0.02)


func _dump_bones(player: WalkerController, tag: String) -> void:
	print("==== BONES ", tag, " ====")
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		print("NO_SKEL")
		return
	for bone in ["hips", "foot_l", "foot_r", "hem_l", "hem_r", "train", "hand_l", "hand_r"]:
		var i := rig.find_bone(bone)
		if i < 0:
			print("BONE_MISS ", bone)
			continue
		var world := rig.global_transform * rig.get_bone_global_pose(i).origin
		print("BONE ", bone, " rel=", world - player.global_position)
	if player.motion != null:
		print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))


func _dump_grind(player: WalkerController, skate: SkateStateModule) -> void:
	var top := float(skate.get("_grind_top"))
	print("==== GRIND CONTACT ====")
	print("RIDE ", skate.get_grind_ride_y(), " TOP ", top, " PLAYER_Y ", player.global_position.y)
	for needle in ["skateboard_truck_F_mesh", "skateboard_truck_R_mesh", "skateboard_wheel_FL_mesh", "skateboard_wheel_FR_mesh", "skateboard_mesh"]:
		var n := player.find_child(needle, true, false) as MeshInstance3D
		if n == null or n.mesh == null:
			print("MISS ", needle)
			continue
		var box := n.global_transform * n.mesh.get_aabb()
		print("AABB ", needle, " min_y=", box.position.y, " max_y=", box.position.y + box.size.y, " dy_top=", box.position.y - top, " xz=", Vector2(box.position.x + box.size.x * 0.5, box.position.z + box.size.z * 0.5))


func _world_aabb(node: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var box := mi.global_transform * mi.mesh.get_aabb()
				if first:
					acc = box
					first = false
				else:
					acc = acc.merge(box)
		for c in n.get_children():
			stack.append(c)
	return acc
