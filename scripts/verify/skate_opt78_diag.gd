extends SceneTree
## Live diagnosis: board/pigeon assets, robe clear, Mixamo bones, grind seat, ice/snow.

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
		player.velocity = Vector3(0.0, 0.0, -0.4)
		await physics_frame
		await process_frame

	print("BOARD_NODE ", player.find_child("StreetSkateboard", true, false) != null)
	print("FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null and flock is MultiMeshInstance3D:
		var mm := (flock as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null:
			print("PIGEON_SURFACES ", mm.mesh.get_surface_count(), " VERTS ", mm.mesh.surface_get_array_len(0), " AABB ", mm.mesh.get_aabb())
			print("PIGEON_SCALE ", flock.get("_mesh_scale"))
	var cloth_clear := 0.0
	var rest_ready := 0.0
	var walker_mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if walker_mesh != null:
		var mat := walker_mesh.get_surface_override_material(0)
		if mat == null:
			mat = walker_mesh.get_active_material(0)
		if mat is ShaderMaterial:
			cloth_clear = float((mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			rest_ready = float((mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"))
			print("SKATE_ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))
		print("MESH_FMT_CUSTOM ", walker_mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0 if walker_mesh.mesh else 0)
	print("SKATE_CLEAR ", cloth_clear, " REST_READY ", rest_ready)
	print("CLIP ", player.motion._mixamo_clip if player.motion else "", " SRC ", player.motion._src_ready if player.motion else false)
	_dump_bones(player, "GLIDE")
	if player.motion != null and player.motion._src_skel != null:
		print("SRC_BONES ", player.motion._src_skel.get_bone_count())
		for bone in ["Hips", "LeftLeg", "LeftShin", "LeftFoot", "LeftArm", "Head"]:
			var i: int = player.motion._src_skel.find_bone(bone)
			if i >= 0:
				print("SRC ", bone, " ", player.motion._src_skel.get_bone_global_pose(i).origin)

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
		skate.set("_trick_t", 0.38)
		skate.set("_trick_dur", 0.72)
	for _f in range(12):
		if skate != null:
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.38)
		player.global_position = Vector3(5.0, -0.58, -74.2)
		await physics_frame
		await process_frame
	print("KICK CLIP ", player.motion._mixamo_clip if player.motion else "")
	_dump_bones(player, "KICK")
	if player.motion != null and player.motion._src_skel != null:
		for bone in ["Hips", "LeftLeg", "LeftShin", "LeftFoot", "LeftArm"]:
			var i: int = player.motion._src_skel.find_bone(bone)
			if i >= 0:
				print("KICK_SRC ", bone, " ", player.motion._src_skel.get_bone_global_pose(i).origin)

	print("ICE_MASK ", IceSurface.snow_mask_at(5.0, -74.2), " SNOW_MASK ", IceSurface.snow_mask_at(8.2, -70.2))
	print("LIVE_SNOW ", skate.snow_mask if skate else -1)
	var rail := main.find_child("IceGrindRailWest", true, false)
	if rail == null:
		rail = main.find_child("CopingBody", true, false)
	print("RAIL ", rail)
	print("GRIND_RIDE ", skate.call("get_grind_ride_y") if skate != null and skate.has_method("get_grind_ride_y") else "n/a")
	print("DIAG78_DONE")
	quit(0)


func _dump_bones(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for bone in ["hips", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "upper_arm_r", "head"]:
		var i := skel.find_bone(bone)
		if i < 0:
			continue
		var world := skel.global_transform * skel.get_bone_global_pose(i).origin
		print(tag, " ", bone, " REL ", world - player.global_position, " LOCAL ", skel.get_bone_global_pose(i).origin)
