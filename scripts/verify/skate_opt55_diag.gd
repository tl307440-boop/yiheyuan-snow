extends SceneTree
## Isolate remaining skate defects before opt55 fixes.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_dump_pigeons()
	_dump_board()
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.fov = 40.0
	main.add_child(qa)
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)

	_dump_character(player, "BOOT")

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(16):
		await physics_frame
		await process_frame
	await _shot(qa, player, "skate_opt55_walk", Vector3(1.85, 0.92, 1.95), Vector3(0.02, 0.82, 0.0))

	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(28):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_character(player, "GLIDE")
	await _shot(qa, player, "skate_opt55_glide", Vector3(1.85, 0.92, 1.95), Vector3(0.02, 0.42, 0.0))

	# Force original walk mesh while skating.
	var walk_mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	if walk_mi != null:
		walk_mi.visible = true
	if skate_mi != null:
		skate_mi.visible = false
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _a in range(10):
		if walk_mi != null:
			walk_mi.visible = true
		if skate_mi != null:
			skate_mi.visible = false
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_character(player, "WALKMESH_NOBONES")
	await _shot(qa, player, "skate_opt55_walkmesh_nobones", Vector3(1.85, 0.92, 1.95), Vector3(0.02, 0.42, 0.0))

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
	for _b in range(12):
		if walk_mi != null:
			walk_mi.visible = true
		if skate_mi != null:
			skate_mi.visible = false
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_character(player, "WALKMESH_BONES")
	await _shot(qa, player, "skate_opt55_walkmesh_bones", Vector3(1.85, 0.92, 1.95), Vector3(0.02, 0.42, 0.0))

	if walk_mi != null:
		walk_mi.visible = false
	if skate_mi != null:
		skate_mi.visible = true
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _c in range(12):
		if walk_mi != null:
			walk_mi.visible = false
		if skate_mi != null:
			skate_mi.visible = true
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_character(player, "SKATEMESH_NOBONES")
	await _shot(qa, player, "skate_opt55_skatemesh_nobones", Vector3(1.85, 0.92, 1.95), Vector3(0.02, 0.42, 0.0))

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
	player._character_model.remove_meta("debug_lock_clear")
	for _d in range(12):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_character(player, "SKATEMESH_BONES")
	await _shot(qa, player, "skate_opt55_skatemesh_bones", Vector3(1.85, 0.92, 1.95), Vector3(0.02, 0.42, 0.0))

	print("SKATE_OPT55_DIAG_DONE")
	quit(0)


func _dump_pigeons() -> void:
	for path in [
		"res://assets/models/creatures/city_pigeon.glb",
		"res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb",
		"res://assets/models/creatures/_candidates/city_pigeon_redownload.glb",
	]:
		if not ResourceLoader.exists(path):
			print("PIGEON_MISSING ", path)
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			print("PIGEON_LOAD_FAIL ", path)
			continue
		var inst := packed.instantiate()
		var mi := _find_mesh(inst)
		if mi == null or mi.mesh == null:
			print("PIGEON_NOMESH ", path)
			inst.free()
			continue
		var aabb := mi.mesh.get_aabb()
		var mat := mi.get_active_material(0)
		var albedo := ""
		var nrm := ""
		var verts := _vert_count(mi.mesh)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			albedo = str(bm.albedo_texture.resource_path) if bm.albedo_texture != null else "none"
			if bm.albedo_texture != null:
				albedo += " %sx%s" % [bm.albedo_texture.get_width(), bm.albedo_texture.get_height()]
			nrm = str(bm.normal_texture.resource_path) if bm.normal_texture != null else "none"
			print("PIGEON ", path, " AABB ", aabb.size, " SURF ", mi.mesh.get_surface_count(), " VERTS ", verts, " ALBEDO ", albedo, " NRM ", nrm, " METAL ", bm.metallic, " ROUGH ", bm.roughness, " NODE ", mi.name)
		else:
			print("PIGEON ", path, " AABB ", aabb.size, " VERTS ", verts, " MAT ", mat, " NODE ", mi.name)
		_dump_uv(mi.mesh, path)
		inst.free()


func _dump_uv(mesh: Mesh, path: String) -> void:
	if not (mesh is ArrayMesh):
		return
	var arrays := (mesh as ArrayMesh).surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if uvs.is_empty():
		print("PIGEON_UV_EMPTY ", path)
		return
	var umin := Vector2(INF, INF)
	var umax := Vector2(-INF, -INF)
	for uv in uvs:
		umin.x = minf(umin.x, uv.x)
		umin.y = minf(umin.y, uv.y)
		umax.x = maxf(umax.x, uv.x)
		umax.y = maxf(umax.y, uv.y)
	print("PIGEON_UV ", path, " min ", umin, " max ", umax, " count ", uvs.size())


func _dump_board() -> void:
	var path := "res://assets/models/props/street_skateboard.glb"
	if not ResourceLoader.exists(path):
		print("BOARD_MISSING")
		return
	var packed := load(path) as PackedScene
	var inst := packed.instantiate()
	print("BOARD_ROOT ", inst.name)
	_dump_tree(inst, 0)
	inst.free()


