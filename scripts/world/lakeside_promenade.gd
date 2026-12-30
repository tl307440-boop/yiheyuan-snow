@tool
extends Node3D
class_name LakesidePromenade

## Root assembler for the Summer Palace Lakeside Snowy Promenade & Scenic Viewing Terrace (V2.1).
## - Walkable snow promenade along +X beside Long Corridor (x in [+2.1, +10.5], z in [+4.0, -52.0])
## - Scenic viewing terrace at z in [-52.0, -68.0], x in [-4.0, +14.0], floor y = 0.0
## - Granite ashlar embankment dropping to frozen Kunming Lake ice at y = -1.2
## - Carved white marble balustrades (balustrade_segment.tscn) + Tripo Hero Stone Lion MultiMesh
## - CC0 Poly Haven scanned rock GLBs (AssetCatalog + MultiMeshInstance3D) with procedural Taihu fallback
## - Hero gnarled weeping willows at (9.5, 0, -34) and (12.5, 0, -58) with Poly Haven bark PBR + wind sway
## - Spatial North/South static batching keeping < 45 total meshes & < 160K rendered tris!
## - All walkable snow ground colliders set metadata surface_type = "snow".

const SCENE_BALUSTRADE := "res://scenes/modular/balustrade_segment.tscn"
const GrindRailScript := preload("res://scripts/world/grind_rail.gd")
const TRIPO_LION_HEIGHT := 1.78
const TRIPO_LION_YAW_FIX := -PI * 0.5 # stone_lion.glb faces +X natively -> -PI/2 aligns front to +Z

var _gen_root: Node3D = null
var _lion_post_transforms: Array[Transform3D] = []


func _ready() -> void:
	rebuild()


func rebuild() -> void:
	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
		remove_child(_gen_root)
	_gen_root = Node3D.new()
	_gen_root.name = "GeneratedLakesidePromenade"
	add_child(_gen_root)
	_lion_post_transforms.clear()

	# Two spatial containers so looking out over the viewing deck frustum-culls the North promenade!
	var north_zone := Node3D.new()
	north_zone.name = "PromenadeZoneNorth"
	_gen_root.add_child(north_zone)

	var south_zone := Node3D.new()
	south_zone.name = "PromenadeZoneSouth"
	_gen_root.add_child(south_zone)

	_build_snow_ground_and_colliders(north_zone, south_zone)
	_build_granite_embankment_perimeter(north_zone, south_zone)
	_build_marble_balustrades(north_zone, south_zone)
	_build_weeping_willows(north_zone, south_zone)
	_build_left_courtyard_backdrop(north_zone)
	_build_snow_drifts(north_zone, south_zone)

	# Batch North & South static procedural geometry separately for crisp frustum culling (< 32 meshes!)
	var north_batch := Node3D.new()
	north_batch.name = "BatchedNorthMeshes"
	north_zone.add_child(north_batch)
	var north_skips: Array[Node] = [north_batch]
	CorridorBuilder.batch_subtree_meshes(
		north_zone,
		north_skips,
		LakesideBuilder.LAKESIDE_NO_SHADOW_TOKENS,
		north_batch,
		"LakesideNorth"
	)

	var south_batch := Node3D.new()
	south_batch.name = "BatchedSouthMeshes"
	south_zone.add_child(south_batch)
	var south_skips: Array[Node] = [south_batch]
	CorridorBuilder.batch_subtree_meshes(
		south_zone,
		south_skips,
		LakesideBuilder.LAKESIDE_NO_SHADOW_TOKENS,
		south_batch,
		"LakesideSouth"
	)

	# Mount GPU-instanced Tripo Hero Stone Lions (1 draw call!) & CC0 Poly Haven scanned rocks (<= 3 draw calls!)
	_mount_instanced_hero_stone_lions()
	_build_scanned_rocks_and_boulders()
	_build_balustrade_grind_rails()


