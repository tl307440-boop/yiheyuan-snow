@tool
extends Node3D
class_name MarbleBoatPier

## Walkable snowy stone quay connecting to LakesidePromenade's west terrace opening
## (x = -4.0, z in [-56.0, -66.0]) and extending out to x = -32.0, z in [-54.0, -72.0].
## Moors Qingyanfang (Marble Boat, marble_boat.glb) at (-22.0, -1.2, -76.5) with
## waterline ice-crack collar, pier lanterns, and `set_night_lighting(level: float) -> void`.

const GLB_MARBLE_BOAT := "res://TripoModels/MarbleBoat/MarbleBoat.glb"
const GLB_MARBLE_BOAT_META := "res://TripoModels/MarbleBoat/marble_boat_meta.json"
const GLB_MARBLE_BOAT_FALLBACK := "res://assets/models/landmarks/marble_boat.glb"
const SCENE_BALUSTRADE := "res://scenes/modular/balustrade_segment.tscn"
const SCENE_LAMP_STAND := "res://scenes/props/landmark_lamp_stand.tscn"
const SeatAnchorScript := preload("res://scripts/world/seat_anchor.gd")
const SHADER_SNOW := "res://assets/shaders/snow_accumulate.gdshader"

const SNOW_DIFF_PATH := "res://assets/textures/pbr/snow/snow_diff.jpg"
const SNOW_NOR_PATH := "res://assets/textures/pbr/snow/snow_nor_gl.png"
const SNOW_RGH_PATH := "res://assets/textures/pbr/snow/snow_rough.png"
const GRANITE_DIFF_PATH := "res://assets/textures/pbr/granite/granite_diff.jpg"
const GRANITE_NOR_PATH := "res://assets/textures/pbr/granite/granite_nor_gl.png"
const GRANITE_RGH_PATH := "res://assets/textures/pbr/granite/granite_rough.png"
const ICE_TEX_PATH := "res://assets/textures/environment/tex_kunming_ice.jpeg"

const PIER_MIN_X := -32.0
const PIER_MAX_X := -4.0
const PIER_MIN_Z := -72.0
const PIER_MAX_Z := -54.0
const LAKE_ICE_Y := -1.2

const BOAT_POS := Vector3(-22.0, -1.2, -78.4)
const BOAT_YAW := -1.326 # -76 deg: bow points ENE toward Kunming Lake & Longevity Hill (ref 03.jpeg)

var _gen_root: Node3D = null
var _boat_window_mats: Array[StandardMaterial3D] = []
var _boat_glass_mats: Array[StandardMaterial3D] = []
var _boat_snow_mats: Array[ShaderMaterial] = []
var _pier_lamp_stands: Array[Node] = []
var _pier_lamp_lights: Array[OmniLight3D] = []
var _night_lights: Array[Dictionary] = [] # { light: OmniLight3D, max_energy: float }
var _current_night_level: float = 0.0


func _ready() -> void:
	rebuild()
	set_night_lighting(_current_night_level)


func rebuild() -> void:
	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
		remove_child(_gen_root)
	_gen_root = Node3D.new()
	_gen_root.name = "GeneratedMarbleBoatPier"
	add_child(_gen_root)

	_boat_window_mats.clear()
	_boat_glass_mats.clear()
	_boat_snow_mats.clear()
	_pier_lamp_stands.clear()
	_pier_lamp_lights.clear()
	_night_lights.clear()

	_build_quay_deck_and_embankment()
	_build_pier_balustrades_and_lanterns()
	_mount_marble_boat_and_ice_ring()
	_batch_static_pier_geometry()


func set_night_lighting(level: float) -> void:
	_current_night_level = clampf(level, 0.0, 1.0)
	var t := _smoothstep(0.08, 0.78, _current_night_level)

	for wm in _boat_window_mats:
		if wm != null:
			wm.emission_enabled = t > 0.005
			wm.emission_energy_multiplier = lerpf(0.0, 2.8, t)
			wm.albedo_color = Color(0.24, 0.18, 0.14).lerp(Color(1.0, 0.84, 0.52), t)

	# Authentic "外冷内暖": exterior marble hull stays cold moonlit (zero plaster emission!),
	# only recessed interior cabin glass glows softly warm amber at night.
	for gm in _boat_glass_mats:
		if gm != null:
			gm.emission_enabled = t > 0.01
			gm.emission_energy_multiplier = lerpf(0.0, 2.2, t)
			gm.albedo_color = Color(0.04, 0.06, 0.09).lerp(Color(0.92, 0.70, 0.36), t * 0.72)

	# LandmarkLampStand is not a @tool script, so in the editor it is a placeholder
	# instance: has_method("set_lit") is true but the call itself fails.
	if not Engine.is_editor_hint():
		for stand in _pier_lamp_stands:
			if stand != null and is_instance_valid(stand) and stand.has_method("set_lit"):
				stand.call("set_lit", t > 0.25, 0.0)
	for pl in _pier_lamp_lights:
		if pl != null and is_instance_valid(pl):
			pl.visible = t > 0.05
			pl.light_energy = 1.25 * t

	for entry in _night_lights:
		var light: OmniLight3D = entry["light"]
		var max_e: float = entry["max_energy"]
		if light != null:
			light.visible = t > 0.01
			light.light_energy = max_e * t


# -------------------------------------------------------------------------
# 1. Walkable Snowy Stone Quay Deck (y = 0.0) & Granite Embankment (y = -1.2)
# -------------------------------------------------------------------------