func _dump_tree(node: Node, depth: int) -> void:
	var pad := ""
	for _i in range(depth):
		pad += "  "
	var extra := ""
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		extra = " AABB %s" % (node as MeshInstance3D).mesh.get_aabb().size
	print("BOARD_NODE ", pad, node.name, extra)
	for child in node.get_children():
		_dump_tree(child, depth + 1)


func _dump_character(player: WalkerController, tag: String) -> void:
	print("CHAR ", tag)
	var model := player.get("_character_model") as Node
	if model != null:
		_dump_meshes(model, tag)
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var walk_mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print(tag, " VIS walk=", walk_mi != null and walk_mi.visible, " skate=", skate_mi != null and skate_mi.visible)
	if skate_mi != null and skate_mi.mesh != null:
		print(tag, " SKATE_AABB ", skate_mi.get_aabb(), " SURF ", skate_mi.mesh.get_surface_count(), " SKIN ", skate_mi.skin != null, " SKEL ", skate_mi.skeleton)
	if walk_mi != null and walk_mi.mesh != null:
		print(tag, " WALK_AABB ", walk_mi.get_aabb(), " SURF ", walk_mi.mesh.get_surface_count(), " SKIN ", walk_mi.skin != null, " SKEL ", walk_mi.skeleton)
		_dump_mesh_skin(walk_mi, tag + "_WALK")
	if skate_mi != null and skate_mi.mesh != null:
		_dump_mesh_skin(skate_mi, tag + "_SKATE")
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		print(tag, " BONES ", skel.get_bone_count())
		for bone in ["hips", "thigh_l", "shin_l", "foot_l", "hem_l", "hem_r", "train", "ribbon_l", "silk_l"]:
			var i := skel.find_bone(bone)
			if i >= 0:
				print(tag, " BONE ", bone, " pose ", skel.get_bone_global_pose(i).origin, " rest ", skel.get_bone_rest(i).origin)


func _dump_meshes(node: Node, tag: String) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		print(tag, " MESH ", mi.name, " vis=", mi.visible, " surfaces=", mi.mesh.get_surface_count() if mi.mesh else 0)
	for child in node.get_children():
		_dump_meshes(child, tag)


func _dump_mesh_skin(mi: MeshInstance3D, tag: String) -> void:
	if mi.mesh == null or not (mi.mesh is ArrayMesh):
		return
	var mesh := mi.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var indices = arrays[Mesh.ARRAY_INDEX]
	print(tag, " VERTS ", verts.size(), " BONES_TYPE ", typeof(bones), " BONES_N ", bones.size() if bones != null else -1, " W_N ", weights.size() if weights != null else -1, " IDX ", indices.size() if indices != null else -1, " FMT ", mesh.surface_get_format(0))
	if mi.skin != null:
		print(tag, " BINDS ", mi.skin.get_bind_count())
		for i in mini(mi.skin.get_bind_count(), 40):
			print(tag, " BIND ", i, " name=", mi.skin.get_bind_name(i), " bone=", mi.skin.get_bind_bone(i))
	if bones == null or weights == null or verts.is_empty():
		return
	var stride := 8 if bones.size() >= verts.size() * 8 else 4
	var ymin := INF
	var ymax := -INF
	for p in verts:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	print(tag, " Y ", ymin, " .. ", ymax, " STRIDE ", stride)
	var cloth_leg := 0
	var cloth_hem := 0
	var low := 0
	var hem_ids := {}
	if mi.skin != null:
		for i in mi.skin.get_bind_count():
			var n := String(mi.skin.get_bind_name(i))
			if n.begins_with("hem") or n == "train" or n.begins_with("ribbon") or n.begins_with("silk"):
				hem_ids[i] = true
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	for vi in verts.size():
		if verts[vi].y > 0.70:
			continue
		low += 1
		var leg_w := 0.0
		var hem_w := 0.0
		for k in stride:
			var b := int(bones[vi * stride + k])
			var w := float(weights[vi * stride + k])
			if w <= 0.0001:
				continue
			if hem_ids.has(b):
				hem_w += w
			if skel != null and mi.skin != null and b >= 0 and b < mi.skin.get_bind_count():
				var bi := mi.skin.get_bind_bone(b)
				if bi >= 0:
					var bn := skel.get_bone_name(bi)
					if bn.begins_with("thigh") or bn.begins_with("shin"):
						leg_w += w
		if leg_w > 0.08:
			cloth_leg += 1
		if hem_w > 0.08:
			cloth_hem += 1
	print(tag, " LOW_VERTS ", low, " LEG_WEIGHTED ", cloth_leg, " HEM_WEIGHTED ", cloth_hem)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE


func _shot(cam: Camera3D, player: WalkerController, name: String, offset: Vector3, look: Vector3) -> void:
	cam.global_position = player.global_position + offset
	cam.look_at(player.global_position + look, Vector3.UP)
	cam.current = true
	for _i in range(12):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % name))
	print("CAPTURED ", name)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _vert_count(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		var arr := (mesh as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		return verts.size()
	return -1
