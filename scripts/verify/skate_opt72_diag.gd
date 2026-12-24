extends SceneTree
## Numeric dump: Mixamo source motion, retarget pose, grind contact, board AABB.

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
	var motion: Node = player.motion
	print("SRC_READY ", motion.get("_src_ready") if motion else false)
	var src_skel: Skeleton3D = motion.get("_src_skel") if motion else null
	if src_skel != null:
		print("SRC_BONES ", src_skel.get_bone_count())
		var names: PackedStringArray = []
		for i in mini(src_skel.get_bone_count(), 24):
			names.append(src_skel.get_bone_name(i))
		print("SRC_NAMES ", names)
		for bone in ["Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftArm", "Spine", "mixamorig:Hips", "hips"]:
			print("SRC_FIND ", bone, " ", src_skel.find_bone(bone))
		print("SRC_SCALE ", src_skel.global_transform.basis.get_scale())
	var dst: Skeleton3D = player.find_child("Skeleton3D", true, false) as Skeleton3D
	if dst != null:
		print("DST_BONES ", dst.get_bone_count())
		var dnames: PackedStringArray = []
		for i in mini(dst.get_bone_count(), 20):
			dnames.append(dst.get_bone_name(i))
		print("DST_NAMES ", dnames)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(40):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_pair(player, motion, "GLIDE")
	_dump_board(player)

	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(8):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(16):
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.36)
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			player.velocity = Vector3.ZERO
			await physics_frame
			await process_frame
	_dump_pair(player, motion, "KICK")
	if src_skel != null:
		_src_motion(motion, src_skel)

	if skate != null:
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _g in range(16):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	_dump_grind(player, skate)
	print("DIAG72_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = -0.4


func _dump_pair(player: WalkerController, motion: Node, tag: String) -> void:
	print(tag, " CLIP ", motion.get("_mixamo_clip") if motion else "", " SRC ", motion.get("_src_ready") if motion else false)
	var dst := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if dst != null:
		for bone in ["hips", "spine", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "hand_l", "hem_l", "train"]:
			var i := dst.find_bone(bone)
			if i < 0:
				print(tag, " DST missing ", bone)
				continue
			var p := dst.global_transform * dst.get_bone_global_pose(i).origin
			var q := dst.get_bone_pose_rotation(i)
			print(tag, " DST ", bone, " w=", p, " poseq=", q)
	var src: Skeleton3D = motion.get("_src_skel") if motion else null
	var src_player: AnimationPlayer = motion.get("_src_player") if motion else null
	if src_player != null:
		print(tag, " SRC_ANIM ", src_player.current_animation, " t=", src_player.current_animation_position, " playing=", src_player.is_playing())
	if src != null:
		for bone in ["Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftArm", "Spine1"]:
			var i := src.find_bone(bone)
			if i < 0:
				print(tag, " SRC missing ", bone)
				continue
			print(tag, " SRC ", bone, " local=", src.get_bone_global_pose(i).origin)


func _src_motion(motion: Node, src: Skeleton3D) -> void:
	var src_player: AnimationPlayer = motion.get("_src_player")
	if src_player == null or not src_player.has_animation("SkateKickflip"):
		print("NO_KICK_CLIP")
		return
	var foot := src.find_bone("LeftFoot")
	var hips := src.find_bone("Hips")
	var hand := src.find_bone("LeftArm")
	src_player.play("SkateIdle")
	src_player.seek(0.3, true)
	src_player.advance(0.0)
	src.force_update_all_bone_transforms()
	var idle_foot := src.get_bone_global_pose(foot).origin if foot >= 0 else Vector3.ZERO
	var idle_hip := src.get_bone_global_pose(hips).origin if hips >= 0 else Vector3.ZERO
	var idle_arm := src.get_bone_global_pose(hand).origin if hand >= 0 else Vector3.ZERO
	print("SRC_IDLE foot=", idle_foot, " hip=", idle_hip, " arm=", idle_arm)
	src_player.play("SkateKickflip")
	for u in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var clip := src_player.get_animation("SkateKickflip")
		src_player.seek(float(u) * clip.length, true)
		src_player.advance(0.0)
		src.force_update_all_bone_transforms()
		var f := src.get_bone_global_pose(foot).origin if foot >= 0 else Vector3.ZERO
		var h := src.get_bone_global_pose(hips).origin if hips >= 0 else Vector3.ZERO
		var a := src.get_bone_global_pose(hand).origin if hand >= 0 else Vector3.ZERO
		print("SRC_KICK u=", u, " dfoot=", f - idle_foot, " dhip=", h - idle_hip, " darm=", a - idle_arm)


func _dump_board(player: WalkerController) -> void:
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("BOARD_GLB ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	if board == null:
		return
	var ymin := 99.0
	var ymax := -99.0
	var stack: Array = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var aabb := mi.global_transform * mi.get_aabb()
			ymin = minf(ymin, aabb.position.y)
			ymax = maxf(ymax, aabb.position.y + aabb.size.y)
			print("BOARD_MESH ", mi.name, " y=", aabb.position.y, "..", aabb.position.y + aabb.size.y)
		for c in n.get_children():
			stack.append(c)
	print("BOARD_Y ", ymin, "..", ymax, " PLAYER_Y ", player.global_position.y)
	var dst := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if dst != null:
		for bone in ["foot_l", "foot_r"]:
			var i := dst.find_bone(bone)
			if i >= 0:
				var p := dst.global_transform * dst.get_bone_global_pose(i).origin
				print("FOOT_ABOVE_BOARD ", bone, " foot_y=", p.y, " board_top=", ymax, " delta=", p.y - ymax)


func _dump_grind(player: WalkerController, skate: SkateStateModule) -> void:
	print("GRIND MODE ", skate.mode if skate else -1, " PLAYER ", player.global_position)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var wheel_bottom := 99.0
	if board != null:
		print("GRIND BOARD ", board.global_position)
		var stack: Array = [board]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				var mi := n as MeshInstance3D
				var aabb := mi.global_transform * mi.get_aabb()
				var nm := String(mi.name).to_lower()
				if nm.contains("wheel") and not nm.contains("fittings"):
					wheel_bottom = minf(wheel_bottom, aabb.position.y)
					print("GRIND WHEEL ", mi.name, " y=", aabb.position.y)
			for c in n.get_children():
				stack.append(c)
	print("GRIND WHEEL_BOTTOM ", wheel_bottom)
	var east := current_scene.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		var coping := east.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			var aabb := coping.global_transform * coping.mesh.get_aabb()
			print("GRIND COPING TOP ", aabb.position.y + aabb.size.y, " BOT ", aabb.position.y)
		print("GRIND META ", east.get_meta("grind_top_y"), " RAIL_POS ", east.global_position)
	if skate != null:
		print("GRIND RIDE ", skate.call("get_grind_ride_y"), " GAP ", wheel_bottom - (-0.616))
	var flock := current_scene.find_child("LakeFlock", true, false)
	if flock != null and flock.get("multimesh") != null:
		var mm: MultiMesh = flock.get("multimesh")
		print("PIGEON_MESH ", mm.mesh != null, " AABB ", mm.mesh.get_aabb() if mm.mesh else AABB())
	print("SNOW_MASK_ICE ", IceSurfaceQuery.snow_mask_at(5.0, -74.2))
	print("SNOW_MASK_SHORE ", IceSurfaceQuery.snow_mask_at(9.2, -30.0))
