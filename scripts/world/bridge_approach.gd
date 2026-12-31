@tool
extends Node3D
class_name BridgeApproach

## Walkable Seventeen-Arch Bridgehead Approach & first 4 arched stone spans
## extending southward from LakesidePromenade (z = +4.0, x in [+2.5, +10.0])
## out to z = +38.0, curving gently eastward (+X) over frozen Kunming Lake.
## - Smoothly cambered walkable snow deck rising y = 0.0 -> +1.85m (max slope ~5.3 deg <= 10 deg)
## - Walkable StaticBody3D collider strictly sets set_meta("surface_type", "snow")
## - True granite ashlar masonry piers & 4 semicircular stone arches dropping to y = -1.38
## - Flanked on both sides by white marble balustrades & GPU-instanced Tripo stone_lion.glb pillars

const TRIPO_LION_HEIGHT := 1.72
const TRIPO_LION_YAW_FIX := -PI * 0.5 # stone_lion.glb faces +X -> -PI/2 aligns front to +Z
const GrindRailScript := preload("res://scripts/world/grind_rail.gd")

const ARCH_COUNT := 4
const CAMBER_START_T := 0.16
const MAX_HEIGHT := 1.85
const BRIDGE_END_Z := 38.0
const BRIDGE_START_Z := 4.0

var _gen_root: Node3D = null


func _ready() -> void:
	rebuild()


func rebuild() -> void:
	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
		remove_child(_gen_root)
	_gen_root = Node3D.new()
	_gen_root.name = "GeneratedBridgeApproach"
	add_child(_gen_root)

	_build_walkable_deck_and_collider()
	_build_masonry_piers_and_arches()
	_build_bridge_balustrades_and_lions()


# -------------------------------------------------------------------------
# Smooth Horizontal Curve + Walkable Camber Profile (t in [0.0, 1.0])
# -------------------------------------------------------------------------

static func _center_at(t: float) -> Vector3:
	var z := lerpf(BRIDGE_START_Z, BRIDGE_END_Z, t)
	var curve_t := maxf(0.0, (t - 0.10) / 0.90)
	var x := 6.25 + 10.5 * pow(curve_t, 1.85)
	var y := 0.0
	if t > CAMBER_START_T:
		var u := clampf((t - CAMBER_START_T) / (1.0 - CAMBER_START_T), 0.0, 1.0)
		# Smooth cubic S-curve rise (0.0 -> 1.85m over ~30m -> max slope ~5.2 deg)
		y = MAX_HEIGHT * (u * u * (3.0 - 2.0 * u))
	return Vector3(x, y, z)


static func _half_width_at(t: float) -> float:
	# Flush at z=+4.0 with LakesidePromenade [2.30..10.20], tapering gracefully to 6.4m bridge deck
	var taper := clampf(t / 0.20, 0.0, 1.0)
	var smooth := taper * taper * (3.0 - 2.0 * taper)
	return lerpf(3.92, 3.20, smooth)


static func _frame_at(t: float) -> Dictionary:
	var eps := 0.004
	var p := _center_at(t)
	var p0 := _center_at(maxf(0.0, t - eps))
	var p1 := _center_at(minf(1.0, t + eps))
	var tan := (p1 - p0).normalized()
	var tan_xz := Vector3(tan.x, 0.0, tan.z).normalized()
	# Right-hand outward normal (+X when walking south along +Z -> tan_xz=(0,0,1) => right=(-1,0,0),
	# so use Vector3(tan_xz.z, 0.0, -tan_xz.x) which equals (+1, 0, 0) at z=+4.0!)
	var right_xz := Vector3(tan_xz.z, 0.0, -tan_xz.x).normalized()
	var up := right_xz.cross(tan).normalized()
	if up.y < 0.0:
		up = -up
	return {
		"pos": p,
		"tan": tan,
		"tan_xz": tan_xz,
		"right": right_xz,
		"up": up,
		"hw": _half_width_at(t),
	}


# -------------------------------------------------------------------------
# 1. Walkable Cambered Snow Deck + Side Stone Copings + "snow" Collider
# -------------------------------------------------------------------------

