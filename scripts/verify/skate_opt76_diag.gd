extends SceneTree
## Live facts: GLB board/birds, Mixamo source, robe over deck, grind seating.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("BOARD_GLB ", ResourceLoader.exists("res://assets/models/props/street_skateboard.glb"))
	print("PIGEON_GLB ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))
	print("MIXAMO_IDLE ", ResourceLoader.exists("res://assets/animations/mixamo/skate_idle.glb"))
	print("MIXAMO_KICK ", ResourceLoader.exists("res://assets/animations/mixamo/skate_kickflip.glb"))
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
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		if skate != null and skate.owns_movement():
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var board := player.find_child("StreetSkateboard", true, false)
	var fallback := player.find_child("FallbackDeck", true, false)
	print("BOARD_NODE ", board != null, " FALLBACK ", fallback != null)
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_MESH ", flock.multimesh.mesh.resource_name, " SURF ", flock.multimesh.mesh.get_surface_count(), " AABB ", flock.multimesh.mesh.get_aabb())
	else:
		print("PIGEON_MESH missing")
	var src := player.find_child("SkateSourceRig", true, false)
	print("SRC_RIG ", src != null, " SRC_READY ", player.motion._src_ready if player.motion else false, " CLIP ", player.motion._mixamo_clip if player.motion else "")
	if src != null:
		var src_player := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if src_player != null:
			print("SRC_ANIMS ", src_player.get_animation_list())
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var sm := mi.get_surface_override_material(0) as ShaderMaterial
		if sm != null:
			print("SHADER_CLEAR ", sm.get_shader_parameter("skate_clear"), " REST ", sm.get_shader_parameter("skate_rest_ready"), " ORIGIN ", sm.get_shader_parameter("skate_origin"))
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		print("CUSTOM0 ", arrays[Mesh.ARRAY_CUSTOM0] != null, " VERTS ", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	_dump_pose(player, "GLIDE")
	_dump_robe(player, skate)
	if skate != null:
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.38)
		skate.set("_trick_dur", 0.72)
	for _k in range(10):
		if skate != null:
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.38)
		await physics_frame
		await process_frame
	print("KICK CLIP ", player.motion._mixamo_clip if player.motion else "")
	_dump_pose(player, "KICK")
	print("SNOW_ICE ", IceSurface.snow_mask_at(5.0, -74.2), " SNOW_SHORE ", IceSurface.snow_mask_at(8.2, -70.2))
	print("GRIND_RIDE ", skate.call("get_grind_ride_y") if skate else -1)
	print("DIAG76_DONE")
	quit(0)


func _dump_pose(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for bone in ["hips", "spine", "head", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "hem_l", "train"]:
		var i := skel.find_bone(bone)
		if i < 0:
			print(tag, " BONE_MISSING ", bone)
			continue
		var p := skel.get_bone_global_pose(i).origin
		print(tag, " BONE ", bone, " ", p)


func _dump_robe(player: WalkerController, skate: SkateStateModule) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if mi == null or mi.mesh == null or skel == null:
		print("NO_SKIN")
		return
	var origin := mi.to_local(skate.call("get_board_visual_origin")) if skate != null else Vector3.ZERO
	print("BOARD_LOCAL ", origin)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	var bone_xforms: Array[Transform3D] = []
	for i in skel.get_bone_count():
		bone_xforms.append(skel.get_bone_global_pose(i) * skel.get_bone_global_rest(i).affine_inverse())
	var stride := 4
	if bones is PackedInt32Array and verts.size() > 0:
		stride = int((bones as PackedInt32Array).size() / verts.size())
	var over := 0
	var over_low := 0
	var body_keep := 0
	for i in verts.size():
		var rest: Vector3 = verts[i]
		if custom is PackedFloat32Array and (custom as PackedFloat32Array).size() > i * 3 + 2:
			rest = Vector3(
				(custom as PackedFloat32Array)[i * 3 + 0],
				(custom as PackedFloat32Array)[i * 3 + 1],
				(custom as PackedFloat32Array)[i * 3 + 2]
			)
		var skinned := Vector3.ZERO
		var wsum := 0.0
		for k in stride:
			var bi := (bones as PackedInt32Array)[i * stride + k]
			var wt := (weights as PackedFloat32Array)[i * stride + k]
			if wt <= 0.0001 or bi < 0 or bi >= bone_xforms.size():
				continue
			skinned += (bone_xforms[bi] * verts[i]) * wt
			wsum += wt
		if wsum > 0.0001:
			skinned /= wsum
		else:
			skinned = verts[i]
		if rest.y > 0.85 and rest.y < 1.25 and absf(rest.x) < 0.12:
			body_keep += 1
		var dx := absf(skinned.x - origin.x)
		var dz := absf(skinned.z - origin.z)
		if dx < 0.16 and dz < 0.46 and rest.y < 0.92:
			over += 1
			if skinned.y < origin.y + 0.16:
				over_low += 1
	print("ROBE_OVER_DECK n=", over, " low=", over_low, " torso_samples=", body_keep)
	print("NOTE robe dump is CPU skin, shader gather is GPU-only")
