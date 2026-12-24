extends SceneTree
## Headless facts for ice skate + dual-view. Run:
## Godot --headless --path <project> --script res://scripts/verify/skate_system_verify.gd

var _fails: PackedStringArray = PackedStringArray()
var _passes: PackedStringArray = PackedStringArray()


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		_fail("load_main", "change_scene failed %s" % err)
		_finish()
		return
	await process_frame
	await physics_frame
	await physics_frame
	await physics_frame

	var player := get_first_node_in_group("player_walker") as WalkerController
	if player == null:
		_fail("player", "WalkerController missing")
		_finish()
		return

	_ok("input_toggle_view", InputMap.has_action("toggle_view"))
	_ok("input_interact_skate", InputMap.has_action("interact_skate"))
	_ok("input_free_look", InputMap.has_action("free_look"))
	_ok("input_skate_jump", InputMap.has_action("skate_jump"))

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	_ok("skate_module", skate != null)
	_ok("ice_ray", player.get_node_or_null("IceRayCast") != null)
	_ok("spring_arm", player.get_node_or_null("HeadPivot/SpringArm3D") != null)
	_ok("unified_camera", player.get_camera() != null and player.get_camera().get_parent() is SpringArm3D)

	var lake_body := _find_ice_body()
	_ok("ice_group", lake_body != null)

	var ice_play_early := current_scene.find_child("IcePlayground", true, false) if current_scene != null else null
	var lake_flock_early: MultiMeshInstance3D = null
	if ice_play_early != null:
		lake_flock_early = ice_play_early.get_node_or_null("LakeFlock") as MultiMeshInstance3D
	var flock_near := false
	if lake_flock_early != null:
		var flock_birds: Variant = lake_flock_early.get("birds")
		if flock_birds is Array:
			for bird in flock_birds:
				if bird is Dictionary and bird.has("p"):
					var bp: Vector3 = bird["p"]
					if Vector2(bp.x - 5.0, bp.z + 76.0).length() < 4.5:
						flock_near = true
						break
	_ok("pigeons_near_terrace_ice", flock_near)

	# Walk spawn still corridor stone.
	player.global_position = Vector3(0.0, 0.05, -3.5)
	player.velocity = Vector3.ZERO
	await physics_frame
	await physics_frame
	var surf := player.force_refresh_surface(true)
	_ok("walk_surface_kept", surf == "stone" or surf == "snow")

	var start_pos := player.global_position
	player.set_third_person(true)
	await process_frame
	await process_frame
	_ok("toggle_3p", player.is_third_person)
	player.set_third_person(false)
	await process_frame
	_ok("toggle_1p", not player.is_third_person)
	_ok("walk_unmoved_by_toggle", player.global_position.distance_to(start_pos) < 0.35)

	# Drop onto ice beyond terrace stairs.
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.velocity = Vector3.ZERO
	for _i in range(8):
		await physics_frame
	if skate != null:
		skate.walk_tick_query()
	_ok("on_ice", skate != null and skate.on_ice)

	if skate != null and skate.on_ice:
		skate.try_mount()
		await physics_frame
		_ok("mounted", skate.owns_movement())
		player.velocity = Vector3(0.0, 0.0, -4.2)
		for _j in range(20):
			await physics_frame
		var coast_speed := Vector2(player.velocity.x, player.velocity.z).length()
		_ok("ice_inertia", coast_speed > 1.1)
		skate.dismount(false)
		await physics_frame
		_ok("dismounted", not skate.owns_movement())
	else:
		_fail("on_ice", "player not detecting ice_surface at terrace ice")

	# Walk movement still works on promenade.
	player.global_position = Vector3(6.0, 0.08, -22.0)
	player.velocity = Vector3.ZERO
	player.set_look_angles(0.0, 0.0)
	var before := player.global_position
	player.velocity = Vector3(0.0, 0.0, -2.2)
	for _k in range(12):
		await physics_frame
	_ok("walk_moves", player.global_position.distance_to(before) > 0.15)

	var board := player.get_node_or_null("SkateboardMount/BoardMesh/StreetSkateboard")
	if board == null:
		board = player.get_node_or_null("CharacterRoot/SkateboardMount/BoardMesh/StreetSkateboard")
	_ok("board_glb", board != null)
	var ice_play := current_scene.get_node_or_null("IcePlayground") if current_scene != null else null
	if ice_play == null and current_scene != null:
		ice_play = current_scene.find_child("IcePlayground", true, false)
	var lake_flock: MultiMeshInstance3D = null
	if ice_play != null:
		lake_flock = ice_play.get_node_or_null("LakeFlock") as MultiMeshInstance3D
	_ok("pigeon_mesh", lake_flock != null and lake_flock.multimesh != null and lake_flock.multimesh.mesh != null and lake_flock.multimesh.mesh.get_aabb().size.z > 1.0)
	var pigeon_dielectric := false
	if lake_flock != null and lake_flock.multimesh != null and lake_flock.multimesh.mesh != null:
		var pmat := lake_flock.multimesh.mesh.surface_get_material(0)
		if pmat is ShaderMaterial:
			var metal_v: Variant = (pmat as ShaderMaterial).get_shader_parameter("metallic_val")
			pigeon_dielectric = metal_v == null or float(metal_v) <= 0.02
		elif pmat is BaseMaterial3D:
			pigeon_dielectric = (pmat as BaseMaterial3D).metallic <= 0.05
	_ok("pigeon_dielectric", pigeon_dielectric)
	var board_len := 0.0
	if board is Node3D:
		board_len = _node_aabb_length(board as Node3D)
	_ok("board_real_scale", board_len > 0.72 and board_len < 1.06)
	_ok("grind_rails", get_nodes_in_group("ice_grind_rail").size() >= 4)
	var east_rail := root.find_child("EastIceCoping", true, false) as Node3D
	_ok("grind_rail_at_wall", east_rail != null and absf(east_rail.global_position.x - 9.52) < 0.08 and float(east_rail.get_meta("grind_top_y")) > -0.78)
	_ok("grind_rail_on_ice_foot", east_rail != null and east_rail.global_position.x < 9.85)
	var deck_wood := false
	if board is Node:
		var deck_mi := (board as Node).find_child("skateboard_mesh", true, false) as MeshInstance3D
		if deck_mi != null:
			var deck_mat := deck_mi.get_active_material(0)
			if deck_mat is ShaderMaterial:
				var wood_tex: Variant = (deck_mat as ShaderMaterial).get_shader_parameter("wood_albedo")
				var atlas_tex: Variant = (deck_mat as ShaderMaterial).get_shader_parameter("deck_albedo")
				deck_wood = (wood_tex is Texture2D and String((wood_tex as Texture2D).resource_path).contains("wood")) or (atlas_tex is Texture2D)
			elif deck_mat is BaseMaterial3D:
				var wood_tex := (deck_mat as BaseMaterial3D).albedo_texture
				deck_wood = wood_tex != null and String(wood_tex.resource_path).contains("wood")
	_ok("board_wood_pbr", deck_wood)
	_ok("grind_posts", east_rail != null and east_rail.find_child("CopingPost_00", true, false) != null)
	var performer := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var performer_shader := false
	if performer != null:
		var pmat := performer.get_surface_override_material(0)
		performer_shader = pmat is ShaderMaterial
	_ok("performer_skate_shader", performer_shader)
	_ok("skate_cloth_mesh", performer != null and performer.visible)
	var wheel_clean := false
	if board is Node:
		var wheel_mi := (board as Node).find_child("skateboard_wheel_FL_mesh", true, false) as MeshInstance3D
		if wheel_mi != null:
			var wmat := wheel_mi.get_active_material(0)
			if wmat is BaseMaterial3D:
				var bm := wmat as BaseMaterial3D
				wheel_clean = bm.metallic <= 0.12 and bm.roughness >= 0.22 and bm.roughness <= 0.56
	_ok("board_wheel_urethane", wheel_clean)
	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	var shore_snow := float(IceQ.snow_mask_at(10.5, -24.0))
	var bare_ice := float(IceQ.snow_mask_at(5.0, -76.0))
	_ok("snow_mask_range", shore_snow >= 0.0 and shore_snow <= 1.0 and bare_ice >= 0.0 and bare_ice <= 1.0)
	print("SNOW_MASK shore=", shore_snow, " bare=", bare_ice)
	print("BOARD_LEN=", board_len)
	if player.motion != null:
		_ok("skate_bones", player.motion.has_method("_apply_skate_bones"))
	else:
		_fail("skate_bones", "WinterMotion missing")
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_ok("skate_clips", anim != null and anim.has_animation("SkateIdle") and anim.has_animation("SkateKickflip") and anim.has_animation("SkateGrind"))
	_ok("shore_snowier", shore_snow > bare_ice + 0.25)
	_ok("mixamo_hooks", player.motion != null and player.motion.has_method("_import_authored_mixamo_clips") and player.motion.has_method("_mixamo_clip_for_pose"))
	_ok("mixamo_drop_folder", DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://assets/animations/mixamo")) or DirAccess.open("res://assets/animations/mixamo") != null)
	var authored_idle := false
	if player.motion != null:
		authored_idle = bool(player.motion.get("_src_ready"))
	_ok("authored_skate_clip", authored_idle)

	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _m in range(6):
		await physics_frame
		await process_frame
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _n in range(18):
		await physics_frame
		await process_frame
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var hips_y := 9.0
	if skel != null:
		hips_y = skel.get_bone_pose_position(skel.find_bone("hips")).y
	_ok("skate_hips_crouch", hips_y < 0.88)
	var foot_y := 9.0
	var head_y := 0.0
	if skel != null:
		var foot_i := skel.find_bone("foot_l")
		var head_i := skel.find_bone("head")
		if foot_i >= 0:
			foot_y = (skel.global_transform * skel.get_bone_global_pose(foot_i).origin).y - player.global_position.y
		if head_i >= 0:
			head_y = (skel.global_transform * skel.get_bone_global_pose(head_i).origin).y - player.global_position.y
	_ok("skate_feet_on_deck", foot_y < 0.30 and foot_y > 0.20)
	_ok("skate_head_above_feet", head_y > foot_y + 0.55)
	var mixamo_clip := ""
	if player.motion != null:
		mixamo_clip = String(player.motion.get("_mixamo_clip"))
	var playing := ""
	if anim != null:
		playing = String(anim.current_animation)
	var generated_only := mixamo_clip.is_empty()
	_ok("skate_pose_driven", generated_only or mixamo_clip.begins_with("Skate") or mixamo_clip.begins_with("skate"))
	var src_ready := player.motion != null and bool(player.motion.get("_src_ready"))
	_ok("skate_clip_playing", playing.begins_with("Skate") or playing.begins_with("skate") or (src_ready and playing == "Idle"))
	_ok("skate_skeletal_clip", mixamo_clip.begins_with("Skate") or mixamo_clip.begins_with("skate"))
	var hem_scale := Vector3.ONE
	if skel != null:
		var hem_i := skel.find_bone("hem_l")
		if hem_i >= 0:
			hem_scale = skel.get_bone_pose_scale(hem_i)
	_ok("hem_unscaled", hem_scale.distance_to(Vector3.ONE) < 0.04)
	var hem_y := 0.0
	if skel != null:
		var hem_i := skel.find_bone("hem_l")
		if hem_i >= 0:
			hem_y = skel.get_bone_global_pose(hem_i).origin.y
	var skate_clear := 0.0
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var walk_mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if skate_mi != null:
		var smat := skate_mi.get_surface_override_material(0)
		if smat is ShaderMaterial:
			skate_clear = float((smat as ShaderMaterial).get_shader_parameter("skate_clear"))
	_ok("skate_hem_lifted", skate_clear > 0.55 and skate_mi != null and skate_mi.visible and walk_mi != null and not walk_mi.visible)
	var hide_cards := 0.0
	if skate_mi != null:
		var hmat := skate_mi.get_surface_override_material(0)
		if hmat is ShaderMaterial:
			hide_cards = float((hmat as ShaderMaterial).get_shader_parameter("skate_hide_cards"))
	var shell := player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	_ok("skate_hide_hanging_cards", hide_cards > 0.5)
	_ok("skate_closed_hem_shell", shell != null and shell.visible and shell.mesh != null)
	var occlude := _board_occlude_tris(player)
	print("BOARD_OCCLUDE_TRIS=", occlude)
	_ok("robe_clears_board", occlude <= 36)
	print("SKATE_HIPS_Y=", hips_y, " FOOT_Y=", foot_y, " HEAD_Y=", head_y, " MIXAMO=", mixamo_clip, " HEM_SCALE=", hem_scale, " HEM_Y=", hem_y, " CLEAR=", skate_clear)
	var idle_foot := foot_y
	if skate != null and skate.owns_movement():
		skate.call("_do_ollie")
		await physics_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _kick in range(9):
			await physics_frame
			await process_frame
		var kick_clip := String(player.motion.get("_mixamo_clip")) if player.motion != null else ""
		_ok("kickflip_clip", kick_clip == "SkateKickflip")
		var kick_foot_l := idle_foot
		var kick_foot_r := idle_foot
		if skel != null:
			var kf := skel.find_bone("foot_l")
			var kfr := skel.find_bone("foot_r")
			if kf >= 0:
				kick_foot_l = (skel.global_transform * skel.get_bone_global_pose(kf).origin).y - player.global_position.y
			if kfr >= 0:
				kick_foot_r = (skel.global_transform * skel.get_bone_global_pose(kfr).origin).y - player.global_position.y
		var kick_foot := maxf(kick_foot_l, kick_foot_r)
		print("KICKFLIP_CLIP=", kick_clip, " FOOT_L=", kick_foot_l, " FOOT_R=", kick_foot_r, " IDLE_FOOT=", idle_foot, " TRICK_T=", skate.get("_trick_t"))
		var src_moved := false
		var src_skel: Skeleton3D = player.motion.get("_src_skel") if player.motion != null else null
		if src_skel != null:
			for src_name in ["LeftFoot", "RightFoot"]:
				var src_foot := src_skel.find_bone(src_name)
				if src_foot >= 0:
					var src_p := src_skel.get_bone_global_pose(src_foot).origin
					src_moved = src_moved or src_p.z < -12.0 or src_p.y > 9.5
					print("KICKFLIP_SRC_FOOT ", src_name, "=", src_p)
		var kick_hand := 0.0
		if skel != null:
			for hand_name in ["hand_l", "hand_r"]:
				var hid := skel.find_bone(hand_name)
				if hid >= 0:
					kick_hand = maxf(kick_hand, skel.get_bone_global_pose(hid).origin.y)
		print("KICKFLIP_HAND=", kick_hand)
		_ok("kickflip_skeletal", kick_clip == "SkateKickflip" and src_moved and kick_hand > 0.92)
		_ok("kickflip_foot_lift", kick_foot > idle_foot + 0.04 and kick_foot < idle_foot + 0.42)
		_ok("kickflip_airborne", int(skate.mode) == int(SkateStateModule.Mode.TRICK) or int(skate.mode) == int(SkateStateModule.Mode.JUMP_1))
	else:
		_fail("kickflip_clip", "not skating")

	# Zone feel: same coast impulse dies faster on packed shore snow than on bare ice.
	if skate != null:
		skate.dismount(true)
	player.set_movement_enabled(true)
	var ice_speed := await _coast_speed(player, skate, Vector3(5.0, -1.12, -76.0))
	var snow_speed := await _coast_speed(player, skate, Vector3(10.4, -1.12, -24.0))
	print("COAST ice=", ice_speed, " snow=", snow_speed, " snow_mask_ice=", IceQ.snow_mask_at(5.0, -76.0), " snow_mask_shore=", IceQ.snow_mask_at(10.4, -24.0))
	_ok("zone_coast_split", ice_speed > snow_speed + 0.28 and ice_speed > snow_speed * 1.22)

	if skate != null:
		skate.dismount(true)
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.velocity = Vector3.ZERO
	for _g in range(6):
		await physics_frame
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -1.2 + 0.584)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
	for _h in range(10):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, skate.get_grind_ride_y(), -30.4)
		await physics_frame
		await process_frame
	var truck := player.find_child("skateboard_truck_F_mesh", true, false) as MeshInstance3D
	var wheel := player.find_child("skateboard_wheel_FL_mesh", true, false) as MeshInstance3D
	var coping := current_scene.find_child("CopingBody", true, false) as MeshInstance3D
	var truck_min := 9.0
	var wheel_min := 9.0
	var crest := -9.0
	if truck != null and truck.mesh != null:
		var tbox := truck.global_transform * truck.mesh.get_aabb()
		truck_min = tbox.position.y
	if wheel != null and wheel.mesh != null:
		var wbox := wheel.global_transform * wheel.mesh.get_aabb()
		wheel_min = wbox.position.y
	if coping != null and coping.mesh != null:
		var cbox := coping.global_transform * coping.mesh.get_aabb()
		crest = cbox.position.y + cbox.size.y
	print("GRIND_SEAT truck=", truck_min, " wheel=", wheel_min, " crest=", crest)
	_ok("grind_truck_in_groove", truck_min < crest - 0.018 and truck_min > crest - 0.070)
	_ok("grind_wheel_hangs_clear", wheel != null and absf((wheel.global_transform.origin.x) - 9.52) > 0.07)
	var snow_on_rail := false
	var shore := current_scene.find_child("ShoreSnowPatches", true, false)
	if shore != null:
		for patch in shore.get_children():
			if patch is Node3D and absf((patch as Node3D).global_position.x - 9.52) < 1.6:
				snow_on_rail = true
	_ok("grind_rail_clear_of_snow_mound", not snow_on_rail)

	_finish()