func _build_quay_deck_and_embankment() -> void:
	var w := PIER_MAX_X - PIER_MIN_X # 28.0m
	var d := PIER_MAX_Z - PIER_MIN_Z # 18.0m
	var cx := (PIER_MIN_X + PIER_MAX_X) * 0.5 # -18.0
	var cz := (PIER_MIN_Z + PIER_MAX_Z) * 0.5 # -63.0

	var snow_mat := _make_snow_pbr_material(Color(0.86, 0.87, 0.88), 0.90, 0.94, 0.30, 0.25, 0.20, 0.18, false)
	var granite_mat := _make_snow_pbr_material(Color(0.95, 0.92, 0.86), 0.92, 0.62, 0.64, 0.22, 0.30, 0.12, true)
	var mortar_mat := _make_snow_pbr_material(Color(0.42, 0.40, 0.38), 0.94, 0.50, 0.65, 0.22, 0.35, 0.08, true)

	# Walkable snow surface collider ("snow" surface_type for snow crunch & decals!)
	var snow_body := StaticBody3D.new()
	snow_body.name = "PierSnowCollider"
	snow_body.set_meta("surface_type", "snow")
	_gen_root.add_child(snow_body)

	var col := CollisionShape3D.new()
	col.name = "PierDeckCol"
	var box := BoxShape3D.new()
	box.size = Vector3(w, 0.32, d)
	col.shape = box
	col.position = Vector3(cx, -0.16, cz)
	snow_body.add_child(col)

	# Solid quay embankment walls (y = -1.36..0.0) around pier perimeter, leaving north stair opening (x in [-18,-14]) and shore side (x = -4.0) open
	var emb_body := StaticBody3D.new()
	emb_body.name = "PierEmbankmentCollider"
	emb_body.set_meta("surface_type", "stone")
	var emb_h := absf(LAKE_ICE_Y) + 0.16
	var emb_cy := -emb_h * 0.5
	var emb_segs := [
		["NorthWallWest", Vector3(-25.0, emb_cy, PIER_MIN_Z + 0.30), Vector3(14.0, emb_h, 0.60)],
		["NorthWallEast", Vector3(-9.0, emb_cy, PIER_MIN_Z + 0.30), Vector3(10.0, emb_h, 0.60)],
		["WestWall", Vector3(PIER_MIN_X + 0.30, emb_cy, cz), Vector3(0.60, emb_h, d)],
		["SouthWall", Vector3(cx, emb_cy, PIER_MAX_Z - 0.30), Vector3(w, emb_h, 0.60)],
	]
	for seg_def in emb_segs:
		var ecol := CollisionShape3D.new()
		ecol.name = String(seg_def[0])
		var ebox := BoxShape3D.new()
		ebox.size = seg_def[2] as Vector3
		ecol.shape = ebox
		ecol.position = seg_def[1] as Vector3
		emb_body.add_child(ecol)
	_gen_root.add_child(emb_body)

	# Subtle organically rippled walkable snow top patch at y = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 175508
	var top_mi := MeshInstance3D.new()
	top_mi.name = "PierSnowSurface"
	top_mi.mesh = _create_snow_deck_mesh(w, d, rng)
	top_mi.material_override = snow_mat
	top_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_mi.position = Vector3(cx, 0.0, cz)
	_gen_root.add_child(top_mi)

	# Solid granite embankment core dropping below lake ice (y = -1.36 .. -0.02)
	var emb_mi := MeshInstance3D.new()
	emb_mi.name = "PierGraniteEmbankment"
	var emb_mesh := BoxMesh.new()
	emb_mesh.size = Vector3(w - 0.04, 1.34, d - 0.04)
	emb_mi.mesh = emb_mesh
	emb_mi.material_override = granite_mat
	emb_mi.position = Vector3(cx, -0.69, cz)
	_gen_root.add_child(emb_mi)

	# Stepped projecting granite coping slabs along the outer pier perimeter (North, West, South)
	var coping_specs := [
		["PierNorthCoping", cx, -0.10, PIER_MIN_Z + 0.14, w, 0.22, 0.44],
		["PierSouthCoping", cx, -0.10, PIER_MAX_Z - 0.14, w, 0.22, 0.44],
		["PierWestCoping", PIER_MIN_X + 0.14, -0.10, cz, 0.44, 0.22, d],
	]
	for cs in coping_specs:
		var cmi := MeshInstance3D.new()
		cmi.name = cs[0]
		var bm := BoxMesh.new()
		bm.size = Vector3(cs[4], cs[5], cs[6])
		cmi.mesh = bm
		cmi.material_override = granite_mat
		cmi.position = Vector3(cs[1], cs[2], cs[3])
		_gen_root.add_child(cmi)

	# Grounded solid granite boat-mooring stairs (PIER_MIN_Z -> -74.1, top down to LAKE_ICE_Y - 0.16)
	var bottom_y := LAKE_ICE_Y - 0.16
	var treads: Array[Vector2] = []
	for si in range(5):
		var top_y := -0.12 - float(si) * 0.24
		var step_h := top_y - bottom_y
		var step_z := PIER_MIN_Z - 0.21 - float(si) * 0.42
		var step_y := (top_y + bottom_y) * 0.5
		treads.append(Vector2(step_z, top_y))
		var smi := MeshInstance3D.new()
		smi.name = "MooringStep_%d" % si
		var sbm := BoxMesh.new()
		sbm.size = Vector3(4.2, step_h, 0.44)
		smi.mesh = sbm
		smi.material_override = granite_mat
		smi.position = Vector3(-16.0, step_y, step_z)
		_gen_root.add_child(smi)

	# Continuous walkable convex ramp collider flush with pier top (-72.0, 0.0) down to ice (-74.1, -1.2)
	var stairs_body := StaticBody3D.new()
	stairs_body.name = "MooringStairsCollider"
	stairs_body.set_meta("stair_treads", treads)
	stairs_body.position = Vector3(-16.0, 0.0, 0.0)
	stairs_body.set_meta("surface_type", "stone")
	var scol := CollisionShape3D.new()
	scol.name = "MooringStairsShape"
	var convex := ConvexPolygonShape3D.new()
	var z_top := PIER_MIN_Z
	var z_bot := PIER_MIN_Z - 2.10
	var z_back := PIER_MIN_Z + 0.25
	var hw := 2.1
	convex.points = PackedVector3Array([
		Vector3(-hw, 0.0, z_back),
		Vector3(hw, 0.0, z_back),
		Vector3(-hw, 0.0, z_top),
		Vector3(hw, 0.0, z_top),
		Vector3(-hw, LAKE_ICE_Y, z_bot),
		Vector3(hw, LAKE_ICE_Y, z_bot),
		Vector3(-hw, bottom_y, z_back),
		Vector3(hw, bottom_y, z_back),
		Vector3(-hw, bottom_y, z_bot),
		Vector3(hw, bottom_y, z_bot),
	])
	scol.shape = convex
	stairs_body.add_child(scol)
	_gen_root.add_child(stairs_body)

	# 2 carved stone mooring bollards near north edge clear of boarding doorway (x in [-29.0..-26.2]) & ice stairs (x in [-18.0..-14.0])
	for bx in [-13.2, -30.2]:
		var bmi := MeshInstance3D.new()
		bmi.name = "MooringBollard"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.14
		cyl.bottom_radius = 0.18
		cyl.height = 0.65
		cyl.radial_segments = 10
		bmi.mesh = cyl
		bmi.material_override = mortar_mat
		bmi.position = Vector3(bx, 0.32, PIER_MIN_Z + 0.55)
		_gen_root.add_child(bmi)


