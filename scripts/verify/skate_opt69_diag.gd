extends SceneTree
## Diagnose Mixamo retarget, robe shader, grind contact, ice/snow masks.

const IceSurface := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var motion: Node = player.motion
	print("SRC_READY ", motion.get("_src_ready") if motion else false)
	print("GLB_BOARD ", ResourceLoader.exists("res://assets/models/props/street_skateboard.glb"))
	print("GLB_PIGEON ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))
	var src := player.find_child("SkateSourceRig", true, false)
	print("SRC_RIG ", src != null)
	if src != null:
		var src_skel := src.find_child("Skeleton3D", true, false) as Skeleton3D
		var src_player := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if src_skel != null:
			var names: PackedStringArray = PackedStringArray()
			for i in src_skel.get_bone_count():
				names.append(src_skel.get_bone_name(i))
			print("SRC_BONES ", ",".join(names))
		if src_player != null:
			print("SRC_CLIPS ", src_player.get_animation_list())
			for clip_name in ["SkateIdle", "SkateKickflip"]:
				if src_player.has_animation(clip_name):
					var anim := src_player.get_animation(clip_name)
					print("CLIP ", clip_name, " LEN ", anim.length, " TRACKS ", anim.get_track_count())

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(10):
		await physics_frame
		await process_frame
	_dump_pose(player, "WALK")

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	_dump_pose(player, "GLIDE")
	print("GLIDE BOARD ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	print("GLIDE CLIP ", motion.get("_mixamo_clip") if motion else "", " SRC ", motion.get("_src_ready") if motion else false)

	if skate != null and skate.owns_movement():
		skate.call("_do_ollie")
		for _e in range(6):
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(12):
			await physics_frame
			await process_frame
		_dump_pose(player, "KICK")
		print("KICK CLIP ", motion.get("_mixamo_clip") if motion else "", " T ", skate.get("_trick_t"))
		if src != null:
			var src_skel2 := src.find_child("Skeleton3D", true, false) as Skeleton3D
			if src_skel2 != null:
				for bone in ["Hips", "LeftFoot", "LeftShin", "LeftArm"]:
					var bi := src_skel2.find_bone(bone)
					if bi >= 0:
						print("KICK SRC ", bone, " ", src_skel2.get_bone_global_pose(bi).origin)

	var east := main.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		print("RAIL POS ", east.global_position, " TOP ", east.get_meta("grind_top_y"))
		var coping := east.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			print("COPING AABB ", coping.global_transform * coping.mesh.get_aabb())
		var wear := east.find_child("GrindWear_L", true, false) as MeshInstance3D
		if wear != null:
			print("WEAR POS ", wear.global_position, " MESH ", wear.mesh.get_aabb() if wear.mesh else AABB())
	print("SNOW ice ", IceSurface.snow_mask_at(5.0, -76.0), " shore ", IceSurface.snow_mask_at(10.5, -24.0), " split ", IceSurface.snow_mask_at(6.4, -22.4), " open ", IceSurface.snow_mask_at(-8.0, -90.0))
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON AABB ", flock.multimesh.mesh.get_aabb())
	print("skate_opt69_DIAG_DONE")
	quit(0)


func _dump_pose(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print(tag, " NO_SKEL")
		return
	print(tag, " POS ", player.global_position)
	for bone in ["hips", "head", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "hand_l", "hem_l", "train"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			var gp := skel.get_bone_global_pose(i).origin
			var world := skel.global_transform * gp
			print(tag, " BONE ", bone, " G ", gp, " WREL ", world - player.global_position)
	var walk_mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if walk_mi != null:
		var wmat := walk_mi.get_surface_override_material(0)
		if wmat is ShaderMaterial:
			print(tag, " CLEAR ", (wmat as ShaderMaterial).get_shader_parameter("skate_clear"), " REST ", (wmat as ShaderMaterial).get_shader_parameter("skate_rest_ready"))
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	if board != null:
		print(tag, " BOARD ", board.global_position, " ROT ", board.rotation)
		var wheel := board.find_child("skateboard_wheel_FL_mesh", true, false) as MeshInstance3D
		if wheel == null:
			wheel = board.find_child("skateboard_wheel_FL", true, false) as MeshInstance3D
		if wheel != null:
			print(tag, " WHEEL ", wheel.global_position)
