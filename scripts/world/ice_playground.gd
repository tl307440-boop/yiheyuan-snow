extends Node3D
## Ice access stairs from the viewing terrace, packed-snow kicker ramps, and lake flock.

const LAKE_ICE_Y := -1.2
const GrindRailScript := preload("res://scripts/world/grind_rail.gd")
const SkateGapManagerScript := preload("res://scripts/world/skate_gap_zone.gd")
const SNOW_DIFF := "res://assets/textures/pbr/snow/snow_diff.jpg"
const SNOW_NOR := "res://assets/textures/pbr/snow/snow_nor_gl.png"
const SNOW_RGH := "res://assets/textures/pbr/snow/snow_rough.png"
const GRANITE_DIFF := "res://assets/textures/pbr/granite/granite_diff.jpg"
const GRANITE_NOR := "res://assets/textures/pbr/granite/granite_nor_gl.png"
const GRANITE_RGH := "res://assets/textures/pbr/granite/granite_rough.png"

var _gap_manager: SkateGapManagerScript = null


func _ready() -> void:
	name = "IcePlayground"
	call_deferred("_build_play_ice_detail")
	call_deferred("_reassert_play_hole")
	_build_terrace_ice_stairs()
	_build_snow_kickers()
	_build_shore_snow_patches()
	_build_open_ice_snow_drifts()
	_build_ice_grind_rails()
	_gap_manager = SkateGapManagerScript.new()
	add_child(_gap_manager)
	var flock_script := load("res://scripts/world/lake_flock.gd") as Script
	if flock_script != null:
		var flock := MultiMeshInstance3D.new()
		flock.set_script(flock_script)
		add_child(flock)


func get_gap_manager() -> SkateGapManagerScript:
	return _gap_manager


func _build_play_ice_detail() -> void:
	# Near-camera skate zone needs denser ice than the 800 m lake plane, otherwise
	# low third-person views shear into huge triangles.
	var root := get_tree().current_scene if get_tree() != null else null
	if root == null:
		root = get_parent()
	var lake := root.find_child("LakeSurface", true, false) as MeshInstance3D if root != null else null
	var mat: Material = lake.get_active_material(0) if lake != null else null
	if mat == null:
		push_warning("IcePlayground: LakeSurface missing; skip play ice detail")
		return
	if mat is ShaderMaterial:
		_apply_play_hole(mat as ShaderMaterial)
	var detail := MeshInstance3D.new()
	detail.name = "PlayIceDetail"
	var plane := PlaneMesh.new()
	plane.size = Vector2(84.0, 108.0)
	plane.subdivide_width = 168
	plane.subdivide_depth = 216
	detail.mesh = plane
	if mat is ShaderMaterial:
		var detail_mat := (mat as ShaderMaterial).duplicate() as ShaderMaterial
		detail_mat.set_shader_parameter("play_hole", 0.0)
		_sync_play_ice_params(detail_mat, mat as ShaderMaterial)
		detail_mat.set_shader_parameter("snow_coverage", 0.28)
		detail_mat.set_shader_parameter("ice_contrast", 1.88)
		detail_mat.set_shader_parameter("snow_softness", 0.042)
		detail_mat.set_shader_parameter("ice_roughness", 0.018)
		detail_mat.set_shader_parameter("deep_ice_color", Color(0.002, 0.008, 0.024))
		detail_mat.set_shader_parameter("shallow_ice_color", Color(0.008, 0.028, 0.062))
		detail_mat.set_shader_parameter("snow_roughness", 0.96)
		detail_mat.set_shader_parameter("crack_visibility", 1.12)
		detail_mat.set_shader_parameter("snow_glint_strength", 0.92)
		detail_mat.set_shader_parameter("shore_snow_strength", 0.88)
		detail.material_override = detail_mat
	else:
		detail.material_override = mat
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	detail.position = Vector3(2.0, LAKE_ICE_Y + 0.006, -48.0)
	add_child(detail)


func _reassert_play_hole() -> void:
	var root := get_tree().current_scene if get_tree() != null else get_parent()
	var lake := root.find_child("LakeSurface", true, false) as MeshInstance3D if root != null else null
	if lake != null and lake.get_active_material(0) is ShaderMaterial:
		_apply_play_hole(lake.get_active_material(0) as ShaderMaterial)


