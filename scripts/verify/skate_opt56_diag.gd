extends SceneTree
## Diagnose pigeon UVs/materials, hem skin weights, Mixamo clip names, grind mesh.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_pigeon("city_pigeon", "res://assets/models/creatures/city_pigeon.glb")
	_dump_pigeon("innerscene", "res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb")
	_dump_pigeon("redownload", "res://assets/models/creatures/_candidates/city_pigeon_redownload.glb")
	_dump_board()
	_dump_mixamo()
	await _dump_runtime()
	quit(0)


func _dump_pigeon(tag: String, path: String) -> void:
	print("PIGEON_BEGIN ", tag, " exists=", ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		print("PIGEON_FAIL load ", tag)
		return
	var inst := packed.instantiate()
	var meshes: Array = []
	_collect_meshes(inst, meshes)
	print("PIGEON_MESH_COUNT ", tag, " ", meshes.size(), " children=", inst.get_child_count())
	for mi in meshes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		print("  NODE ", mi.name, " surfaces=", mesh.get_surface_count(), " aabb=", mesh.get_aabb())
		for s in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var uv_min := Vector2(INF, INF)
			var uv_max := Vector2(-INF, -INF)
			for uv in uvs:
				uv_min = uv_min.min(uv)
				uv_max = uv_max.max(uv)
			var mat: Material = (mi as MeshInstance3D).get_active_material(s)
			var albedo_path := ""
			var albedo_size := Vector2i.ZERO
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				if bm.albedo_texture != null:
					albedo_path = bm.albedo_texture.resource_path
					albedo_size = Vector2i(bm.albedo_texture.get_width(), bm.albedo_texture.get_height())
				print("  SURF ", s, " verts=", verts.size(), " uvs=", uvs.size(), " uv=", uv_min, "..", uv_max, " mat=", bm.resource_name, " albedo=", albedo_path, " size=", albedo_size, " metal=", bm.metallic, " rough=", bm.roughness)
			else:
				print("  SURF ", s, " verts=", verts.size(), " uvs=", uvs.size(), " uv=", uv_min, "..", uv_max, " mat=", mat)
	inst.free()


func _collect_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node)
	for child in node.get_children():
		_collect_meshes(child, out)


func _dump_board() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	if packed == null:
		print("BOARD_FAIL")
		return
	var inst := packed.instantiate() as Node3D
	var meshes: Array = []
	_collect_meshes(inst, meshes)
	print("BOARD_MESHES ", meshes.size())
	for mi in meshes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		print("  BOARD ", mi.name, " aabb=", mesh.get_aabb(), " mat=", (mi as MeshInstance3D).get_active_material(0))
	inst.free()


func _dump_mixamo() -> void:
	for clip in ["skate_idle", "skate_kickflip", "skate_ollie", "skate_grind"]:
		var path := "res://assets/animations/mixamo/%s.glb" % clip
		print("MIXAMO ", clip, " exists=", ResourceLoader.exists(path))
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		var inst := packed.instantiate()
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var sk := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		print("  clips=", ap.get_animation_list() if ap != null else [], " bones=", sk.get_bone_count() if sk != null else 0)
		inst.free()


func _dump_runtime() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		print("MAIN_FAIL ", err)
		return
	for _i in range(12):
		await process_frame
		await physics_frame
	var player := get_first_node_in_group("player_walker") as Node3D
	if player == null:
		print("NO_PLAYER")
		return
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("WALKER_MESH ", mesh != null, " SKEL_BONES ", skel.get_bone_count() if skel != null else 0)
	if skel != null:
		var names: PackedStringArray = PackedStringArray()
		for i in skel.get_bone_count():
			names.append(skel.get_bone_name(i))
		print("BONES ", ",".join(names))
	if mesh != null and mesh.mesh != null and skel != null:
		_dump_hem_weights(mesh, skel)
	var flock := current_scene.find_child("LakeFlock", true, false) as MultiMeshInstance3D if current_scene != null else null
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		var pm := flock.multimesh.mesh
		print("FLOCK_AABB ", pm.get_aabb(), " surfaces=", pm.get_surface_count())
		var arrays: Array = pm.surface_get_arrays(0)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		print("FLOCK_UVS ", uvs.size())
		var mat := pm.surface_get_material(0)
		print("FLOCK_MAT ", mat, " shader=", (mat as ShaderMaterial).shader.resource_path if mat is ShaderMaterial else "")
		if mat is ShaderMaterial:
			var alb: Variant = (mat as ShaderMaterial).get_shader_parameter("albedo_texture")
			print("FLOCK_ALBEDO ", alb, " path=", (alb as Texture2D).resource_path if alb is Texture2D else "none")
		print("FLOCK_OVERRIDE ", flock.material_override)
	var east := current_scene.find_child("EastIceCoping", true, false) if current_scene != null else null
	if east != null:
		print("EAST_RAIL ", east.global_position if east is Node3D else east)
		var coping := east.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null:
			print("COPING_AABB ", coping.get_aabb(), " mat=", coping.material_override)


func _dump_hem_weights(mesh_i: MeshInstance3D, skel: Skeleton3D) -> void:
	var mesh := mesh_i.mesh
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var skin := mesh_i.skin
	print("HEM_DUMP verts=", verts.size(), " bones=", bones.size(), " skin=", skin != null)
	if bones.is_empty() or weights.is_empty():
		return
	var stride := 4
	if bones.size() == verts.size() * 8:
		stride = 8
	var counts := {}
	var hem_n := 0
	for i in verts.size():
		if verts[i].y > 0.42:
			continue
		hem_n += 1
		var best_w := -1.0
		var best_b := 0
		for k in stride:
			var w := weights[i * stride + k]
			if w > best_w:
				best_w = w
				best_b = bones[i * stride + k]
		var bone_name := str(best_b)
		if skin != null and best_b >= 0 and best_b < skin.get_bind_count():
			var bind_name := String(skin.get_bind_name(best_b))
			if bind_name.is_empty():
				var bi := skin.get_bind_bone(best_b)
				if bi >= 0 and bi < skel.get_bone_count():
					bind_name = skel.get_bone_name(bi)
			bone_name = bind_name
		counts[bone_name] = int(counts.get(bone_name, 0)) + 1
	print("HEM_VERTS ", hem_n)
	var keys: Array = counts.keys()
	keys.sort()
	for key in keys:
		print("  HEM_BONE ", key, " ", counts[key])
