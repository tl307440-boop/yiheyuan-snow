class_name SkateCloth
extends RefCounted
## Walking keeps the authored WinterWalker drape.
## Skating discards only hanging silk cards and replaces the hem with a closed
## silk shell so the deck, trucks and boots stay readable without paper shreds.

var walk_mesh: MeshInstance3D
var skate_mesh: MeshInstance3D
var skirt_shell: MeshInstance3D
var _ready_ok := false
var _rest_baked := false
var _hips_bind := 0
var _skating := false

const CLOTH_BONES := ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "silk_l", "silk_r"]


func setup(model: Node3D) -> void:
	walk_mesh = model.find_child("WinterWalker", true, false) as MeshInstance3D
	if walk_mesh == null or walk_mesh.mesh == null:
		return
	var parent := walk_mesh.get_parent()
	if parent == null:
		return
	_bake_rest_custom(walk_mesh)
	_ensure_skate_mesh(parent)
	walk_mesh.extra_cull_margin = 1.85
	walk_mesh.visible = true
	_ensure_skirt_shell(parent)
	_ready_ok = true
	set_skating(false)


func set_skating(skating: bool) -> void:
	if not _ready_ok:
		return
	_skating = skating
	# Walk keeps the authored drape. Skate uses the rebound silk mesh so hanging
	# cards follow the hips instead of tearing into paper shards, then the
	# intact hem is lifted in rest space so deck, trucks and boots stay readable.
	var use_skate := skating and skate_mesh != null and skate_mesh.mesh != null
	if walk_mesh != null:
		walk_mesh.visible = not use_skate
	if skate_mesh != null:
		skate_mesh.visible = use_skate
	if skirt_shell != null:
		# Closed silk hem replaces hanging cards while skating so the deck,
		# trucks and boots stay readable and the robe no longer shreds.
		skirt_shell.visible = use_skate
		_set_mat_float(skirt_shell, "skate_clear", 1.0 if use_skate else 0.0)
	_set_mat_float(walk_mesh, "skate_hide_cards", 0.0)
	_set_mat_float(skate_mesh, "skate_hide_cards", 1.0 if use_skate else 0.0)
	_set_mat_float(walk_mesh, "skate_clear", 0.0 if use_skate else (1.0 if skating else 0.0))
	_set_mat_float(skate_mesh, "skate_clear", 1.0 if use_skate else 0.0)


func apply_shader_params(clear: float, origin: Vector3, axis: Vector3, foot_l: Vector3 = Vector3.ZERO, foot_r: Vector3 = Vector3.ZERO, back: Vector3 = Vector3(0.0, 0.0, 1.0), body: Vector3 = Vector3(0.0, 0.86, 0.0), hand_l: Vector3 = Vector3.ZERO, hand_r: Vector3 = Vector3.ZERO, head: Vector3 = Vector3(0.0, 1.52, 0.0), hip_rest: Vector3 = Vector3(0.0, 0.90, 0.0)) -> void:
	var use_skate := _skating and skate_mesh != null and skate_mesh.mesh != null
	_set_params(walk_mesh, 0.0 if use_skate else (clear if _skating else 0.0), origin, axis, foot_l, foot_r, back, body, hand_l, hand_r, head, hip_rest)
	if skate_mesh != null and skate_mesh != walk_mesh:
		_set_params(skate_mesh, clear if use_skate else 0.0, origin, axis, foot_l, foot_r, back, body, hand_l, hand_r, head, hip_rest)
	if skirt_shell != null:
		_set_skirt_params(skirt_shell, clear if use_skate else 0.0, origin, axis, back)
	_set_mat_float(walk_mesh, "skate_hide_cards", 0.0)
	_set_mat_float(skate_mesh, "skate_hide_cards", 1.0 if use_skate else 0.0)


func rest_baked() -> bool:
	return _rest_baked