func _apply_play_hole(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("play_hole", 1.0)
	mat.set_shader_parameter("play_hole_center", Vector2(2.0, -48.0))
	mat.set_shader_parameter("play_hole_half", Vector2(42.0, 54.0))


func _sync_play_ice_params(dst: ShaderMaterial, src: ShaderMaterial) -> void:
	for key in [
		"ice_scale", "macro_ice_scale", "snow_coverage", "ice_roughness", "snow_roughness",
		"ice_contrast", "crack_visibility", "snow_softness", "shore_snow_strength", "shore_snow_width",
		"snow_glint_strength", "deep_ice_color", "shallow_ice_color", "snow_color",
		"parallax_depth", "snow_albedo_texture", "snow_normal_texture", "snow_normal_scale",
		"snow_roughness_texture", "snow_detail_scale", "normal_scale",
		"crack_color"
	]:
		dst.set_shader_parameter(key, src.get_shader_parameter(key))


func _build_terrace_ice_stairs() -> void:
	var granite := _pbr(GRANITE_DIFF, GRANITE_NOR, GRANITE_RGH, Color(0.62, 0.60, 0.57), 0.78)
	var snow: Material = LakesideBuilder.mat_snow_thick()
	var holder := Node3D.new()
	holder.name = "TerraceIceStairs"
	add_child(holder)

	var body := StaticBody3D.new()
	body.name = "TerraceIceStairsCollider"
	body.set_meta("surface_type", "stone")
	holder.add_child(body)

	# Opening sits in the terrace south rail gap around x = 5.0, z = -68.
	for i in range(5):
		var top_y := -0.08 - float(i) * 0.24
		var step_z := -68.18 - float(i) * 0.46
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(3.15, 0.22, 0.48)
		mesh.mesh = box
		mesh.material_override = granite
		mesh.position = Vector3(5.0, top_y - 0.08, step_z)
		holder.add_child(mesh)

		var snow_cap := MeshInstance3D.new()
		var snow_box := BoxMesh.new()
		snow_box.size = Vector3(3.05, 0.035, 0.42)
		snow_cap.mesh = snow_box
		snow_cap.material_override = snow
		snow_cap.position = Vector3(5.0, top_y + 0.03, step_z)
		holder.add_child(snow_cap)

	var col := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	var hw := 1.58
	convex.points = PackedVector3Array([
		Vector3(5.0 - hw, 0.0, -67.85),
		Vector3(5.0 + hw, 0.0, -67.85),
		Vector3(5.0 - hw, 0.0, -68.15),
		Vector3(5.0 + hw, 0.0, -68.15),
		Vector3(5.0 - hw, LAKE_ICE_Y, -70.55),
		Vector3(5.0 + hw, LAKE_ICE_Y, -70.55),
		Vector3(5.0 - hw, LAKE_ICE_Y - 0.18, -67.85),
		Vector3(5.0 + hw, LAKE_ICE_Y - 0.18, -67.85),
		Vector3(5.0 - hw, LAKE_ICE_Y - 0.18, -70.55),
		Vector3(5.0 + hw, LAKE_ICE_Y - 0.18, -70.55),
	])
	col.shape = convex
	body.add_child(col)


func _build_snow_kickers() -> void:
	var snow: Material = LakesideBuilder.mat_snow_ice_patch()
	var specs := [
		[Vector3(5.2, LAKE_ICE_Y, -78.5), 18.0],
		[Vector3(-2.4, LAKE_ICE_Y, -86.0), -12.0],
		[Vector3(12.8, LAKE_ICE_Y, -92.5), 32.0],
		# Phase 4 unified P2-to-Rail flow kickers (both >= 3.2m clear of all PentatonicTrack lanterns)
		[Vector3(12.0, LAKE_ICE_Y, -15.2), 60.0, "FlowKicker_NorthEntry"],
		[Vector3(27.8, LAKE_ICE_Y, -34.4), 168.0, "FlowKicker_ArcMid"],
	]
	for i in range(specs.size()):
		var spec: Array = specs[i]
		var ramp := StaticBody3D.new()
		ramp.name = String(spec[2]) if spec.size() >= 3 else ("SnowKicker_%d" % i)
		ramp.set_meta("surface_type", "snow")
		ramp.position = spec[0]
		ramp.rotation_degrees = Vector3(0.0, spec[1], 0.0)
		add_child(ramp)

		var mi := MeshInstance3D.new()
		mi.mesh = _kicker_mesh()
		mi.material_override = snow
		ramp.add_child(mi)

		var cs := CollisionShape3D.new()
		var shape := ConvexPolygonShape3D.new()
		shape.points = PackedVector3Array([
			Vector3(-1.15, 0.0, 1.35), Vector3(1.15, 0.0, 1.35),
			Vector3(-1.15, 0.0, -1.15), Vector3(1.15, 0.0, -1.15),
			Vector3(-1.05, 0.62, -1.15), Vector3(1.05, 0.62, -1.15),
			Vector3(-1.15, -0.08, 1.35), Vector3(1.15, -0.08, 1.35),
			Vector3(-1.15, -0.08, -1.15), Vector3(1.15, -0.08, -1.15),
		])
		cs.shape = shape
		ramp.add_child(cs)


func _build_shore_snow_patches() -> void:
	# Packed shore snow that matches IceSurfaceQuery.snow_mask_at so coasting zones read visually.
	var snow: Material = LakesideBuilder.mat_snow_ice_patch()
	var holder := Node3D.new()
	holder.name = "ShoreSnowPatches"
	add_child(holder)
	var patches := [
		[Vector3(5.62, LAKE_ICE_Y, -17.2), Vector3(2.15, 0.392, 5.4), 14.0],
		[Vector3(5.48, LAKE_ICE_Y, -22.8), Vector3(2.18, 0.404, 4.8), -11.0],
		[Vector3(5.70, LAKE_ICE_Y, -28.6), Vector3(2.05, 0.386, 5.4), 7.0],
		[Vector3(5.42, LAKE_ICE_Y, -34.4), Vector3(2.16, 0.398, 5.0), -16.0],
		[Vector3(5.58, LAKE_ICE_Y, -41.2), Vector3(2.08, 0.378, 5.4), 9.0],
		[Vector3(5.50, LAKE_ICE_Y, -48.0), Vector3(2.12, 0.372, 4.6), -8.0],
		[Vector3(5.66, LAKE_ICE_Y, -56.4), Vector3(1.96, 0.358, 4.4), 12.0],
		[Vector3(7.85, LAKE_ICE_Y, -69.42), Vector3(6.6, 0.346, 2.15), 4.0],
		[Vector3(2.15, LAKE_ICE_Y, -69.50), Vector3(5.4, 0.328, 2.02), -3.0],
	]
	for i in range(patches.size()):
		var spec: Array = patches[i]
		var patch := Node3D.new()
		patch.name = "ShoreSnow_%02d" % i
		patch.position = spec[0]
		patch.rotation_degrees = Vector3(0.0, spec[2], 0.0)
		holder.add_child(patch)
		var mi := MeshInstance3D.new()
		mi.mesh = _snow_mound_mesh(spec[1])
		mi.material_override = snow
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.add_child(mi)
	_batch_static_child(holder, "BatchedShoreSnowPatches", "ShoreSnow")


func _batch_static_child(holder: Node3D, batch_name: String, prefix: String) -> void:
	var batch_root := Node3D.new()
	batch_root.name = batch_name
	holder.add_child(batch_root)
	var skips: Array[Node] = [batch_root]
	CorridorBuilder.batch_subtree_meshes(
		holder,
		skips,
		LakesideBuilder.LAKESIDE_NO_SHADOW_TOKENS,
		batch_root,
		prefix
	)


func _snow_mound_mesh(size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var h := size.y
	var segs_x := 14
	var segs_z := 18
	for iz in range(segs_z):
		for ix in range(segs_x):
			var u0 := float(ix) / float(segs_x)
			var u1 := float(ix + 1) / float(segs_x)
			var v0 := float(iz) / float(segs_z)
			var v1 := float(iz + 1) / float(segs_z)
			var p00 := _mound_point(u0, v0, hx, hz, h)
			var p10 := _mound_point(u1, v0, hx, hz, h)
			var p01 := _mound_point(u0, v1, hx, hz, h)
			var p11 := _mound_point(u1, v1, hx, hz, h)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _mound_point(u: float, v: float, hx: float, hz: float, h: float) -> Vector3:
	var x := lerpf(-hx, hx, u)
	var z := lerpf(-hz, hz, v)
	var nx := absf(u * 2.0 - 1.0)
	var nz := absf(v * 2.0 - 1.0)
	var warp := 0.34 * sin(x * 0.72 + z * 0.48) + 0.18 * sin(z * 1.35 - x * 0.92) + 0.08 * sin((x + z) * 2.05)
	var radial := sqrt(nx * nx * 0.70 + nz * nz * 0.88)
	var edge := clampf(radial + warp * 0.28, 0.0, 1.28)
	var dome := pow(clampf(1.0 - edge, 0.0, 1.0), 1.42)
	var ripple := 0.014 * sin(x * 2.1 + z * 1.4) + 0.008 * sin(z * 3.4 - x * 1.2)
	return Vector3(x * (1.0 - 0.10 * nx), 0.002 + (h + ripple) * dome, z * (1.0 - 0.08 * nz))


func _build_open_ice_snow_drifts() -> void:
	# Mid-lake packed drifts so bare-ice windows and snow patches read as separate rides.
	var snow: Material = LakesideBuilder.mat_snow_ice_patch()
	var holder := Node3D.new()
	holder.name = "OpenIceSnowDrifts"
	add_child(holder)
	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	var idx := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for iz in range(9):
		for ix in range(7):
			var x := -15.2 + float(ix) * 5.1 + rng.randf_range(-1.4, 1.4)
			var z := -96.4 + float(iz) * 4.4 + rng.randf_range(-1.3, 1.3)
			var mask := float(IceQ.snow_mask_at(x, z))
			if mask < 0.46:
				continue
			if Vector2(x - 5.0, z + 76.0).length() < 6.2:
				continue
			var patch := Node3D.new()
			patch.name = "IceDrift_%02d" % idx
			idx += 1
			patch.position = Vector3(x, LAKE_ICE_Y, z)
			patch.rotation_degrees = Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0)
			holder.add_child(patch)
			var mi := MeshInstance3D.new()
			var span := 1.62 + mask * 0.92 + rng.randf_range(-0.18, 0.28)
			mi.mesh = _snow_mound_mesh(Vector3(span, 0.142 + mask * 0.078, span * rng.randf_range(1.12, 1.68)))
			mi.material_override = snow
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			patch.add_child(mi)
	_batch_static_child(holder, "BatchedIceDrifts", "IceDrift")


func _build_ice_grind_rails() -> void:
	# Ice-level 汉白玉 coping on the lake-side foot of the granite embankment.
	# Promenade balustrades sit ~2 m above the ice, so grind rails must live on the ice.
	var holder := Node3D.new()
	holder.name = "IceGrindRails"
	add_child(holder)
	var marble: Material = LakesideBuilder.mat_marble_ice_foot()
	var coping: Material = LakesideBuilder.mat_marble_coping()
	var relief: Material = LakesideBuilder.mat_marble_ice_relief()
	var snow: Material = LakesideBuilder.mat_snow_thick()
	# East wall centre is x=10.5 / x=14.0; terrace south wall is z=-68. Sit rails on the ice foot.
	var runs := [
		[Vector3(9.52, LAKE_ICE_Y, -9.5), Vector3(9.52, LAKE_ICE_Y, -49.8), "EastIceCoping", Vector3(1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0)],
		[Vector3(13.02, LAKE_ICE_Y, -53.4), Vector3(13.02, LAKE_ICE_Y, -67.2), "TerraceEastIceCoping", Vector3(1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0)],
		[Vector3(13.4, LAKE_ICE_Y, -68.78), Vector3(6.95, LAKE_ICE_Y, -68.78), "TerraceSouthEastIceCoping", Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0)],
		[Vector3(3.05, LAKE_ICE_Y, -68.78), Vector3(-3.45, LAKE_ICE_Y, -68.78), "TerraceSouthWestIceCoping", Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0)],
	]
	for spec in runs:
		_add_grind_rail(holder, spec[0], spec[1], String(spec[2]), spec[3], spec[4], marble, coping, relief, snow)
	_batch_static_child(holder, "BatchedIceGrindRails", "IceRail")


