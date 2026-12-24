extends SceneTree
## Isolate why skating shreds the robe: idle vs skate, CUSTOM0, CharacterRoot, birds.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _hold := ""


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
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var qa := Camera3D.new()
	qa.fov = 36.0
	main.add_child(qa)

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(false)
	_hold = "idle"
	for _w in range(20):
		await physics_frame
		await process_frame
	_dump_all("IDLE")
	await _shot(qa, Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt85_idle")

	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		print("ON_ICE ", _skate.on_ice, " SNOW ", _skate.snow_mask)
		_skate.try_mount()
	_hold = "glide"
	for _j in range(30):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_all("GLIDE")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt85_glide")

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)
	for _a in range(18):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_all("SKIP_CLEAR0")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt85_skip_clear0")

	# Keep skate pose but restore CharacterRoot like walking.
	var char_root := _player.get_node_or_null("CharacterRoot") as Node3D
	if char_root != null:
		char_root.position = Vector3.ZERO
		char_root.rotation = Vector3.ZERO
	for _b in range(12):
		_apply_hold()
		if char_root != null:
			char_root.position = Vector3.ZERO
			char_root.rotation = Vector3.ZERO
		await physics_frame
		await process_frame
	_dump_all("SKIP_ROOT0")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt85_skip_root0")

	_dump_pigeon(main)
	print("OPT85_DIAG_DONE")
	quit(0)


func _apply_hold() -> void:
	if _player == null:
		return
	if _hold == "glide":
		if _skate != null and _skate.owns_movement():
			_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
		_player.velocity.x = 0.0
		_player.velocity.z = -0.4


func _shot(qa: Camera3D, offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	qa.global_position = origin + offset
	qa.look_at(origin + look_off, Vector3.UP)
	qa.current = true
	for _i in range(8):
		_apply_hold()
		await physics_frame
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _dump_all(tag: String) -> void:
	var mi := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	var char_root := _player.get_node_or_null("CharacterRoot") as Node3D
	print(tag, " ROOT ", char_root.position if char_root else Vector3.INF, " ROT ", char_root.rotation if char_root else Vector3.INF)
	print(tag, " MODEL ", _player._character_model.position if _player._character_model else Vector3.INF, " SCALE ", _player._character_model.scale if _player._character_model else Vector3.INF)
	print(tag, " CLEAR ", _player._character_model.get_meta("skate_clear", -1.0) if _player._character_model else -1.0)
	print(tag, " SKIP ", _player.motion.debug_skip_skate_bones if _player.motion else false)
	if mi == null or mi.mesh == null:
		print(tag, " MESH_MISS")
		return
	print(tag, " SURF ", mi.mesh.get_surface_count(), " AABB ", mi.get_aabb(), " MESH_AABB ", mi.mesh.get_aabb())
	print(tag, " VIS ", mi.visible, " SKIN ", mi.skin != null, " SKEL ", mi.skeleton)
	var fmt: int = mi.mesh.surface_get_format(0)
	print(tag, " CUSTOM0 ", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, " BONES ", (fmt & Mesh.ARRAY_FORMAT_BONES) != 0, " WEIGHTS ", (fmt & Mesh.ARRAY_FORMAT_WEIGHTS) != 0)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	print(tag, " VERTS ", verts.size())
	if arrays[Mesh.ARRAY_CUSTOM0] != null:
		var custom = arrays[Mesh.ARRAY_CUSTOM0]
		print(tag, " CUSTOM_TYPE ", typeof(custom), " SIZE ", custom.size() if custom != null else -1)
		if custom is PackedFloat32Array and custom.size() >= 6:
			print(tag, " C0_0 ", custom[0], ",", custom[1], ",", custom[2], " C0_1 ", custom[3], ",", custom[4], ",", custom[5])
			print(tag, " V0 ", verts[0], " V1 ", verts[1] if verts.size() > 1 else Vector3.ZERO)
	var mat := mi.get_surface_override_material(0)
	if mat is ShaderMaterial:
		print(tag, " SHADER_CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " REST ", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"))
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print(tag, " SKEL_MISS")
		return
	print(tag, " CLIP ", _player.motion._mixamo_clip if _player.motion else "", " SRC ", _player.motion._src_ready if _player.motion else false)
	for bone in ["hips", "spine", "chest", "head", "thigh_l", "shin_l", "foot_l", "foot_r", "hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "locks", "silk_l"]:
		var i := skel.find_bone(bone)
		if i < 0:
			print(tag, " MISS ", bone)
			continue
		var world := skel.global_transform * skel.get_bone_global_pose(i).origin
		var pose_r := skel.get_bone_pose_rotation(i)
		print(tag, " ", bone, " REL ", world - _player.global_position, " Q ", pose_r)


func _dump_pigeon(main: Node) -> void:
	print("PIGEON_GLB ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))
	if ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"):
		var packed := load("res://assets/models/creatures/city_pigeon.glb") as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_dump_mesh_tree(inst, "PIGEON")
			inst.free()
	print("BOARD_GLB ", ResourceLoader.exists("res://assets/models/props/street_skateboard.glb"))
	print("BOARD_NODE ", main.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", main.find_child("FallbackDeck", true, false) != null)


func _dump_mesh_tree(node: Node, tag: String) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		print(tag, " MESH ", mi.name, " AABB ", mi.mesh.get_aabb() if mi.mesh else AABB(), " SURF ", mi.mesh.get_surface_count() if mi.mesh else 0)
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var arrays: Array = mi.mesh.surface_get_arrays(0)
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			if not uvs.is_empty():
				var umin := uvs[0]
				var umax := uvs[0]
				for uv in uvs:
					umin = Vector2(minf(umin.x, uv.x), minf(umin.y, uv.y))
					umax = Vector2(maxf(umax.x, uv.x), maxf(umax.y, uv.y))
				print(tag, " UV ", umin, " -> ", umax, " N ", uvs.size())
		var mat := mi.get_active_material(0)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			print(tag, " MAT albedo ", bm.albedo_texture.resource_path if bm.albedo_texture else "none", " nor ", bm.normal_texture.resource_path if bm.normal_texture else "none")
	for child in node.get_children():
		_dump_mesh_tree(child, tag)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
