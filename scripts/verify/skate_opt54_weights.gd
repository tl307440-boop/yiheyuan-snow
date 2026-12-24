extends SceneTree
## Dump performer cloth skin weights and Mixamo clip motion with the rig in-tree.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_mixamo_in_tree()
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	if packed == null:
		packed = load("res://assets/models/characters/winter_walker.glb") as PackedScene
	if packed == null:
		print("NO_CHARACTER")
		quit(1)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("MESH ", mi.name if mi != null else "none", " SKEL ", skel.get_bone_count() if skel != null else -1)
	if skel != null:
		var names: PackedStringArray = PackedStringArray()
		for i in skel.get_bone_count():
			names.append(skel.get_bone_name(i))
		print("BONES ", ",".join(names))
	if mi != null and mi.mesh != null and skel != null:
		_dump_weights(mi, skel)
	print("WEIGHT_DUMP_DONE")
	quit(0)


func _dump_mixamo_in_tree() -> void:
	for path in [
		"res://assets/animations/mixamo/skate_idle.glb",
		"res://assets/animations/mixamo/skate_kickflip.glb",
		"res://assets/animations/mixamo/skate_ollie.glb",
	]:
		var packed := load(path) as PackedScene
		var inst := packed.instantiate()
		root.add_child(inst)
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		if ap == null or skel == null:
			print("MIXAMO_TREE_FAIL ", path)
			inst.queue_free()
			continue
		var clip := String(ap.get_animation_list()[0])
		var anim := ap.get_animation(clip)
		print("MIXAMO_TREE ", path.get_file(), " len=", anim.length, " tracks=", anim.get_track_count(), " loop=", anim.loop_mode)
		ap.play(clip)
		var foot := skel.find_bone("LeftFoot")
		if foot < 0:
			foot = skel.find_bone("mixamorig_LeftFoot")
		if foot < 0:
			foot = skel.find_bone("mixamorig:LeftFoot")
		print("FOOT_BONE ", foot, " name=", skel.get_bone_name(foot) if foot >= 0 else "?")
		for u in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
			ap.seek(float(u) * anim.length, true)
			ap.advance(0.001)
			skel.force_update_all_bone_transforms()
			var fy := skel.get_bone_global_pose(foot).origin.y if foot >= 0 else -1.0
			print("  u=", u, " footY=", fy)
		inst.queue_free()


func _dump_weights(mi: MeshInstance3D, skel: Skeleton3D) -> void:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null:
		print("NOT_ARRAYMESH")
		return
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	if bones == null or weights == null:
		print("NO_SKIN_ARRAYS")
		return
	var bone_stride := 4
	if bones.size() == verts.size() * 8:
		bone_stride = 8
	var influence := {}
	var cloth_leg := 0
	var cloth_n := 0
	var boot_n := 0
	for vi in verts.size():
		var p: Vector3 = verts[vi]
		var top_bone := -1
		var top_w := -1.0
		var leg_w := 0.0
		for k in bone_stride:
			var w: float = float(weights[vi * bone_stride + k])
			if w <= 0.001:
				continue
			var b: int = int(bones[vi * bone_stride + k])
			var bind_name := ""
			if mi.skin != null and b < mi.skin.get_bind_count():
				bind_name = String(mi.skin.get_bind_name(b))
				if bind_name.is_empty():
					var bi := mi.skin.get_bind_bone(b)
					if bi >= 0:
						bind_name = skel.get_bone_name(bi)
			else:
				bind_name = skel.get_bone_name(b) if b < skel.get_bone_count() else str(b)
			influence[bind_name] = float(influence.get(bind_name, 0.0)) + w
			if w > top_w:
				top_w = w
				top_bone = b
			if bind_name.begins_with("thigh") or bind_name.begins_with("shin") or bind_name.begins_with("foot"):
				leg_w += w
		var cloth := p.y < 1.05 and p.y > 0.08 and absf(p.x) < 0.55
		if cloth:
			cloth_n += 1
			if leg_w > 0.25:
				cloth_leg += 1
		if p.y < 0.14:
			boot_n += 1
	print("VERTS ", verts.size(), " STRIDE ", bone_stride, " CLOTH ", cloth_n, " CLOTH_LEG25 ", cloth_leg, " BOOTISH ", boot_n)
	var ymin := 999.0
	var ymax := -999.0
	var cloth_ymin := 999.0
	var cloth_ymax := -999.0
	for vi in verts.size():
		var p: Vector3 = verts[vi]
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
		var leg_w := 0.0
		for k in bone_stride:
			var w: float = float(weights[vi * bone_stride + k])
			if w <= 0.001:
				continue
			var b: int = int(bones[vi * bone_stride + k])
			var bind_name := ""
			if mi.skin != null and b < mi.skin.get_bind_count():
				bind_name = String(mi.skin.get_bind_name(b))
				if bind_name.is_empty():
					var bi := mi.skin.get_bind_bone(b)
					if bi >= 0:
						bind_name = skel.get_bone_name(bi)
			if bind_name.begins_with("thigh") or bind_name.begins_with("shin") or bind_name.begins_with("foot"):
				leg_w += w
		if leg_w > 0.25:
			cloth_ymin = minf(cloth_ymin, p.y)
			cloth_ymax = maxf(cloth_ymax, p.y)
	print("YRANGE ", ymin, " ", ymax, " LEG25_Y ", cloth_ymin, " ", cloth_ymax)
	var keys: Array = influence.keys()
	keys.sort_custom(func(a, b): return float(influence[a]) > float(influence[b]))
	for k in keys:
		print("INFLUENCE ", k, " ", snappedf(float(influence[k]), 0.01))


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