func _build_balustrade_grind_rails() -> void:
	var rail_holder := Node3D.new()
	rail_holder.name = "BalustradeGrindRails"
	_gen_root.add_child(rail_holder)

	var specs := [
		["PromenadeEastSouthRail", Vector3(10.22, 0.975, 3.1), Vector3(10.22, 0.975, -28.6), Vector3(1.0, 0.0, 0.0)],
		["PromenadeEastNorthRail", Vector3(10.22, 0.975, -31.8), Vector3(10.22, 0.975, -51.4), Vector3(1.0, 0.0, 0.0)],
		["TerraceEastBalustradeRail", Vector3(13.72, 0.975, -53.1), Vector3(13.72, 0.975, -66.8), Vector3(1.0, 0.0, 0.0)],
		["TerraceFrontEastBalustradeRail", Vector3(13.0, 0.975, -67.72), Vector3(7.2, 0.975, -67.72), Vector3(0.0, 0.0, -1.0)],
	]
	for sp in specs:
		var gr := GrindRailScript.create_from_points(
			PackedVector3Array([sp[1], sp[2]]),
			String(sp[0]),
			sp[3],
			0.88,
			3.4
		)
		rail_holder.add_child(gr)


# -------------------------------------------------------------------------
# 1. Thick Powdery Snow Ground (y = 0.0) & "snow" Surface Colliders
# -------------------------------------------------------------------------

func _build_snow_ground_and_colliders(north_zone: Node3D, south_zone: Node3D) -> void:
	var snow_mat := LakesideBuilder.mat_snow_thick()
	var earth_mat := LakesideBuilder.mat_granite_mortar()

	# Format: [name, min_x, max_x, min_z, max_z, top_y, walkable_snow_collider, is_south]
	# Ends flush at z = +4.0 so south promenade connects seamlessly into BridgeApproach (x in [2.5, 10.0], z = +4.0..+38.0)
	var ground_strips := [
		["PromenadeMainSnow", 2.22, 10.50, -52.0, 4.0, 0.0, true, false],
		["TerraceEastApronSnow", 2.78, 14.00, -58.0, -52.0, 0.0, true, true],
		["ViewingTerraceFrontSnow", -4.00, 14.00, -68.0, -58.0, 0.0, true, true],
		["TerraceWestWingSnow", -4.00, -2.78, -58.0, -52.0, 0.0, true, true],
		["WestCourtyardSnow", -12.50, -2.22, -52.0, 4.0, -0.02, true, false],
	]

	var snow_body := StaticBody3D.new()
	snow_body.name = "LakesideSnowGroundCollider"
	snow_body.set_meta("surface_type", "snow")
	_gen_root.add_child(snow_body)

	var rng := RandomNumberGenerator.new()
	rng.seed = 314159

	for strip in ground_strips:
		var sname: String = strip[0]
		var x0: float = strip[1]
		var x1: float = strip[2]
		var z0: float = strip[3]
		var z1: float = strip[4]
		var ty: float = strip[5]
		var add_col: bool = strip[6]
		var is_south: bool = strip[7]
		var target_zone := south_zone if is_south else north_zone

		var w := x1 - x0
		var d := z1 - z0
		var cx := (x0 + x1) * 0.5
		var cz := (z0 + z1) * 0.5

		var mi := MeshInstance3D.new()
		mi.name = sname
		var spacing := 2.4 if sname == "WestCourtyardSnow" else 0.40
		mi.mesh = _create_snow_ground_patch(w, d, rng, spacing)
		if sname == "PromenadeMainSnow":
			_gen_root.set_meta("snow_cell_spacing", spacing)
		mi.material_override = snow_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(cx, ty, cz)
		target_zone.add_child(mi)

		# Solid foundation backing dropped cleanly below max snow groove depression (-0.085m)
		var sub := MeshInstance3D.new()
		sub.name = "%s_Base" % sname
		var bm := BoxMesh.new()
		bm.size = Vector3(w - 0.04, 1.24, d - 0.04)
		sub.mesh = bm
		sub.material_override = earth_mat
		sub.position = Vector3(cx, ty - 0.73, cz)
		target_zone.add_child(sub)

		if add_col:
			var col := CollisionShape3D.new()
			col.name = "%s_Col" % sname
			var box := BoxShape3D.new()
			box.size = Vector3(w, 0.30, d)
			col.shape = box
			col.position = Vector3(cx, ty - 0.15, cz)
			snow_body.add_child(col)