func _add_grind_rail(
	parent: Node3D,
	a: Vector3,
	b: Vector3,
	rail_name: String,
	wall_dir: Vector3,
	open_side: Vector3,
	marble: Material,
	coping: Material,
	relief: Material,
	snow: Material
) -> void:
	var delta := b - a
	var length := Vector2(delta.x, delta.z).length()
	if length < 0.4:
		return
	var mid := (a + b) * 0.5
	var yaw := atan2(-delta.x, -delta.z)
	var rail := StaticBody3D.new()
	rail.name = rail_name
	rail.position = Vector3(mid.x, LAKE_ICE_Y, mid.z)
	rail.rotation.y = yaw
	rail.add_to_group("ice_grind_rail")
	rail.set_meta("surface_type", "stone")
	parent.add_child(rail)

	var top_y := LAKE_ICE_Y + 0.584
	var gr := GrindRailScript.create_from_points(
		PackedVector3Array([Vector3(a.x, top_y, a.z), Vector3(b.x, top_y, b.z)]),
		rail_name + "_GrindRail",
		open_side,
		0.88,
		3.4
	)
	parent.add_child(gr)

	var wall_local := rail.transform.basis.inverse() * wall_dir.normalized()
	wall_local.y = 0.0
	if wall_local.length_squared() > 0.0001:
		wall_local = wall_local.normalized()
	else:
		wall_local = Vector3(1.0, 0.0, 0.0)

	LakesideBuilder._add_chamfered_box(
		rail, Vector3(0.0, 0.034, 0.0), Vector3(0.168, 0.068, length + 0.04),
		marble, "CopingFooting", 0.010
	)
	LakesideBuilder._add_chamfered_box(
		rail, Vector3(0.0, 0.186, 0.0), Vector3(0.078, 0.248, maxf(length - 0.12, 0.4)),
		marble, "CopingStoneBody", 0.008
	)
	LakesideBuilder._add_chamfered_box(
		rail, wall_local * 0.20 + Vector3(0.0, 0.228, 0.0), Vector3(0.046, 0.26, maxf(length - 0.42, 0.4)),
		relief, "CopingReliefPanel", 0.006
	)

	var body := MeshInstance3D.new()
	body.name = "CopingBody"
	body.mesh = _coping_mesh(length)
	body.material_override = coping
	body.position = Vector3(0.0, 0.048, 0.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	rail.add_child(body)

	_add_grind_wear_tracks(rail, length)

	var posts := maxi(2, int(floor(length / 2.4)) + 1)
	for i in range(posts):
		var t := 0.0 if posts == 1 else float(i) / float(posts - 1)
		var along := lerpf(-length * 0.5 + 0.22, length * 0.5 - 0.22, t)
		_add_coping_post(rail, wall_local * 0.26 + Vector3(0.0, 0.0, along), i, marble, relief, snow)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.118, 0.48, length)
	cs.shape = shape
	# Visual 汉白玉 crest is local y=0.584. Collision used to stop at 0.48,
	# so the board looked planted on a lower invisible box.
	cs.position = Vector3(0.0, 0.344, 0.0)
	rail.add_child(cs)