func _ensure_skate_mesh(parent: Node) -> void:
	var existing := parent.get_node_or_null("WinterWalkerSkate") as MeshInstance3D
	if existing != null:
		skate_mesh = existing
	else:
		skate_mesh = MeshInstance3D.new()
		skate_mesh.name = "WinterWalkerSkate"
		parent.add_child(skate_mesh)
	skate_mesh.skeleton = walk_mesh.skeleton
	skate_mesh.skin = walk_mesh.skin
	skate_mesh.transform = walk_mesh.transform
	skate_mesh.extra_cull_margin = 1.85
	skate_mesh.cast_shadow = walk_mesh.cast_shadow
	skate_mesh.mesh = _build_skate_mesh()
	skate_mesh.visible = false
	if walk_mesh.mesh == null or skate_mesh.mesh == null:
		return
	for s in mini(walk_mesh.mesh.get_surface_count(), skate_mesh.mesh.get_surface_count()):
		var ov := walk_mesh.get_surface_override_material(s)
		if ov is ShaderMaterial:
			var sm := (ov as ShaderMaterial).duplicate() as ShaderMaterial
			sm.set_shader_parameter("skate_rest_ready", 1.0)
			sm.set_shader_parameter("skate_hide_cards", 0.0)
			skate_mesh.set_surface_override_material(s, sm)
		elif ov != null:
			skate_mesh.set_surface_override_material(s, ov)
		elif walk_mesh.mesh.surface_get_material(s) != null:
			skate_mesh.set_surface_override_material(s, walk_mesh.mesh.surface_get_material(s))
	_bake_rest_custom(skate_mesh)
	skate_mesh.skin = walk_mesh.skin
	skate_mesh.skeleton = walk_mesh.skeleton