static func _create_snow_ground_patch(width: float, depth: float, rng: RandomNumberGenerator, cell_spacing: float = 0.40) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Subdivided walkable snow patches (~0.40m spacing) support smooth vertex groove displacement!
	var sx := clampi(int(ceil(width / cell_spacing)), 2, 56)
	var sz := clampi(int(ceil(depth / cell_spacing)), 2, 160)
	var p0_r := rng.randf_range(0.0, TAU)
	var p1_r := rng.randf_range(0.0, TAU)

	var grid: Array = []
	for iz in range(sz + 1):
		var tz := float(iz) / float(sz)
		var z := lerpf(-depth * 0.5, depth * 0.5, tz)
		var row: Array = []
		for ix in range(sx + 1):
			var tx := float(ix) / float(sx)
			var x := lerpf(-width * 0.5, width * 0.5, tx)
			var interior := sin(tx * PI) * sin(tz * PI)
			var ripple := (
				0.013 * sin(x * 0.55 + z * 0.38 + p0_r)
				+ 0.007 * cos(x * 1.15 - z * 0.82 + p1_r)
			) * interior
			row.append(Vector3(x, ripple, z))
		grid.append(row)

	for iz in range(sz):
		for ix in range(sx):
			var p0: Vector3 = grid[iz][ix]
			var p1: Vector3 = grid[iz][ix + 1]
			var p2: Vector3 = grid[iz + 1][ix + 1]
			var p3: Vector3 = grid[iz + 1][ix]
			var n := (p2 - p0).cross(p1 - p0).normalized()
			if n.y < 0.0:
				n = -n
			LakesideBuilder._add_quad_oriented(
				st, p0, p1, p2, p3,
				Vector2(float(ix) / sx * (width * 0.25), float(iz) / sz * (depth * 0.25)),
				Vector2(float(ix + 1) / sx * (width * 0.25), float(iz) / sz * (depth * 0.25)),
				Vector2(float(ix + 1) / sx * (width * 0.25), float(iz + 1) / sz * (depth * 0.25)),
				Vector2(float(ix) / sx * (width * 0.25), float(iz + 1) / sz * (depth * 0.25)),
				n
			)

	st.generate_normals()
	return st.commit()


# -------------------------------------------------------------------------
# 2. Granite Ashlar Stone Embankment Wall (y = 0.0 down to lake ice y = -1.2 / -1.38)
# -------------------------------------------------------------------------

