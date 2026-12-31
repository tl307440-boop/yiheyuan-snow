class_name WorldGrounding
extends RefCounted
## Generalized grounding & anti-float helper for static props and frozen-lake landmarks.
## - sample_ground_y(): returns exact floor/ice plane height beneath any world XZ point.
## - ground_prop(): sinks prop base below snow-ripple troughs and adds a low beveled snow collar.
## - build_grounded_stone_shoal_pad(): builds a carved granite/Hanbaiyu rocky shoal islet sunk into
##   frozen Kunming Lake ice so lake landmarks never float on bare ice.

const IceSurface := preload("res://scripts/world/ice_surface_query.gd")
const TAIHU_CLIFF_GLB := "res://TripoModels/TaihuCliff/TaihuCliff.glb"
const SHADER_SNOW := "res://assets/shaders/snow_accumulate.gdshader"
const GRANITE_DIFF := "res://assets/textures/pbr/granite/granite_diff.jpg"
const GRANITE_NOR := "res://assets/textures/pbr/granite/granite_nor_gl.png"
const GRANITE_RGH := "res://assets/textures/pbr/granite/granite_rough.png"
const SNOW_DIFF := "res://assets/textures/pbr/snow/snow_diff.jpg"
const SNOW_NOR := "res://assets/textures/pbr/snow/snow_nor_gl.png"
const SNOW_RGH := "res://assets/textures/pbr/snow/snow_rough.png"


static func sample_ground_y(world_xz: Vector2, fallback_y: float = 0.0) -> float:
	var x := world_xz.x
	var z := world_xz.y
	# LakesidePromenade main snow decks
	if x >= -12.5 and x <= 14.0 and z >= -68.0 and z <= 4.0:
		if x >= 2.22 and x <= 10.50 and z >= -52.0:
			return 0.0
		if z <= -52.0 and z >= -68.0 and x >= -4.0 and x <= 14.0:
			return 0.0
		if x >= -12.5 and x <= -2.22 and z >= -52.0:
			return -0.02
	# MarbleBoatPier snow quay deck
	if x >= -32.0 and x <= -4.0 and z >= -72.0 and z <= -54.0:
		return 0.0
	# BridgeApproach cambered snow deck
	if z >= 4.0 and z <= 38.0:
		var t := clampf((z - 4.0) / 34.0, 0.0, 1.0)
		var c := BridgeApproach._center_at(t)
		var hw := BridgeApproach._half_width_at(t) + 0.5
		if absf(x - c.x) <= hw:
			return c.y
	# Open frozen Kunming Lake ice
	if x >= -200.0 and x <= 600.0 and z >= -550.0 and z <= 200.0:
		return IceSurface.surface_height_at(x, z, -1.194)
	return fallback_y