func _build_skate_mesh() -> ArrayMesh:
	if walk_mesh == null or walk_mesh.mesh == null:
		return null
	var src := walk_mesh.mesh
	var baked := ArrayMesh.new()
	var cloth_ids := _cloth_bind_ids(walk_mesh)
	var hips := _bind_index(walk_mesh, "hips")
	var hem_l := _bind_index(walk_mesh, "hem_l")
	var hem_r := _bind_index(walk_mesh, "hem_r")
	var train := _bind_index(walk_mesh, "train")
	for s in src.get_surface_count():
		var arrays: Array = src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var fmt: int = src.surface_get_format(s)
		var stride := 8 if (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
		if bones != null and weights != null:
			var new_bones: PackedInt32Array = bones.duplicate()
			var new_weights: PackedFloat32Array = weights.duplicate()
			for i in verts.size():
				if not _is_skate_cloth_vert(verts[i], bones, weights, i, stride, cloth_ids):
					continue
				var hem := hem_l if verts[i].x < 0.0 else hem_r
				if verts[i].z > 0.10:
					hem = train
				for k in stride:
					var idx := i * stride + k
					if idx >= new_bones.size() or idx >= new_weights.size():
						break
					new_bones[idx] = 0
					new_weights[idx] = 0.0
				new_bones[i * stride + 0] = hips
				new_weights[i * stride + 0] = 0.58
				new_bones[i * stride + 1] = hem
				new_weights[i * stride + 1] = 0.42
			arrays[Mesh.ARRAY_BONES] = new_bones
			arrays[Mesh.ARRAY_WEIGHTS] = new_weights
		fmt &= ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		if arrays[Mesh.ARRAY_CUSTOM0] != null:
			fmt |= Mesh.ARRAY_FORMAT_CUSTOM0
			fmt |= Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if arrays[Mesh.ARRAY_CUSTOM1] != null:
			fmt |= Mesh.ARRAY_FORMAT_CUSTOM1
			fmt |= Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
		var mat := src.surface_get_material(s)
		if mat != null:
			baked.surface_set_material(s, mat)
	return baked


func _is_skate_cloth_vert(v: Vector3, bones, weights, i: int, stride: int, cloth_ids: Dictionary) -> bool:
	if v.y > 1.14 or v.y < 0.012:
		return false
	var boot_l := Vector2(v.x + 0.075, v.z + 0.025).length()
	var boot_r := Vector2(v.x - 0.075, v.z + 0.025).length()
	var boot_d := minf(boot_l, boot_r)
	if v.y < 0.205 and boot_d < 0.090:
		return false
	if v.y < 0.52 and boot_d < 0.058:
		return false
	var radial := Vector2(v.x, v.z).length()
	if v.y > 0.90 and absf(v.x) > 0.15:
		return false
	if v.y > 0.60 and radial < 0.098:
		return false
	var cloth_w := 0.0
	if bones != null and weights != null:
		for k in stride:
			var idx := i * stride + k
			if idx >= bones.size() or idx >= weights.size():
				break
			if cloth_ids.has(int(bones[idx])):
				cloth_w += float(weights[idx])
	if cloth_w > 0.06:
		return true
	return v.y < 0.92 and radial > 0.078 and boot_d > 0.054


func _ensure_skirt_shell(parent: Node) -> void:
	var existing := parent.get_node_or_null("SkateSkirtShell") as MeshInstance3D
	if existing != null:
		skirt_shell = existing
	else:
		skirt_shell = MeshInstance3D.new()
		skirt_shell.name = "SkateSkirtShell"
		parent.add_child(skirt_shell)
	skirt_shell.skeleton = walk_mesh.skeleton
	skirt_shell.skin = walk_mesh.skin
	skirt_shell.mesh = _build_skirt_mesh()
	skirt_shell.extra_cull_margin = 1.85
	skirt_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	skirt_shell.set_surface_override_material(0, _make_skirt_material())
	skirt_shell.visible = false


func _make_skirt_material() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	var shader := load("res://assets/shaders/skate_skirt.gdshader") as Shader
	sm.shader = shader
	if ResourceLoader.exists("res://assets/textures/pbr/silk/silk_diff.jpg"):
		sm.set_shader_parameter("silk_albedo", load("res://assets/textures/pbr/silk/silk_diff.jpg"))
	if ResourceLoader.exists("res://assets/textures/pbr/silk/silk_nor_gl.jpg"):
		sm.set_shader_parameter("silk_normal", load("res://assets/textures/pbr/silk/silk_nor_gl.jpg"))
	if ResourceLoader.exists("res://assets/textures/pbr/silk/silk_rough.jpg"):
		sm.set_shader_parameter("silk_rough", load("res://assets/textures/pbr/silk/silk_rough.jpg"))
	sm.set_shader_parameter("robe_tint", Vector3(0.48, 0.34, 0.68))
	sm.set_shader_parameter("silk_scale", 5.6)
	sm.set_shader_parameter("skate_clear", 0.0)
	return sm


func _build_skirt_mesh() -> ArrayMesh:
	var rings := 16
	var bins := 40
	var y0 := 0.348
	var y1 := 0.836
	var radius := []
	radius.resize(rings)
	for r in rings:
		var row: PackedFloat32Array = PackedFloat32Array()
		row.resize(bins)
		for b in bins:
			row[b] = 0.0
		radius[r] = row
	if walk_mesh != null and walk_mesh.mesh != null:
		var arrays: Array = walk_mesh.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in verts:
			if v.y < y0 or v.y > y1:
				continue
			var rad := Vector2(v.x, v.z).length()
			if rad < 0.070:
				continue
			var t := clampf((v.y - y0) / maxf(y1 - y0, 0.001), 0.0, 0.999)
			var ri := int(t * float(rings - 1))
			var ang := atan2(v.x, v.z)
			var bi := int(floor((ang + PI) / TAU * float(bins))) % bins
			var row: PackedFloat32Array = radius[ri]
			row[bi] = maxf(row[bi], rad)
			radius[ri] = row
	for r in rings:
		var row: PackedFloat32Array = radius[r]
		for _pass in range(3):
			var nxt := row.duplicate()
			for b in bins:
				var prev := row[(b - 1 + bins) % bins]
				var next := row[(b + 1) % bins]
				var filled := row[b]
				if filled < 0.04:
					filled = maxf(prev, next)
				nxt[b] = lerpf(filled, (prev + filled + next) / 3.0, 0.45)
			row = nxt
		var t := float(r) / float(rings - 1)
		var floor_r := lerpf(0.186, 0.128, t)
		for b in bins:
			row[b] = clampf(maxf(row[b] * 0.96, floor_r), floor_r, 0.28)
		radius[r] = row

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bones := PackedInt32Array([_hips_bind, 0, 0, 0])
	var weights := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
	for r in range(rings - 1):
		var t0 := float(r) / float(rings - 1)
		var t1 := float(r + 1) / float(rings - 1)
		var ya := lerpf(y0, y1, t0)
		var yb := lerpf(y0, y1, t1)
		var row_a: PackedFloat32Array = radius[r]
		var row_b: PackedFloat32Array = radius[r + 1]
		for b in bins:
			var b1 := (b + 1) % bins
			var a0 := -PI + TAU * float(b) / float(bins)
			var a1 := -PI + TAU * float(b1) / float(bins)
			var fold0 := 1.0 + 0.055 * sin(a0 * 7.0 + t0 * 5.0)
			var fold1 := 1.0 + 0.055 * sin(a1 * 7.0 + t0 * 5.0)
			var fold2 := 1.0 + 0.055 * sin(a0 * 7.0 + t1 * 5.0)
			var fold3 := 1.0 + 0.055 * sin(a1 * 7.0 + t1 * 5.0)
			var p00 := Vector3(sin(a0) * row_a[b] * fold0, ya, cos(a0) * row_a[b] * fold0)
			var p10 := Vector3(sin(a1) * row_a[b1] * fold1, ya, cos(a1) * row_a[b1] * fold1)
			var p01 := Vector3(sin(a0) * row_b[b] * fold2, yb, cos(a0) * row_b[b] * fold2)
			var p11 := Vector3(sin(a1) * row_b[b1] * fold3, yb, cos(a1) * row_b[b1] * fold3)
			_skirt_tri(st, p00, p10, p11, bones, weights, Vector2(float(b) / bins, t0), Vector2(float(b + 1) / bins, t0), Vector2(float(b + 1) / bins, t1))
			_skirt_tri(st, p00, p11, p01, bones, weights, Vector2(float(b) / bins, t0), Vector2(float(b + 1) / bins, t1), Vector2(float(b) / bins, t1))
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _skirt_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, bones: PackedInt32Array, weights: PackedFloat32Array, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2) -> void:
	st.set_bones(bones)
	st.set_weights(weights)
	st.set_uv(uv_a)
	st.add_vertex(a)
	st.set_bones(bones)
	st.set_weights(weights)
	st.set_uv(uv_b)
	st.add_vertex(b)
	st.set_bones(bones)
	st.set_weights(weights)
	st.set_uv(uv_c)
	st.add_vertex(c)


