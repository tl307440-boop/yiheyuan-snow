extends SceneTree
## Dump destination/source bone rotations across skate poses.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(32):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(14):
		await physics_frame
		await process_frame
	_dump("WALK", player)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_dump("GLIDE", player)

	skate.mode = SkateStateModule.Mode.TRICK
	skate.set("_trick_name", "kickflip")
	skate.set("_trick_t", 0.36)
	skate.set("_trick_dur", 0.72)
	for _k in range(10):
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.36)
		player.global_position = Vector3(5.0, -0.58, -74.2)
		await physics_frame
		await process_frame
	_dump("KICK", player)
	print("skate_opt87_BONES_DONE")
	quit(0)


func _dump(tag: String, player: WalkerController) -> void:
	print("==== ", tag, " ====")
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		return
	for bone in ["hips", "spine", "chest", "thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r", "upper_arm_l", "upper_arm_r", "hem_l", "train"]:
		var i := rig.find_bone(bone)
		if i < 0:
			print("MISS ", bone)
			continue
		var e := rig.get_bone_pose_rotation(i).get_euler()
		print("DST ", bone, " eul=", e, " pos=", rig.get_bone_pose_position(i))
	if player.motion != null and player.motion._src_skel != null:
		var src: Skeleton3D = player.motion._src_skel
		print("SRC_ANIM ", player.motion._src_player.current_animation if player.motion._src_player else "")
		for bone in ["Hips", "Spine1", "Chest", "LeftLeg", "LeftShin", "LeftFoot", "RightLeg", "RightShin", "RightFoot", "LeftArm", "RightArm"]:
			var i := src.find_bone(bone)
			if i < 0:
				print("SRC_MISS ", bone)
				continue
			print("SRC ", bone, " eul=", src.get_bone_pose_rotation(i).get_euler(), " g=", src.get_bone_global_pose(i).origin)
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null and mesh.mesh != null:
		print("SURFACES ", mesh.mesh.get_surface_count())
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_surface_override_material(s)
			var clear = null
			if mat is ShaderMaterial:
				clear = (mat as ShaderMaterial).get_shader_parameter("skate_clear")
			print("  SURF ", s, " mat=", mat.get_class() if mat else "none", " clear=", clear)
