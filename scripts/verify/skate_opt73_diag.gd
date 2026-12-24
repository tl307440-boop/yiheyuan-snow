extends SceneTree
## Runtime facts: robe clearance, Mixamo pose, board/bird assets, grind, ice/snow.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")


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
	print("BOARD_GLB_EXISTS ", ResourceLoader.exists("res://assets/models/props/street_skateboard.glb"))
	print("PIGEON_GLB_EXISTS ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))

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

	_dump_assets(player)
	_dump_cloth(player)
	_dump_pose(player, motion, "GLIDE")
	print("SNOW_ICE ", IceSurface.snow_mask_at(5.0, -74.2), " SNOW_SHORE ", IceSurface.snow_mask_at(9.4, -30.0), " SNOW_MID ", IceSurface.snow_mask_at(2.0, -48.0))

	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(10):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(18):
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.36)
			player.global_position = Vector3(5.0, -0.62, -74.2)
			player.velocity = Vector3.ZERO
			await physics_frame
			await process_frame
	_dump_pose(player, motion, "KICK")
	_src_kick(motion)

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
	print("DIAG73_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = -0.4


func _dump_assets(player: WalkerController) -> void:
	var board := player.find_child("StreetSkateboard", true, false)
	print("BOARD_INSTANCE ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var flock := current_scene.find_child("LakeFlock", true, false)
	if flock != null and flock.get("multimesh") != null:
		var mm: MultiMesh = flock.get("multimesh")
		print("PIGEON_AABB ", mm.mesh.get_aabb() if mm.mesh else AABB(), " SCALE ", flock.get("_mesh_scale"))
		print("PIGEON_VERTS ", _vert_count(mm.mesh))


func _vert_count(mesh: Mesh) -> int:
	if mesh == null or mesh.get_surface_count() < 1:
		return 0
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return verts.size()


func _dump_cloth(player: WalkerController) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		print("CLOTH_MESH missing")
		return
	var mat := mi.get_surface_override_material(0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		print("CLOTH_CLEAR ", sm.get_shader_parameter("skate_clear"))
		print("CLOTH_REST ", sm.get_shader_parameter("skate_rest_ready"))
		print("CLOTH_ORIGIN ", sm.get_shader_parameter("skate_origin"))
		print("CLOTH_AXIS ", sm.get_shader_parameter("skate_axis"))
		print("CLOTH_BACK ", sm.get_shader_parameter("skate_back"))
	var fmt: int = mi.mesh.surface_get_format(0)
	print("CLOTH_FMT_CUSTOM0 ", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	var ymin := 99.0
	var ymax := -99.0
	var hem_n := 0
	var hem_ymin := 99.0
	if custom is PackedFloat32Array:
		var packed: PackedFloat32Array = custom
		print("CLOTH_CUSTOM_SIZE ", packed.size(), " VERTS ", verts.size())
		for i in verts.size():
			var ry := packed[i * 3 + 1] if packed.size() > i * 3 + 1 else verts[i].y
			ymin = minf(ymin, ry)
			ymax = maxf(ymax, ry)
			if ry < 0.55:
				hem_n += 1
				hem_ymin = minf(hem_ymin, ry)
	print("CLOTH_REST_Y ", ymin, "..", ymax, " HEM_N ", hem_n, " HEM_YMIN ", hem_ymin)
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT_Y ", root.position.y)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		var ymax_b := -99.0
		var stack: Array = [board]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				var aabb := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
				ymax_b = maxf(ymax_b, aabb.position.y + aabb.size.y)
			for c in n.get_children():
				stack.append(c)
		print("BOARD_TOP_WORLD ", ymax_b, " MESH_LOCAL_BOARD ", mi.to_local(Vector3(player.global_position.x, ymax_b, player.global_position.z)))


func _dump_pose(player: WalkerController, motion: Node, tag: String) -> void:
	print(tag, " CLIP ", motion.get("_mixamo_clip") if motion else "", " SRC ", motion.get("_src_ready") if motion else false)
	var dst := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if dst == null:
		return
	for bone in ["hips", "spine", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "upper_arm_r"]:
		var i := dst.find_bone(bone)
		if i < 0:
			continue
		var p := dst.global_transform * dst.get_bone_global_pose(i).origin
		print(tag, " ", bone, " ", p)
	var src_player: AnimationPlayer = motion.get("_src_player") if motion else null
	if src_player != null:
		print(tag, " SRC_ANIM ", src_player.current_animation, " t=", src_player.current_animation_position)


func _src_kick(motion: Node) -> void:
	var src_player: AnimationPlayer = motion.get("_src_player") if motion else null
	var src: Skeleton3D = motion.get("_src_skel") if motion else null
	if src_player == null or src == null or not src_player.has_animation("SkateKickflip"):
		print("NO_KICK_CLIP")
		return
	print("SRC_CLIPS ", src_player.get_animation_list())
	var foot := src.find_bone("LeftFoot")
	var hips := src.find_bone("Hips")
	var arm := src.find_bone("LeftArm")
	src_player.play("SkateIdle")
	src_player.seek(0.3, true)
	src_player.advance(0.0)
	src.force_update_all_bone_transforms()
	var idle_foot := src.get_bone_global_pose(foot).origin if foot >= 0 else Vector3.ZERO
	var idle_hip := src.get_bone_global_pose(hips).origin if hips >= 0 else Vector3.ZERO
	var idle_arm := src.get_bone_global_pose(arm).origin if arm >= 0 else Vector3.ZERO
	print("SRC_IDLE foot=", idle_foot, " hip=", idle_hip, " arm=", idle_arm)
	src_player.play("SkateKickflip")
	var clip := src_player.get_animation("SkateKickflip")
	print("KICK_LEN ", clip.length)
	for u in [0.0, 0.25, 0.5, 0.75, 1.0]:
		src_player.seek(float(u) * clip.length, true)
		src_player.advance(0.0)
		src.force_update_all_bone_transforms()
		var f := src.get_bone_global_pose(foot).origin if foot >= 0 else Vector3.ZERO
		var h := src.get_bone_global_pose(hips).origin if hips >= 0 else Vector3.ZERO
		var a := src.get_bone_global_pose(arm).origin if arm >= 0 else Vector3.ZERO
		print("SRC_KICK u=", u, " dfoot=", f - idle_foot, " dhip=", h - idle_hip, " darm=", a - idle_arm)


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
	print("GRIND WHEEL_BOTTOM ", wheel_bottom, " RIDE ", skate.call("get_grind_ride_y") if skate else -1, " GAP_CREST ", wheel_bottom + 0.616, " GAP_GROOVE ", wheel_bottom + 0.644)
	var east := current_scene.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		var coping := east.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			var aabb := coping.global_transform * coping.mesh.get_aabb()
			print("GRIND COPING TOP ", aabb.position.y + aabb.size.y)
		print("GRIND META ", east.get_meta("grind_top_y"), " RAIL ", east.global_position)