func _build_walkable_deck_and_collider() -> void:
	var snow_mat := LakesideBuilder.mat_snow_thick()
	var granite_mat := LakesideBuilder.mat_granite_wall()

	var n_steps := 36
	var x_segs := 4

	var st_snow := SurfaceTool.new()
	st_snow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_coping := SurfaceTool.new()
	st_coping.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_verts := PackedVector3Array()
	var col_indices := PackedInt32Array()

	var grid: Array = []
	var frames: Array[Dictionary] = []

	for iz in range(n_steps + 1):
		var t := float(iz) / float(n_steps)
		var fr := _frame_at(t)
		frames.append(fr)
		var c: Vector3 = fr["pos"]
		var right: Vector3 = fr["right"]
		var hw: float = fr["hw"]
		var row: Array = []
		for ix in range(x_segs + 1):
			var tx := float(ix) / float(x_segs)
			var lateral := lerpf(-hw + 0.12, hw - 0.12, tx)
			var crown := 0.012 * sin(tx * PI)
			var pt := c + right * lateral + Vector3(0.0, crown, 0.0)
			row.append(pt)
		grid.append(row)

	for iz in range(n_steps):
		var t0 := float(iz) / float(n_steps)
		var t1 := float(iz + 1) / float(n_steps)
		for ix in range(x_segs):
			var p0: Vector3 = grid[iz][ix]
			var p1: Vector3 = grid[iz][ix + 1]
			var p2: Vector3 = grid[iz + 1][ix + 1]
			var p3: Vector3 = grid[iz + 1][ix]
			var n := (p2 - p0).cross(p1 - p0).normalized()
			if n.y < 0.0:
				n = -n
			LakesideBuilder._add_quad_oriented(
				st_snow, p0, p1, p2, p3,
				Vector2(float(ix) / x_segs * 2.0, t0 * 8.5),
				Vector2(float(ix + 1) / x_segs * 2.0, t0 * 8.5),
				Vector2(float(ix + 1) / x_segs * 2.0, t1 * 8.5),
				Vector2(float(ix) / x_segs * 2.0, t1 * 8.5),
				n
			)

	# Build clean single-strip walkable collision surface matching exact camber + end blocker wall
	for iz in range(n_steps):
		var fl0: Vector3 = grid[iz][0]
		var fr0: Vector3 = grid[iz][x_segs]
		var fr1: Vector3 = grid[iz + 1][x_segs]
		var fl1: Vector3 = grid[iz + 1][0]
		var base_i := col_verts.size()
		col_verts.append(fl0)
		col_verts.append(fr0)
		col_verts.append(fr1)
		col_verts.append(fl1)
		col_indices.append_array([base_i, base_i + 1, base_i + 2, base_i, base_i + 2, base_i + 3])

	# Exposed granite coping ledge along both outer sides (y = deck_y - 0.18 .. deck_y - 0.01)
	for iz in range(n_steps):
		var f0 := frames[iz]
		var f1 := frames[iz + 1]
		for side: float in [-1.0, 1.0]:
			var out0: Vector3 = f0["right"] * side
			var out1: Vector3 = f1["right"] * side
			var edge0: Vector3 = f0["pos"] + out0 * (float(f0["hw"]) + 0.18)
			var edge1: Vector3 = f1["pos"] + out1 * (float(f1["hw"]) + 0.18)
			var in0: Vector3 = f0["pos"] + out0 * (float(f0["hw"]) - 0.25)
			var in1: Vector3 = f1["pos"] + out1 * (float(f1["hw"]) - 0.25)
			# Top bevel & outer lip
			LakesideBuilder._add_quad_oriented(
				st_coping,
				in0 - Vector3(0.0, 0.01, 0.0), edge0 - Vector3(0.0, 0.02, 0.0),
				edge1 - Vector3(0.0, 0.02, 0.0), in1 - Vector3(0.0, 0.01, 0.0),
				Vector2(0.0, 0.0), Vector2(0.3, 0.0), Vector2(0.3, 1.0), Vector2(0.0, 1.0),
				Vector3.UP
			)
			LakesideBuilder._add_quad_oriented(
				st_coping,
				edge0 - Vector3(0.0, 0.02, 0.0), edge0 - Vector3(0.0, 0.22, 0.0),
				edge1 - Vector3(0.0, 0.22, 0.0), edge1 - Vector3(0.0, 0.02, 0.0),
				Vector2(0.0, 0.0), Vector2(0.0, 0.2), Vector2(1.0, 0.2), Vector2(1.0, 0.0),
				out0
			)

	st_snow.generate_normals()
	var snow_mi := MeshInstance3D.new()
	snow_mi.name = "BridgeDeckSnow"
	snow_mi.mesh = st_snow.commit()
	snow_mi.material_override = snow_mat
	snow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gen_root.add_child(snow_mi)

	st_coping.generate_normals()
	var cop_mi := MeshInstance3D.new()
	cop_mi.name = "BridgeDeckCoping"
	cop_mi.mesh = st_coping.commit()
	cop_mi.material_override = granite_mat
	_gen_root.add_child(cop_mi)

	# Walkable snow collider strictly tagged surface_type = "snow"
	var body := StaticBody3D.new()
	body.name = "BridgeDeckSnowCollider"
	body.set_meta("surface_type", "snow")
	var col := CollisionShape3D.new()
	var cshape := ConcavePolygonShape3D.new()
	var tri_faces := PackedVector3Array()
	for i in range(0, col_indices.size(), 3):
		tri_faces.append(col_verts[col_indices[i]])
		tri_faces.append(col_verts[col_indices[i + 1]])
		tri_faces.append(col_verts[col_indices[i + 2]])
	cshape.set_faces(tri_faces)
	col.shape = cshape
	body.add_child(col)
	_gen_root.add_child(body)