static func add_snow_contact_collar(
	parent: Node3D,
	local_y: float,
	radius: float = 0.56,
	height: float = 0.12,
	node_name: String = "SnowContactCollar"
) -> MeshInstance3D:
	var existing := parent.get_node_or_null(node_name) as MeshInstance3D
	if existing != null:
		return existing
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var r_bot := radius * 1.18
	var r_mid := radius * 0.90
	var r_top := radius * 0.52
	var y_bot := -0.06
	var y_mid := height * 0.45
	var y_top := height
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var wob0 := 1.0 + 0.06 * sin(a0 * 3.0)
		var wob1 := 1.0 + 0.06 * sin(a1 * 3.0)
		var b0 := Vector3(cos(a0) * r_bot * wob0, y_bot, sin(a0) * r_bot * wob0)
		var b1 := Vector3(cos(a1) * r_bot * wob1, y_bot, sin(a1) * r_bot * wob1)
		var m0 := Vector3(cos(a0) * r_mid * wob0, y_mid, sin(a0) * r_mid * wob0)
		var m1 := Vector3(cos(a1) * r_mid * wob1, y_mid, sin(a1) * r_mid * wob1)
		var t0 := Vector3(cos(a0) * r_top, y_top, sin(a0) * r_top)
		var t1 := Vector3(cos(a1) * r_top, y_top, sin(a1) * r_top)
		# Lower skirt
		st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(m1)
		st.add_vertex(b0); st.add_vertex(m1); st.add_vertex(m0)
		# Upper crown
		st.add_vertex(m0); st.add_vertex(m1); st.add_vertex(t1)
		st.add_vertex(m0); st.add_vertex(t1); st.add_vertex(t0)
		# Top cap
		st.add_vertex(t0); st.add_vertex(t1); st.add_vertex(Vector3(0.0, y_top * 0.92, 0.0))
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.position = Vector3(0.0, local_y, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = LakesideBuilder.mat_snow_thick()
	parent.add_child(mi)
	return mi


static func ground_prop(
	node: Node3D,
	sink_depth: float = 0.09,
	add_snow_collar: bool = true,
	collar_radius: float = 0.56,
	collar_height: float = 0.14
) -> void:
	if node == null:
		return
	node.position.y -= sink_depth
	if add_snow_collar:
		var inv_sc := 1.0 / maxf(node.scale.x, 0.01)
		var inv_sy := 1.0 / maxf(node.scale.y, 0.01)
		add_snow_contact_collar(
			node,
			sink_depth * inv_sy,
			collar_radius * inv_sc,
			collar_height * inv_sy
		)


static func build_grounded_stone_shoal_pad(
	parent: Node3D,
	pos_xz: Vector2,
	ice_y: float,
	radius: float = 2.65,
	top_above_ice: float = 0.36,
	seed_val: int = 4401
) -> Node3D:
	var pad := Node3D.new()
	pad.name = "LakeShoalPad"
	pad.position = Vector3(pos_xz.x, ice_y, pos_xz.y)
	parent.add_child(pad)

	var granite_mat := _make_snow_pbr(Color(0.84, 0.85, 0.88), 0.90, 0.72, 0.56, 0.24, 0.32, 0.14, true)
	var marble_mat := _make_snow_pbr(Color(0.92, 0.93, 0.95), 0.86, 0.80, 0.52, 0.22, 0.28, 0.16, true)
	var snow_mat := LakesideBuilder.mat_snow_thick()

	var bottom_y := -0.78
	var step_top := 0.14
	var upper_top := top_above_ice - 0.08
	var coping_top := top_above_ice

	# Lower stepped octagonal granite ring (deeply embedded below ice)
	var lower_h := step_top - bottom_y
	var lower_mi := MeshInstance3D.new()
	lower_mi.name = "ShoalGraniteBaseRing"
	var lower_cyl := CylinderMesh.new()
	lower_cyl.top_radius = radius
	lower_cyl.bottom_radius = radius * 1.08
	lower_cyl.height = lower_h
	lower_cyl.radial_segments = 8
	lower_mi.mesh = lower_cyl
	lower_mi.position = Vector3(0.0, bottom_y + lower_h * 0.5, 0.0)
	lower_mi.rotation.y = PI / 8.0
	lower_mi.material_override = granite_mat
	pad.add_child(lower_mi)

	# Upper octagonal granite drum
	var drum_h := upper_top - bottom_y
	var drum_mi := MeshInstance3D.new()
	drum_mi.name = "ShoalGraniteDrum"
	var drum_cyl := CylinderMesh.new()
	drum_cyl.top_radius = radius * 0.78
	drum_cyl.bottom_radius = radius * 0.82
	drum_cyl.height = drum_h
	drum_cyl.radial_segments = 8
	drum_mi.mesh = drum_cyl
	drum_mi.position = Vector3(0.0, bottom_y + drum_h * 0.5, 0.0)
	drum_mi.rotation.y = PI / 8.0
	drum_mi.material_override = granite_mat
	pad.add_child(drum_mi)

	# Beveled Hanbaiyu marble coping slab (top flush at exact top_above_ice)
	var cap_h := coping_top - upper_top
	var cap_mi := MeshInstance3D.new()
	cap_mi.name = "ShoalMarbleCap"
	var cap_cyl := CylinderMesh.new()
	cap_cyl.top_radius = radius * 0.83
	cap_cyl.bottom_radius = radius * 0.86
	cap_cyl.height = cap_h
	cap_cyl.radial_segments = 8
	cap_mi.mesh = cap_cyl
	cap_mi.position = Vector3(0.0, upper_top + cap_h * 0.5, 0.0)
	cap_mi.rotation.y = PI / 8.0
	cap_mi.material_override = marble_mat
	pad.add_child(cap_mi)

	# Frosted snow-drift bank around the waterline
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var r_in := radius * 0.88
		var r_out0 := radius * (1.18 + 0.10 * sin(a0 * 4.0 + float(seed_val)))
		var r_out1 := radius * (1.18 + 0.10 * sin(a1 * 4.0 + float(seed_val)))
		var y_in0 := 0.22 + 0.04 * cos(a0 * 3.0)
		var y_in1 := 0.22 + 0.04 * cos(a1 * 3.0)
		var i0 := Vector3(cos(a0) * r_in, y_in0, sin(a0) * r_in)
		var i1 := Vector3(cos(a1) * r_in, y_in1, sin(a1) * r_in)
		var o0 := Vector3(cos(a0) * r_out0, -0.08, sin(a0) * r_out0)
		var o1 := Vector3(cos(a1) * r_out1, -0.08, sin(a1) * r_out1)
		st.add_vertex(i0); st.add_vertex(i1); st.add_vertex(o1)
		st.add_vertex(i0); st.add_vertex(o1); st.add_vertex(o0)
	st.generate_normals()
	var bank_mi := MeshInstance3D.new()
	bank_mi.name = "ShoalSnowBank"
	bank_mi.mesh = st.commit()
	bank_mi.material_override = snow_mat
	bank_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.add_child(bank_mi)

	# 4 half-buried low snow-capped Taihu rocks anchoring the shoal rim (with matching colliders!)
	var sb := StaticBody3D.new()
	sb.name = "LakeShoalCollider"
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface_type", "stone")
	pad.add_child(sb)

	_mount_shoal_rocks(pad, sb, radius, rng)

	var col_low := CollisionShape3D.new()
	col_low.name = "ShoalLowerStepCol"
	var cyl_low := CylinderShape3D.new()
	cyl_low.radius = radius * 1.02
	cyl_low.height = step_top - bottom_y
	col_low.shape = cyl_low
	col_low.position = Vector3(0.0, bottom_y + cyl_low.height * 0.5, 0.0)
	sb.add_child(col_low)

	var col_top := CollisionShape3D.new()
	col_top.name = "ShoalUpperPlatformCol"
	var cyl_top := CylinderShape3D.new()
	cyl_top.radius = radius * 0.84
	cyl_top.height = coping_top - bottom_y
	col_top.shape = cyl_top
	col_top.position = Vector3(0.0, bottom_y + cyl_top.height * 0.5, 0.0)
	sb.add_child(col_top)

	return pad


static func _mount_shoal_rocks(pad: Node3D, col_body: StaticBody3D, radius: float, rng: RandomNumberGenerator) -> void:
	var rock_mesh: Mesh = null
	if ResourceLoader.exists(TAIHU_CLIFF_GLB):
		var rpk := ResourceLoader.load(TAIHU_CLIFF_GLB) as PackedScene
		if rpk != null:
			var sc := rpk.instantiate()
			if sc != null:
				var stack: Array[Node] = [sc]
				while not stack.is_empty():
					var cur: Node = stack.pop_back()
					if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
						rock_mesh = (cur as MeshInstance3D).mesh.duplicate() as Mesh
						break
					for ch in cur.get_children():
						stack.append(ch)
				sc.free()
	if rock_mesh == null:
		var abs_p := ProjectSettings.globalize_path(TAIHU_CLIFF_GLB)
		if FileAccess.file_exists(abs_p):
			var doc := GLTFDocument.new()
			var st := GLTFState.new()
			if doc.append_from_file(abs_p, st) == OK:
				var sc := doc.generate_scene(st)
				if sc != null:
					var stack: Array[Node] = [sc]
					while not stack.is_empty():
						var cur: Node = stack.pop_back()
						if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
							rock_mesh = (cur as MeshInstance3D).mesh.duplicate() as Mesh
							break
						for ch in cur.get_children():
							stack.append(ch)
					sc.free()
	if rock_mesh == null and AssetCatalog.has_asset("rock_shore_01"):
		var data := AssetCatalog.extract_normalized_mesh_data("rock_shore_01", 1.0, {})
		if data.get("mesh") is Mesh:
			rock_mesh = data["mesh"] as Mesh

	if rock_mesh == null:
		return

	var rock_mat := _make_snow_pbr(Color(0.84, 0.86, 0.90), 0.86, 0.82, 0.50, 0.24, 0.34, 0.14, false)
	for s in range(rock_mesh.get_surface_count()):
		var orig := rock_mesh.surface_get_material(s)
		if orig is StandardMaterial3D and rock_mat is ShaderMaterial:
			var std := orig as StandardMaterial3D
			var sm := (rock_mat as ShaderMaterial).duplicate() as ShaderMaterial
			sm.set_shader_parameter("albedo_color", std.albedo_color * Color(0.86, 0.88, 0.92))
			sm.set_shader_parameter("orm_packed", std.roughness_texture != null)
			sm.set_shader_parameter("metallic_val", 1.0 if std.roughness_texture != null else std.metallic)
			if std.albedo_texture != null:
				sm.set_shader_parameter("albedo_texture", std.albedo_texture)
			if std.normal_texture != null:
				sm.set_shader_parameter("normal_texture", std.normal_texture)
			if std.roughness_texture != null:
				sm.set_shader_parameter("roughness_texture", std.roughness_texture)
			rock_mesh.surface_set_material(s, sm)
		else:
			rock_mesh.surface_set_material(s, rock_mat)

	var aabb := rock_mesh.get_aabb()
	var max_ext := maxf(maxf(aabb.size.x, aabb.size.z), 0.01)
	var rock_h_raw := maxf(aabb.size.y, 0.01)
	var base_norm := 1.45 / max_ext
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rock_mesh
	mm.instance_count = 4
	var base_angs := [0.45, 2.05, 3.65, 5.15]
	for i in range(4):
		var ang: float = base_angs[i] + rng.randf_range(-0.25, 0.25)
		var r_off := radius * rng.randf_range(0.84, 0.96)
		var target_h := rng.randf_range(0.82, 1.18)
		var sc_h := target_h / rock_h_raw
		var sc_xz := base_norm * rng.randf_range(0.76, 1.02)
		var yaw := rng.randf_range(0.0, TAU)
		var bs := Basis(Vector3.UP, yaw).scaled(Vector3(sc_xz, sc_h, sc_xz))
		# Sunk -0.35m into lake ice so rocks visibly lock into frozen surface without dwarfing the marble stand
		var pos := Vector3(cos(ang) * r_off, -0.35 - aabb.position.y * sc_h, sin(ang) * r_off)
		mm.set_instance_transform(i, Transform3D(bs, pos))

		var rcs := CollisionShape3D.new()
		rcs.name = "ShoalRockCol_%d" % i
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(maxf(0.35, aabb.size.x * sc_xz * 0.98), maxf(0.35, aabb.size.y * sc_h * 0.98), maxf(0.35, aabb.size.z * sc_xz * 0.98))
		rcs.shape = rbox
		var c_local := aabb.position + aabb.size * 0.5
		rcs.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Basis(Vector3.UP, yaw) * Vector3(c_local.x * sc_xz, c_local.y * sc_h, c_local.z * sc_xz))
		col_body.add_child(rcs)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ShoalTaihuRocks_MM"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.add_child(mmi)