func _coast_speed(player: WalkerController, skate: SkateStateModule, feet: Vector3) -> float:
	if skate == null:
		return 0.0
	player.global_position = feet
	player.velocity = Vector3.ZERO
	player.set_movement_enabled(true)
	for _i in range(6):
		await physics_frame
	skate.walk_tick_query()
	if skate.on_ice and not skate.owns_movement():
		skate.try_mount()
	player.velocity = Vector3(0.0, 0.0, -5.4)
	for _j in range(36):
		player.global_position.x = feet.x
		player.global_position.z = feet.z
		await physics_frame
		skate.walk_tick_query()
	print("COAST_STATE feet=", feet, " pos=", player.global_position, " on_ice=", skate.on_ice, " skating=", skate.owns_movement(), " snow=", skate.snow_mask, " mode=", skate.mode)
	return Vector2(player.velocity.x, player.velocity.z).length()


func _board_occlude_tris(player: WalkerController) -> int:
	var mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	if mi == null or not mi.visible:
		mi = player.find_child("WinterWalker", true, false) as MeshInstance3D
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if mi == null or mi.mesh == null or board == null or mi.skin == null:
		return 9999
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skel == null:
		return 9999
	skel.force_update_all_bone_transforms()
	var board_box := AABB()
	var first := true
	var stack: Array[Node] = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var box := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).mesh.get_aabb()
			if first:
				board_box = box
				first = false
			else:
				board_box = board_box.merge(box)
		for c in n.get_children():
			stack.append(c)
	var deck_top := board_box.position.y + board_box.size.y
	var expanded := board_box.grow(0.03)
	expanded.position.y = board_box.position.y - 0.02
	expanded.size.y = (deck_top + 0.10) - expanded.position.y
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var hide = arrays[Mesh.ARRAY_CUSTOM1]
	if bones == null or weights == null or idx.size() < 3:
		return 9999
	var fmt: int = mi.mesh.surface_get_format(0)
	var stride := 8 if (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	var world := PackedVector3Array()
	world.resize(verts.size())
	for i in verts.size():
		var acc := Vector3.ZERO
		var wsum := 0.0
		for k in stride:
			var bidx := i * stride + k
			if bidx >= bones.size() or bidx >= weights.size():
				break
			var w := float(weights[bidx])
			if w <= 0.0001:
				continue
			var bind := int(bones[bidx])
			if bind < 0 or bind >= mi.skin.get_bind_count():
				continue
			var bone_i := mi.skin.get_bind_bone(bind)
			if bone_i < 0:
				bone_i = skel.find_bone(String(mi.skin.get_bind_name(bind)))
			if bone_i < 0:
				continue
			var xf := skel.global_transform * skel.get_bone_global_pose(bone_i) * mi.skin.get_bind_pose(bind)
			acc += xf * verts[i] * w
			wsum += w
		world[i] = acc / wsum if wsum > 0.0001 else mi.global_transform * verts[i]
	var hide_on := false
	var mat := mi.get_surface_override_material(0)
	if mat is ShaderMaterial:
		hide_on = float((mat as ShaderMaterial).get_shader_parameter("skate_hide_cards")) > 0.5
	var tris := 0
	for t in range(0, idx.size() - 2, 3):
		var ia := idx[t]
		var ib := idx[t + 1]
		var ic := idx[t + 2]
		if hide_on and hide != null:
			var h0 := float((hide as PackedFloat32Array)[ia * 3])
			var h1 := float((hide as PackedFloat32Array)[ib * 3])
			var h2 := float((hide as PackedFloat32Array)[ic * 3])
			if h0 > 0.5 and h1 > 0.5 and h2 > 0.5:
				continue
		if _boot_vert(verts[ia]) and _boot_vert(verts[ib]) and _boot_vert(verts[ic]):
			continue
		var tri := AABB(world[ia], Vector3.ZERO).expand(world[ib]).expand(world[ic])
		if tri.intersects(expanded):
			tris += 1
	var shell := player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	if shell != null and shell.visible and shell.mesh != null:
		var sverts: PackedVector3Array = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var sidx: PackedInt32Array = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] if shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if sidx.size() >= 3:
			for t in range(0, sidx.size() - 2, 3):
				var a := shell.global_transform * sverts[sidx[t]]
				var b := shell.global_transform * sverts[sidx[t + 1]]
				var c := shell.global_transform * sverts[sidx[t + 2]]
				var tri := AABB(a, Vector3.ZERO).expand(b).expand(c)
				if tri.intersects(expanded):
					tris += 1
	return tris