static func _create_snow_deck_mesh(width: float, depth: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sx := 8
	var sz := 6
	var p0 := rng.randf_range(0.0, TAU)
	var p1 := rng.randf_range(0.0, TAU)
	var grid: Array = []
	for iz in range(sz + 1):
		var vz := float(iz) / float(sz)
		var pz := lerpf(-depth * 0.5, depth * 0.5, vz)
		var row: Array[Vector3] = []
		for ix in range(sx + 1):
			var vx := float(ix) / float(sx)
			var px := lerpf(-width * 0.5, width * 0.5, vx)
			var edge_fade := minf(minf(vx, 1.0 - vx), minf(vz, 1.0 - vz))
			edge_fade = clampf(edge_fade * 5.0, 0.0, 1.0)
			var ripple := 0.025 * sin(px * 0.38 + p0) * cos(pz * 0.42 + p1) * edge_fade
			row.append(Vector3(px, ripple, pz))
		grid.append(row)

	for iz in range(sz):
		var r0: Array = grid[iz]
		var r1: Array = grid[iz + 1]
		for ix in range(sx):
			var p00: Vector3 = r0[ix]
			var p10: Vector3 = r0[ix + 1]
			var p11: Vector3 = r1[ix + 1]
			var p01: Vector3 = r1[ix]
			for v in [p00, p10, p11, p00, p11, p01]:
				st.set_uv(Vector2((v.x + width * 0.5) * 0.25, (v.z + depth * 0.5) * 0.25))
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


# -------------------------------------------------------------------------
# 2. Marble Balustrades (keeping x = -4.0, z in [-56, -66] open!) & Pier Lanterns
# -------------------------------------------------------------------------

func _build_pier_balustrades_and_lanterns() -> void:
	var bal_scene: PackedScene = null
	if ResourceLoader.exists(SCENE_BALUSTRADE):
		var loaded := load(SCENE_BALUSTRADE)
		if loaded is PackedScene:
			bal_scene = loaded

	var bal_holder := Node3D.new()
	bal_holder.name = "PierBalustrades"
	_gen_root.add_child(bal_holder)

	# Perimeter runs: leave x = -3.72, z in [-56.0, -66.0] open for LakesidePromenade terrace passage!
	# North rail opens at x = -18.0..-14.0 (ice stairs) and x = -29.0..-26.2 (starboard-stern boat boarding doorway!)
	var runs := [
		[Vector2(-3.72, -67.72), Vector2(-3.72, -71.72), 2, false, true, "EastNorthStub"],
		[Vector2(-3.72, -71.72), Vector2(-14.00, -71.72), 4, false, true, "NorthRailEast"],
		[Vector2(-18.00, -71.72), Vector2(-26.20, -71.72), 3, true, true, "NorthRailMid"],
		[Vector2(-29.00, -71.72), Vector2(-31.72, -71.72), 1, true, true, "NorthRailWest"],
		[Vector2(-31.72, -71.72), Vector2(-31.72, -54.28), 7, false, true, "WestEndRail"],
		[Vector2(-31.72, -54.28), Vector2(-3.72, -54.28), 11, false, true, "SouthRail"],
		[Vector2(-3.72, -54.28), Vector2(-3.72, -56.00), 1, false, true, "EastSouthStub"],
	]
	for r in runs:
		_place_balustrade_run(bal_holder, bal_scene, r[0], r[1], r[2], r[3], r[4], r[5])

	# Replace plain brown cylindrical pole lamps with authentic carved white-marble LandmarkLampStand!
	var stand_packed: PackedScene = load(SCENE_LAMP_STAND) as PackedScene if ResourceLoader.exists(SCENE_LAMP_STAND) else null
	if stand_packed != null:
		var stand_defs := [
			["PierLampStand_East", Vector3(-9.2, 0.0, -71.05)],
			["PierLampStand_West", Vector3(-30.55, 0.0, -71.05)],
		]
		for sd in stand_defs:
			var stand := stand_packed.instantiate() as Node3D
			stand.name = String(sd[0])
			stand.position = sd[1] as Vector3
			stand.scale = Vector3.ONE * 1.05
			_gen_root.add_child(stand)
			_pier_lamp_stands.append(stand)
			var wl := stand.get_node_or_null("LandmarkWarmLight") as OmniLight3D
			if wl != null:
				# Tight localized range so PierLampStand_West never bleaches the Marble Boat bow!
				wl.omni_range = 6.5
				wl.omni_attenuation = 1.75
				wl.light_energy = 0.0
				wl.visible = false
				_pier_lamp_lights.append(wl)

	# Walkable carved Hanbaiyu marble boarding steps linking pier doorway (x=-22.2) to Qingyanfang deck
	_build_boat_boarding_steps()


func _place_balustrade_run(
	parent: Node3D,
	bal_scene: PackedScene,
	start_xz: Vector2,
	end_xz: Vector2,
	count: int,
	include_first: bool,
	include_last: bool,
	run_name: String
) -> void:
	var run_node := Node3D.new()
	run_node.name = run_name
	parent.add_child(run_node)

	var delta := end_xz - start_xz
	var total_len := delta.length()
	var seg_len := total_len / float(count)
	var dir := delta / maxf(total_len, 0.001)
	var yaw := atan2(-dir.y, dir.x)

	for i in range(count):
		var p0 := start_xz + dir * (seg_len * float(i))
		var p1 := start_xz + dir * (seg_len * float(i + 1))
		var mid := (p0 + p1) * 0.5
		var seg: Node3D
		if bal_scene != null:
			var inst := bal_scene.instantiate()
			if inst is LakesideBuilder:
				var lb := inst as LakesideBuilder
				lb.segment_length = seg_len
				lb.include_start_post = (i > 0) or include_first
				lb.include_end_post = (i == count - 1) and include_last
				lb.start_post_lion = false
				lb.end_post_lion = false
			seg = inst as Node3D
		else:
			seg = Node3D.new()
		seg.name = "%s_%02d" % [run_name, i]
		seg.position = Vector3(mid.x, 0.0, mid.y)
		seg.rotation.y = yaw
		run_node.add_child(seg)


func _load_boat_meta() -> Dictionary:
	var abs_meta := ProjectSettings.globalize_path(GLB_MARBLE_BOAT_META)
	if FileAccess.file_exists(abs_meta):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_meta))
		if parsed is Dictionary:
			return parsed as Dictionary
	return {}


