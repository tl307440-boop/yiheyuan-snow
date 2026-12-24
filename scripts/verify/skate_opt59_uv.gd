extends SceneTree

func _initialize() -> void:
	var packed := load("res://assets/models/creatures/city_pigeon.glb") as PackedScene
	var inst := packed.instantiate()
	var mi := inst.find_child("Mesh", true, false) as MeshInstance3D
	if mi == null:
		mi = _find(inst)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var umin := Vector2(99, 99)
	var umax := Vector2(-99, -99)
	for uv in uvs:
		umin.x = minf(umin.x, uv.x)
		umin.y = minf(umin.y, uv.y)
		umax.x = maxf(umax.x, uv.x)
		umax.y = maxf(umax.y, uv.y)
	print("UV_COUNT ", uvs.size(), " MIN ", umin, " MAX ", umax)
	print("UV0 ", uvs[0], " UV1 ", uvs[1], " UV2 ", uvs[2])
	var img := (load("res://assets/models/creatures/city_pigeon_diffuse.jpg") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	var hit_a := 0
	var hit_b := 0
	var n := mini(uvs.size(), 400)
	for i in n:
		var uv := uvs[i]
		var xa := clampi(int(uv.x * float(w - 1)), 0, w - 1)
		var ya := clampi(int(uv.y * float(h - 1)), 0, h - 1)
		var yb := clampi(int((1.0 - uv.y) * float(h - 1)), 0, h - 1)
		var ca := img.get_pixel(xa, ya)
		var cb := img.get_pixel(xa, yb)
		if ca.r > 0.46 and (ca.r - ca.g) > 0.07:
			hit_a += 1
		if cb.r > 0.46 and (cb.r - cb.g) > 0.07:
			hit_b += 1
	print("PINK_HITS uv_v ", hit_a, " flipped ", hit_b, " of ", n)
	inst.free()
	quit(0)


func _find(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for c in node.get_children():
		var f := _find(c)
		if f != null:
			return f
	return null