func _add_coping_post(parent: Node3D, pos: Vector3, index: int, marble: Material, relief: Material, snow: Material) -> void:
	# Ice-foot 望柱 scaled from the promenade lotus posts so the grind rail reads as 汉白玉.
	var post := Node3D.new()
	post.name = "CopingPost_%02d" % index
	post.position = pos
	parent.add_child(post)
	LakesideBuilder._add_chamfered_box(post, Vector3(0.0, 0.050, 0.0), Vector3(0.34, 0.10, 0.34), marble, "PostFootLower", 0.018)
	LakesideBuilder._add_chamfered_box(post, Vector3(0.0, 0.118, 0.0), Vector3(0.30, 0.055, 0.30), relief, "PostFootMolding", 0.012)
	LakesideBuilder._add_chamfered_box(post, Vector3(0.0, 0.455, 0.0), Vector3(0.24, 0.62, 0.24), marble, "PostShaft", 0.020)
	LakesideBuilder._add_box(post, Vector3(0.0, 0.455, 0.0), Vector3(0.262, 0.46, 0.145), relief, "ShaftReliefX")
	LakesideBuilder._add_box(post, Vector3(0.0, 0.455, 0.0), Vector3(0.145, 0.46, 0.262), relief, "ShaftReliefZ")
	LakesideBuilder._add_box(post, Vector3(0.0, 0.792, 0.0), Vector3(0.30, 0.048, 0.30), relief, "CapitalLowerPetal")
	LakesideBuilder._add_chamfered_box(post, Vector3(0.0, 0.842, 0.0), Vector3(0.33, 0.052, 0.33), marble, "CapitalMidLotus", 0.014)
	LakesideBuilder._add_chamfered_box(post, Vector3(0.0, 0.888, 0.0), Vector3(0.29, 0.040, 0.29), marble, "CapitalTopAbacus", 0.012)
	LakesideBuilder._add_cyl(post, Vector3(0.0, 0.942, 0.0), 0.092, 0.112, 0.068, relief, 10, "LotusPetalRing")
	LakesideBuilder._add_sphere(post, Vector3(0.0, 1.012, 0.0), 0.096, Vector3(1.0, 1.16, 1.0), marble, "LotusBudBody", 12, 7)
	LakesideBuilder._add_sphere(post, Vector3(0.0, 1.098, 0.0), 0.034, Vector3(1.0, 1.38, 1.0), marble, "LotusTipPearl", 8, 5)
	LakesideBuilder._add_sphere(post, Vector3(0.0, 1.048, 0.0), 0.046, Vector3(1.02, 0.18, 1.02), snow, "LotusSnowCap", 10, 5)


