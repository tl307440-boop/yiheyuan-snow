extends SceneTree
## Isolate robe shred: idle pose vs Mixamo skate pose, plus grind contact.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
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
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(16):
		await physics_frame
		await process_frame
	await _shot(qa, player, "skate_opt33_ab_walk")
	_dump_skin(player)

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	await _shot(qa, player, "skate_opt33_ab_skate")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
		player.motion.debug_keep_tree = true
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null and anim.has_animation("Idle"):
		anim.play("Idle")
	for _k in range(16):
		await physics_frame
		await process_frame
	await _shot(qa, player, "skate_opt33_ab_idle_on_board")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
		player.motion.debug_keep_tree = false
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for i in skel.get_bone_count():
			skel.reset_bone_pose(i)
	for _r in range(8):
		await process_frame
	await _shot(qa, player, "skate_opt33_ab_rest")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
		player.motion.debug_keep_tree = false
	print("SKATE_OPT33_AB_DONE")
	quit(0)


func _dump_skin(player: WalkerController) -> void:
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh == null or mesh.mesh == null:
		return
	var arrays := mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	print("SKIN verts=", verts.size(), " bones=", bones.size() if bones != null else 0, " weights=", weights.size() if weights != null else 0)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var skin := mesh.skin
	if skin != null:
		print("SKIN binds=", skin.get_bind_count())
		for i in mini(skin.get_bind_count(), 32):
			print("BIND ", i, " name=", skin.get_bind_name(i), " bone=", skin.get_bind_bone(i))
	if bones == null or weights == null or skel == null:
		return
	var stride := 4
	if verts.size() > 0 and bones.size() == verts.size() * 8:
		stride = 8
	var hist := {}
	var low_hem := 0
	for vi in verts.size():
		if verts[vi].y > 0.55:
			continue
		low_hem += 1
		var best_w := -1.0
		var best_b := -1
		for k in stride:
			var w := float(weights[vi * stride + k])
			if w > best_w:
				best_w = w
				best_b = int(bones[vi * stride + k])
		var bind_name := str(best_b)
		if skin != null and best_b >= 0 and best_b < skin.get_bind_count():
			bind_name = skin.get_bind_name(best_b)
			if bind_name.is_empty():
				var bi := skin.get_bind_bone(best_b)
				if bi >= 0:
					bind_name = skel.get_bone_name(bi)
		hist[bind_name] = int(hist.get(bind_name, 0)) + 1
	print("LOW_HEM verts=", low_hem, " primary=", hist)


func _shot(cam: Camera3D, player: Node3D, name: String) -> void:
	cam.global_position = player.global_position + Vector3(1.85, 0.95, 2.05)
	cam.look_at(player.global_position + Vector3(0.02, 0.55, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % name)
	img.save_png(path)
	print("CAPTURED ", path)