func _build_boat_boarding_steps() -> void:
	var meta := _load_boat_meta()
	var deck_y_local := float(meta.get("deck_y_local", 2.02))
	var target_y := LAKE_ICE_Y + deck_y_local # exact +0.82m flush with boat paved deck!
	var step_cx := -27.60
	var step_w := 2.55
	var z_start := -71.85
	var z_ramp_end := -73.45
	var z_bridge_end := -74.75
	var total_d := absf(z_ramp_end - z_start)
	var base_y := LAKE_ICE_Y - 0.16

	var marble_mat := _make_snow_pbr_material(Color(0.86, 0.89, 0.94), 0.86, 0.82, 0.54, 0.26, 0.30, 0.16, true)

	var root_steps := Node3D.new()
	root_steps.name = "PierBoatBoardingSteps"
	_gen_root.add_child(root_steps)

	# 4 stepped carved Hanbaiyu marble treads + grounded stone plinth dropping into lake ice
	var n_steps := 4
	var tread_d := total_d / float(n_steps)
	for i in range(n_steps):
		var t_top := lerpf(0.08, target_y, float(i + 1) / float(n_steps))
		var h_i := t_top - base_y
		var cz := z_start - tread_d * (float(i) + 0.5)
		var tread := MeshInstance3D.new()
		tread.name = "BoardingStepTread_%d" % i
		var bm := BoxMesh.new()
		bm.size = Vector3(step_w, h_i, tread_d + 0.04)
		tread.mesh = bm
		tread.material_override = marble_mat
		tread.position = Vector3(step_cx, base_y + h_i * 0.5, cz)
		root_steps.add_child(tread)

	# Flat Hanbaiyu boarding threshold bridge reaching smoothly across waterline gap onto boat stern deck
	var bridge_len := absf(z_bridge_end - z_ramp_end) + 0.10
	var bridge_h := target_y - base_y
	var bridge_mi := MeshInstance3D.new()
	bridge_mi.name = "BoardingThresholdBridge"
	var bbm := BoxMesh.new()
	bbm.size = Vector3(step_w, bridge_h, bridge_len)
	bridge_mi.mesh = bbm
	bridge_mi.material_override = marble_mat
	bridge_mi.position = Vector3(step_cx, base_y + bridge_h * 0.5, 0.5 * (z_ramp_end + z_bridge_end))
	root_steps.add_child(bridge_mi)

	# Twin low carved marble cheek curbs flanking the climbing stairs (stop clear of boat deck interior)
	var slope_ang := atan2(target_y, total_d)
	var curb_h := 0.38
	var curb_w := 0.26
	var curb_len := sqrt(total_d * total_d + target_y * target_y) + 0.14
	var z_mid := 0.5 * (z_start + z_ramp_end)
	var y_mid := 0.5 * target_y

	var body := StaticBody3D.new()
	body.name = "BoatBoardingStepsCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface_type", "stone")
	root_steps.add_child(body)

	var ramp_col := CollisionShape3D.new()
	ramp_col.name = "BoardingRampShape"
	var convex := ConvexPolygonShape3D.new()
	var hw := step_w * 0.5
	convex.points = PackedVector3Array([
		Vector3(-hw, 0.0, z_start + 0.15), Vector3(hw, 0.0, z_start + 0.15),
		Vector3(-hw, target_y, z_ramp_end), Vector3(hw, target_y, z_ramp_end),
		Vector3(-hw, base_y, z_start + 0.15), Vector3(hw, base_y, z_start + 0.15),
		Vector3(-hw, base_y, z_ramp_end), Vector3(hw, base_y, z_ramp_end),
	])
	ramp_col.shape = convex
	ramp_col.position = Vector3(step_cx, 0.0, 0.0)
	body.add_child(ramp_col)

	var b_col := CollisionShape3D.new()
	b_col.name = "BoardingBridgeSlabCol"
	var b_box := BoxShape3D.new()
	b_box.size = Vector3(step_w, bridge_h, bridge_len)
	b_col.shape = b_box
	b_col.position = Vector3(step_cx, base_y + bridge_h * 0.5, 0.5 * (z_ramp_end + z_bridge_end) - 0.08)
	body.add_child(b_col)

	for side in [-1.0, 1.0]:
		var cx_side: float = step_cx + side * (step_w * 0.5 + curb_w * 0.5)
		var curb := MeshInstance3D.new()
		curb.name = "BoardingCurb_%s" % ("R" if side > 0 else "L")
		var cbm := BoxMesh.new()
		cbm.size = Vector3(curb_w, curb_h, curb_len)
		curb.mesh = cbm
		curb.material_override = marble_mat
		curb.position = Vector3(cx_side, y_mid + curb_h * 0.5, z_mid)
		curb.rotation.x = slope_ang
		root_steps.add_child(curb)

		var ccol := CollisionShape3D.new()
		ccol.name = "BoardingCurbCol_%s" % ("R" if side > 0 else "L")
		var cbox := BoxShape3D.new()
		cbox.size = Vector3(curb_w + 0.04, curb_h + 0.12, curb_len + 0.08)
		ccol.shape = cbox
		ccol.position = Vector3(cx_side, y_mid + curb_h * 0.5, z_mid)
		ccol.rotation.x = slope_ang
		body.add_child(ccol)