# -------------------------------------------------------------------------
# 2. Granite Ashlar Piers & 4 True Semicircular Arched Vaults (dropping to y = -1.38)
# -------------------------------------------------------------------------

func _build_masonry_piers_and_arches() -> void:
	var granite_mat := LakesideBuilder.mat_granite_wall()
	var vault_mat := LakesideBuilder.mat_granite_mortar()

	var st_wall := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_vault := SurfaceTool.new()
	st_vault.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_ring := SurfaceTool.new()
	st_ring.begin(Mesh.PRIMITIVE_TRIANGLES)

	var base_y := -1.38 # seats cleanly below frozen lake surface y = -1.2

	# Approach solid stone abutment from t = 0.0 to 0.22 (connects seamlessly to LakesidePromenade embankment)
	_append_solid_abutment(st_wall, 0.0, 0.22, 8, base_y)

	# 4 True Arched Spans covering t in [0.22, 0.98]
	var span_t0 := 0.22
	var span_t1 := 0.98
	var span_dt := (span_t1 - span_t0) / float(ARCH_COUNT)

	for a_idx in range(ARCH_COUNT):
		var t_start := span_t0 + float(a_idx) * span_dt
		var t_end := t_start + span_dt
		# Pier occupies outer 14% on each end of span; true semicircular vault opens across middle 72%
		var t_arch0 := lerpf(t_start, t_end, 0.14)
		var t_arch1 := lerpf(t_start, t_end, 0.86)

		# Solid ashlar pier columns before & after vault
		_append_solid_abutment(st_wall, t_start, t_arch0, 2, base_y)
		if a_idx == ARCH_COUNT - 1:
			_append_solid_abutment(st_wall, t_arch1, 1.0, 3, base_y)
		else:
			_append_solid_abutment(st_wall, t_arch1, t_end, 2, base_y)

		# Curved semicircular stone vault opening across [t_arch0, t_arch1]
		_append_bridge_arch_span(st_wall, st_vault, st_ring, t_arch0, t_arch1, base_y)

	st_wall.generate_normals()
	var wall_mi := MeshInstance3D.new()
	wall_mi.name = "BridgeMasonryWalls"
	wall_mi.mesh = st_wall.commit()
	wall_mi.material_override = granite_mat
	_gen_root.add_child(wall_mi)

	st_vault.generate_normals()
	var vault_mi := MeshInstance3D.new()
	vault_mi.name = "BridgeArchVaults"
	vault_mi.mesh = st_vault.commit()
	vault_mi.material_override = vault_mat
	_gen_root.add_child(vault_mi)

	st_ring.generate_normals()
	var ring_mi := MeshInstance3D.new()
	ring_mi.name = "BridgeArchVoussoirRings"
	ring_mi.mesh = st_ring.commit()
	ring_mi.material_override = LakesideBuilder.mat_marble()
	_gen_root.add_child(ring_mi)

	# Snow accumulation collars where the masonry piers meet the frozen lake surface
	var snow_mat := LakesideBuilder.mat_snow_thick()
	var pier_ts: Array[float] = []
	for a_idx in range(ARCH_COUNT):
		var ts := span_t0 + float(a_idx) * span_dt
		var te := ts + span_dt
		var ta0 := lerpf(ts, te, 0.14)
		var ta1 := lerpf(ts, te, 0.86)
		pier_ts.append((ts + ta0) * 0.5)
		pier_ts.append((ta1 + te) * 0.5)
	for pi in range(pier_ts.size()):
		var fr := _frame_at(pier_ts[pi])
		var pc: Vector3 = fr["pos"]
		var right: Vector3 = fr["right"]
		var hw := float(fr["hw"])
		for side: float in [-1.0, 1.0]:
			var sp := pc + right * (side * (hw + 0.05))
			sp.y = -1.25
			var mi := LakesideBuilder._add_sphere(
				_gen_root, sp, 0.55, Vector3(1.75, 0.30, 1.30), snow_mat,
				"PierSnowCollar_%02d" % pi, 10, 4
			)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _append_solid_abutment(st: SurfaceTool, t0: float, t1: float, steps: int, base_y: float) -> void:
	for i in range(steps):
		var a := lerpf(t0, t1, float(i) / float(steps))
		var b := lerpf(t0, t1, float(i + 1) / float(steps))
		var fa := _frame_at(a)
		var fb := _frame_at(b)
		var ca: Vector3 = fa["pos"]
		var cb: Vector3 = fb["pos"]
		var ra: Vector3 = fa["right"]
		var rb: Vector3 = fb["right"]
		var hwa := float(fa["hw"]) - 0.02
		var hwb := float(fb["hw"]) - 0.02

		for s: float in [-1.0, 1.0]:
			var top_a := Vector3(ca.x + ra.x * s * hwa, ca.y - 0.16, ca.z + ra.z * s * hwa)
			var top_b := Vector3(cb.x + rb.x * s * hwb, cb.y - 0.16, cb.z + rb.z * s * hwb)
			var bot_a := Vector3(top_a.x + ra.x * s * 0.16, base_y, top_a.z + ra.z * s * 0.16)
			var bot_b := Vector3(top_b.x + rb.x * s * 0.16, base_y, top_b.z + rb.z * s * 0.16)
			var out_n := (ra * s).normalized()
			LakesideBuilder._add_quad_oriented(
				st, top_a, top_b, bot_b, bot_a,
				Vector2(a * 12.0, 0.0), Vector2(b * 12.0, 0.0),
				Vector2(b * 12.0, 1.0), Vector2(a * 12.0, 1.0),
				out_n
			)

	# Cap far end (t == 1.0) cleanly with stone abutment face
	if t1 >= 0.999:
		var fe := _frame_at(1.0)
		var ce: Vector3 = fe["pos"]
		var re: Vector3 = fe["right"]
		var hwe := float(fe["hw"]) + 0.14
		var p_tl := Vector3(ce.x - re.x * hwe, ce.y - 0.16, ce.z - re.z * hwe)
		var p_tr := Vector3(ce.x + re.x * hwe, ce.y - 0.16, ce.z + re.z * hwe)
		var p_bl := Vector3(p_tl.x, base_y, p_tl.z)
		var p_br := Vector3(p_tr.x, base_y, p_tr.z)
		LakesideBuilder._add_quad_oriented(
			st, p_tl, p_tr, p_br, p_bl,
			Vector2(0.0, 0.0), Vector2(2.0, 0.0), Vector2(2.0, 1.0), Vector2(0.0, 1.0),
			fe["tan_xz"]
		)


