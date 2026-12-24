extends SceneTree
## Live diagnostic: walk silhouette vs skate robe, bones, assets, zones.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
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
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(false)
	player.velocity = Vector3.ZERO
	for _w in range(16):
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.55, 0.85, 2.15), player.global_position + Vector3(0.0, 0.85, 0.0))
	await _save("skate_opt37_diag_walk")
	_dump_char(player, "WALK")

	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.85, 0.72, 2.05), player.global_position + Vector3(0.04, 0.28, 0.0))
	await _save("skate_opt37_diag_skate")
	_dump_char(player, "SKATE")

	var model := player.find_child("winter_performer", true, false)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _k in range(10):
		await physics_frame
		await process_frame
	await _save("skate_opt37_diag_clear0")
	_dump_char(player, "CLEAR0")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	for _m in range(12):
		await physics_frame
		await process_frame
	await _save("skate_opt37_diag_skip")
	_dump_char(player, "SKIP")

	print("BOARD ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	print("PIGEON_GLB ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))
	if flock != null and flock.get("multimesh") != null:
		var mm: MultiMesh = flock.get("multimesh")
		print("FLOCK_MESH ", mm.mesh, " SURF ", mm.mesh.get_surface_count() if mm.mesh else 0)
		if mm.mesh != null:
			print("FLOCK_AABB ", mm.mesh.get_aabb(), " MAT ", mm.mesh.surface_get_material(0))
	print("SNOW ice ", IceSurfaceQuery.snow_mask_at(5.0, -76.0), " shore ", IceSurfaceQuery.snow_mask_at(8.55, -18.9), " split ", IceSurfaceQuery.snow_mask_at(8.15, -20.6))
	print("OPT37_DIAG_DONE")
	quit(0)


func _dump_char(player: WalkerController, tag: String) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false, " TREE ", player.motion.tree.active if player.motion and player.motion.tree else -1)
	if mi != null and mi.mesh != null:
		print(tag, " AABB ", mi.get_aabb(), " VIS ", mi.visible, " SKIN ", mi.skin != null)
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))
	if skel != null:
		var names := ["hips", "head", "foot_l", "hem_l", "train", "ribbon_l", "silk_l", "locks"]
		for bone_name in names:
			var i := skel.find_bone(bone_name)
			if i < 0:
				print(tag, " BONE_MISS ", bone_name)
				continue
			var pose := skel.get_bone_pose(i)
			var g := skel.global_transform * skel.get_bone_global_pose(i).origin
			print(tag, " ", bone_name, " pose_o=", pose.origin, " scale=", pose.basis.get_scale(), " world_y=", g.y - player.global_position.y)
		var exploded := 0
		for i in skel.get_bone_count():
			var sc := skel.get_bone_pose(i).basis.get_scale()
			if sc.x < 0.2 or sc.x > 3.0 or sc.y < 0.2 or sc.y > 3.0:
				exploded += 1
				print(tag, " BAD_SCALE ", skel.get_bone_name(i), " ", sc)
		print(tag, " BAD_SCALE_COUNT ", exploded)


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	var qa := current_scene.get_node_or_null("SkateQaCam") as Camera3D if current_scene != null else null
	for _i in range(8):
		if qa != null:
			qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