func _coping_mesh(length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := length * 0.5
	# Ice-foot 汉白玉 grind coping. Street-deck wheel centres sit ~9.4 cm off
	# the rail axis, so the worn crest stays inside the inner wheel faces and
	# the twin truck grooves take the hangers.
	var profile := [
		Vector2(-0.058, 0.00),
		Vector2(-0.058, 0.472),
		Vector2(-0.054, 0.508),
		Vector2(-0.048, 0.528),
		Vector2(-0.042, 0.536),
		Vector2(-0.038, 0.538),
		Vector2(-0.034, 0.534),
		Vector2(-0.026, 0.498),
		Vector2(-0.016, 0.528),
		Vector2(-0.006, 0.538),
		Vector2(0.000, 0.542),
		Vector2(0.006, 0.538),
		Vector2(0.016, 0.528),
		Vector2(0.026, 0.498),
		Vector2(0.034, 0.534),
		Vector2(0.038, 0.538),
		Vector2(0.042, 0.536),
		Vector2(0.048, 0.528),
		Vector2(0.054, 0.508),
		Vector2(0.058, 0.472),
		Vector2(0.058, 0.00),
	]
	for i in range(profile.size() - 1):
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		var a := Vector3(p0.x, p0.y, -hz)
		var b := Vector3(p1.x, p1.y, -hz)
		var c := Vector3(p1.x, p1.y, hz)
		var d := Vector3(p0.x, p0.y, hz)
		var u0 := float(i) / float(profile.size() - 1)
		var u1 := float(i + 1) / float(profile.size() - 1)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(c)
		st.set_uv(Vector2(u1, 0.0))
		st.add_vertex(b)
		st.set_uv(Vector2(u0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(u0, 1.0))
		st.add_vertex(d)
		st.set_uv(Vector2(u1, 1.0))
		st.add_vertex(c)
	var left := Vector3(profile[0].x, 0.0, 0.0)
	var right := Vector3(profile[profile.size() - 1].x, 0.0, 0.0)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(Vector3(left.x, 0.0, -hz))
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(Vector3(right.x, 0.0, hz))
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(Vector3(right.x, 0.0, -hz))
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(Vector3(left.x, 0.0, -hz))
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(Vector3(left.x, 0.0, hz))
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(Vector3(right.x, 0.0, hz))
	var centroid := Vector2.ZERO
	for p in profile:
		centroid += p
	centroid /= float(profile.size())
	for end_z in [-hz, hz]:
		var end_z_f: float = float(end_z)
		var flip: bool = end_z_f > 0.0
		for i in range(profile.size()):
			var p0: Vector2 = profile[i]
			var p1: Vector2 = profile[(i + 1) % profile.size()]
			var c0 := Vector3(centroid.x, centroid.y, end_z_f)
			var a := Vector3(p0.x, p0.y, end_z_f)
			var b := Vector3(p1.x, p1.y, end_z_f)
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(c0)
			if flip:
				st.set_uv(Vector2(p1.x, p1.y))
				st.add_vertex(b)
				st.set_uv(Vector2(p0.x, p0.y))
				st.add_vertex(a)
			else:
				st.set_uv(Vector2(p0.x, p0.y))
				st.add_vertex(a)
				st.set_uv(Vector2(p1.x, p1.y))
				st.add_vertex(b)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _grind_groove_mesh(length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := length * 0.5
	var profile := [
		Vector2(-0.118, 0.000),
		Vector2(-0.088, 0.016),
		Vector2(-0.056, -0.148),
		Vector2(-0.018, 0.010),
		Vector2(0.000, 0.018),
		Vector2(0.018, 0.010),
		Vector2(0.056, -0.148),
		Vector2(0.088, 0.016),
		Vector2(0.118, 0.000),
	]
	for i in range(profile.size() - 1):
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		var a := Vector3(p0.x, p0.y, -hz)
		var b := Vector3(p1.x, p1.y, -hz)
		var c := Vector3(p1.x, p1.y, hz)
		var d := Vector3(p0.x, p0.y, hz)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(c)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(b)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(d)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(c)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _grind_wear_material() -> Material:
	var mat := LakesideBuilder.make_marble_material(
		"ice_grind_wear_v3", Color(0.28, 0.25, 0.22), 0.78, 0.0, 0.99, 0.42, 4.8, 1.95, 0.03
	)
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("dirt_floor_y", -1.2)
		(mat as ShaderMaterial).set_shader_parameter("dirt_span", 0.34)
		(mat as ShaderMaterial).set_shader_parameter("polish", 0.0)
		(mat as ShaderMaterial).set_shader_parameter("grind_wear", 1.0)
		(mat as ShaderMaterial).set_shader_parameter("grind_top_y", -0.616)
	return mat


func _add_grind_wear_tracks(parent: Node3D, length: float) -> void:
	# Shallow worn 汉白玉 in the truck grooves. Sit inside the channel so the
	# crest still reads as stone, not a pair of dark metal rails.
	for x in [-0.026, 0.026]:
		var track := MeshInstance3D.new()
		track.name = "GrindWear_%s" % ("L" if x < 0.0 else "R")
		var box := BoxMesh.new()
		box.size = Vector3(0.034, 0.012, maxf(length - 0.36, 0.4))
		track.mesh = box
		var mat := LakesideBuilder.mat_marble_coping()
		if mat is ShaderMaterial:
			var wear := (mat as ShaderMaterial).duplicate() as ShaderMaterial
			wear.set_shader_parameter("albedo_color", Color(0.42, 0.38, 0.34))
			wear.set_shader_parameter("roughness_val", 0.18)
			wear.set_shader_parameter("polish", 0.92)
			wear.set_shader_parameter("grind_wear", 1.0)
			wear.set_shader_parameter("snow_amount", 0.0)
			wear.set_shader_parameter("grime_strength", 0.36)
			track.material_override = wear
		else:
			track.material_override = mat
		track.position = Vector3(x, 0.048 + 0.508, 0.0)
		track.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(track)


func _kicker_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs_x := 18
	var segs_z := 22
	for iz in range(segs_z):
		for ix in range(segs_x):
			var u0 := float(ix) / float(segs_x)
			var u1 := float(ix + 1) / float(segs_x)
			var v0 := float(iz) / float(segs_z)
			var v1 := float(iz + 1) / float(segs_z)
			var p00 := _kicker_point(u0, v0)
			var p10 := _kicker_point(u1, v0)
			var p01 := _kicker_point(u0, v1)
			var p11 := _kicker_point(u1, v1)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _kicker_point(u: float, v: float) -> Vector3:
	var z := lerpf(1.35, -1.15, v)
	var half := lerpf(1.15, 1.05, v)
	var x := lerpf(-half, half, u)
	var nx := absf(u * 2.0 - 1.0)
	var nz := absf(v * 2.0 - 1.0)
	var edge := clampf(sqrt(nx * nx * 0.78 + nz * nz * 0.70), 0.0, 1.2)
	var fade := pow(clampf(1.0 - edge, 0.0, 1.0), 0.72)
	var y := lerpf(0.0, 0.58, pow(v, 1.12)) * fade
	var crown := 0.055 * sin(u * PI) * sin(v * PI) * fade
	var lip := 0.028 * sin(u * PI * 3.0 + v * 2.2) * fade
	var warp := 0.08 * sin(x * 2.4 + z * 1.7) * fade
	return Vector3(x * (1.0 - 0.10 * nx) + warp, y + crown + lip, z * (1.0 - 0.08 * nz))


func _pbr(diff: String, nor: String, rgh: String, fallback: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = fallback
	mat.roughness = roughness
	if ResourceLoader.exists(diff):
		mat.albedo_texture = load(diff) as Texture2D
		mat.uv1_scale = Vector3(1.4, 1.4, 1.4)
	if ResourceLoader.exists(nor):
		mat.normal_enabled = true
		mat.normal_texture = load(nor) as Texture2D
	if ResourceLoader.exists(rgh):
		mat.roughness_texture = load(rgh) as Texture2D
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat
