extends SceneTree
## Wheel track vs coping grooves, skinned robe over deck.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		if skate != null and skate.owns_movement():
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_dump_skinned_robe(player, skate)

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
	_dump_wheels(player)
	print("DIAG74B_DONE")
	quit(0)


func _dump_skinned_robe(player: WalkerController, skate: SkateStateModule) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if mi == null or mi.mesh == null or skel == null:
		print("NO_SKIN")
		return
	var origin := mi.to_local(skate.call("get_board_visual_origin")) if skate != null else Vector3.ZERO
	print("ORIGIN ", origin, " SKEL ", skel.get_bone_count())
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	if bones == null or weights == null:
		print("NO_WEIGHTS")
		return
	var bone_xforms: Array[Transform3D] = []
	for i in skel.get_bone_count():
		bone_xforms.append(skel.get_bone_global_pose(i) * skel.get_bone_global_rest(i).affine_inverse())
	var over := 0
	var over_low := 0
	var ymin := 99.0
	var ymax := -99.0
	var stride_b := 4
	if bones is PackedInt32Array and (bones as PackedInt32Array).size() == verts.size() * 8:
		stride_b = 8
	for i in verts.size():
		var v: Vector3 = verts[i]
		var skinned := Vector3.ZERO
		var wsum := 0.0
		for k in stride_b:
			var bi := 0
			var wt := 0.0
			if bones is PackedInt32Array:
				bi = (bones as PackedInt32Array)[i * stride_b + k]
			if weights is PackedFloat32Array:
				wt = (weights as PackedFloat32Array)[i * stride_b + k]
			if wt <= 0.0001 or bi < 0 or bi >= bone_xforms.size():
				continue
			skinned += (bone_xforms[bi] * v) * wt
			wsum += wt
		if wsum > 0.0001:
			skinned /= wsum
		else:
			skinned = v
		var rest_y := v.y
		if custom is PackedFloat32Array and (custom as PackedFloat32Array).size() > i * 3 + 1:
			rest_y = (custom as PackedFloat32Array)[i * 3 + 1]
		var dx := absf(skinned.x - origin.x)
		var dz := absf(skinned.z - origin.z)
		if dx < 0.14 and dz < 0.42 and rest_y > 0.08 and rest_y < 1.05:
			over += 1
			ymin = minf(ymin, skinned.y)
			ymax = maxf(ymax, skinned.y)
			if skinned.y < origin.y + 0.18:
				over_low += 1
	print("SKINNED_CLOTH_OVER n=", over, " low=", over_low, " y=", ymin, "..", ymax)


func _dump_wheels(player: WalkerController) -> void:
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var rail := current_scene.find_child("EastIceCoping", true, false) as Node3D
	if board == null or rail == null:
		return
	var stack: Array = [board]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var nm := String(mi.name).to_lower()
			if nm.contains("wheel") and not nm.contains("fittings"):
				var c := mi.global_transform.origin
				var local := rail.to_local(c)
				print("WHEEL ", mi.name, " world=", c, " rail_local=", local)
		for child in n.get_children():
			stack.append(child)
	print("RAIL ", rail.global_position, " YAW ", rail.rotation.y)