# -------------------------------------------------------------------------
# 3. Marble Boat (清晏舫) Mooring, Material Wiring, & Ice-Crack Collar
# -------------------------------------------------------------------------

func _mount_marble_boat_and_ice_ring() -> void:
	var boat_root := Node3D.new()
	boat_root.name = "QingyanfangMarbleBoat"
	boat_root.position = BOAT_POS
	boat_root.rotation.y = BOAT_YAW
	_gen_root.add_child(boat_root)

	var boat_meta := _load_boat_meta()
	var boat_inst := _load_glb_disk_first(GLB_MARBLE_BOAT)
	var using_b2_boat := boat_inst != null
	if boat_inst == null and ResourceLoader.exists(GLB_MARBLE_BOAT_FALLBACK):
		var packed := load(GLB_MARBLE_BOAT_FALLBACK)
		if packed is PackedScene:
			boat_inst = (packed as PackedScene).instantiate() as Node3D
	if boat_inst != null:
		boat_inst.name = "MarbleBoatGLB"
		boat_root.add_child(boat_inst)
		if using_b2_boat:
			_apply_b2_boat_pbr_snow_materials(boat_inst)
		else:
			_apply_boat_materials(boat_inst)

	var deck_y_local := float(boat_meta.get("deck_y_local", 2.02))
	# Fitted flat snow-dusted Hanbaiyu stone deck paving (replaces jagged Tripo ribbed floor!)
	var deck_mat := _make_snow_pbr_material(Color(0.86, 0.89, 0.94), 0.86, 0.72, 0.52, 0.24, 0.28, 0.16, true)
	var slab_t := 0.16
	var paving_holder := Node3D.new()
	paving_holder.name = "MarbleBoatPavedDeck"
	boat_root.add_child(paving_holder)
	var slab_defs := [
		["SternDeckSlab", Vector3(0.0, deck_y_local - slab_t * 0.5, 6.60), Vector3(6.20, slab_t, 3.70)],
		["PortGallerySlab", Vector3(-2.58, deck_y_local - slab_t * 0.5, 0.0), Vector3(1.14, slab_t, 9.90)],
		["StarboardGallerySlab", Vector3(2.58, deck_y_local - slab_t * 0.5, 0.0), Vector3(1.14, slab_t, 9.90)],
		["BowDeckSlab", Vector3(0.0, deck_y_local - slab_t * 0.5, -6.42), Vector3(5.30, slab_t, 3.35)],
	]
	for sd in slab_defs:
		var smi := MeshInstance3D.new()
		smi.name = String(sd[0])
		var sbm := BoxMesh.new()
		sbm.size = sd[2] as Vector3
		smi.mesh = sbm
		smi.material_override = deck_mat
		smi.position = sd[1] as Vector3
		paving_holder.add_child(smi)

	# Walkable multi-shape architectural collider: fitted lower hull slab (flush with starboard-stern doorway!)
	# + paddle-wheel box colliders + enclosed cabin core + bulwark rails with open 2.8m stern boarding doorway!
	var hull_span := Vector3(6.30, deck_y_local + 0.24, 18.60)
	var boat_col_body := StaticBody3D.new()
	boat_col_body.name = "MarbleBoatCollider"
	boat_col_body.collision_layer = 1
	boat_col_body.collision_mask = 0
	boat_col_body.set_meta("surface_type", "stone")
	boat_root.add_child(boat_col_body)

	var hull_cs := CollisionShape3D.new()
	hull_cs.name = "HullLowerDeckSlab"
	var hull_box := BoxShape3D.new()
	hull_box.size = hull_span
	hull_cs.shape = hull_box
	hull_cs.position = Vector3(0.0, deck_y_local - hull_span.y * 0.5, 0.0)
	boat_col_body.add_child(hull_cs)

	# Side paddle-wheel housings (z in [-3.8..-0.2], clear of stern doorway z in [+5.2..+8.0] & gallery)
	for side_x in [-3.78, 3.78]:
		var wcs := CollisionShape3D.new()
		wcs.name = "PaddleWheelCol_%s" % ("L" if side_x < 0.0 else "R")
		var wbox := BoxShape3D.new()
		wbox.size = Vector3(1.18, 3.20, 3.60)
		wcs.shape = wbox
		wcs.position = Vector3(side_x, 1.35, -2.05)
		boat_col_body.add_child(wcs)

	var cabin_cs := CollisionShape3D.new()
	cabin_cs.name = "CabinCoreWall"
	var cabin_box := BoxShape3D.new()
	cabin_box.size = Vector3(4.00, 5.40, 9.00)
	cabin_cs.shape = cabin_box
	cabin_cs.position = Vector3(0.0, deck_y_local + 2.70, 0.10)
	boat_col_body.add_child(cabin_cs)

	var rail_h := 1.05
	var rail_t := 0.34
	var rail_y := deck_y_local + rail_h * 0.5
	var rail_defs := [
		["PortBulwarkCol", Vector3(-3.35, rail_y, 0.20), Vector3(rail_t, rail_h, 16.60)],
		["BowBulwarkCol", Vector3(0.0, rail_y, -8.25), Vector3(6.40, rail_h, rail_t)],
		["SternBulwarkCol", Vector3(0.0, rail_y, 8.55), Vector3(6.80, rail_h, rail_t)],
		# Starboard side leaves z in [+5.2, +8.0] 100% open to PierBoatBoardingSteps!
		["StarboardBulwarkFwdCol", Vector3(3.35, rail_y, -1.55), Vector3(rail_t, rail_h, 13.50)],
		["StarboardBulwarkAftCol", Vector3(3.35, rail_y, 8.28), Vector3(rail_t, rail_h, 0.56)],
	]
	for rd in rail_defs:
		var rcs := CollisionShape3D.new()
		rcs.name = String(rd[0])
		var rbox := BoxShape3D.new()
		rbox.size = rd[2] as Vector3
		rcs.shape = rbox
		rcs.position = rd[1] as Vector3
		boat_col_body.add_child(rcs)

	# Carved Hanbaiyu bow viewing bench & SeatAnchor facing Kunming Lake, 17-Arch Bridge & Foxiangge
	var bench_local := Vector3(0.0, deck_y_local, -6.55)
	var bench_mi := MeshInstance3D.new()
	bench_mi.name = "BoatBowBenchSeat"
	var bench_top := BoxMesh.new()
	bench_top.size = Vector3(1.60, 0.14, 0.52)
	bench_mi.mesh = bench_top
	bench_mi.material_override = deck_mat
	bench_mi.position = bench_local + Vector3(0.0, 0.45, 0.0)
	boat_root.add_child(bench_mi)
	for lx in [-0.58, 0.58]:
		var leg := MeshInstance3D.new()
		leg.name = "BoatBowBenchLeg_%s" % ("L" if lx < 0.0 else "R")
		var lbm := BoxMesh.new()
		lbm.size = Vector3(0.24, 0.38, 0.44)
		leg.mesh = lbm
		leg.material_override = deck_mat
		leg.position = bench_local + Vector3(lx, 0.19, 0.0)
		boat_root.add_child(leg)

	# Keep subtle carved front molding cap under bow seat for clean silhouette
	var rail_trim := MeshInstance3D.new()
	rail_trim.name = "BoatBowBenchApron"
	var rtm := BoxMesh.new()
	rtm.size = Vector3(1.18, 0.12, 0.34)
	rail_trim.mesh = rtm
	rail_trim.material_override = deck_mat
	rail_trim.position = bench_local + Vector3(0.0, 0.34, 0.0)
	boat_root.add_child(rail_trim)

	var bench_col := CollisionShape3D.new()
	bench_col.name = "BoatBowBenchCol"
	var bench_box := BoxShape3D.new()
	bench_box.size = Vector3(1.66, 0.56, 0.58)
	bench_col.shape = bench_box
	bench_col.position = bench_local + Vector3(0.0, 0.28, 0.0)
	boat_col_body.add_child(bench_col)

	var bow_anchor := SeatAnchorScript.new()
	bow_anchor.name = "BoatBowSeat"
	bow_anchor.seat_id = "marble_boat_bow"
	bow_anchor.seat_label = "清晏舫船头 · 凭栏观雪"
	bow_anchor.prompt_text = "[E] 坐赏石舫雪景 · 聆听《发如雪》"
	bow_anchor.seat_height = 0.6575
	bow_anchor.is_pavilion = true
	bow_anchor.use_look_target_world = true
	bow_anchor.look_target_world = Vector3(168.0, 22.0, -295.0)
	bow_anchor.camera_orbit_local = Vector3(-1.45, 0.42, -2.05)
	bow_anchor.position = bench_local
	bow_anchor.rotation.y = 0.0
	boat_root.add_child(bow_anchor)

	# Tight interior-only shadow-casting warm amber cabin lights ("外冷内暖": hull blocks light spilling outside!)
	var f1_pos := Vector3(0.0, 2.85, 0.25)
	var f2_pos := Vector3(0.0, 5.65, 0.35)
	var f1_arr: Variant = boat_meta.get("floor1_light_local", [])
	if f1_arr is Array and (f1_arr as Array).size() >= 3:
		f1_pos = Vector3(float(f1_arr[0]), float(f1_arr[1]), float(f1_arr[2]))
	var f2_arr: Variant = boat_meta.get("floor2_light_local", [])
	if f2_arr is Array and (f2_arr as Array).size() >= 3:
		f2_pos = Vector3(float(f2_arr[0]), float(f2_arr[1]), float(f2_arr[2]))

	var cabin_defs := [
		["BoatCabinLight_1F", f1_pos + Vector3(0.0, -0.18, 0.0), 4.6, 1.35],
		["BoatCabinLight_2F", f2_pos + Vector3(0.0, -0.05, 0.0), 4.2, 1.55],
	]
	for cd in cabin_defs:
		var clight := OmniLight3D.new()
		clight.name = String(cd[0])
		clight.position = cd[1] as Vector3
		clight.light_color = Color(1.0, 0.62, 0.22)
		clight.light_energy = 0.0
		clight.omni_range = float(cd[2])
		clight.omni_attenuation = 2.15
		clight.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		clight.shadow_bias = 0.03
		clight.shadow_normal_bias = 0.9
		clight.shadow_blur = 2.2
		clight.shadow_enabled = true
		clight.visible = false
		boat_root.add_child(clight)
		_night_lights.append({"light": clight, "max_energy": float(cd[3])})

	# Subtle ice-crack frost collar hugging the moored hull at lake level (y = -1.185)
	_build_waterline_ice_crack_ring(boat_root)