func _build_granite_embankment_perimeter(north_zone: Node3D, south_zone: Node3D) -> void:
	var n_holder := Node3D.new()
	n_holder.name = "GraniteEmbankmentsNorth"
	north_zone.add_child(n_holder)

	var s_holder := Node3D.new()
	s_holder.name = "GraniteEmbankmentsSouth"
	south_zone.add_child(s_holder)

	LakesideBuilder.build_granite_embankment_strip(n_holder, Vector2(10.5, 4.0), Vector2(10.5, -52.0), Vector2(1.0, 0.0), 0.0, -1.38, "EmbankmentEastMain")
	LakesideBuilder.build_granite_embankment_strip(n_holder, Vector2(-4.0, -52.0), Vector2(-12.5, -52.0), Vector2(0.0, -1.0), 0.0, -1.38, "EmbankmentCourtyardSouth")
	LakesideBuilder.build_granite_embankment_strip(n_holder, Vector2(-12.5, -52.0), Vector2(-12.5, 4.0), Vector2(-1.0, 0.0), 0.0, -1.38, "EmbankmentCourtyardWest")
	LakesideBuilder.build_granite_embankment_strip(n_holder, Vector2(-12.5, 4.0), Vector2(-2.22, 4.0), Vector2(0.0, 1.0), 0.0, -1.38, "EmbankmentNorthCap")

	LakesideBuilder.build_granite_embankment_strip(s_holder, Vector2(10.5, -52.0), Vector2(14.0, -52.0), Vector2(0.0, 1.0), 0.0, -1.38, "EmbankmentEastBastionStep")
	LakesideBuilder.build_granite_embankment_strip(s_holder, Vector2(14.0, -52.0), Vector2(14.0, -68.0), Vector2(1.0, 0.0), 0.0, -1.38, "EmbankmentTerraceEast")
	# Leave a 3.2 m ice-stair opening on the south terrace (x in [3.4, 6.6]).
	LakesideBuilder.build_granite_embankment_strip(s_holder, Vector2(14.0, -68.0), Vector2(6.6, -68.0), Vector2(0.0, -1.0), 0.0, -1.38, "EmbankmentTerraceSouthEast")
	LakesideBuilder.build_granite_embankment_strip(s_holder, Vector2(3.4, -68.0), Vector2(-4.0, -68.0), Vector2(0.0, -1.0), 0.0, -1.38, "EmbankmentTerraceSouthWest")
	# West terrace embankment leaves x = -4.0, z in [-56.0, -66.0] 100% open to MarbleBoatPier!
	LakesideBuilder.build_granite_embankment_strip(s_holder, Vector2(-4.0, -68.0), Vector2(-4.0, -66.0), Vector2(-1.0, 0.0), 0.0, -1.38, "EmbankmentTerraceWestSouth")
	LakesideBuilder.build_granite_embankment_strip(s_holder, Vector2(-4.0, -56.0), Vector2(-4.0, -52.0), Vector2(-1.0, 0.0), 0.0, -1.38, "EmbankmentTerraceWestNorth")


# -------------------------------------------------------------------------
# 3. Carved White Marble Balustrades (balustrade_segment.tscn) + Tripo Stone Lions
# -------------------------------------------------------------------------

func _build_marble_balustrades(north_zone: Node3D, south_zone: Node3D) -> void:
	var n_holder := Node3D.new()
	n_holder.name = "MarbleBalustradesNorth"
	north_zone.add_child(n_holder)

	var s_holder := Node3D.new()
	s_holder.name = "MarbleBalustradesSouth"
	south_zone.add_child(s_holder)

	var bal_scene: PackedScene = null
	if ResourceLoader.exists(SCENE_BALUSTRADE):
		var loaded := load(SCENE_BALUSTRADE)
		if loaded is PackedScene:
			bal_scene = loaded

	var use_glb_lions := AssetCatalog.has_asset("stone_lion")

	# 1) East lakeside edge beside corridor: z = +4.00..-52.22 (south opening z=+4.0, x in [+2.5,+10.0] left open to BridgeApproach!)
	_place_balustrade_run(
		n_holder, bal_scene,
		Vector2(10.22, 4.00), Vector2(10.22, -52.22),
		23, [14], PI, "EastPromenadeRail", true, true, use_glb_lions
	)

	# 2) Bastion flare step: corner lion at (13.72, -52.22)
	_place_balustrade_run(
		s_holder, bal_scene,
		Vector2(10.22, -52.22), Vector2(13.72, -52.22),
		2, [2], 0.0, "BastionFlareRail", false, true, use_glb_lions
	)

	# 3) East viewing terrace edge: panoramic SE corner hero lion at (13.72, -67.72)
	_place_balustrade_run(
		s_holder, bal_scene,
		Vector2(13.72, -52.22), Vector2(13.72, -67.72),
		6, [6], PI, "TerraceEastRail", false, true, use_glb_lions
	)

	# 4) Panoramic front viewing terrace edge: 3 prominent Tripo guardian stone lions facing viewing deck!
	_place_balustrade_run(
		s_holder, bal_scene,
		Vector2(13.72, -67.72), Vector2(6.6, -67.72),
		3, [3], PI, "TerraceFrontRailEast", false, true, use_glb_lions
	)
	_place_balustrade_run(
		s_holder, bal_scene,
		Vector2(3.4, -67.72), Vector2(-3.72, -67.72),
		3, [1, 3], PI, "TerraceFrontRailWest", true, true, use_glb_lions
	)

	# 5) West viewing terrace edge: clean 10m unobstructed opening at z in [-56.0, -66.0] to MarbleBoatPier!
	_place_balustrade_run(
		s_holder, bal_scene,
		Vector2(-3.72, -67.72), Vector2(-3.72, -66.00),
		1, [], PI, "TerraceWestRailSouth", false, true, use_glb_lions
	)
	_place_balustrade_run(
		s_holder, bal_scene,
		Vector2(-3.72, -56.00), Vector2(-3.72, -52.22),
		2, [], PI, "TerraceWestRailNorth", true, true, use_glb_lions
	)