func _bake_rest_custom(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	var src := mi.mesh
	var baked := ArrayMesh.new()
	var any := false
	var cloth_ids := _cloth_bind_ids(mi)
	_hips_bind = _bind_index(mi, "hips")
	for s in src.get_surface_count():
		var arrays: Array = src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var custom := PackedFloat32Array()
		custom.resize(verts.size() * 3)
		var hide := PackedFloat32Array()
		hide.resize(verts.size() * 3)
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var fmt: int = src.surface_get_format(s)
		var stride := 8 if (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
		for i in verts.size():
			custom[i * 3 + 0] = verts[i].x
			custom[i * 3 + 1] = verts[i].y
			custom[i * 3 + 2] = verts[i].z
			hide[i * 3 + 0] = 1.0 if _is_hanging_card(verts[i], bones, weights, i, stride, cloth_ids) else 0.0
			hide[i * 3 + 1] = 0.0
			hide[i * 3 + 2] = 0.0
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		arrays[Mesh.ARRAY_CUSTOM1] = hide
		fmt &= ~(Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		fmt &= ~(Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		fmt |= Mesh.ARRAY_FORMAT_CUSTOM0
		fmt |= Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		fmt |= Mesh.ARRAY_FORMAT_CUSTOM1
		fmt |= Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
		fmt &= ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
		if baked.get_surface_count() <= s:
			push_warning("SkateCloth: rest CUSTOM bake failed on surface %s" % s)
			return
		var mat := src.surface_get_material(s)
		if mat != null:
			baked.surface_set_material(s, mat)
		any = true
	if not any:
		return
	mi.mesh = baked
	_rest_baked = true
	for s in mi.mesh.get_surface_count():
		var ov := mi.get_surface_override_material(s)
		if ov is ShaderMaterial:
			(ov as ShaderMaterial).set_shader_parameter("skate_rest_ready", 1.0)
			(ov as ShaderMaterial).set_shader_parameter("skate_hide_cards", 0.0)


func _is_hanging_card(v: Vector3, bones, weights, i: int, stride: int, cloth_ids: Dictionary) -> bool:
	if v.y > 0.88 or v.y < 0.012:
		return false
	var boot_l := Vector2(v.x + 0.075, v.z + 0.025).length()
	var boot_r := Vector2(v.x - 0.075, v.z + 0.025).length()
	if v.y < 0.195 and minf(boot_l, boot_r) < 0.092:
		return false
	var radial := Vector2(v.x, v.z).length()
	if v.y > 0.56 and radial < 0.092:
		return false
	if v.y < 0.34 and radial < 0.078:
		return false
	var cloth_w := 0.0
	if bones != null and weights != null:
		for k in stride:
			var idx := i * stride + k
			if idx >= bones.size() or idx >= weights.size():
				break
			if cloth_ids.has(int(bones[idx])):
				cloth_w += float(weights[idx])
	if cloth_w > 0.18 and v.y < 0.80:
		return true
	return v.y < 0.72 and radial > 0.118


func _cloth_bind_ids(mi: MeshInstance3D) -> Dictionary:
	var ids := {}
	if mi == null or mi.skin == null:
		return ids
	for i in mi.skin.get_bind_count():
		var bind_name := String(mi.skin.get_bind_name(i))
		if bind_name.is_empty() and mi.skin.get_bind_bone(i) >= 0:
			var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
			if skel != null:
				bind_name = skel.get_bone_name(mi.skin.get_bind_bone(i))
		if CLOTH_BONES.has(bind_name):
			ids[i] = true
	return ids


func _bind_index(mi: MeshInstance3D, bone_name: String) -> int:
	if mi == null or mi.skin == null:
		return 0
	for i in mi.skin.get_bind_count():
		var bind_name := String(mi.skin.get_bind_name(i))
		if bind_name == bone_name:
			return i
		if bind_name.is_empty() and mi.skin.get_bind_bone(i) >= 0:
			var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
			if skel != null and skel.get_bone_name(mi.skin.get_bind_bone(i)) == bone_name:
				return i
	return 0


func _set_params(mi: MeshInstance3D, clear: float, origin: Vector3, axis: Vector3, foot_l: Vector3, foot_r: Vector3, back: Vector3 = Vector3(0.0, 0.0, 1.0), body: Vector3 = Vector3(0.0, 0.86, 0.0), hand_l: Vector3 = Vector3.ZERO, hand_r: Vector3 = Vector3.ZERO, head: Vector3 = Vector3(0.0, 1.52, 0.0), hip_rest: Vector3 = Vector3(0.0, 0.90, 0.0)) -> void:
	if mi == null or mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_surface_override_material(s)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			sm.set_shader_parameter("skate_clear", clear)
			sm.set_shader_parameter("skate_origin", origin)
			sm.set_shader_parameter("skate_axis", axis)
			sm.set_shader_parameter("skate_back", back)
			sm.set_shader_parameter("skate_body", body)
			sm.set_shader_parameter("skate_hip_rest", hip_rest)
			sm.set_shader_parameter("skate_foot_l", foot_l)
			sm.set_shader_parameter("skate_foot_r", foot_r)
			sm.set_shader_parameter("skate_hand_l", hand_l)
			sm.set_shader_parameter("skate_hand_r", hand_r)
			sm.set_shader_parameter("skate_head", head)
			sm.set_shader_parameter("skate_rest_ready", 1.0 if _rest_baked else 0.0)


func _set_skirt_params(mi: MeshInstance3D, clear: float, origin: Vector3, axis: Vector3, back: Vector3) -> void:
	if mi == null:
		return
	var mat := mi.get_surface_override_material(0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		sm.set_shader_parameter("skate_clear", clear)
		sm.set_shader_parameter("skate_origin", origin)
		sm.set_shader_parameter("skate_axis", axis)
		sm.set_shader_parameter("skate_back", back)


func _set_mat_float(mi: MeshInstance3D, key: String, value: float) -> void:
	if mi == null or mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_surface_override_material(s)
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter(key, value)
