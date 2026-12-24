extends SceneTree
## Compare walk vs skate bone poses and board parenting.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(10):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var board := player.find_child("StreetSkateboard", true, false)
	print("BOARD_PATH ", board.get_path() if board else "MISSING")
	if board != null:
		var p: Node = board
		while p != null:
			print("  PARENT ", p.get_path(), " vis=", (p as Node3D).visible if p is Node3D else true)
			p = p.get_parent()

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	for _w in range(8):
		await physics_frame
		await process_frame
	print("==== WALK ====")
	_dump_bones(player)

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _s in range(24):
		await physics_frame
		await process_frame
	print("==== SKATE ====")
	_dump_bones(player)
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null:
		print("SKATE_MESH_AABB ", mesh.global_transform * mesh.get_aabb(), " visible=", mesh.visible)
	var hair_names: PackedStringArray = PackedStringArray()
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for i in rig.get_bone_count():
			var bn := rig.get_bone_name(i)
			if bn.contains("lock") or bn.contains("hair") or bn.contains("head") or bn.contains("hem") or bn.contains("ribbon") or bn.contains("silk") or bn.contains("train"):
				hair_names.append(bn)
		print("CLOTH_HAIR_BONES ", ",".join(hair_names))
	if player.motion != null:
		print("SRC_READY ", player.motion.get("_src_ready"), " CLIP ", player.motion.get("_mixamo_clip"))
		var src: Skeleton3D = player.motion.get("_src_skel")
		if src != null:
			print("SRC_CLIP_LIST")
			var sp: AnimationPlayer = player.motion.get("_src_player")
			if sp != null:
				for n in sp.get_animation_list():
					print("  SRC_ANIM ", n, " len=", sp.get_animation(n).length)
	quit(0)


func _dump_bones(player: WalkerController) -> void:
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		print("NO_RIG")
		return
	rig.force_update_all_bone_transforms()
	for bone_name in ["hips", "spine", "chest", "neck", "head", "thigh_l", "shin_l", "foot_l", "upper_arm_l", "hem_l", "train", "locks", "locks_tip"]:
		var i := rig.find_bone(bone_name)
		if i < 0:
			print("MISSING ", bone_name)
			continue
		var pose := rig.get_bone_pose(i)
		var glob := rig.get_bone_global_pose(i)
		var world := rig.global_transform * glob.origin
		print(bone_name, " pose_o=", pose.origin, " pose_s=", pose.basis.get_scale(), " world=", world, " relY=", world.y - player.global_position.y)
	var head_i := rig.find_bone("head")
	if head_i >= 0:
		print("HEAD_BASIS ", rig.get_bone_global_pose(head_i).basis)
