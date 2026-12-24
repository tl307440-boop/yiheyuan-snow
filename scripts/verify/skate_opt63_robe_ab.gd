extends SceneTree
## A/B robe: original weights vs rebound, idle vs Mixamo, to isolate shred.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(30):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame

	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	_dump_weights("WALK", walk)
	_dump_weights("SKATE", skate_mi)

	var qa := Camera3D.new()
	qa.fov = 40.0
	main.add_child(qa)
	qa.global_position = player.global_position + Vector3(2.15, 0.92, 2.25)
	qa.look_at(player.global_position + Vector3(0.02, 0.28, 0.0), Vector3.UP)
	qa.current = true

	# A: rebound skate mesh, current pipeline
	await _shot(qa, out_dir, "skate_opt63_ab_rebind")

	# B: show original walk mesh while skating, Mixamo still on
	if walk != null:
		walk.visible = true
	if skate_mi != null:
		skate_mi.visible = false
	await _shot(qa, out_dir, "skate_opt63_ab_origmesh")

	# C: rebound mesh, skip skate bones so Idle remains
	if walk != null:
		walk.visible = false
	if skate_mi != null:
		skate_mi.visible = true
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _k in range(8):
		await process_frame
	await _shot(qa, out_dir, "skate_opt63_ab_idle_rebind")

	print("ROBE_AB_DONE")
	quit(0)


func _dump_weights(tag: String, mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null or mi.skin == null:
		print(tag, " MISSING")
		return
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := 4 if bones.size() == verts.size() * 4 else 8
	var hist := {}
	var cloth := 0
	var mixed := 0
	for i in verts.size():
		var p: Vector3 = verts[i]
		if p.y > 1.05 or p.y < 0.16:
			continue
		cloth += 1
		var used := 0
		var best_b := 0
		var best_w := -1.0
		for k in stride:
			var w := weights[i * stride + k]
			if w > 0.02:
				used += 1
			if w > best_w:
				best_w = w
				best_b = bones[i * stride + k]
		if used > 1:
			mixed += 1
		var bn := str(best_b)
		if best_b >= 0 and best_b < mi.skin.get_bind_count():
			bn = String(mi.skin.get_bind_name(best_b))
		hist[bn] = int(hist.get(bn, 0)) + 1
	print(tag, " cloth=", cloth, " mixed=", mixed, " hist=", hist, " binds=", mi.skin.get_bind_count())


func _shot(cam: Camera3D, out_dir: String, name: String) -> void:
	cam.current = true
	for _i in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s.png" % name))
	print("CAPTURED ", name)