func _load_glb_disk_first(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var pk := ResourceLoader.load(res_path) as PackedScene
		if pk != null:
			return pk.instantiate() as Node3D
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_p, st) == OK:
			var sc := doc.generate_scene(st) as Node3D
			if sc != null:
				return sc
	return null


func _apply_b2_boat_pbr_snow_materials(root_node: Node) -> void:
	if not ResourceLoader.exists(SHADER_SNOW):
		return
	var snow_shader := load(SHADER_SNOW) as Shader
	var s_diff := load(SNOW_DIFF_PATH) as Texture2D if ResourceLoader.exists(SNOW_DIFF_PATH) else null
	var s_nor := load(SNOW_NOR_PATH) as Texture2D if ResourceLoader.exists(SNOW_NOR_PATH) else null
	var s_rgh := load(SNOW_RGH_PATH) as Texture2D if ResourceLoader.exists(SNOW_RGH_PATH) else null

	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			var is_glass_node := mi.name.to_lower().contains("glass")
			for s_idx in range(mesh.get_surface_count()):
				var orig := mesh.surface_get_material(s_idx)
				var mname := orig.resource_name.to_lower() if orig != null else ""
				if is_glass_node or mname.contains("glass") or mname.contains("window"):
					var gm := StandardMaterial3D.new()
					gm.albedo_color = Color(0.04, 0.06, 0.09)
					gm.roughness = 0.14
					gm.metallic = 0.16
					gm.emission = Color(1.0, 0.64, 0.22)
					gm.emission_enabled = false
					gm.emission_energy_multiplier = 0.0
					mi.set_surface_override_material(s_idx, gm)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					_boat_glass_mats.append(gm)
					continue
				if orig is StandardMaterial3D:
					var std := orig as StandardMaterial3D
					var sm := ShaderMaterial.new()
					sm.shader = snow_shader
					sm.set_shader_parameter("albedo_color", std.albedo_color * Color(0.82, 0.86, 0.92))
					sm.set_shader_parameter("roughness_val", 0.88)
					sm.set_shader_parameter("metallic_val", 1.0 if std.roughness_texture != null else std.metallic)
					sm.set_shader_parameter("orm_packed", std.roughness_texture != null)
					sm.set_shader_parameter("snow_amount", 0.78)
					sm.set_shader_parameter("snow_max_opacity", 0.64)
					sm.set_shader_parameter("snow_threshold", 0.56)
					sm.set_shader_parameter("snow_softness", 0.30)
					sm.set_shader_parameter("snow_roughness", 0.80)
					sm.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
					sm.set_shader_parameter("glint_strength", 0.18)
					sm.set_shader_parameter("noise_scale", 0.30)
					sm.set_shader_parameter("snow_uv_scale", 0.24)
					sm.set_shader_parameter("emission_color", Vector3(0.0, 0.0, 0.0))
					sm.set_shader_parameter("emission_strength", 0.0)
					if std.albedo_texture != null:
						sm.set_shader_parameter("albedo_texture", std.albedo_texture)
					if std.normal_texture != null:
						sm.set_shader_parameter("normal_texture", std.normal_texture)
						sm.set_shader_parameter("normal_scale", 0.85)
					if std.roughness_texture != null:
						sm.set_shader_parameter("roughness_texture", std.roughness_texture)
					if s_diff != null:
						sm.set_shader_parameter("snow_albedo_texture", s_diff)
					if s_nor != null:
						sm.set_shader_parameter("snow_normal_texture", s_nor)
						sm.set_shader_parameter("snow_normal_scale", 0.62)
					if s_rgh != null:
						sm.set_shader_parameter("snow_roughness_texture", s_rgh)
					mi.set_surface_override_material(s_idx, sm)
					_boat_snow_mats.append(sm)


