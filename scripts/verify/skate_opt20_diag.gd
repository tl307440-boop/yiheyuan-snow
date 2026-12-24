extends SceneTree
## Isolate performer mesh vs texture vs skate pose. Windowed Forward+ capture.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("D:/godot/颐和园/screenshots/realism")
	_dump_glb("PERFORMER", "res://assets/models/characters/winter_performer.glb")
	_dump_glb("WALKER", "res://assets/models/characters/winter_walker.glb")
	_dump_glb("MIXAMO", "res://assets/animations/mixamo/skate_idle.glb")
	_dump_glb("KICK", "res://assets/animations/mixamo/skate_kickflip.glb")

	var world := Node3D.new()
	world.name = "DiagWorld"
	root.add_child(world)
	var env := WorldEnvironment.new()
	var we := Environment.new()
	we.background_mode = Environment.BG_COLOR
	we.background_color = Color(0.42, 0.46, 0.50)
	we.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.ambient_light_color = Color(0.72, 0.76, 0.80)
	we.ambient_light_energy = 0.85
	env.environment = we
	world.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	light.light_energy = 1.15
	world.add_child(light)
	var cam := Camera3D.new()
	cam.fov = 36.0
	world.add_child(cam)
	cam.current = true

	await _shot_model(world, cam, "res://assets/models/characters/winter_performer.glb", "skate_opt20_performer_orig", false)
	await _shot_model(world, cam, "res://assets/models/characters/winter_performer.glb", "skate_opt20_performer_solid", true)
	await _shot_model(world, cam, "res://assets/models/characters/winter_walker.glb", "skate_opt20_walker_orig", false)
	await _shot_model(world, cam, "res://assets/models/characters/winter_walker.glb", "skate_opt20_walker_solid", true)

	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	world.queue_free()
	for _i in range(14):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(0.4, 0.08, -8.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(12):
		await physics_frame
		await process_frame
	var qa := Camera3D.new()
	qa.fov = 34.0
	main.add_child(qa)
	var p := player.global_position
	await _cam_look(qa, p + Vector3(1.55, 1.15, 1.85), p + Vector3(0.0, 0.95, 0.0))
	await _save("skate_opt20_walk_close")
	_dump_runtime(player, "WALK")

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	for _j in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _s in range(22):
		await physics_frame
		await process_frame
	p = player.global_position
	await _cam_look(qa, p + Vector3(1.45, 0.72, 1.75), p + Vector3(0.0, 0.42, 0.0))
	await _save("skate_opt20_skate_close")
	_dump_runtime(player, "SKATE")

	var model := player.find_child("winter_performer", true, false) as Node3D
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	_solid_rider(player, true)
	for _k in range(10):
		await physics_frame
		await process_frame
	await _save("skate_opt20_skate_solid")
	_solid_rider(player, false)

	print("SKATE_OPT20_DIAG_DONE")
	quit(0)


func _dump_glb(tag: String, path: String) -> void:
	print("==== ", tag, " ", path)
	var packed := load(path) as PackedScene
	if packed == null:
		print(tag, " NULL")
		return
	var inst := packed.instantiate()
	_print_tree(inst, 0)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	if mi != null and mi.mesh != null:
		var aabb := mi.get_aabb()
		print(tag, "_MESH_AABB ", aabb, " verts=", _vert_count(mi.mesh), " surfaces=", mi.mesh.get_surface_count())
		var mat := mi.get_active_material(0)
		print(tag, "_MAT ", mat)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			print(tag, "_ALBEDO ", bm.albedo_texture, " nor=", bm.normal_texture, " transp=", bm.transparency, " cull=", bm.cull_mode)
	inst.free()


func _shot_model(world: Node3D, cam: Camera3D, path: String, tag: String, solid: bool) -> void:
	var packed := load(path) as PackedScene
	var inst := packed.instantiate() as Node3D
	world.add_child(inst)
	var aabb := _aabb(inst)
	print(tag, "_WORLD_AABB ", aabb)
	if solid:
		_paint_solid(inst)
	var center := aabb.position + aabb.size * 0.5
	if aabb.size.y > 0.05 and absf(aabb.size.y - 1.75) > 0.25:
		var s := 1.75 / maxf(aabb.size.y, 0.05)
		inst.scale = Vector3.ONE * s
		aabb = _aabb(inst)
		center = aabb.position + aabb.size * 0.5
	cam.global_position = center + Vector3(1.35, 0.35, 2.15)
	cam.look_at(center + Vector3(0.0, 0.05, 0.0), Vector3.UP)
	for _i in range(8):
		await process_frame
	await _save(tag)
	inst.queue_free()
	await process_frame


func _paint_solid(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.albedo_color = Color(0.55, 0.42, 0.62)
		mat.roughness = 0.62
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
	for c in n.get_children():
		_paint_solid(c)


func _solid_rider(player: Node, on: bool) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		return
	if on:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.42, 0.62)
		mat.roughness = 0.62
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
	else:
		mi.material_override = null


func _dump_runtime(player: Node, tag: String) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if mi != null:
		print(tag, "_MESH_AABB ", mi.global_transform * mi.get_aabb(), " vis=", mi.visible, " override=", mi.material_override)
		var mat := mi.get_active_material(0)
		print(tag, "_MAT ", mat)
		if mat is ShaderMaterial:
			print(tag, "_CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	if skel != null:
		for bone in ["hips", "spine", "head", "foot_l", "foot_r", "hem_l", "train"]:
			var i := skel.find_bone(bone)
			if i < 0:
				continue
			var gp := skel.get_bone_global_pose(i)
			print(tag, "_BONE ", bone, " origin=", gp.origin, " pose_r=", skel.get_bone_pose_rotation(i), " pose_p=", skel.get_bone_pose_position(i), " pose_s=", skel.get_bone_pose_scale(i))
	var motion: Variant = player.get("motion")
	if motion != null:
		print(tag, "_CLIP ", motion.get("_mixamo_clip"), " SRC ", motion.get("_src_ready"))


func _print_tree(n: Node, depth: int) -> void:
	var extra := ""
	if n is Skeleton3D:
		extra = " bones=%d" % (n as Skeleton3D).get_bone_count()
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		extra = " aabb=%s" % (n as MeshInstance3D).get_aabb()
	print("  ".repeat(depth), n.get_class(), " ", n.name, extra)
	for c in n.get_children():
		_print_tree(c, depth + 1)


func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n as MeshInstance3D
	for c in n.get_children():
		var found := _find_mesh(c)
		if found != null:
			return found
	return null


func _vert_count(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		n += verts.size()
	return n


func _aabb(n: Node) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array = [[n, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var world := xf * (node as MeshInstance3D).get_aabb()
			if first:
				acc = world
				first = false
			else:
				acc = acc.merge(world)
		for c in node.get_children():
			stack.append([c, xf])
	return acc


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(10):
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := "D:/godot/颐和园/screenshots/realism/%s.png" % shot
	img.save_png(path)
	print("CAPTURED ", path, " size=", img.get_width(), "x", img.get_height())
