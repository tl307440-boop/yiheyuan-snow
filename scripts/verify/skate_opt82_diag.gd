extends SceneTree
## Live facts for skate/robe/Mixamo/grind/zones before opt82.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule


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
	_hide_ui(main)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null:
		flock.set("capture_frozen", true)
		var mesh := flock.multimesh.mesh if flock.multimesh != null else null
		print("PIGEON_MESH ", mesh, " VERTS ", _vert_count(mesh), " FALLBACK ", mesh != null and mesh.get_aabb().size.length() < 0.35)

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(true)

	var qa := Camera3D.new()
	qa.fov = 36.0
	main.add_child(qa)
	await _shot_player(qa, Vector3(1.55, 0.95, 1.85), Vector3(0.0, 0.92, 0.0), "skate_opt82_pre_walk")

	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	for _j in range(36):
		_hold_glide()
		await physics_frame
		await process_frame
		_hold_glide()

	print("BOARD_GLB ", _player.find_child("StreetSkateboard", true, false) != null)
	print("FALLBACK ", _player.find_child("FallbackDeck", true, false) != null)
	print("CLIP ", _player.motion._mixamo_clip if _player.motion else "", " SRC ", _player.motion._src_ready if _player.motion else false)
	print("SNOW_ICE ", IceSurfaceQuery.snow_mask_at(5.0, -74.2), " SNOW_SHORE ", IceSurfaceQuery.snow_mask_at(8.6, -69.4))
	_dump_cloth()
	_dump_feet()
	await _shot_player(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.62, 0.0), "skate_opt82_pre_glide")
	await _shot_player(qa, Vector3(-0.72, 0.42, -0.86), Vector3(0.02, 0.16, 0.0), "skate_opt82_pre_feet")
	await _shot_player(qa, Vector3(0.10, 2.15, 0.22), Vector3(0.04, 0.12, 0.02), "skate_opt82_pre_lookdown")
	if _player.get_camera() != null:
		_player.get_camera().current = true
	await _save("skate_opt82_pre_game")
	qa.current = true

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)
	for _k in range(12):
		_hold_glide()
		await physics_frame
		await process_frame
		_hold_glide()
	_dump_cloth()
	await _shot_player(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.62, 0.0), "skate_opt82_pre_skip_clear0")

	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 1.0)
	for _m in range(12):
		_hold_glide()
		await physics_frame
		await process_frame
		_hold_glide()
	await _shot_player(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.62, 0.0), "skate_opt82_pre_skip_clear1")

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = false
	if _player._character_model != null:
		_player._character_model.remove_meta("debug_lock_clear")

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	for _f in range(14):
		_hold_kick()
		await physics_frame
		await process_frame
		_hold_kick()
	print("KICK CLIP ", _player.motion._mixamo_clip if _player.motion else "")
	_dump_feet()
	await _shot_player(qa, Vector3(-2.15, 0.95, -2.15), Vector3(0.02, 0.38, 0.0), "skate_opt82_pre_kick")

	print("OPT82_PRE_DONE")
	quit(0)


func _hold_glide() -> void:
	if _skate != null and _skate.owns_movement():
		_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity.x = 0.0
	_player.velocity.z = -0.4


func _hold_kick() -> void:
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	_player.global_position = Vector3(5.0, -0.58, -74.2)
	_player.velocity = Vector3.ZERO


func _shot_player(qa: Camera3D, offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	qa.global_position = origin + offset
	qa.look_at(origin + look_off, Vector3.UP)
	qa.current = true
	for _i in range(10):
		if shot.contains("walk"):
			pass
		elif shot.contains("kick"):
			_hold_kick()
		else:
			_hold_glide()
		await physics_frame
		await process_frame
	await _save(shot)


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _dump_cloth() -> void:
	var mi := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	var root_n := _player.get_node_or_null("CharacterRoot") as Node3D
	print("ROOT_Y ", root_n.position.y if root_n else -1, " ROOT_YAW ", root_n.rotation.y if root_n else -1)
	if mi == null or mi.mesh == null:
		print("NO_MESH")
		return
	var mat := mi.get_active_material(0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		print("CLEAR ", sm.get_shader_parameter("skate_clear"), " READY ", sm.get_shader_parameter("skate_rest_ready"))
		print("ORIGIN ", sm.get_shader_parameter("skate_origin"), " FOOT_L ", sm.get_shader_parameter("skate_foot_l"))
	var fmt: int = mi.mesh.surface_get_format(0)
	print("CUSTOM0 ", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, " VERTS ", _vert_count(mi.mesh))
	if (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0:
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var custom = arrays[Mesh.ARRAY_CUSTOM0]
		if custom is PackedFloat32Array:
			var pf: PackedFloat32Array = custom
			var min_y := 999.0
			var max_y := -999.0
			var i := 1
			while i < pf.size():
				min_y = minf(min_y, pf[i])
				max_y = maxf(max_y, pf[i])
				i += 3
			print("CUSTOM0_Y ", min_y, " .. ", max_y, " N ", pf.size() / 3)
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for bone in ["hem_l", "hem_r", "train", "ribbon_l", "silk_l", "hips", "thigh_l"]:
			var bi := skel.find_bone(bone)
			if bi < 0:
				continue
			print("BONE ", bone, " ROT ", skel.get_bone_pose_rotation(bi), " POS ", skel.get_bone_pose_position(bi))


func _dump_feet() -> void:
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	var board := _player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if board == null:
		board = _player.find_child("StreetSkateboard", true, false) as MeshInstance3D
	if board != null and board.mesh != null:
		var box: AABB = board.global_transform * board.mesh.get_aabb()
		print("DECK_AABB ", box, " TOP ", box.position.y + box.size.y)
	if skel == null:
		return
	for bone in ["foot_l", "foot_r", "hips", "head"]:
		var i := skel.find_bone(bone)
		if i < 0:
			continue
		var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(i).origin
		print(bone, " REL ", world - _player.global_position, " MESH ", mi.to_local(world) if mi else Vector3.ZERO)


func _vert_count(mesh: Mesh) -> int:
	if mesh == null or mesh.get_surface_count() < 1:
		return 0
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return verts.size()


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
