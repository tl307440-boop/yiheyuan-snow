extends SceneTree
## Dump rider skinning / Mixamo / grind contact facts.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(12):
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "WALK")

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "SKATE")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
		player.motion.debug_keep_tree = true
	for _k in range(12):
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "SKATE_KEEP_TREE")
	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
		player.motion.debug_keep_tree = false

	if skate != null and skate.owns_movement():
		skate.call("_do_ollie")
		for _e in range(6):
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(16):
			await physics_frame
			await process_frame
		_dump_rider(player, skate, "KICK")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.global_position = Vector3(9.52, -0.62, -30.4)
	player.velocity = Vector3(0.0, 0.0, -3.4)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		if not skate.owns_movement():
			skate.try_mount()
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.658)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(10):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, -0.608, -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	_dump_rider(player, skate, "GRIND")
	var rail := main.find_child("EastIceCoping", true, false) as Node3D
	if rail != null:
		print("RAIL pos=", rail.global_position, " top_meta=", rail.get_meta("grind_top_y"))
		var coping := rail.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			var aabb := coping.global_transform * coping.mesh.get_aabb()
			print("COPING_AABB ", aabb, " top=", aabb.position.y + aabb.size.y)
		var wear := rail.find_child("GrindWear_L", true, false) as Node3D
		if wear != null:
			print("WEAR_L ", wear.global_position)

	print("SKATE_OPT33_DUMP_DONE")
	quit(0)


func _dump_rider(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("==== ", tag, " ====")
	print(tag, " player=", player.global_position, " mode=", skate.mode if skate else -1)
	if player.motion != null:
		print(tag, " src_ready=", player.motion.get("_src_ready"), " clip=", player.motion.get("_mixamo_clip"), " skip=", player.motion.get("debug_skip_skate_bones"))
	if anim != null:
		print(tag, " anim=", anim.current_animation, " playing=", anim.is_playing(), " tree_off_idle_has=", anim.has_animation("Idle"))
		var src_player: Variant = player.motion.get("_src_player") if player.motion != null else null
		if src_player is AnimationPlayer:
			var sp := src_player as AnimationPlayer
			print(tag, " src_anim=", sp.current_animation, " src_list=", ",".join(sp.get_animation_list()))
	if mesh != null and mesh.mesh != null:
		var local_aabb := mesh.get_aabb()
		var world_aabb := mesh.global_transform * local_aabb
		print(tag, " MESH local=", local_aabb, " world=", world_aabb, " surfaces=", mesh.mesh.get_surface_count(), " vis=", mesh.visible)
		print(tag, " MESH_SCALE ", mesh.scale, " global_basis_scale=", mesh.global_transform.basis.get_scale())
	if board != null:
		print(tag, " BOARD ", board.global_position, " aabb=", _world_aabb(board))
		var wheel := board.find_child("skateboard_wheel_FL_mesh", true, false) as MeshInstance3D
		if wheel == null:
			wheel = board.find_child("skateboard_wheel_FL", true, false) as MeshInstance3D
		if wheel != null:
			print(tag, " WHEEL_FL ", wheel.global_position, " aabb=", _world_aabb(wheel))
	if skel == null:
		return
	print(tag, " BONES ", skel.get_bone_count())
	var names: PackedStringArray = PackedStringArray()
	var bad_scale := 0
	for i in skel.get_bone_count():
		var bone := skel.get_bone_name(i)
		names.append(bone)
		var rest_s := skel.get_bone_rest(i).basis.get_scale()
		var pose_s := skel.get_bone_pose_scale(i)
		if rest_s.distance_to(Vector3.ONE) > 0.05 or pose_s.distance_to(Vector3.ONE) > 0.05:
			bad_scale += 1
			print(tag, " SCALE ", bone, " rest=", rest_s, " pose=", pose_s)
	print(tag, " BONE_NAMES ", ",".join(names))
	print(tag, " BAD_SCALE_COUNT ", bad_scale)
	for bone in ["hips", "spine", "chest", "head", "upper_arm_l", "thigh_l", "foot_l", "foot_r", "hem_l", "hem_r", "train", "silk_l", "ribbon_l", "locks", "locks_tip"]:
		var i := skel.find_bone(bone)
		if i < 0:
			print(tag, " MISSING ", bone)
			continue
		var w := skel.global_transform * skel.get_bone_global_pose(i).origin
		var pose_r := skel.get_bone_pose_rotation(i)
		print(tag, " BONE ", bone, " w=", w, " relY=", w.y - player.global_position.y, " pose_q=", pose_r, " parent=", skel.get_bone_parent(i))
	if player.motion != null:
		var src_skel: Variant = player.motion.get("_src_skel")
		if src_skel is Skeleton3D:
			var ss := src_skel as Skeleton3D
			var src_names: PackedStringArray = PackedStringArray()
			for i in ss.get_bone_count():
				src_names.append(ss.get_bone_name(i))
			print(tag, " SRC_BONES ", ",".join(src_names))
			var hips_i := ss.find_bone("Hips")
			if hips_i >= 0:
				print(tag, " SRC_HIPS ", ss.get_bone_global_pose(hips_i).origin, " rest=", ss.get_bone_global_rest(hips_i).origin)


func _world_aabb(node: Node3D) -> AABB:
	var combined := AABB()
	var has := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var box := mi.global_transform * mi.mesh.get_aabb()
				if not has:
					combined = box
					has = true
				else:
					combined = combined.merge(box)
		for c in n.get_children():
			stack.append(c)
	return combined