static func _make_snow_pbr(
	base_col: Color,
	rough_v: float,
	snow_amt: float,
	snow_thresh: float,
	snow_soft: float,
	noise_sc: float,
	glint: float,
	use_granite: bool
) -> Material:
	if not ResourceLoader.exists(SHADER_SNOW):
		var fb := StandardMaterial3D.new()
		fb.albedo_color = base_col
		fb.roughness = rough_v
		return fb
	var m := ShaderMaterial.new()
	m.shader = load(SHADER_SNOW) as Shader
	m.set_shader_parameter("albedo_color", base_col)
	m.set_shader_parameter("roughness_val", rough_v)
	m.set_shader_parameter("snow_amount", snow_amt)
	m.set_shader_parameter("snow_max_opacity", 0.84)
	m.set_shader_parameter("snow_threshold", snow_thresh)
	m.set_shader_parameter("snow_softness", snow_soft)
	m.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
	m.set_shader_parameter("glint_strength", glint)
	m.set_shader_parameter("noise_scale", noise_sc)
	m.set_shader_parameter("snow_uv_scale", 0.28)
	if use_granite:
		m.set_shader_parameter("uv_scale", Vector2(2.0, 2.0))
		if ResourceLoader.exists(GRANITE_DIFF):
			m.set_shader_parameter("albedo_texture", load(GRANITE_DIFF) as Texture2D)
		if ResourceLoader.exists(GRANITE_NOR):
			m.set_shader_parameter("normal_texture", load(GRANITE_NOR) as Texture2D)
			m.set_shader_parameter("normal_scale", 0.78)
		if ResourceLoader.exists(GRANITE_RGH):
			m.set_shader_parameter("roughness_texture", load(GRANITE_RGH) as Texture2D)
	if ResourceLoader.exists(SNOW_DIFF):
		m.set_shader_parameter("snow_albedo_texture", load(SNOW_DIFF) as Texture2D)
	if ResourceLoader.exists(SNOW_NOR):
		m.set_shader_parameter("snow_normal_texture", load(SNOW_NOR) as Texture2D)
	if ResourceLoader.exists(SNOW_RGH):
		m.set_shader_parameter("snow_roughness_texture", load(SNOW_RGH) as Texture2D)
	return m
