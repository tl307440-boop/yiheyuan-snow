extends SceneTree
## Isolate skating robe shred: Idle bones, Mixamo bones, shader clear, root yaw.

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
	for _i in range(28):
		await process_frame
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame

	var cam := Camera3D.new()
	cam.fov = 36.0
	main.add_child(cam)
	cam.current = true
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("BONES ", rig.get_bone_count() if rig else -1)
	if rig != null:
		for i in rig.get_bone_count():
			print("  ", i, " ", rig.get_bone_name(i), " parent=", rig.get_bone_parent(i))
	_dump_weights(mesh)

	await _shot(cam, player, out_dir, "skate_opt88_iso_live")

	player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 0.0)
	await _settle(player, skate)
	await _shot(cam, player, out_dir, "skate_opt88_iso_skip_clear0")

	player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 1.0)
	await _settle(player, skate)
	await _shot(cam, player, out_dir, "skate_opt88_iso_skip_clear1")

	player.motion.debug_skip_skate_bones = false
	player._character_model.set_meta("debug_lock_clear", 0.0)
	await _settle(player, skate)
	await _shot(cam, player, out_dir, "skate_opt88_iso_bones_clear0")

	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	if root_n != null:
		print("ROOT yaw=", rad_to_deg(root_n.rotation.y), " y=", root_n.position.y)
		root_n.rotation.y = 0.0
		root_n.position.y = 0.0
	player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 0.0)
	await _settle(player, skate)
	if root_n != null:
		root_n.rotation.y = 0.0
		root_n.position.y = 0.0
	await _shot(cam, player, out_dir, "skate_opt88_iso_skip_noroot")

	print("skate_opt88_ISO_DONE")
	quit(0)


func _settle(player: WalkerController, skate: SkateStateModule) -> void:
	for _i in range(14):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame


func _shot(cam: Camera3D, player: Node3D, out_dir: String, shot: String) -> void:
	var origin := player.global_position
	cam.global_position = origin + Vector3(-2.15, 1.18, -2.25)
	cam.look_at(origin + Vector3(0.0, 0.55, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _dump_weights(mesh: MeshInstance3D) -> void:
	if mesh == null or mesh.mesh == null:
		return
	var arrays: Array = mesh.mesh.surface_get_arrays(0)
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	print("HAS_BONES ", bones != null, " HAS_WEIGHTS ", weights != null, " CUSTOM0 ", arrays[Mesh.ARRAY_CUSTOM0] != null)
	if bones == null or weights == null:
		return
	print("BONE_ARR ", bones.size(), " WEIGHT_ARR ", weights.size(), " VERTS ", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
