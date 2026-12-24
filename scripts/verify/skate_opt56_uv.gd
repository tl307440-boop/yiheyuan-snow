extends SceneTree
## Sample pigeon UVs against the atlas and dump sleeve skin weights.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_sample_pigeon_uvs()
	await _dump_sleeves()
	quit(0)


func _sample_pigeon_uvs() -> void:
	var packed := load("res://assets/models/creatures/city_pigeon.glb") as PackedScene
	var inst := packed.instantiate()
	var mi := inst.find_child("Mesh", true, false) as MeshInstance3D
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tex := load("res://assets/models/creatures/city_pigeon_diffuse.jpg") as Texture2D
	var img := tex.get_image()
	if img == null:
		print("NO_IMAGE")
		inst.free()
		return
	if img.is_compressed():
		img.decompress()
	print("IMG ", img.get_width(), "x", img.get_height(), " format=", img.get_format())
	var magenta := 0
	var grey := 0
	var other := 0
	var samples := 0
	var acc := Vector3.ZERO
	var step := maxi(1, uvs.size() / 400)
	for i in range(0, uvs.size(), step):
		var uv := uvs[i]
		var x := clampi(int(uv.x * float(img.get_width() - 1)), 0, img.get_width() - 1)
		var y := clampi(int(uv.y * float(img.get_height() - 1)), 0, img.get_height() - 1)
		var c := img.get_pixel(x, y)
		var yflip := clampi(int((1.0 - uv.y) * float(img.get_height() - 1)), 0, img.get_height() - 1)
		var cf := img.get_pixel(x, yflip)
		acc += Vector3(c.r, c.g, c.b)
		samples += 1
		if c.r > 0.45 and c.b > 0.28 and c.g < 0.42:
			magenta += 1
		elif absf(c.r - c.g) < 0.12 and absf(c.g - c.b) < 0.18:
			grey += 1
		else:
			other += 1
		if samples <= 8:
			print("UV_SAMPLE i=", i, " uv=", uv, " y0=", c, " yflip=", cf, " v=", verts[i])
	acc /= float(maxi(samples, 1))
	print("UV_STATS samples=", samples, " magenta=", magenta, " grey=", grey, " other=", other, " avg=", acc)
	# Also sample with V flipped average
	var acc_f := Vector3.ZERO
	var mag_f := 0
	var n_f := 0
	for i in range(0, uvs.size(), step):
		var uv := uvs[i]
		var x := clampi(int(uv.x * float(img.get_width() - 1)), 0, img.get_width() - 1)
		var y := clampi(int((1.0 - uv.y) * float(img.get_height() - 1)), 0, img.get_height() - 1)
		var c := img.get_pixel(x, y)
		acc_f += Vector3(c.r, c.g, c.b)
		n_f += 1
		if c.r > 0.45 and c.b > 0.28 and c.g < 0.42:
			mag_f += 1
	acc_f /= float(maxi(n_f, 1))
	print("UV_FLIP_STATS magenta=", mag_f, " avg=", acc_f)
	inst.free()


func _dump_sleeves() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		return
	for _i in range(10):
		await process_frame
	var player := get_first_node_in_group("player_walker") as Node3D
	var mesh_i := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var mesh := mesh_i.mesh
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skin := mesh_i.skin
	var stride := 4 if bones.size() == verts.size() * 4 else 8
	var counts := {}
	var n := 0
	for i in verts.size():
		var p := verts[i]
		if p.y < 0.48 or p.y > 1.22:
			continue
		if absf(p.x) < 0.12:
			continue
		n += 1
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
				if bi >= 0:
					bind_name = skel.get_bone_name(bi)
			bone_name = bind_name
		counts[bone_name] = int(counts.get(bone_name, 0)) + 1
	print("SLEEVE_VERTS ", n, " stride=", stride, " binds=", skin.get_bind_count() if skin else 0)
	if skin != null:
		for b in skin.get_bind_count():
			print("  BIND ", b, " name=", skin.get_bind_name(b), " bone=", skin.get_bind_bone(b))
	var keys: Array = counts.keys()
	keys.sort()
	for key in keys:
		print("  SLEEVE_BONE ", key, " ", counts[key])
