extends SceneTree
## Isolate robe shred, Mixamo bones, grind contact.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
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
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 38.0
	main.add_child(qa)

	_dump_mesh(player)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(16):
		await physics_frame
		await process_frame
	_dump_bones(player, "WALK")
	await _cam_look_player(qa, player, Vector3(-1.55, 1.05, -1.72), Vector3(0.0, 0.86, 0.0))
	await _save("skate_opt71_walk")

	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	_dump_state(player, skate, "GLIDE_FULL")
	_dump_bones(player, "GLIDE_FULL")
	await _cam_look_player(qa, player, Vector3(-1.48, 0.72, -1.86), Vector3(0.0, 0.42, 0.0))
	await _save("skate_opt71_glide_full")
	await _cam_look_player(qa, player, Vector3(0.38, 1.22, 0.52), Vector3(0.04, 0.14, 0.02))
	await _save("skate_opt71_glide_lookdown")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _a in range(18):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	_dump_state(player, skate, "SKIP_CLEAR0")
	_dump_bones(player, "SKIP_CLEAR0")
	await _cam_look_player(qa, player, Vector3(-1.48, 0.72, -1.86), Vector3(0.0, 0.42, 0.0))
	await _save("skate_opt71_skip_clear0")

	player._character_model.set_meta("debug_lock_clear", 1.0)
	for _b in range(18):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	_dump_state(player, skate, "SKIP_CLEAR1")
	await _cam_look_player(qa, player, Vector3(-1.48, 0.72, -1.86), Vector3(0.0, 0.42, 0.0))
	await _save("skate_opt71_skip_clear1")

	player._character_model.remove_meta("debug_lock_clear")
	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
		player.motion.debug_identity_retarget = true
	for _c in range(18):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	_dump_state(player, skate, "IDENTITY")
	_dump_bones(player, "IDENTITY")
	await _cam_look_player(qa, player, Vector3(-1.48, 0.72, -1.86), Vector3(0.0, 0.42, 0.0))
	await _save("skate_opt71_identity")

	if player.motion != null:
		player.motion.debug_identity_retarget = false
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _d in range(18):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	_dump_state(player, skate, "BONES_CLEAR0")
	_dump_bones(player, "BONES_CLEAR0")
	await _cam_look_player(qa, player, Vector3(-1.48, 0.72, -1.86), Vector3(0.0, 0.42, 0.0))
	await _save("skate_opt71_bones_clear0")
	player._character_model.remove_meta("debug_lock_clear")

	if skate != null and skate.owns_movement():
		skate.dismount(true)
	player.global_position = Vector3(9.52, -0.606, -30.4)
	player.velocity = Vector3(0.0, 0.0, -3.4)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		if not skate.owns_movement():
			skate.try_mount()
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		skate.mode = SkateStateModule.Mode.GRIND
	for _g in range(20):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, skate.call("get_grind_ride_y"), -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	_dump_state(player, skate, "GRIND")
	_dump_grind(player, skate)
	await _cam_look(qa, Vector3(8.28, -0.38, -29.72), Vector3(9.52, -0.58, -30.40))
	await _save("skate_opt71_grind_close")
	print("skate_opt71_DIAG_DONE")
	quit(0)


func _hold_glide(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = -0.4


func _dump_mesh(player: WalkerController) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		print("MESH missing")
		return
	print("MESH surfaces=", mi.mesh.get_surface_count(), " scale=", mi.global_transform.basis.get_scale())
	var has_c0 := false
	var ymin := 99.0
	var ymax := -99.0
	var c0min := 99.0
	var c0max := -99.0
	for s in mi.mesh.get_surface_count():
		var arrays: Array = mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var custom = arrays[Mesh.ARRAY_CUSTOM0]
		if custom != null and custom.size() > 0:
			has_c0 = true
			for i in range(0, custom.size(), 3):
				c0min = minf(c0min, float(custom[i + 1]))
				c0max = maxf(c0max, float(custom[i + 1]))
		for v in verts:
			ymin = minf(ymin, v.y)
			ymax = maxf(ymax, v.y)
		var mat := mi.get_surface_override_material(s)
		if mat is ShaderMaterial:
			print("MESH mat rest_ready=", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"), " clear=", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	print("MESH y=", ymin, "..", ymax, " CUSTOM0=", has_c0, " c0y=", c0min, "..", c0max)


func _dump_bones(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print(tag, " NO_SKEL")
		return
	for bone in ["hips", "head", "foot_l", "foot_r", "hand_l", "hand_r", "hem_l", "train"]:
		var i := skel.find_bone(bone)
		if i < 0:
			print(tag, " BONE missing ", bone)
			continue
		var p := skel.global_transform * skel.get_bone_global_pose(i).origin
		print(tag, " BONE ", bone, " ", p, " local=", skel.get_bone_global_pose(i).origin)


func _dump_state(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print(tag, " MODE ", skate.mode if skate else -1, " POS ", player.global_position)
	if player.motion != null:
		print(tag, " CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"), " SKIP ", player.motion.debug_skip_skate_bones, " ID ", player.motion.debug_identity_retarget)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print(tag, " CLEAR ", sm.get_shader_parameter("skate_clear"), " REST ", sm.get_shader_parameter("skate_rest_ready"), " ORIGIN ", sm.get_shader_parameter("skate_origin"))
	print(tag, " BOARD ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)


func _dump_grind(player: WalkerController, skate: SkateStateModule) -> void:
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var wheel_bottom := 99.0
	if board != null:
		print("GRIND BOARD ", board.global_position, " PLAYER ", player.global_position)
		var stack: Array = [board]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				var mesh_mi := n as MeshInstance3D
				var aabb := mesh_mi.global_transform * mesh_mi.get_aabb()
				var nm := String(mesh_mi.name).to_lower()
				if nm.contains("wheel") and not nm.contains("fittings"):
					wheel_bottom = minf(wheel_bottom, aabb.position.y)
					print("GRIND WHEEL ", mesh_mi.name, " y=", aabb.position.y, "..", aabb.position.y + aabb.size.y)
			for c in n.get_children():
				stack.append(c)
	print("GRIND WHEEL_BOTTOM ", wheel_bottom)
	var east := current_scene.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		var coping := east.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			var aabb := coping.global_transform * coping.mesh.get_aabb()
			print("GRIND COPING TOP ", aabb.position.y + aabb.size.y, " AABB ", aabb)
		print("GRIND META TOP ", east.get_meta("grind_top_y") if east.has_meta("grind_top_y") else "none")
	if skate != null:
		print("GRIND RIDE ", skate.call("get_grind_ride_y"), " TOP ", skate.get("_grind_top"))


func _cam_look_player(cam: Camera3D, player: Node3D, offset: Vector3, look: Vector3) -> void:
	await _cam_look(cam, player.global_position + offset, player.global_position + look)


func _cam_look(cam: Camera3D, from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true
	for _i in range(8):
		await process_frame


func _save(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		print("SAVE_FAIL ", shot_name)
		return
	var path := _out_dir.path_join(shot_name + ".png")
	img.save_png(path)
	print("SAVED ", path, " ", img.get_width(), "x", img.get_height())
