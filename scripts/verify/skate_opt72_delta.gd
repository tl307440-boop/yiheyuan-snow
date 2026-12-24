extends SceneTree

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
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(30):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var src: Skeleton3D = motion.get("_src_skel")
	var idle_basis: Dictionary = motion.get("_src_idle_basis")
	print("RETARGET_CACHED ", motion.get("_retarget_cached"), " CLIP ", motion.get("_mixamo_clip"))
	if src != null:
		for bone in ["Hips", "Spine1", "LeftArm", "LeftForeArm", "LeftLeg", "LeftShin", "LeftFoot", "RightFoot"]:
			var i := src.find_bone(bone)
			if i < 0 or not idle_basis.has(bone):
				print("MISS ", bone)
				continue
			var now: Basis = motion.call("_mirror_src_basis", src.get_bone_global_pose(i).basis)
			var idle: Basis = idle_basis[bone]
			var delta := (now * idle.inverse()).orthonormalized()
			var ang := delta.get_rotation_quaternion().get_angle()
			print("DELTA ", bone, " deg=", rad_to_deg(ang), " idle_y=", idle.y, " now_y=", now.y)
	# Grind raycast from each wheel down onto the coping.
	if skate != null:
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _g in range(12):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
		await physics_frame
		await process_frame
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var space := player.get_world_3d().direct_space_state
	if board != null:
		var stack: Array = [board]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				var nm := String(mi.name)
				if nm.begins_with("skateboard_wheel_") and nm.ends_with("_mesh"):
					var aabb := mi.global_transform * mi.get_aabb()
					var bottom := Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
					var q := PhysicsRayQueryParameters3D.create(bottom + Vector3(0, 0.08, 0), bottom + Vector3(0, -0.12, 0))
					var hit := space.intersect_ray(q)
					print("WHEEL_RAY ", nm, " bottom=", bottom, " hit=", hit.get("position", Vector3.INF), " collider=", hit.get("collider", null))
			for c in n.get_children():
				stack.append(c)
	print("DELTA_DONE")
	quit(0)