func _place_balustrade_run(
	parent: Node3D,
	bal_scene: PackedScene,
	start_xz: Vector2,
	end_xz: Vector2,
	count: int,
	lion_post_indices: Array,
	lion_local_yaw: float,
	run_name: String,
	include_first_post: bool = true,
	include_last_post: bool = true,
	defer_glb_lions: bool = false
) -> void:
	var run_node := Node3D.new()
	run_node.name = run_name
	parent.add_child(run_node)

	var delta := end_xz - start_xz
	var total_len := delta.length()
	var seg_len := total_len / float(count)
	var dir := delta / total_len
	var yaw := atan2(-dir.y, dir.x)

	for i in range(count):
		var p0 := start_xz + dir * (seg_len * float(i))
		var p1 := start_xz + dir * (seg_len * float(i + 1))
		var mid := (p0 + p1) * 0.5

		var want_start := (i > 0) or include_first_post
		var want_end := (i == count - 1) and include_last_post
		var start_lion := want_start and lion_post_indices.has(i)
		var end_lion := want_end and lion_post_indices.has(count)

		if defer_glb_lions and start_lion:
			var world_yaw := yaw + lion_local_yaw + TRIPO_LION_YAW_FIX
			_lion_post_transforms.append(Transform3D(Basis(Vector3.UP, world_yaw), Vector3(p0.x, 0.0, p0.y)))
		if defer_glb_lions and end_lion:
			var world_yaw_e := yaw + lion_local_yaw + TRIPO_LION_YAW_FIX
			_lion_post_transforms.append(Transform3D(Basis(Vector3.UP, world_yaw_e), Vector3(p1.x, 0.0, p1.y)))

		var seg: LakesideBuilder
		if bal_scene != null:
			seg = bal_scene.instantiate() as LakesideBuilder
		else:
			seg = LakesideBuilder.new()

		seg.name = "%s_%02d" % [run_name, i]
		seg.position = Vector3(mid.x, 0.0, mid.y)
		seg.rotation.y = yaw
		seg.segment_length = seg_len
		seg.include_start_post = want_start
		seg.include_end_post = want_end
		seg.start_post_lion = start_lion
		seg.end_post_lion = end_lion
		seg.lion_facing_yaw = lion_local_yaw
		seg.build_collider = true
		seg.defer_lion_posts = defer_glb_lions
		seg.segment_seed = i + run_name.hash()
		run_node.add_child(seg)
		seg.rebuild()


