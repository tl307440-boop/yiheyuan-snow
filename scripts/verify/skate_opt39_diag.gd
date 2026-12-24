extends SceneTree
## Isolate robe shred: walk vs skate, skip bones, shader clear, skin weights.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("D:/godot/颐和园/screenshots/realism")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(18):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	player.set_third_person(true)
	player.set_movement_enabled(false)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	_dump_mesh(mi, skel)
	_dump_assets(player, main)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	await _wait_frames(12)
	await _shot(player, "skate_opt39_walk")

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame
	_dump_pose(player, "SKATE_FULL")
	await _shot(player, "skate_opt39_skate_full")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	player.get_node("CharacterRoot") if player.has_node("CharacterRoot") else null
	var model := player.find_child("WinterWalker", true, false)
	if model != null:
		var host := model.get_parent()
		while host != null and not host.has_meta("skate_clear") and host.get_parent() != null:
			host = host.get_parent()
	# Force shader clear off while bones stay skipped.
	_lock_clear(player, 0.0)
	await _wait_frames(10)
	_dump_pose(player, "SKATE_SKIP_CLEAR0")
	await _shot(player, "skate_opt39_skip_clear0")

	_lock_clear(player, 1.0)
	await _wait_frames(10)
	await _shot(player, "skate_opt39_skip_clear1")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
		player.motion.debug_identity_retarget = true
	_lock_clear(player, 0.0)
	await _wait_frames(12)
	_dump_pose(player, "SKATE_IDENTITY_CLEAR0")
	await _shot(player, "skate_opt39_identity_clear0")

	print("OPT39_DIAG_DONE")
	quit(0)


func _dump_assets(player: Node, main: Node) -> void:
	print("BOARD_GLB_NODE ", player.find_child("StreetSkateboard", true, false) != null)
	print("FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_AABB ", flock.multimesh.mesh.get_aabb(), " SURF ", flock.multimesh.mesh.get_surface_count())
		var mat := flock.multimesh.mesh.surface_get_material(0)
		print("PIGEON_MAT ", mat.get_class() if mat else "null")


func _dump_mesh(mi: MeshInstance3D, skel: Skeleton3D) -> void:
	if mi == null or mi.mesh == null:
		print("MESH missing")
		return
	print("MESH_SURFACES ", mi.mesh.get_surface_count(), " AABB ", mi.mesh.get_aabb())
	if skel != null:
		print("BONE_COUNT ", skel.get_bone_count())
		for i in skel.get_bone_count():
			print("BONE_NAME ", i, " ", skel.get_bone_name(i), " parent ", skel.get_bone_parent(i))
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	print("VERT_COUNT ", verts.size(), " BONES ", bones.size() if bones else 0, " WEIGHTS ", weights.size() if weights else 0)
	if bones == null or weights == null or verts.is_empty():
		return
	var stride := 8 if bones.size() >= verts.size() * 8 else 4
	print("WEIGHT_STRIDE ", stride)
	var cloth_bones := {}
	var low_hist := {}
	var n := verts.size()
	var step := maxi(1, n / 400)
	var sampled := 0
	for vi in range(0, n, step):
		sampled += 1
		var y: float = verts[vi].y
		var base := vi * stride
		for k in stride:
			var w: float = float(weights[base + k])
			if w < 0.08:
				continue
			var bi := int(bones[base + k])
			var bname := skel.get_bone_name(bi) if skel != null and bi >= 0 and bi < skel.get_bone_count() else str(bi)
			if y < 0.55:
				low_hist[bname] = float(low_hist.get(bname, 0.0)) + w
			cloth_bones[bname] = float(cloth_bones.get(bname, 0.0)) + w
	print("SAMPLED ", sampled)
	var keys: Array = cloth_bones.keys()
	keys.sort_custom(func(a, b): return float(cloth_bones[a]) > float(cloth_bones[b]))
	for key in keys:
		print("WEIGHT_ALL ", key, " ", cloth_bones[key])
	var low_keys: Array = low_hist.keys()
	low_keys.sort_custom(func(a, b): return float(low_hist[a]) > float(low_hist[b]))
	for key in low_keys:
		print("WEIGHT_LOW ", key, " ", low_hist[key])


func _dump_pose(player: Node, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	print(tag, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "")
	for bone in ["hips", "thigh_l", "shin_l", "foot_l", "thigh_r", "hem_l", "train", "silk_l", "ribbon_l"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			var p := skel.get_bone_global_pose(i)
			print(tag, " ", bone, " o=", p.origin, " q=", p.basis.get_rotation_quaternion())


func _lock_clear(player: Node, value: float) -> void:
	var model := player.get("_character_model") as Node
	if model != null:
		model.set_meta("debug_lock_clear", value)
	var stack: Array[Node] = [player]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var mat := mi.get_surface_override_material(s)
					if mat is ShaderMaterial:
						(mat as ShaderMaterial).set_shader_parameter("skate_clear", value)
		for c in n.get_children():
			stack.append(c)


func _shot(player: Node3D, tag: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 42.0
	current_scene.add_child(cam)
	cam.global_position = player.global_position + Vector3(1.85, 0.72, 1.55)
	cam.look_at(player.global_position + Vector3(0.02, 0.28, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/%s.png" % tag)
	print("SHOT ", tag)
	cam.queue_free()


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
		await physics_frame