func _boot_vert(v: Vector3) -> bool:
	if v.y > 0.22:
		return false
	var boot_l := Vector2(v.x + 0.075, v.z + 0.025).length()
	var boot_r := Vector2(v.x - 0.075, v.z + 0.025).length()
	return minf(boot_l, boot_r) < 0.11


func _node_aabb_length(root_n: Node3D) -> float:
	var acc := AABB()
	var first := true
	var stack: Array = [[root_n, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is Node3D and node != root_n:
			xf = xf * (node as Node3D).transform
		elif node == root_n:
			xf = Transform3D.IDENTITY
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var world := xf * (node as MeshInstance3D).get_aabb()
			if first:
				acc = world
				first = false
			else:
				acc = acc.merge(world)
		for child in node.get_children():
			stack.append([child, xf])
	return maxf(acc.size.x, acc.size.z)


func _find_ice_body() -> Node:
	var nodes := get_nodes_in_group("ice_surface")
	if nodes.is_empty():
		return null
	return nodes[0]


func _ok(id: String, cond: bool) -> void:
	if cond:
		_passes.append(id)
		print("PASS ", id)
	else:
		_fail(id, "condition false")


func _fail(id: String, msg: String) -> void:
	_fails.append("%s: %s" % [id, msg])
	print("FAIL ", id, " ", msg)


func _finish() -> void:
	print("SKATE_VERIFY_PASS=", _passes.size(), " FAIL=", _fails.size())
	for f in _fails:
		print("SKATE_VERIFY_FAIL_ITEM=", f)
	quit(0 if _fails.is_empty() else 1)
