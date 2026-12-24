extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	await process_frame
	await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.set_movement_enabled(true)
	for _i in range(6):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(16):
		await physics_frame
		await process_frame
	var src: Skeleton3D = player.motion.get("_src_skel")
	var idle_basis: Dictionary = player.motion.get("_src_idle_basis")
	print("CACHED ", player.motion.get("_retarget_cached"), " idle_keys=", idle_basis.keys())
	for bone_name in ["Hips", "Head", "LeftFoot", "LeftHand"]:
		var i := src.find_bone(bone_name)
		var now := src.get_bone_global_pose(i)
		print("SRC_NOW ", bone_name, " origin=", now.origin, " q=", now.basis.get_rotation_quaternion())
		if idle_basis.has(bone_name):
			var idle_b: Basis = idle_basis[bone_name]
			print("SRC_IDLE ", bone_name, " q=", idle_b.get_rotation_quaternion())
			var src_now_b: Basis = player.motion.call("_mirror_src_basis", now.basis)
			var delta := (src_now_b * idle_b.inverse()).orthonormalized()
			print("DELTA ", bone_name, " q=", delta.get_rotation_quaternion(), " angle=", delta.get_rotation_quaternion().get_angle())
	quit(0)
