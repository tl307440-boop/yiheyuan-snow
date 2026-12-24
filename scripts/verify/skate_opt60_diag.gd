extends SceneTree
## Diagnose robe bind-pose Y, skate_clear, Mixamo kickflip, snow masks.

const MAIN := "res://scenes/main.tscn"
const IceQ := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(18):
		await process_frame
		await physics_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("no player")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(10):
		await physics_frame
		await process_frame
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _k in range(24):
		await physics_frame
		await process_frame

	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var walk_mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("SKATE_MI ", skate_mi != null, " VIS ", skate_mi.visible if skate_mi else false)
	print("WALK_MI ", walk_mi != null, " VIS ", walk_mi.visible if walk_mi else false)
	var mi := skate_mi if skate_mi != null and skate_mi.visible else walk_mi
	if mi != null and mi.mesh != null:
		var aabb := mi.get_aabb()
		print("MESH_AABB pos=", aabb.position, " size=", aabb.size)
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ymin := 99.0
		var ymax := -99.0
		var below_010 := 0
		var below_018 := 0
		var between := 0
		for v in verts:
			ymin = minf(ymin, v.y)
			ymax = maxf(ymax, v.y)
			if v.y < 0.102:
				below_010 += 1
			if v.y < 0.180:
				below_018 += 1
			if v.y >= 0.102 and v.y <= 0.620:
				between += 1
		print("VERT_Y min=", ymin, " max=", ymax, " n=", verts.size(), " y<0.102=", below_010, " y<0.180=", below_018, " lift_band=", between)
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("FOOT_L ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_l"))
			print("FOOT_R ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_r"))
			print("ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))

	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone in ["hips", "hem_l", "hem_r", "train", "foot_l", "foot_r", "hand_l", "upper_arm_l"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print("BONE ", bone, " pose=", skel.get_bone_pose_position(i), " glob=", skel.get_bone_global_pose(i).origin)

	print("SRC_READY ", player.motion.get("_src_ready") if player.motion else false)
	print("MIXAMO ", player.motion.get("_mixamo_clip") if player.motion else "")
	print("SNOW 5,-74.2 ", IceQ.snow_mask_at(5.0, -74.2), " 5,-76 ", IceQ.snow_mask_at(5.0, -76.0), " 10.4,-24 ", IceQ.snow_mask_at(10.4, -24.0), " 8.55,-23.4 ", IceQ.snow_mask_at(8.55, -23.4), " 6.4,-22.4 ", IceQ.snow_mask_at(6.4, -22.4))

	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(8):
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(12):
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.34)
			await physics_frame
			await process_frame
		print("KICK CLIP ", player.motion.get("_mixamo_clip") if player.motion else "")
		print("KICK MODE ", skate.mode, " T ", skate.get("_trick_t"), " POS ", player.global_position)
		if skel != null:
			for bone in ["hips", "foot_l", "foot_r", "hand_l", "upper_arm_l", "shin_l", "thigh_l"]:
				var i := skel.find_bone(bone)
				if i >= 0:
					var world := skel.global_transform * skel.get_bone_global_pose(i).origin
					print("KICK BONE ", bone, " relY=", world.y - player.global_position.y, " world=", world)
		var src_skel: Skeleton3D = player.motion.get("_src_skel") if player.motion else null
		if src_skel != null:
			var lf := src_skel.find_bone("LeftFoot")
			if lf >= 0:
				print("SRC LeftFoot ", src_skel.get_bone_global_pose(lf).origin)
			var la := src_skel.find_bone("LeftArm")
			if la >= 0:
				print("SRC LeftArm basis y=", src_skel.get_bone_global_pose(la).basis.y)

	var east := main.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		print("RAIL pos=", east.global_position, " top=", east.get_meta("grind_top_y"))
		var body := east.find_child("CopingBody", true, false) as MeshInstance3D
		if body != null:
			print("COPING AABB ", body.global_transform * body.get_aabb())
	print("DIAG_DONE")
	quit(0)