func _mount_instanced_hero_stone_lions() -> void:
	if _lion_post_transforms.is_empty() or not AssetCatalog.has_asset("stone_lion"):
		return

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
	if data.is_empty() or not (data.get("mesh") is Mesh):
		return

	# Per-instance weathering variation + subtle natural pose/scale jitter
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260217
	var final_xforms: Array[Transform3D] = []
	var custom_data: Array[Color] = []
	for i in range(_lion_post_transforms.size()):
		var base_xf: Transform3D = _lion_post_transforms[i]
		var yaw_jitter := rng.randf_range(-0.035, 0.035)
		var scale_jitter := 1.0 + rng.randf_range(-0.028, 0.028)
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
	for i in range(final_xforms.size()):
		mm.set_instance_transform(i, final_xforms[i])
		mm.set_instance_custom_data(i, custom_data[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "HeroStoneLionPillars_MM"
	mmi.multimesh = mm
	# Render sculpted 14.7K-tri lions once in color pass; lightweight 12-tri shadow proxy casts exact pillar shadows!
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gen_root.add_child(mmi)

	# Dedicated box colliders matching each Tripo Hero Stone Lion post & pedestal (0.56 x 1.78 x 0.44)
	for i in range(final_xforms.size()):
		var xf: Transform3D = final_xforms[i]
		var l_body := StaticBody3D.new()
		l_body.name = "HeroLionPostCollider_%02d" % i
		var l_col := CollisionShape3D.new()
		var l_box := BoxShape3D.new()
		l_box.size = Vector3(0.56, TRIPO_LION_HEIGHT, 0.44)
		l_col.shape = l_box
		l_col.position = Vector3(0.0, TRIPO_LION_HEIGHT * 0.5, 0.0)
		l_body.add_child(l_col)
		l_body.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		_gen_root.add_child(l_body)

	# Lightweight 12-tri box shadow proxy per hero lion pillar (cuts ~176K redundant shadow-cascade tris!)
	var proxy_mm := MultiMesh.new()
	proxy_mm.transform_format = MultiMesh.TRANSFORM_3D
	var pbox := BoxMesh.new()
	pbox.size = Vector3(0.30, 1.68, 0.30)
	proxy_mm.mesh = pbox
	proxy_mm.instance_count = final_xforms.size()
	for i in range(final_xforms.size()):
		var t: Transform3D = final_xforms[i]
		proxy_mm.set_instance_transform(i, Transform3D(t.basis, t.origin + Vector3(0.0, 0.84, 0.0)))
	var proxy_mmi := MultiMeshInstance3D.new()
	proxy_mmi.name = "HeroStoneLionShadowProxies_MM"
	proxy_mmi.multimesh = proxy_mm
	proxy_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_gen_root.add_child(proxy_mmi)


# -------------------------------------------------------------------------
# 4. CC0 Poly Haven Scanned Garden & Shoreline Rocks (with procedural Taihu fallback)
# -------------------------------------------------------------------------

func _build_scanned_rocks_and_boulders() -> void:
	var holder := Node3D.new()
	holder.name = "ScannedRocksAndBoulders"
	_gen_root.add_child(holder)

	# Check hot-swap taihu_rock.glb first, then our 3 bundled CC0 Poly Haven scanned rock GLBs!
	var slot_garden := "taihu_rock" if AssetCatalog.has_asset("taihu_rock") else "rock_garden_01"
	var slot_boulder := "rock_boulder_01"
	var slot_shore := "rock_shore_01"

	var have_scanned := (
		AssetCatalog.has_asset(slot_garden)
		or AssetCatalog.has_asset(slot_boulder)
		or AssetCatalog.has_asset(slot_shore)
	)

	# [slot, pos, target_height, yaw, scale_mul, add_collider, cast_shadow]
	var rock_placements := [
		# Promenade & Viewing Terrace focal garden rocks (strictly off walking paths, pier opening z in [-56,-66], & bridge opening z=+4!)
		[slot_shore, Vector3(8.85, -0.04, -7.2), 1.15, 0.4, Vector3(1.0, 1.0, 1.0), true, true],
		[slot_garden, Vector3(8.70, -0.05, -17.0), 1.08, 1.7, Vector3(0.95, 1.0, 0.95), true, true],
		[slot_shore, Vector3(8.20, -0.05, -37.4), 1.18, 2.5, Vector3(1.05, 1.0, 1.0), true, true],
		[slot_garden, Vector3(11.75, -0.05, -53.8), 0.96, 4.1, Vector3(0.90, 0.95, 0.90), true, true],
		[slot_shore, Vector3(-4.65, -0.06, -46.5), 1.05, 5.2, Vector3(0.90, 0.95, 0.90), true, true],

		# Courtyard left-side scholar rocks (matching 04.jpeg foreground left!)
		[slot_shore, Vector3(-3.85, -0.06, -3.2), 1.32, 0.9, Vector3(1.0, 1.08, 1.0), true, true],
		[slot_garden, Vector3(-5.15, -0.06, -19.0), 1.25, 2.8, Vector3(0.95, 1.0, 0.95), true, true],
		[slot_garden, Vector3(-4.55, -0.06, -37.5), 1.15, 4.6, Vector3(0.92, 1.0, 0.92), true, true],

		# Low snow-capped shoreline boulders sitting on frozen Kunming Lake ice outside embankment (04.jpeg right!)
		[slot_boulder, Vector3(11.75, -1.24, -18.5), 0.68, 0.7, Vector3(0.82, 0.95, 0.78), true, false],
		[slot_shore, Vector3(12.10, -1.24, -32.2), 0.78, 2.3, Vector3(1.15, 0.85, 1.05), true, false],
		[slot_garden, Vector3(11.45, -1.22, -35.8), 0.62, 3.9, Vector3(0.95, 0.85, 0.95), true, false],
		[slot_boulder, Vector3(15.30, -1.24, -56.2), 0.72, 1.4, Vector3(0.85, 0.95, 0.82), true, false],
	]

	if not have_scanned:
		# Clean standalone procedural Taihu rock fallback if no .glb files are present
		for i in range(rock_placements.size()):
			var rp: Array = rock_placements[i]
			var h: float = float(rp[2])
			LakesideBuilder.build_taihu_rock_cluster(holder, rp[1], Vector3(h, h, h), 11 + i * 13, "FallbackTaihu_%02d" % i, bool(rp[5]))
		return

	# Group scanned rock placements by (slot, cast_shadow) for ultra-clean MultiMeshInstance3D GPU instancing!
	var groups: Dictionary = {}
	var mesh_cache: Dictionary = {}
	for i in range(rock_placements.size()):
		var rp: Array = rock_placements[i]
		var slot: String = String(rp[0])
		if not AssetCatalog.has_asset(slot):
			slot = slot_garden if AssetCatalog.has_asset(slot_garden) else slot_boulder
		if not AssetCatalog.has_asset(slot):
			continue
		var pos: Vector3 = rp[1]
		var target_h: float = float(rp[2])
		var yaw: float = float(rp[3])
		var smul: Vector3 = rp[4]
		var add_col: bool = bool(rp[5])
		var shadow_on: bool = bool(rp[6])

		if not mesh_cache.has(slot):
			mesh_cache[slot] = AssetCatalog.extract_normalized_mesh_data(slot, 1.0, {
				"albedo_tint": Color(0.92, 0.91, 0.90),
				"snow_amount": 0.84,
				"snow_threshold": 0.44,
				"snow_softness": 0.24,
				"noise_scale": 0.70,
				"glint_strength": 0.14,
				"normal_scale": 1.05,
				"roughness_val": 0.88,
			})
		var slot_data: Dictionary = mesh_cache[slot]
		if slot_data.is_empty() or not (slot_data.get("mesh") is Mesh):
			continue

		var gkey := "%s_%d" % [slot, 1 if shadow_on else 0]
		if not groups.has(gkey):
			groups[gkey] = {
				"slot": slot,
				"shadow": shadow_on,
				"xforms": [] as Array[Transform3D],
			}
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled_local(smul * target_h), pos)
		(groups[gkey]["xforms"] as Array).append(xf)

		if add_col:
			var mesh_aabb := (slot_data["mesh"] as Mesh).get_aabb()
			var col_scale := smul * target_h
			var body := StaticBody3D.new()
			body.name = "RockCollider_%02d" % i
			body.position = pos
			body.rotation.y = yaw
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(
				maxf(0.25, mesh_aabb.size.x * col_scale.x * 0.94),
				maxf(0.25, mesh_aabb.size.y * col_scale.y * 0.95),
				maxf(0.25, mesh_aabb.size.z * col_scale.z * 0.94)
			)
			col.shape = box
			var center_local := mesh_aabb.position + mesh_aabb.size * 0.5
			col.position = Vector3(center_local.x * col_scale.x, center_local.y * col_scale.y, center_local.z * col_scale.z)
			body.add_child(col)
			holder.add_child(body)

	for gkey in groups.keys():
		var g: Dictionary = groups[gkey]
		var slot: String = g["slot"]
		var shadow_on: bool = g["shadow"]
		var xforms: Array = g["xforms"]
		if xforms.is_empty():
			continue

		var mesh_data: Dictionary = mesh_cache[slot]

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_data["mesh"] as Mesh
		mm.instance_count = xforms.size()
		for idx in range(xforms.size()):
			mm.set_instance_transform(idx, xforms[idx] as Transform3D)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "ScannedRocks_%s_MM" % gkey
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mmi)


