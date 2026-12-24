extends SceneTree
## Reproduce opt92 capture framing and dump live heights.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(32):
		await process_frame
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var cam := Camera3D.new()
	cam.fov = 36.0
	main.add_child(cam)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity.x = 0.0
		player.velocity.z = -0.4
		await physics_frame
		await process_frame
	_dump(player, skate, "GLIDE")
	_dump_skin(player)
	cam.global_position = player.global_position + Vector3(-2.15, 1.18, -2.25)
	cam.look_at(player.global_position + Vector3(0.0, 0.55, 0.0), Vector3.UP)
	cam.current = true
	for _k in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("skate_opt93_repro_glide.png"))
	cam.global_position = player.global_position + Vector3(-0.78, 0.38, -0.92)
	cam.look_at(player.global_position + Vector3(0.02, 0.18, 0.0), Vector3.UP)
	for _m in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("skate_opt93_repro_feet.png"))
	print("skate_opt93_REPRO_DONE")
	quit(0)


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print("==== ", tag, " ====")
	print("PLAYER ", player.global_position, " MODE ", skate.mode if skate else -1)
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT y=", root.position.y, " yaw=", rad_to_deg(root.rotation.y))
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["hips", "foot_l", "foot_r", "head"]:
			var i := rig.find_bone(bone)
			if i < 0:
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " world=", world, " rel_y=", world.y - player.global_position.y)
	var deck := player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if deck != null:
		var wa := _world_aabb(deck)
		print("DECK top=", wa.position.y + wa.size.y, " aabb=", wa)
	if skate != null:
		print("BOARD_ORIGIN ", skate.call("get_board_visual_origin"))


func _dump_skin(player: WalkerController) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if mi == null or rig == null or mi.mesh == null or mi.skin == null:
		print("SKIN missing")
		return
	print("SKIN binds=", mi.skin.get_bind_count(), " skeleton=", mi.skeleton, " skin=", mi.skin)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var fmt: int = mi.mesh.surface_get_format(0)
	var stride := 8 if (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
	var min_y := INF
	var max_y := -INF
	var boot_min := INF
	var sample_n := mini(verts.size(), 4000)
	var step := maxi(int(verts.size() / sample_n), 1)
	for i in range(0, verts.size(), step):
		var p := _skin_point(mi, rig, verts[i], bones, weights, i, stride)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
		if verts[i].y < 0.18:
			boot_min = minf(boot_min, p.y)
	print("SKINNED y=", min_y, "..", max_y, " rest_low_skinned_min=", boot_min, " verts=", verts.size())


func _skin_point(mi: MeshInstance3D, rig: Skeleton3D, v: Vector3, bones, weights, i: int, stride: int) -> Vector3:
	if bones == null or weights == null:
		return mi.global_transform * v
	var acc := Vector3.ZERO
	var wsum := 0.0
	for k in stride:
		var idx := i * stride + k
		if idx >= bones.size() or idx >= weights.size():
			break
		var w := float(weights[idx])
		if w <= 0.0001:
			continue
		var bind_i := int(bones[idx])
		if bind_i < 0 or bind_i >= mi.skin.get_bind_count():
			continue
		var bone_i := mi.skin.get_bind_bone(bind_i)
		if bone_i < 0:
			var bname := String(mi.skin.get_bind_name(bind_i))
			bone_i = rig.find_bone(bname)
		if bone_i < 0:
			continue
		var pose := rig.get_bone_global_pose(bone_i) * mi.skin.get_bind_pose(bind_i)
		acc += (pose * v) * w
		wsum += w
	if wsum <= 0.0001:
		return mi.global_transform * v
	return rig.global_transform * (acc / wsum)


func _world_aabb(mi: MeshInstance3D) -> AABB:
	var local := mi.get_aabb()
	var xf := mi.global_transform
	var out := AABB(xf * local.get_endpoint(0), Vector3.ZERO)
	for i in 8:
		out = out.expand(xf * local.get_endpoint(i))
	return out