func _append_bridge_arch_span(
	st_wall: SurfaceTool,
	st_vault: SurfaceTool,
	st_ring: SurfaceTool,
	t0: float,
	t1: float,
	base_y: float
) -> void:
	var segs := 14
	var spring_y := -1.16 # arch spring line right above frozen ice surface y=-1.2

	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var ta := lerpf(t0, t1, u0)
		var tb := lerpf(t0, t1, u1)
		var fa := _frame_at(ta)
		var fb := _frame_at(tb)
		var ca: Vector3 = fa["pos"]
		var cb: Vector3 = fb["pos"]
		var ra: Vector3 = fa["right"]
		var rb: Vector3 = fb["right"]
		var hwa := float(fa["hw"]) - 0.02
		var hwb := float(fb["hw"]) - 0.02

		# Semicircular arch soffit curve rising cleanly up under deck (leaving >= 0.42m keystone crown)
		var arch_max_a := ca.y - 0.44 - spring_y
		var arch_max_b := cb.y - 0.44 - spring_y
		var ya := spring_y + sin(u0 * PI) * arch_max_a
		var yb := spring_y + sin(u1 * PI) * arch_max_b

		# 1. Spandrel side walls above the arch curve on both East & West sides
		for s: float in [-1.0, 1.0]:
			var out_n := (ra * s).normalized()
			var top_a := Vector3(ca.x + ra.x * s * hwa, ca.y - 0.16, ca.z + ra.z * s * hwa)
			var top_b := Vector3(cb.x + rb.x * s * hwb, cb.y - 0.16, cb.z + rb.z * s * hwb)
			var arc_a := Vector3(ca.x + ra.x * s * hwa, ya, ca.z + ra.z * s * hwa)
			var arc_b := Vector3(cb.x + rb.x * s * hwb, yb, cb.z + rb.z * s * hwb)
			LakesideBuilder._add_quad_oriented(
				st_wall, top_a, top_b, arc_b, arc_a,
				Vector2(u0 * 2.0, 0.0), Vector2(u1 * 2.0, 0.0), Vector2(u1 * 2.0, 0.6), Vector2(u0 * 2.0, 0.6),
				out_n
			)

			# Projecting carved stone arch voussoir ring (券脸石) framing each arch opening
			var r_in_a := arc_a + out_n * 0.06
			var r_in_b := arc_b + out_n * 0.06
			var r_out_a := r_in_a + Vector3(0.0, 0.17, 0.0)
			var r_out_b := r_in_b + Vector3(0.0, 0.17, 0.0)
			LakesideBuilder._add_quad_oriented(
				st_ring, r_out_a, r_out_b, r_in_b, r_in_a,
				Vector2(u0 * 4.0, 0.0), Vector2(u1 * 4.0, 0.0), Vector2(u1 * 4.0, 0.25), Vector2(u0 * 4.0, 0.25),
				out_n
			)
			# Lower soffit edge of voussoir ring
			LakesideBuilder._add_quad_oriented(
				st_ring, arc_a, arc_b, r_in_b, r_in_a,
				Vector2(u0 * 4.0, 0.0), Vector2(u1 * 4.0, 0.0), Vector2(u1 * 4.0, 0.15), Vector2(u0 * 4.0, 0.15),
				Vector3.DOWN
			)

		# 2. Inner barrel vault ceiling spanning full bridge width underneath
		var v_la := Vector3(ca.x - ra.x * hwa, ya, ca.z - ra.z * hwa)
		var v_ra := Vector3(ca.x + ra.x * hwa, ya, ca.z + ra.z * hwa)
		var v_lb := Vector3(cb.x - rb.x * hwb, yb, cb.z - rb.z * hwb)
		var v_rb := Vector3(cb.x + rb.x * hwb, yb, cb.z + rb.z * hwb)
		LakesideBuilder._add_quad_oriented(
			st_vault, v_la, v_ra, v_rb, v_lb,
			Vector2(0.0, u0 * 2.0), Vector2(1.0, u0 * 2.0), Vector2(1.0, u1 * 2.0), Vector2(0.0, u1 * 2.0),
			Vector3.DOWN
		)

		# Pier foundation plinth down to base_y at arch spring edges
		if i == 0 or i == segs - 1:
			var px := ca if i == 0 else cb
			var pr := ra if i == 0 else rb
			var phw := hwa if i == 0 else hwb
			var py_top := ya if i == 0 else yb
			var p_n: Vector3 = fa["tan_xz"] if i == 0 else -fb["tan_xz"]
			var pl := Vector3(px.x - pr.x * phw, py_top, px.z - pr.z * phw)
			var p_r := Vector3(px.x + pr.x * phw, py_top, px.z + pr.z * phw)
			LakesideBuilder._add_quad_oriented(
				st_vault, pl, p_r, Vector3(p_r.x, base_y, p_r.z), Vector3(pl.x, base_y, pl.z),
				Vector2(0.0, 0.0), Vector2(2.0, 0.0), Vector2(2.0, 1.0), Vector2(0.0, 1.0),
				p_n
			)