func _build_snow_drifts(north_zone: Node3D, south_zone: Node3D) -> void:
	var snow_mat := LakesideBuilder.mat_snow_thick()
	# Soft pillowy banked snowdrifts seamlessly sunk along the foot of the balustrade (lean 8x4 spheres!)
	var drift_positions := [
		[Vector3(9.75, -0.10, -2.0), Vector3(1.05, 0.32, 4.2), false],
		[Vector3(9.75, -0.10, -13.5), Vector3(1.10, 0.34, 4.8), false],
		[Vector3(9.75, -0.10, -24.5), Vector3(1.05, 0.32, 4.5), false],
		[Vector3(9.72, -0.10, -44.0), Vector3(1.05, 0.34, 5.2), false],
		[Vector3(13.20, -0.10, -63.0), Vector3(1.00, 0.32, 4.2), true],
		[Vector3(5.00, -0.10, -67.25), Vector3(5.40, 0.32, 1.05), true],
		[Vector3(-0.60, -0.10, -67.25), Vector3(3.80, 0.30, 1.00), true],
	]
	for idx in range(drift_positions.size()):
		var dp: Array = drift_positions[idx]
		var target_zone := south_zone if bool(dp[2]) else north_zone
		LakesideBuilder._add_sphere(target_zone, dp[0], 0.55, dp[1], snow_mat, "BalustradeSnowDrift_%02d" % idx, 8, 4)


