extends SceneTree
## Dump skateboard / pigeon / rail / snow-mask facts for visual QA.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_packed("BOARD", "res://assets/models/props/street_skateboard.glb")
	_dump_packed("PIGEON", "res://assets/models/creatures/city_pigeon.glb")
	_dump_packed("PERFORMER", "res://assets/models/characters/winter_performer.glb")

	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		print("LOAD_FAIL ", err)
		quit(1)
		return
	await process_frame
	await physics_frame
	await physics_frame

	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule if player else null
	print("PLAYER ", player != null, " SKATE ", skate != null)
	if player != null:
		print("ANIMS ", _anim_list(player))
		var mount := player.get_node_or_null("SkateboardMount")
		print("MOUNT ", mount)
		if mount != null:
			_print_tree(mount, 0)
			print("BOARD_AABB ", _aabb(mount))

	var flock := current_scene.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		var mesh := flock.multimesh.mesh
		print("FLOCK_MESH_AABB ", mesh.get_aabb())
		print("FLOCK_SCALE ", flock.get("_mesh_scale"), " FOOT ", flock.get("_foot_lift"))
		print("FLOCK_SURFACES ", mesh.get_surface_count())
		var mat := mesh.surface_get_material(0)
		print("FLOCK_MAT ", mat)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("FLOCK_ALBEDO ", sm.get_shader_parameter("albedo_texture"))
		var birds: Variant = flock.get("birds")
		if birds is Array:
			for i in mini(birds.size(), 8):
				print("BIRD ", i, " ", birds[i])

	for rail in get_nodes_in_group("ice_grind_rail"):
		if rail is Node3D:
			print("RAIL ", rail.name, " pos=", (rail as Node3D).global_position, " top=", rail.get_meta("grind_top_y"), " a=", rail.get_meta("grind_a"), " b=", rail.get_meta("grind_b"))

	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	var samples := [
		Vector2(5.0, -76.0), Vector2(5.0, -82.0), Vector2(10.5, -24.0),
		Vector2(12.05, -27.5), Vector2(12.4, -30.0), Vector2(8.0, -40.0),
		Vector2(0.0, -90.0), Vector2(4.8, -77.6), Vector2(11.5, -20.0),
	]
	for s in samples:
		print("SNOW ", s, " = ", IceQ.snow_mask_at(s.x, s.y))

	quit(0)


func _dump_packed(tag: String, path: String) -> void:
	print("==== ", tag, " ", path, " exists=", ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		print(tag, " PACKED_NULL")
		return
	var inst := packed.instantiate()
	_print_tree(inst, 0)
	print(tag, "_AABB ", _aabb(inst))
	inst.free()


func _print_tree(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		extra = " MESH aabb=%s surfaces=%s mat=%s" % [mi.get_aabb() if mi.mesh else "none", mi.mesh.get_surface_count() if mi.mesh else 0, mi.get_active_material(0)]
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var m := mi.get_active_material(s)
				if m is BaseMaterial3D:
					var bm := m as BaseMaterial3D
					extra += " albedo_tex=%s nor=%s" % [bm.albedo_texture, bm.normal_texture]
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		var names: PackedStringArray = PackedStringArray()
		for i in sk.get_bone_count():
			names.append(sk.get_bone_name(i))
		extra = " BONES " + ",".join(names)
	if n is AnimationPlayer:
		extra = " ANIMS " + ",".join((n as AnimationPlayer).get_animation_list())
	print(pad, n.get_class(), " ", n.name, extra)
	for c in n.get_children():
		_print_tree(c, depth + 1)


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
			var local := (node as MeshInstance3D).get_aabb()
			var world := xf * local
			if first:
				acc = world
				first = false
			else:
				acc = acc.merge(world)
		for c in node.get_children():
			stack.append([c, xf])
	return acc


func _anim_list(player: Node) -> String:
	var ap := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return "none"
	return ",".join(ap.get_animation_list())