# -------------------------------------------------------------------------
# 3. Carved White Marble Balustrades + GPU-Instanced Tripo Stone Lions
# -------------------------------------------------------------------------

func _build_bridge_balustrades_and_lions() -> void:
	var rail_holder := Node3D.new()
	rail_holder.name = "BridgeBalustrades"
	_gen_root.add_child(rail_holder)

	var post_count := 13 # 13 bays -> 14 posts per side!
	var has_glb_lion := AssetCatalog.has_asset("stone_lion")
	var lion_xforms: Array[Transform3D] = []
	var curb_curves: Array = []

	for side: float in [-1.0, 1.0]:
		var side_name := "East" if side > 0.0 else "West"
		var rail_pts: Array[Vector3] = []
		var rail_normals: Array[Vector3] = []
		var curb_base_pts := PackedVector3Array()
		var curb_crest_pts := PackedVector3Array()
		var curb_steps := 16
		for ci in range(curb_steps + 1):
			var ct := lerpf(0.06, 0.94, float(ci) / float(curb_steps))
			var cfr := _frame_at(ct)
			var cpos: Vector3 = cfr["pos"] + cfr["right"] * (side * (float(cfr["hw"]) - 0.58))
			curb_base_pts.append(cpos)
			curb_crest_pts.append(cpos + Vector3(0.0, 0.48, 0.0))

		for p_i in range(post_count + 1):
			var t := float(p_i) / float(post_count)
			var fr := _frame_at(t)
			var c: Vector3 = fr["pos"]
			var right: Vector3 = fr["right"]
			var tan_xz: Vector3 = fr["tan_xz"]
			var hw := float(fr["hw"]) - 0.14
			var post_pos := c + right * (side * hw)
			rail_pts.append(post_pos)
			rail_normals.append(right * side)

			# Place Tripo Hero Guardian Stone Lion on every post from index 1..post_count (skipping index 0
			# on East side where LakesidePromenade already places a corner post at (10.22, 4.0)!)
			var skip_first := (p_i == 0 and side > 0.0)
			if not skip_first:
				# Face lions inward across the bridge deck (matching docs/refs/02.jpeg!)
				var inward := -right * side
				var yaw_inward := atan2(inward.x, inward.z) + TRIPO_LION_YAW_FIX
				if has_glb_lion:
					lion_xforms.append(Transform3D(Basis(Vector3.UP, yaw_inward), post_pos))
				else:
					# Fallback procedural post if GLB unavailable
					var p_holder := Node3D.new()
					p_holder.position = post_pos
					p_holder.rotation.y = atan2(-tan_xz.z, tan_xz.x)
					rail_holder.add_child(p_holder)
					LakesideBuilder._build_balustrade_post(
						p_holder, Vector3.ZERO, (p_i % 2 == 1),
						PI * 0.5 if side > 0.0 else -PI * 0.5,
						LakesideBuilder.mat_marble(), LakesideBuilder.mat_marble_relief(),
						LakesideBuilder.mat_snow_thick(), "%sPost_%02d" % [side_name, p_i]
					)

		# Build carved marble rail panels between each pair of posts following the exact bridge camber
		for s_i in range(post_count):
			var a := rail_pts[s_i]
			var b := rail_pts[s_i + 1]
			var seg_vec := b - a
			var horiz_len := Vector2(seg_vec.x, seg_vec.z).length()
			var mid := (a + b) * 0.5
			var seg_yaw := atan2(-seg_vec.z, seg_vec.x)
			var slope_pitch := atan2(seg_vec.y, maxf(horiz_len, 0.01))

			var seg_node := Node3D.new()
			seg_node.name = "%sRailSeg_%02d" % [side_name, s_i]
			seg_node.position = mid
			seg_node.rotation = Vector3(0.0, seg_yaw, slope_pitch)
			rail_holder.add_child(seg_node)

			LakesideBuilder.build_balustrade_segment_into(
				seg_node,
				horiz_len,
				false,
				false,
				false,
				false,
				0.0,
				true,
				s_i + (100 if side > 0.0 else 0),
				true
			)

		curb_curves.append({
			"side": side_name,
			"rail_id": "Bridge%sCurvedRail" % side_name,
			"base_pts": curb_base_pts,
			"crest_pts": curb_crest_pts,
			"open_side": Vector3(side, 0.0, 0.0),
		})

	# Closed end railing at z = +38.0 (t = 1.0) so player walks safely to bridgehead overlook
	var end_fr := _frame_at(1.0)
	var end_c: Vector3 = end_fr["pos"]
	var end_r: Vector3 = end_fr["right"]
	var end_hw := float(end_fr["hw"]) - 0.14
	var end_p0 := end_c - end_r * end_hw
	var end_p1 := end_c + end_r * end_hw
	var end_dir := (end_p1 - end_p0)
	var end_len := end_dir.length()
	var end_yaw := atan2(-end_dir.z, end_dir.x)
	var end_seg := Node3D.new()
	end_seg.name = "BridgeEndCapRail"
	end_seg.position = end_c
	end_seg.rotation.y = end_yaw
	rail_holder.add_child(end_seg)
	LakesideBuilder.build_balustrade_segment_into(end_seg, end_len, false, false, false, false, 0.0, true, 999, true)
	# Center finial lion on end cap looking back northwest along the bridge!
	if has_glb_lion:
		var back_dir: Vector3 = -end_fr["tan_xz"]
		lion_xforms.append(Transform3D(Basis(Vector3.UP, atan2(back_dir.x, back_dir.z) + TRIPO_LION_YAW_FIX), end_c))

	# Batch all carved balustrade panels & snow caps into <= 4 clean static meshes!
	var batched_rails := Node3D.new()
	batched_rails.name = "BatchedBridgeBalustrades"
	_gen_root.add_child(batched_rails)
	var skips: Array[Node] = []
	CorridorBuilder.batch_subtree_meshes(
		rail_holder,
		skips,
		LakesideBuilder.LAKESIDE_NO_SHADOW_TOKENS,
		batched_rails,
		"BridgeRail"
	)

	_build_bridge_inner_curb_rails(curb_curves)

	# GPU-Instance all Hero Tripo Stone Lion pillars in 1 Draw Call (+ 1 shadow proxy MultiMesh)
	if has_glb_lion and not lion_xforms.is_empty():
		var data := AssetCatalog.extract_normalized_mesh_data("stone_lion", TRIPO_LION_HEIGHT, {
			"pbr_preset": "marble",
			"fallback_color": Color(0.77, 0.75, 0.71),
			"albedo_tint": Color(1.0, 1.0, 1.0),
			"snow_amount": 0.78,
			"snow_threshold": 0.56,
			"snow_softness": 0.22,
			"noise_scale": 0.76,
			"glint_strength": 0.14,
			"normal_scale": 0.56,
			"roughness_val": 0.66,
		})
		if not data.is_empty() and data.get("mesh") is Mesh:
			# Per-instance weathering variation + subtle natural pose/scale jitter
			var rng := RandomNumberGenerator.new()
			rng.seed = 20260218
			var final_xforms: Array[Transform3D] = []
			var custom_data: Array[Color] = []
			for idx in range(lion_xforms.size()):
				var base_xf: Transform3D = lion_xforms[idx]
				var yaw_jitter := rng.randf_range(-0.035, 0.035)
				var scale_jitter := 1.0 + rng.randf_range(-0.026, 0.026)
				var pos_jitter := Vector3(rng.randf_range(-0.008, 0.008), 0.0, rng.randf_range(-0.008, 0.008))
				var b := Basis(Vector3.UP, yaw_jitter) * base_xf.basis
				b = b.scaled(Vector3.ONE * scale_jitter)
				final_xforms.append(Transform3D(b, base_xf.origin + pos_jitter))
				custom_data.append(Color(
					rng.randf_range(0.20, 0.80),
					rng.randf_range(0.30, 0.72),
					rng.randf_range(0.30, 0.72),
					rng.randf()
				))

			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = data["mesh"] as Mesh
			mm.instance_count = final_xforms.size()
			for idx in range(final_xforms.size()):
				mm.set_instance_transform(idx, final_xforms[idx])
				mm.set_instance_custom_data(idx, custom_data[idx])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "BridgeStoneLions_MM"
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_gen_root.add_child(mmi)

			var pmm := MultiMesh.new()
			pmm.transform_format = MultiMesh.TRANSFORM_3D
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.30, 1.64, 0.30)
			pmm.mesh = pbox
			pmm.instance_count = final_xforms.size()
			for idx in range(final_xforms.size()):
				var xf: Transform3D = final_xforms[idx]
				pmm.set_instance_transform(idx, Transform3D(xf.basis, xf.origin + Vector3(0.0, 0.82, 0.0)))
			var pmmi := MultiMeshInstance3D.new()
			pmmi.name = "BridgeStoneLionShadowProxies_MM"
			pmmi.multimesh = pmm
			pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			_gen_root.add_child(pmmi)

			# Solid per-pillar colliders so snowskate & rider cannot clip bridge stone lion bases
			for idx in range(final_xforms.size()):
				var xf: Transform3D = final_xforms[idx]
				var lb := StaticBody3D.new()
				lb.name = "BridgeLionPostCollider_%02d" % idx
				var lc := CollisionShape3D.new()
				var lbox := BoxShape3D.new()
				lbox.size = Vector3(0.54, TRIPO_LION_HEIGHT, 0.43)
				lc.shape = lbox
				lc.position = Vector3(0.0, TRIPO_LION_HEIGHT * 0.5, 0.0)
				lb.add_child(lc)
				lb.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
				_gen_root.add_child(lb)