func _apply_boat_materials(root_node: Node) -> void:
	var stone_mat := _make_snow_pbr_material(Color(0.95, 0.92, 0.86), 0.88, 0.74, 0.54, 0.24, 0.30, 0.14, true)
	var roof_mat := _make_snow_pbr_material(Color(0.24, 0.27, 0.32), 0.62, 0.84, 0.38, 0.24, 0.28, 0.18, false)
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.38, 0.16, 0.12)
	wood_mat.roughness = 0.68

	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color(0.24, 0.18, 0.14)
	win_mat.roughness = 0.32
	win_mat.emission = Color(1.0, 0.76, 0.38)
	win_mat.emission_enabled = false
	win_mat.emission_energy_multiplier = 0.0
	_boat_window_mats.append(win_mat)

	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			if mesh == null:
				continue
			for s_idx in range(mesh.get_surface_count()):
				var orig := mesh.surface_get_material(s_idx)
				var mname := orig.resource_name.to_lower() if orig != null else ""
				if mname.find("warmwindow") != -1 or mname.find("window") != -1:
					mi.set_surface_override_material(s_idx, win_mat)
				elif mname.find("roof") != -1:
					mi.set_surface_override_material(s_idx, roof_mat)
				elif mname.find("wood") != -1:
					mi.set_surface_override_material(s_idx, wood_mat)
				else:
					mi.set_surface_override_material(s_idx, stone_mat)