# -------------------------------------------------------------------------
# 5. Hero Gnarled Weeping Willows (垂柳)
# -------------------------------------------------------------------------

func _build_weeping_willows(north_zone: Node3D, south_zone: Node3D) -> void:
	# 1. Hero gnarled weeping willow at (9.5, 0.0, -34.0) leaning gracefully out over frozen Kunming Lake!
	LakesideBuilder.build_weeping_willow(
		north_zone,
		Vector3(9.5, 0.0, -34.0),
		Vector2(0.96, -0.28),
		1.12,
		1,
		"HeroWeepingWillow_Primary",
		true
	)

	# 2. Second weeping willow near (12.5, 0.0, -58.0) framing the viewing terrace & frozen lake!
	LakesideBuilder.build_weeping_willow(
		south_zone,
		Vector3(12.5, 0.0, -58.0),
		Vector2(0.84, -0.54),
		1.02,
		2,
		"WeepingWillow_Terrace",
		true
	)


# -------------------------------------------------------------------------
# 6. West Courtyard Backdrop (Grey Garden Wall + Winter Trees matching 04.jpeg left side)
# -------------------------------------------------------------------------

func _build_left_courtyard_backdrop(north_zone: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "WestCourtyardBackdrop"
	north_zone.add_child(holder)

	LakesideBuilder.build_courtyard_garden_wall(holder, -11.6, 3.8, -51.5, 2.35)

	LakesideBuilder.build_weeping_willow(
		holder,
		Vector3(-9.4, -0.02, -13.5),
		Vector2(0.88, -0.45),
		0.92,
		3,
		"CourtyardWinterTree_North",
		true
	)
	LakesideBuilder.build_weeping_willow(
		holder,
		Vector3(-9.8, -0.02, -39.0),
		Vector2(0.92, 0.38),
		0.96,
		4,
		"CourtyardWinterTree_South",
		true
	)
