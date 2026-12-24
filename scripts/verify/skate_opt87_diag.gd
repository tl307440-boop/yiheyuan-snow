extends SceneTree
## Live numbers for rider/board gap, Mixamo source, robe clear, grind seating.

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
	for _w in range(16):
		await physics_frame
		await process_frame
	_dump_mixamo_assets()
	_dump_state("WALK", player, skate)

	skate.walk_tick_query()
	print("ON_ICE ", skate.on_ice, " SNOW ", skate.snow_mask, " POS ", player.global_position)
	skate.try_mount()
	for _j in range(28):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity.x = 0.0
		player.velocity.z = -0.4
		await physics_frame
		await process_frame
	_dump_state("GLIDE", player, skate)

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
	_dump_state("KICK", player, skate)

	skate.mode = SkateStateModule.Mode.GRIND
	skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
	skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
	skate.set("_grind_top", -1.2 + 0.584)
	skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
	player.velocity = Vector3(0.0, 0.0, -2.4)
	for _g in range(16):
		skate.mode = SkateStateModule.Mode.GRIND
		player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
		await physics_frame
		await process_frame
	_dump_state("GRIND", player, skate)
	_dump_grind_rail(main, player, skate)
	print("skate_opt87_DIAG_DONE")
	quit(0)


func _dump_mixamo_assets() -> void:
	for path in [
		"res://assets/animations/mixamo/skate_idle.glb",
		"res://assets/animations/mixamo/skate_kickflip.glb",
		"res://assets/models/props/street_skateboard.glb",
		"res://assets/models/creatures/city_pigeon.glb",
	]:
		print("EXISTS ", path, " ", ResourceLoader.exists(path))
	var packed := load("res://assets/animations/mixamo/skate_kickflip.glb") as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		print("KICK_SKEL ", skel != null, " ANIMS ", ap.get_animation_list() if ap else [])
		if skel != null:
			print("KICK_BONES ", skel.get_bone_count(), " first=", skel.get_bone_name(0) if skel.get_bone_count() > 0 else "")
			var hips := skel.find_bone("Hips")
			if hips < 0:
				hips = skel.find_bone("mixamorig:Hips")
			if hips < 0:
				hips = skel.find_bone("mixamorig_Hips")
			print("KICK_HIPS_NAME_TRY hips=", hips)
			for i in mini(skel.get_bone_count(), 8):
				print("  BONE ", i, " ", skel.get_bone_name(i), " rest_y=", skel.get_bone_global_rest(i).origin.y)
		inst.free()


func _dump_state(tag: String, player: WalkerController, skate: SkateStateModule) -> void:
	print("==== ", tag, " ====")
	print("MODE ", skate.mode, " SKATING ", skate.is_skating(), " PLAYER ", player.global_position)
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT y=", root.position.y, " yaw=", rad_to_deg(root.rotation.y), " scale=", root.scale, " g=", root.global_position)
	var mount := player.get_node_or_null("SkateboardMount") as Node3D
	print("MOUNT ", mount != null, " g=", mount.global_position if mount else Vector3.ZERO, " rot=", mount.rotation if mount else Vector3.ZERO)
	print("BOARD_GLB ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		print("BOARD g=", board.global_position, " aabb=", _world_aabb(board))
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["hips", "foot_l", "foot_r", "thigh_l", "shin_l"]:
			var i := rig.find_bone(bone)
			if i < 0:
				print("BONE_MISS ", bone)
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " world=", world, " rel_y=", world.y - player.global_position.y, " pose=", rig.get_bone_pose_position(i))
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null:
		var mat := mesh.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("CLEAR ", sm.get_shader_parameter("skate_clear"), " REST ", sm.get_shader_parameter("skate_rest_ready"), " ORIGIN ", sm.get_shader_parameter("skate_origin"), " AXIS ", sm.get_shader_parameter("skate_axis"))
		print("MESH_AABB ", mesh.get_aabb(), " g=", mesh.global_position)
	if player.motion != null:
		print("CLIP ", player.motion._mixamo_clip, " SRC_READY ", player.motion._src_ready, " RETARGET ", player.motion._retarget_cached)
		var src := player.motion._src_skel as Skeleton3D
		if src != null:
			print("SRC_BONES ", src.get_bone_count(), " first=", src.get_bone_name(0))
			for name in ["Hips", "LeftFoot", "RightFoot", "mixamorig:Hips", "mixamorig:LeftFoot"]:
				var si := src.find_bone(name)
				if si >= 0:
					print("SRC ", name, " g=", src.get_bone_global_pose(si).origin, " scaled=", player.motion._src_point(name))
			if player.motion._src_player != null:
				print("SRC_PLAYING ", player.motion._src_player.current_animation, " pos=", player.motion._src_player.current_animation_position, " list=", player.motion._src_player.get_animation_list())
	print("SNOW_MASK ice=", IceSurfaceQuery.snow_mask_at(5.0, -74.2), " shore=", IceSurfaceQuery.snow_mask_at(8.6, -69.4), " live=", skate.snow_mask)


func _dump_grind_rail(main: Node, player: WalkerController, skate: SkateStateModule) -> void:
	var rail := main.find_child("EastIceCoping", true, false) as Node3D
	print("RAIL ", rail != null, " g=", rail.global_position if rail else Vector3.ZERO)
	if rail != null:
		var coping := rail.get_node_or_null("CopingBody") as MeshInstance3D
		if coping != null and coping.mesh != null:
			print("COPING_AABB local=", coping.mesh.get_aabb(), " gpos=", coping.global_position)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		print("GRIND_BOARD aabb=", _world_aabb(board))
	print("RIDE ", skate.get_grind_ride_y(), " TOP ", skate.get("_grind_top"))
	var trucks: Array[Node] = []
	_collect_named(board if board != null else player, "truck", trucks)
	for t in trucks:
		if t is Node3D:
			print("TRUCK ", t.name, " g=", (t as Node3D).global_position)
	var wheels: Array[Node] = []
	_collect_named(board if board != null else player, "wheel", wheels)
	for w in wheels:
		if w is Node3D:
			print("WHEEL ", w.name, " g=", (w as Node3D).global_position)


func _collect_named(node: Node, needle: String, out: Array[Node]) -> void:
	if node == null:
		return
	if String(node.name).to_lower().contains(needle):
		out.append(node)
	for child in node.get_children():
		_collect_named(child, needle, out)


func _world_aabb(node: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var local := mi.mesh.get_aabb()
				var xf := mi.global_transform
				var corners: Array[Vector3] = []
				for i in 8:
					corners.append(xf * local.get_endpoint(i))
				for c in corners:
					if first:
						acc = AABB(c, Vector3.ZERO)
						first = false
					else:
						acc = acc.expand(c)
		for child in n.get_children():
			stack.append(child)
	return acc