func _build_waterline_ice_crack_ring(boat_root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 32
	var rng := RandomNumberGenerator.new()
	rng.seed = 40921
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var rx_in := 2.75
		var rz_in := 8.85
		var r_out_0 := 1.45 + 0.45 * sin(a0 * 5.0) + rng.randf_range(-0.15, 0.20)
		var r_out_1 := 1.45 + 0.45 * sin(a1 * 5.0) + rng.randf_range(-0.15, 0.20)
		var p_in0 := Vector3(cos(a0) * rx_in, 0.03, sin(a0) * rz_in)
		var p_in1 := Vector3(cos(a1) * rx_in, 0.03, sin(a1) * rz_in)
		var p_out0 := Vector3(cos(a0) * (rx_in + r_out_0), 0.005, sin(a0) * (rz_in + r_out_0))
		var p_out1 := Vector3(cos(a1) * (rx_in + r_out_1), 0.005, sin(a1) * (rz_in + r_out_1))

		st.set_uv(Vector2(float(i) / float(segs) * 4.0, 0.0))
		st.add_vertex(p_in0)
		st.set_uv(Vector2(float(i + 1) / float(segs) * 4.0, 0.0))
		st.add_vertex(p_in1)
		st.set_uv(Vector2(float(i + 1) / float(segs) * 4.0, 1.0))
		st.add_vertex(p_out1)

		st.set_uv(Vector2(float(i) / float(segs) * 4.0, 0.0))
		st.add_vertex(p_in0)
		st.set_uv(Vector2(float(i + 1) / float(segs) * 4.0, 1.0))
		st.add_vertex(p_out1)
		st.set_uv(Vector2(float(i) / float(segs) * 4.0, 1.0))
		st.add_vertex(p_out0)

	st.generate_normals()
	var ring_mi := MeshInstance3D.new()
	ring_mi.name = "BoatWaterlineIceCrackRing"
	ring_mi.mesh = st.commit()
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ice_ring_mat := StandardMaterial3D.new()
	ice_ring_mat.albedo_color = Color(0.76, 0.84, 0.92, 0.85)
	ice_ring_mat.roughness = 0.42
	ice_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if ResourceLoader.exists(ICE_TEX_PATH):
		ice_ring_mat.albedo_texture = load(ICE_TEX_PATH) as Texture2D
	ring_mi.material_override = ice_ring_mat
	boat_root.add_child(ring_mi)


func _batch_static_pier_geometry() -> void:
	# Batch procedural quay / balustrade geometry while keeping dynamic boat, steps, and LandmarkLampStands live
	var skips: Array[Node] = []
	for ch in _gen_root.get_children():
		if ch.name == "QingyanfangMarbleBoat" or ch.name == "PierBoatBoardingSteps" or ch.name.begins_with("PierLampStand"):
			skips.append(ch)
	var batch_holder := Node3D.new()
	batch_holder.name = "BatchedPierMeshes"
	_gen_root.add_child(batch_holder)
	skips.append(batch_holder)
	CorridorBuilder.batch_subtree_meshes(
		_gen_root,
		skips,
		LakesideBuilder.LAKESIDE_NO_SHADOW_TOKENS,
		batch_holder,
		"MarblePier"
	)


func _make_snow_pbr_material(
	base_col: Color,
	rough_val: float,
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
		fb.roughness = rough_val
		return fb

	var m := ShaderMaterial.new()
	m.shader = load(SHADER_SNOW) as Shader
	m.set_shader_parameter("albedo_color", base_col)
	m.set_shader_parameter("roughness_val", rough_val)
	m.set_shader_parameter("snow_amount", snow_amt)
	m.set_shader_parameter("snow_threshold", snow_thresh)
	m.set_shader_parameter("snow_softness", snow_soft)
	m.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
	m.set_shader_parameter("glint_strength", glint)
	m.set_shader_parameter("noise_scale", noise_sc)

	if use_granite:
		m.set_shader_parameter("uv_scale", Vector2(2.0, 2.0))
		if ResourceLoader.exists(GRANITE_DIFF_PATH):
			m.set_shader_parameter("albedo_texture", load(GRANITE_DIFF_PATH) as Texture2D)
		if ResourceLoader.exists(GRANITE_NOR_PATH):
			m.set_shader_parameter("normal_texture", load(GRANITE_NOR_PATH) as Texture2D)
			m.set_shader_parameter("normal_scale", 0.78)
		if ResourceLoader.exists(GRANITE_RGH_PATH):
			m.set_shader_parameter("roughness_texture", load(GRANITE_RGH_PATH) as Texture2D)

	if ResourceLoader.exists(SNOW_DIFF_PATH):
		m.set_shader_parameter("snow_albedo_texture", load(SNOW_DIFF_PATH) as Texture2D)
	if ResourceLoader.exists(SNOW_NOR_PATH):
		m.set_shader_parameter("snow_normal_texture", load(SNOW_NOR_PATH) as Texture2D)
		m.set_shader_parameter("snow_normal_scale", 0.70)
		m.set_shader_parameter("snow_uv_scale", 0.24)
	if ResourceLoader.exists(SNOW_RGH_PATH):
		m.set_shader_parameter("snow_roughness_texture", load(SNOW_RGH_PATH) as Texture2D)

	return m


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 0.0 if x < edge0 else 1.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