func _build_bridge_inner_curb_rails(curb_curves: Array) -> void:
	var curb_holder := Node3D.new()
	curb_holder.name = "BridgeCurbRails"
	_gen_root.add_child(curb_holder)
	var gr_holder := Node3D.new()
	gr_holder.name = "BridgeGrindRails"
	_gen_root.add_child(gr_holder)

	var marble := LakesideBuilder.mat_marble()
	var coping := LakesideBuilder.mat_marble_relief()

	for cc in curb_curves:
		var side_name := String(cc["side"])
		var base_pts: PackedVector3Array = cc["base_pts"]
		var crest_pts: PackedVector3Array = cc["crest_pts"]
		for i in range(base_pts.size() - 1):
			var p0 := base_pts[i]
			var p1 := base_pts[i + 1]
			var delta := p1 - p0
			var seg_len := delta.length()
			if seg_len < 0.05:
				continue
			var mid := (p0 + p1) * 0.5
			var dir := delta / seg_len
			var basis := Transform3D(Basis.IDENTITY, mid).looking_at(mid + dir, Vector3.UP).basis
			var sb := StaticBody3D.new()
			sb.name = "BridgeInnerCurb_%s_%02d" % [side_name, i]
			sb.transform = Transform3D(basis, mid)
			sb.add_to_group("ice_grind_rail")
			sb.set_meta("surface_type", "stone")
			curb_holder.add_child(sb)

			# Leave crisp recessed vertical masonry joints between visual stone blocks (colliders stay continuous)
			LakesideBuilder._add_chamfered_box(sb, Vector3(0.0, 0.23, 0.0), Vector3(0.14, 0.46, maxf(seg_len - 0.008, 0.08)), marble, "CurbBody", 0.014)
			LakesideBuilder._add_chamfered_box(sb, Vector3(0.0, 0.452, 0.0), Vector3(0.16, 0.056, maxf(seg_len - 0.006, 0.08)), coping, "CurbCoping", 0.010)

			var cs := CollisionShape3D.new()
			var bshape := BoxShape3D.new()
			bshape.size = Vector3(0.16, 0.49, seg_len + 0.06)
			cs.shape = bshape
			cs.position = Vector3(0.0, 0.245, 0.0)
			sb.add_child(cs)

		var gr := GrindRailScript.create_from_points(crest_pts, String(cc["rail_id"]), cc["open_side"], 0.88, 3.6)
		gr_holder.add_child(gr)
