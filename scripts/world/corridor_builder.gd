@tool
extends Node3D
class_name CorridorBuilder

## Modular architectural builder for the Summer Palace Long Corridor (颐和园长廊).
## Powers corridor_bay_standard.tscn, corridor_bay_lantern.tscn, and corridor_pavilion.tscn.

const TEX_SUZHOU_MAIN := "res://assets/textures/architecture/tex_suzhou_beam.jpeg"
const TEX_SUZHOU_ALT := "res://assets/textures/architecture/tex_suzhou_beam_alt.jpeg"
const TEX_STONE_FLOOR := "res://assets/textures/architecture/tex_stone_floor.jpeg"
const SHADER_SNOW_ACCUM := "res://assets/shaders/snow_accumulate.gdshader"
const PBR_ROOF_TILES := "res://assets/textures/pbr/roof_tiles"
const TEX_ROOF_TILES_DIFF := "res://assets/textures/pbr/roof_tiles/roof_tiles_diff_2k.jpg"
const TIMBER_UV_SCALE := Vector2(0.55, 1.45)
const WADANG_LOTUS_SCENE_PATH := "res://assets/models/architecture/wadang_lotus_ornament_v1.glb"
const PALACE_LANTERN_SCENE_PATH := "res://assets/models/architecture/palace_lantern_ornament_v1.glb"
const DOUGONG_CAPITAL_SCENE_PATH := "res://assets/models/architecture/dougong_capital_v2.glb"
const SeatAnchorScript = preload("res://scripts/world/seat_anchor.gd")

const BAY_LENGTH := 4.0
const CORRIDOR_WIDTH := 4.2
const COL_X := 1.92
const COL_HEIGHT := 3.40
const COL_RADIUS := 0.145
const EAVE_X := 2.86

@export_enum("bay_standard", "bay_lantern", "pavilion") var module_type: String = "bay_standard"
@export var include_front_columns: bool = true
@export var include_back_columns: bool = true
@export var open_right_side: bool = false
@export var open_left_side: bool = false
@export var use_alt_beam_texture: bool = false
@export var include_front_gable: bool = false
@export var bay_seed: int = 0

var lantern_pivot: Node3D = null
var lantern_tassel_pivot: Node3D = null
var lantern_light: OmniLight3D = null
var lantern_paper_mat: StandardMaterial3D = null
var pavilion_eave_glow_mat: StandardMaterial3D = null

var _gen_root: Node3D = null

# Shared per-process material cache (kept lightweight and re-checked on shader load)
static var _mat_cache: Dictionary = {}
static var _wadang_lotus_scene: PackedScene = null
static var _palace_lantern_scene: PackedScene = null
static var _dougong_capital_scene: PackedScene = null


static var CORRIDOR_NO_SHADOW_TOKENS: PackedStringArray = PackedStringArray([
	"Icicle", "Tassel", "Lantern", "EaveGlowStrip", "WadangEndTile",
	"EaveRafterTip", "RidgeBeast", "QuetiTrim", "EdgeSnowDrift",
	"KeyTop", "KeyBot", "KeyL", "KeyR", "StrutTop", "StrutBot",
	"MidRail", "Stile", "TopFrame", "BotFrame",
	"LowerLattice", "UpperFretwork", "PavilionWestLattice",
	"StoneSlabFloor", "PavilionStoneFloor",
])


func _ready() -> void:
	rebuild()
	# Standalone modular bay/pavilion scenes self-batch; LongCorridor batches all bays together
	if not (get_parent() is LongCorridor):
		batch_own_meshes()


func batch_own_meshes() -> void:
	if _gen_root == null or not is_instance_valid(_gen_root):
		return
	var skips: Array[Node] = []
	if lantern_pivot != null and is_instance_valid(lantern_pivot):
		skips.append(lantern_pivot)
	batch_subtree_meshes(_gen_root, skips, CORRIDOR_NO_SHADOW_TOKENS, _gen_root, "CorridorModBatch")


## Merges all static MeshInstance3D nodes under `root` into combined ArrayMesh nodes grouped by
## (material, cast_shadow, vertex_color), preserving exact world transforms, non-uniform normals,
## negative-scale triangle winding, UVs, vertex colors, and all non-mesh children (colliders/lights).
static func batch_subtree_meshes(
	root: Node3D,
	skip_roots: Array[Node],
	no_shadow_tokens: PackedStringArray,
	out_parent: Node3D,
	batch_prefix: String = "StaticBatch"
) -> int:
	var skip_set: Dictionary = {}
	for n in skip_roots:
		if n != null and is_instance_valid(n):
			skip_set[n.get_instance_id()] = true

	var entries: Array[Dictionary] = []
	var source_meshes: Array[MeshInstance3D] = []
	_collect_mesh_entries(root, Transform3D.IDENTITY, skip_set, no_shadow_tokens, false, entries, source_meshes)

	if entries.is_empty():
		return 0

	# Bucket by (material_id, cast_shadow, has_color)
	var buckets: Dictionary = {}
	for entry in entries:
		var mi: MeshInstance3D = entry["mi"]
		var rel_xform: Transform3D = entry["xform"]
		var cast_shadow_on: bool = entry["shadow"]
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue

		var flip_winding: bool = rel_xform.basis.determinant() < 0.0
		var norm_basis: Basis = rel_xform.basis.inverse().transposed()
		var surf_count := mesh.get_surface_count()

		for s in range(surf_count):
			var arrays: Array = mesh.surface_get_arrays(s)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var src_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if src_verts.is_empty():
				continue

			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mesh.surface_get_material(s)

			var has_color: bool = arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() == src_verts.size()
			var mat_id: int = mat.get_instance_id() if mat != null else 0
			var key := "%d_%d_%d" % [mat_id, 1 if cast_shadow_on else 0, 1 if has_color else 0]

			if not buckets.has(key):
				buckets[key] = {
					"mat": mat,
					"shadow": cast_shadow_on,
					"has_color": has_color,
					"verts": PackedVector3Array(),
					"norms": PackedVector3Array(),
					"uvs": PackedVector2Array(),
					"cols": PackedColorArray(),
					"indices": PackedInt32Array(),
				}

			var bucket: Dictionary = buckets[key]
			var dst_verts: PackedVector3Array = bucket["verts"]
			var dst_norms: PackedVector3Array = bucket["norms"]
			var dst_uvs: PackedVector2Array = bucket["uvs"]
			var dst_cols: PackedColorArray = bucket["cols"]
			var dst_indices: PackedInt32Array = bucket["indices"]

			var base_v := dst_verts.size()
			var v_count := src_verts.size()

			var has_src_norms: bool = arrays[Mesh.ARRAY_NORMAL] != null and (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == v_count
			var src_norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if has_src_norms else PackedVector3Array()
			var has_src_uvs: bool = arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == v_count
			var src_uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if has_src_uvs else PackedVector2Array()
			var src_cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if has_color else PackedColorArray()

			dst_verts.resize(base_v + v_count)
			dst_norms.resize(base_v + v_count)
			dst_uvs.resize(base_v + v_count)
			if has_color:
				dst_cols.resize(base_v + v_count)

			for vi in range(v_count):
				dst_verts[base_v + vi] = rel_xform * src_verts[vi]
				if has_src_norms:
					var tn: Vector3 = norm_basis * src_norms[vi]
					dst_norms[base_v + vi] = tn.normalized() if tn.length_squared() > 1e-10 else Vector3.UP
				else:
					dst_norms[base_v + vi] = Vector3.UP
				dst_uvs[base_v + vi] = src_uvs[vi] if has_src_uvs else Vector2.ZERO
				if has_color:
					dst_cols[base_v + vi] = src_cols[vi]

			var src_idx_var: Variant = arrays[Mesh.ARRAY_INDEX]
			var has_src_idx: bool = src_idx_var != null and (src_idx_var as PackedInt32Array).size() >= 3
			if has_src_idx:
				var src_idx: PackedInt32Array = src_idx_var
				var tri_count := src_idx.size() / 3
				var base_i := dst_indices.size()
				dst_indices.resize(base_i + tri_count * 3)
				for ti in range(tri_count):
					var o := ti * 3
					var d := base_i + o
					if flip_winding:
						dst_indices[d] = base_v + src_idx[o]
						dst_indices[d + 1] = base_v + src_idx[o + 2]
						dst_indices[d + 2] = base_v + src_idx[o + 1]
					else:
						dst_indices[d] = base_v + src_idx[o]
						dst_indices[d + 1] = base_v + src_idx[o + 1]
						dst_indices[d + 2] = base_v + src_idx[o + 2]
			else:
				var tri_count := v_count / 3
				var base_i := dst_indices.size()
				dst_indices.resize(base_i + tri_count * 3)
				for ti in range(tri_count):
					var o := ti * 3
					var d := base_i + o
					if flip_winding:
						dst_indices[d] = base_v + o
						dst_indices[d + 1] = base_v + o + 2
						dst_indices[d + 2] = base_v + o + 1
					else:
						dst_indices[d] = base_v + o
						dst_indices[d + 1] = base_v + o + 1
						dst_indices[d + 2] = base_v + o + 2

			bucket["verts"] = dst_verts
			bucket["norms"] = dst_norms
			bucket["uvs"] = dst_uvs
			bucket["cols"] = dst_cols
			bucket["indices"] = dst_indices

	# Free merged source MeshInstance3D nodes (colliders/lights/dynamic nodes untouched)
	for mi in source_meshes:
		if is_instance_valid(mi):
			var p := mi.get_parent()
			if p != null:
				p.remove_child(mi)
			mi.queue_free()

	# Prune now-empty pure visual holder Node3Ds (never touch typed script nodes, StaticBody3D, skipped nodes)
	_prune_empty_holders(root, skip_set, out_parent)

	# Emit one batched MeshInstance3D per bucket
	var created := 0
	var batch_idx := 0
	for bkey in buckets.keys():
		var bucket: Dictionary = buckets[bkey]
		var b_verts: PackedVector3Array = bucket["verts"]
		var b_indices: PackedInt32Array = bucket["indices"]
		if b_verts.is_empty() or b_indices.is_empty():
			continue

		var out_arrays := []
		out_arrays.resize(Mesh.ARRAY_MAX)
		out_arrays[Mesh.ARRAY_VERTEX] = b_verts
		out_arrays[Mesh.ARRAY_NORMAL] = bucket["norms"]
		out_arrays[Mesh.ARRAY_TEX_UV] = bucket["uvs"]
		out_arrays[Mesh.ARRAY_INDEX] = b_indices
		if bool(bucket["has_color"]):
			out_arrays[Mesh.ARRAY_COLOR] = bucket["cols"]

		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
		# Generate MikkTSpace tangents for StandardMaterial3D buckets that use normal maps (e.g. Suzhou beams, wood)
		if bucket["mat"] is StandardMaterial3D and (bucket["mat"] as StandardMaterial3D).normal_enabled:
			var st_tan := SurfaceTool.new()
			st_tan.create_from(am, 0)
			st_tan.generate_tangents()
			am = st_tan.commit()

		var bmi := MeshInstance3D.new()
		bmi.name = "%s_%02d" % [batch_prefix, batch_idx]
		bmi.mesh = am
		if bucket["mat"] != null:
			bmi.material_override = bucket["mat"]
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(bucket["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out_parent.add_child(bmi)
		created += 1
		batch_idx += 1

	return created


static func _collect_mesh_entries(
	node: Node,
	parent_xform: Transform3D,
	skip_set: Dictionary,
	no_shadow_tokens: PackedStringArray,
	parent_no_shadow: bool,
	entries: Array[Dictionary],
	source_meshes: Array[MeshInstance3D]
) -> void:
	for child in node.get_children():
		if skip_set.has(child.get_instance_id()):
			continue
		var child_xform := parent_xform
		if child is Node3D:
			child_xform = parent_xform * (child as Node3D).transform

		var child_no_shadow := parent_no_shadow
		if not child_no_shadow:
			var cname := String(child.name)
			for tok in no_shadow_tokens:
				if cname.find(tok) != -1:
					child_no_shadow = true
					break

		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null and mi.visible:
				var cast_on := (not child_no_shadow) and (mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				entries.append({
					"mi": mi,
					"xform": child_xform,
					"shadow": cast_on,
				})
				source_meshes.append(mi)

		if child.get_child_count() > 0:
			_collect_mesh_entries(child, child_xform, skip_set, no_shadow_tokens, child_no_shadow, entries, source_meshes)


static func _prune_empty_holders(node: Node, skip_set: Dictionary, keep_node: Node) -> void:
	var children := node.get_children()
	for child in children:
		if skip_set.has(child.get_instance_id()) or child == keep_node:
			continue
		_prune_empty_holders(child, skip_set, keep_node)
		# Only prune plain untyped Node3D grouping folders that have become empty
		if child.get_child_count() == 0 and child.get_class() == "Node3D" and child.get_script() == null:
			node.remove_child(child)
			child.queue_free()


func rebuild() -> void:
	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
		remove_child(_gen_root)
	_gen_root = Node3D.new()
	_gen_root.name = "GeneratedCorridorModule"
	add_child(_gen_root)

	lantern_pivot = null
	lantern_tassel_pivot = null
	lantern_light = null
	lantern_paper_mat = null
	pavilion_eave_glow_mat = null

	match module_type:
		"bay_standard":
			_build_corridor_bay(false)
		"bay_lantern":
			_build_corridor_bay(true)
		"pavilion":
			_build_end_pavilion()
		_:
			_build_corridor_bay(false)


# -------------------------------------------------------------------------
# Material Helpers (with graceful snow_accumulate.gdshader auto-detection)
# -------------------------------------------------------------------------

static func _load_snow_shader() -> Shader:
	if ResourceLoader.exists(SHADER_SNOW_ACCUM):
		var res := load(SHADER_SNOW_ACCUM)
		if res is Shader:
			return res
	return null


static func _make_snow_aware_mat(
	key: String,
	base_color: Color,
	roughness_val: float,
	snow_amount: float,
	snow_threshold: float,
	snow_softness: float = 0.22,
	noise_scale: float = 0.45,
	glint_strength: float = 0.16,
	tex_path: String = "",
	uv_scale: Vector2 = Vector2.ONE,
	micro_bump: float = 0.14,
	pbr_dir: String = "",
	normal_scale: float = 0.85
) -> Material:
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is Material:
			return cached

	var tex: Texture2D = null
	var nor_tex: Texture2D = null
	var rgh_tex: Texture2D = null
	if tex_path != "" and ResourceLoader.exists(tex_path):
		var loaded := load(tex_path)
		if loaded is Texture2D:
			tex = loaded
		nor_tex = AssetCatalog.find_companion_texture(tex_path, "normal")
		rgh_tex = AssetCatalog.find_companion_texture(tex_path, "roughness")

	if pbr_dir != "":
		var pbr_set := AssetCatalog.discover_pbr_set(pbr_dir)
		if nor_tex == null and pbr_set["normal"] is Texture2D:
			nor_tex = pbr_set["normal"] as Texture2D
		if rgh_tex == null and pbr_set["roughness"] is Texture2D:
			rgh_tex = pbr_set["roughness"] as Texture2D

	var snow_set := AssetCatalog.discover_pbr_set("res://assets/textures/pbr/snow")
	var snow_shader := _load_snow_shader()
	var mat: Material
	if snow_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = snow_shader
		var unames := AssetCatalog.get_shader_uniform_names(snow_shader)
		if tex != null:
			AssetCatalog.set_shader_param_safe(sm, unames, "albedo_texture", tex)
		AssetCatalog.set_shader_param_safe(sm, unames, "albedo_color", base_color)
		AssetCatalog.set_shader_param_safe(sm, unames, "roughness_val", roughness_val)
		AssetCatalog.set_shader_param_safe(sm, unames, "uv_scale", uv_scale)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_amount", snow_amount)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_threshold", snow_threshold)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_softness", snow_softness)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_color", Vector3(0.92, 0.95, 0.99))
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_shadow_tint", Vector3(0.76, 0.84, 0.94))
		AssetCatalog.set_shader_param_safe(sm, unames, "glint_strength", glint_strength)
		AssetCatalog.set_shader_param_safe(sm, unames, "noise_scale", noise_scale)
		AssetCatalog.set_shader_param_safe(sm, unames, "micro_bump_strength", micro_bump)
		if nor_tex != null:
			AssetCatalog.set_shader_param_safe(sm, unames, "normal_texture", nor_tex)
			AssetCatalog.set_shader_param_safe(sm, unames, "normal_scale", normal_scale)
		if rgh_tex != null:
			AssetCatalog.set_shader_param_safe(sm, unames, "roughness_texture", rgh_tex)
		if snow_set["normal"] is Texture2D:
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_normal_texture", snow_set["normal"])
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_normal_scale", 0.85)
		if snow_set["albedo"] is Texture2D:
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_albedo_texture", snow_set["albedo"])
		if snow_set["roughness"] is Texture2D:
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_roughness_texture", snow_set["roughness"])
		mat = sm
	else:
		var pbr := StandardMaterial3D.new()
		if tex != null:
			pbr.albedo_texture = tex
		if nor_tex != null:
			pbr.normal_enabled = true
			pbr.normal_texture = nor_tex
			pbr.normal_scale = normal_scale
		if rgh_tex != null:
			pbr.roughness_texture = rgh_tex
		pbr.albedo_color = base_color.lerp(Color(0.92, 0.95, 0.99), clampf(snow_amount * 0.25, 0.0, 0.55))
		pbr.roughness = roughness_val
		pbr.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
		mat = pbr

	_mat_cache[key] = mat
	return mat


static func _make_std_mat(
	key: String,
	color: Color,
	roughness_val: float = 0.7,
	metallic_val: float = 0.0,
	tex_path: String = "",
	uv_scale: Vector2 = Vector2.ONE,
	transparent: bool = false,
	double_sided: bool = false,
	pbr_dir: String = "",
	normal_scale: float = 0.65
) -> StandardMaterial3D:
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is StandardMaterial3D:
			return cached

	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness_val
	m.metallic = metallic_val
	var nor_tex: Texture2D = null
	var rgh_tex: Texture2D = null
	if tex_path != "" and ResourceLoader.exists(tex_path):
		var loaded := load(tex_path)
		if loaded is Texture2D:
			m.albedo_texture = loaded
		nor_tex = AssetCatalog.find_companion_texture(tex_path, "normal")
		rgh_tex = AssetCatalog.find_companion_texture(tex_path, "roughness")

	if pbr_dir != "":
		var pbr_set := AssetCatalog.discover_pbr_set(pbr_dir)
		if nor_tex == null and pbr_set["normal"] is Texture2D:
			nor_tex = pbr_set["normal"] as Texture2D
		if rgh_tex == null and pbr_set["roughness"] is Texture2D:
			rgh_tex = pbr_set["roughness"] as Texture2D

	if nor_tex != null:
		m.normal_enabled = true
		m.normal_texture = nor_tex
		m.normal_scale = normal_scale
	if rgh_tex != null:
		m.roughness_texture = rgh_tex

	m.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[key] = m
	return m


func _mat_vermilion() -> Material:
	return _make_std_mat("corridor_vermilion", Color(0.43, 0.125, 0.09), 0.62, 0.02, "", Vector2(1.0, 2.0), false, false, "res://assets/textures/pbr/wood", 0.35)


func _mat_vermilion_bench() -> Material:
	return _make_snow_aware_mat(
		"corridor_vermilion_bench",
		Color(0.45, 0.135, 0.095),
		0.60,
		0.42,
		0.80,
		0.22,
		1.25,
		0.12,
		"",
		Vector2(2.0, 1.0),
		0.10,
		"res://assets/textures/pbr/wood",
		0.35
	)


func _mat_dark_timber() -> Material:
	return _make_std_mat("corridor_dark_timber", Color(0.78, 0.70, 0.64), 0.72, 0.0, "res://assets/textures/pbr/wood/wood_diff.jpg", Vector2.ONE, false, false, "res://assets/textures/pbr/wood", 0.45)


func _mat_jade_lattice() -> Material:
	return _make_std_mat("corridor_jade_lattice", Color(0.11, 0.27, 0.21), 0.66, 0.0)


func _mat_teal_bracket() -> Material:
	return _make_std_mat("corridor_teal_bracket", Color(0.12, 0.34, 0.31), 0.64, 0.04)


func _mat_dougong_teal() -> Material:
	return _make_std_mat("corridor_dougong_teal", Color(0.24, 0.55, 0.48), 0.54, 0.04, "", Vector2(1.25, 1.8), false, false, "res://assets/textures/pbr/wood", 0.34)


func _mat_gold_accent() -> Material:
	return _make_std_mat("corridor_gold_accent", Color(0.76, 0.60, 0.25), 0.38, 0.48)


func _mat_stone_plinth() -> Material:
	return _make_snow_aware_mat(
		"corridor_stone_plinth",
		Color(0.68, 0.67, 0.64),
		0.78,
		0.55,
		0.68,
		0.22,
		0.65,
		0.10,
		"",
		Vector2(2.0, 1.0),
		0.12,
		"res://assets/textures/pbr/granite",
		0.65
	)


func _mat_stone_floor() -> Material:
	# Light tracked frost/snow patches on sheltered flagstone floor with synthesized normal + roughness maps
	return _make_snow_aware_mat(
		"corridor_stone_floor",
		Color(0.86, 0.89, 0.93),
		0.68,
		0.30,
		0.84,
		0.26,
		0.42,
		0.10,
		TEX_STONE_FLOOR,
		Vector2(1.0, 1.0),
		0.08,
		"",
		0.90
	)


func _mat_roof_tile() -> Material:
	return _make_snow_aware_mat(
		"corridor_roof_tile",
		Color(0.86, 0.90, 0.94),
		0.62,
		0.84,
		0.42,
		0.24,
		0.48,
		0.14,
		TEX_ROOF_TILES_DIFF,
		Vector2.ONE,
		0.12,
		PBR_ROOF_TILES,
		0.80
	)


func _mat_snow_drift() -> Material:
	return _make_snow_aware_mat(
		"corridor_snow_drift",
		Color(0.92, 0.95, 0.99),
		0.84,
		0.96,
		-0.25,
		0.25,
		0.36,
		0.20,
		"",
		Vector2.ONE,
		0.20
	)


func _mat_icicle() -> StandardMaterial3D:
	var m := _make_std_mat("corridor_icicle", Color(0.84, 0.93, 1.0, 0.76), 0.08, 0.05, "", Vector2.ONE, true, false)
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return m


func _mat_suzhou_beam(alt: bool) -> StandardMaterial3D:
	var key := "corridor_suzhou_alt" if alt else "corridor_suzhou_main"
	var path := TEX_SUZHOU_ALT if alt else TEX_SUZHOU_MAIN
	return _make_std_mat(key, Color(1.0, 0.99, 0.96), 0.68, 0.02, path, Vector2.ONE, false, false, "", 0.60)


func _mat_lantern_frame() -> StandardMaterial3D:
	return _make_std_mat("corridor_lantern_frame", Color(0.44, 0.15, 0.09), 0.46, 0.06, "res://assets/textures/pbr/wood/wood_diff.jpg", Vector2(1.4, 2.2), false, false, "res://assets/textures/pbr/wood", 0.42)


func _mat_lantern_tassel() -> StandardMaterial3D:
	return _make_std_mat("corridor_lantern_tassel", Color(0.68, 0.09, 0.08), 0.78, 0.0)


# -------------------------------------------------------------------------
# Low-level Geometry Primitives (guaranteed outward CW winding for Godot 4)
# -------------------------------------------------------------------------

static func add_tri_oriented(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	desired_normal: Vector3
) -> void:
	var n := (v2 - v0).cross(v1 - v0)
	if n.length_squared() < 1e-10:
		return
	var out_n := desired_normal.normalized()
	if n.dot(out_n) < 0.0:
		st.set_normal(out_n)
		st.set_uv(uv0)
		st.add_vertex(v0)
		st.set_normal(out_n)
		st.set_uv(uv2)
		st.add_vertex(v2)
		st.set_normal(out_n)
		st.set_uv(uv1)
		st.add_vertex(v1)
	else:
		st.set_normal(out_n)
		st.set_uv(uv0)
		st.add_vertex(v0)
		st.set_normal(out_n)
		st.set_uv(uv1)
		st.add_vertex(v1)
		st.set_normal(out_n)
		st.set_uv(uv2)
		st.add_vertex(v2)


static func add_quad_oriented(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	desired_normal: Vector3
) -> void:
	add_tri_oriented(st, p0, p1, p2, uv0, uv1, uv2, desired_normal)
	add_tri_oriented(st, p0, p2, p3, uv0, uv2, uv3, desired_normal)


static func _add_box(
	parent: Node3D,
	pos: Vector3,
	sz: Vector3,
	mat: Material,
	node_name: String = "Box",
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _add_cyl(
	parent: Node3D,
	pos: Vector3,
	r_top: float,
	r_bot: float,
	h: float,
	mat: Material,
	segs: int = 16,
	node_name: String = "Cyl",
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


# -------------------------------------------------------------------------
# 9-Slice UV Mapped Suzhou Painted Beam Mesh (preserves central landscape medallion!)
# -------------------------------------------------------------------------

static func _create_painted_beam_mesh(length: float, height: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hx := length * 0.5
	var hy := height * 0.5
	var hz := depth * 0.5

	# Horizontal 3-band UV mapping so central painting stays natural and side fretwork stretches cleanly
	var shoulder := minf(length * 0.24, 0.78)
	var xs := [-hx, -hx + shoulder, hx - shoulder, hx]
	var us := [0.0, 0.20, 0.80, 1.0]

	# Front (+Z) and Back (-Z) painted vertical faces
	for i in range(3):
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		var u0: float = us[i]
		var u1: float = us[i + 1]

		# +Z face
		add_quad_oriented(
			st,
			Vector3(x0, hy, hz), Vector3(x1, hy, hz),
			Vector3(x1, -hy, hz), Vector3(x0, -hy, hz),
			Vector2(u0, 0.0), Vector2(u1, 0.0),
			Vector2(u1, 1.0), Vector2(u0, 1.0),
			Vector3(0.0, 0.0, 1.0)
		)
		# -Z face
		add_quad_oriented(
			st,
			Vector3(x1, hy, -hz), Vector3(x0, hy, -hz),
			Vector3(x0, -hy, -hz), Vector3(x1, -hy, -hz),
			Vector2(u0, 0.0), Vector2(u1, 0.0),
			Vector2(u1, 1.0), Vector2(u0, 1.0),
			Vector3(0.0, 0.0, -1.0)
		)

	# Bottom (-Y) face (maps decorative border strip cleanly)
	add_quad_oriented(
		st,
		Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz),
		Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz),
		Vector2(0.0, 0.02), Vector2(1.0, 0.02),
		Vector2(1.0, 0.14), Vector2(0.0, 0.14),
		Vector3(0.0, -1.0, 0.0)
	)
	# Top (+Y) face
	add_quad_oriented(
		st,
		Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz),
		Vector3(hx, hy, hz), Vector3(-hx, hy, hz),
		Vector2(0.0, 0.02), Vector2(1.0, 0.02),
		Vector2(1.0, 0.14), Vector2(0.0, 0.14),
		Vector3(0.0, 1.0, 0.0)
	)
	# End caps (+X, -X)
	add_quad_oriented(
		st,
		Vector3(hx, hy, hz), Vector3(hx, hy, -hz),
		Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz),
		Vector2(0.0, 0.0), Vector2(0.15, 0.0),
		Vector2(0.15, 1.0), Vector2(0.0, 1.0),
		Vector3(1.0, 0.0, 0.0)
	)
	add_quad_oriented(
		st,
		Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz),
		Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz),
		Vector2(0.0, 0.0), Vector2(0.15, 0.0),
		Vector2(0.15, 1.0), Vector2(0.0, 1.0),
		Vector3(-1.0, 0.0, 0.0)
	)

	return st.commit()


# -------------------------------------------------------------------------
# Corridor Bay Construction (4.0m long Z in [-2.0, +2.0], width 4.2m X in [-2.1, +2.1])
# -------------------------------------------------------------------------

func _build_corridor_bay(with_lantern: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40721 + bay_seed * 997

	_build_bay_floor_and_collider(rng)
	_build_bay_columns_and_crossbeams()
	_build_bay_side_structures(rng)
	_build_bay_ceiling_and_rafters()
	_build_bay_curved_tiled_roof(rng)
	_build_bay_icicles(rng)

	if with_lantern:
		_build_palace_lantern(Vector3(0.0, 3.44, 0.0), 1.0)


func _build_bay_floor_and_collider(rng: RandomNumberGenerator) -> void:
	# Walkable bluestone flagstone deck top strictly at y = 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := CORRIDOR_WIDTH * 0.5 + 0.14
	var hl := BAY_LENGTH * 0.5
	add_quad_oriented(
		st,
		Vector3(-hw, 0.0, -hl), Vector3(hw, 0.0, -hl),
		Vector3(hw, 0.0, hl), Vector3(-hw, 0.0, hl),
		Vector2(0.0, 0.0), Vector2(2.3, 0.0),
		Vector2(2.3, 2.0), Vector2(0.0, 2.0),
		Vector3.UP
	)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "StoneSlabFloor"
	floor_mi.mesh = st.commit()
	floor_mi.material_override = _mat_stone_floor()
	_gen_root.add_child(floor_mi)

	# Dressed stone plinth foundation skirt below floor (y = -0.36..0.0)
	_add_box(_gen_root, Vector3(0.0, -0.185, 0.0), Vector3(CORRIDOR_WIDTH + 0.34, 0.36, BAY_LENGTH + 0.02), _mat_stone_plinth(), "StonePlinthBase")

	# Walkable floor StaticBody3D collider strictly at y = 0.0 with surface_type = "stone"
	var body := StaticBody3D.new()
	body.name = "CorridorFloorCollider"
	body.set_meta("surface_type", "stone")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(CORRIDOR_WIDTH + 0.24, 0.30, BAY_LENGTH)
	col.shape = shape
	col.position = Vector3(0.0, -0.15, 0.0)
	body.add_child(col)
	_gen_root.add_child(body)

	# Soft wind-blown snow drifts tucked along corridor side edges (skip right side when open!)
	var drift_mat := _mat_snow_drift()
	var sides: Array[float] = []
	if not open_left_side:
		sides.append(-1.0)
	if not open_right_side:
		sides.append(1.0)
	for s in sides:
		var drift_mesh := _create_edge_snow_drift_mesh(BAY_LENGTH * 0.94, 0.62, 0.075, rng)
		var dmi := MeshInstance3D.new()
		dmi.name = "EdgeSnowDrift_%s" % ("R" if s > 0.0 else "L")
		dmi.mesh = drift_mesh
		dmi.material_override = drift_mat
		dmi.position = Vector3(s * (COL_X - 0.14), 0.002, 0.0)
		if s < 0.0:
			dmi.scale = Vector3(-1.0, 1.0, 1.0)
		_gen_root.add_child(dmi)

	# At open +X passages, place a flush granite threshold stone stepping cleanly onto snow promenade
	if open_right_side:
		_add_box(_gen_root, Vector3(COL_X + 0.34, -0.02, 0.0), Vector3(0.68, 0.05, BAY_LENGTH - 0.44), _mat_stone_plinth(), "RightThresholdSlab")


static func _create_edge_snow_drift_mesh(length: float, width: float, max_h: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg_z := 10
	var seg_x := 4
	var p_phase := rng.randf_range(0.0, TAU)
	var pts: Array = []

	for iz in range(seg_z + 1):
		var tz := float(iz) / float(seg_z)
		var z := lerpf(-length * 0.5, length * 0.5, tz)
		var row: Array = []
		for ix in range(seg_x + 1):
			var tx := float(ix) / float(seg_x) # 0 = inward edge (thin), 1 = outer column edge (thicker)
			var x := lerpf(-width * 0.65, width * 0.35, tx)
			var edge_fade := sin(tz * PI) * 0.35 + 0.65
			var profile := sin(tx * PI) * (0.45 + 0.55 * tx)
			var undul := 0.78 + 0.22 * sin(tz * TAU * 1.5 + p_phase + tx * 2.2)
			var y := max_h * profile * edge_fade * undul
			if ix == 0 or ix == seg_x:
				y = 0.0
			row.append(Vector3(x, y, z))
		pts.append(row)

	for iz in range(seg_z):
		for ix in range(seg_x):
			var p0: Vector3 = pts[iz][ix]
			var p1: Vector3 = pts[iz][ix + 1]
			var p2: Vector3 = pts[iz + 1][ix + 1]
			var p3: Vector3 = pts[iz + 1][ix]
			var n := (p2 - p0).cross(p1 - p0).normalized()
			if n.y < 0.0:
				n = -n
			add_quad_oriented(
				st, p0, p1, p2, p3,
				Vector2(float(ix) / seg_x, float(iz) / seg_z),
				Vector2(float(ix + 1) / seg_x, float(iz) / seg_z),
				Vector2(float(ix + 1) / seg_x, float(iz + 1) / seg_z),
				Vector2(float(ix) / seg_x, float(iz + 1) / seg_z),
				n
			)

	st.generate_normals()
	return st.commit()


func _add_dougong_capital(parent: Node3D, pos: Vector3, teal_mat: Material, vermilion_mat: Material, gold_mat: Material) -> bool:
	if _dougong_capital_scene == null and ResourceLoader.exists(DOUGONG_CAPITAL_SCENE_PATH):
		_dougong_capital_scene = load(DOUGONG_CAPITAL_SCENE_PATH) as PackedScene
	if _dougong_capital_scene == null:
		return false
	var inst := _dougong_capital_scene.instantiate() as Node3D
	if inst == null:
		return false
	inst.name = "DougongCapitalBlender"
	inst.position = pos
	parent.add_child(inst)
	_apply_dougong_capital_materials(inst, teal_mat, vermilion_mat, gold_mat)
	return true


func _apply_dougong_capital_materials(node: Node, teal_mat: Material, vermilion_mat: Material, gold_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh := mi.mesh
		if mesh != null:
			for surface in range(mesh.get_surface_count()):
				var src := mesh.surface_get_material(surface)
				var mat_name := src.resource_name.to_lower() if src != null else ""
				var chosen := teal_mat
				if "gold" in mat_name:
					chosen = gold_mat
				elif "vermilion" in mat_name or "red" in mat_name:
					chosen = vermilion_mat
				mi.set_surface_override_material(surface, chosen)
	for child in node.get_children():
		_apply_dougong_capital_materials(child, teal_mat, vermilion_mat, gold_mat)


func _build_bay_columns_and_crossbeams() -> void:
	var z_positions: Array[float] = []
	if include_front_columns:
		z_positions.append(BAY_LENGTH * 0.5)
	if include_back_columns:
		z_positions.append(-BAY_LENGTH * 0.5)

	var verm := _mat_vermilion()
	var plinth := _mat_stone_plinth()
	var teal := _mat_dougong_teal()
	var gold := _mat_gold_accent()

	for idx in range(z_positions.size()):
		var z := z_positions[idx]
		var alt_this := use_alt_beam_texture if (z < 0.0) else (not use_alt_beam_texture)

		# Left & Right Round Columns + Carved Drum Plinths + Bracket Capitals
		for s: float in [-1.0, 1.0]:
			var cx := s * COL_X
			# Carved circular granite drum column base (柱础)
			_add_cyl(_gen_root, Vector3(cx, 0.055, z), 0.175, 0.215, 0.11, plinth, 14, "ColumnBase")
			_add_cyl(_gen_root, Vector3(cx, 0.125, z), 0.155, 0.175, 0.03, plinth, 14, "ColumnNeck")
			# Weathered vermilion round column (红柱)
			_add_cyl(_gen_root, Vector3(cx, 0.13 + (COL_HEIGHT - 0.13) * 0.5, z), COL_RADIUS, COL_RADIUS * 1.04, COL_HEIGHT - 0.13, verm, 18, "VermilionColumn")
			# Decorative teal/gold collar ring near capital (箍头)
			_add_cyl(_gen_root, Vector3(cx, COL_HEIGHT - 0.14, z), COL_RADIUS * 1.12, COL_RADIUS * 1.12, 0.12, teal, 16, "ColumnCollar")
			# Blender-built vertical dougong capital. Fall back to the former two-box block if absent.
			if not _add_dougong_capital(_gen_root, Vector3(cx, 3.18, z), teal, verm, gold):
				_add_box(_gen_root, Vector3(cx, COL_HEIGHT + 0.08, z), Vector3(0.46, 0.16, 0.34), teal, "CapitalBracketLower")
				_add_box(_gen_root, Vector3(cx + s * 0.14, COL_HEIGHT + 0.22, z), Vector3(0.64, 0.14, 0.28), verm, "CapitalBracketUpper")
			# Carved Que-ti knee brackets tucked inside column-beam junction (雀替)
			_add_box(_gen_root, Vector3(cx - s * 0.34, 2.86, z), Vector3(0.44, 0.22, 0.12), teal, "QuetiBracket")
			_add_box(_gen_root, Vector3(cx - s * 0.24, 2.75, z), Vector3(0.24, 0.12, 0.10), gold, "QuetiTrim")

			# Column collider so player slides cleanly around columns
			var cbody := StaticBody3D.new()
			cbody.name = "ColumnCollider"
			var cshape := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = COL_RADIUS + 0.04
			cyl.height = COL_HEIGHT
			cshape.shape = cyl
			cshape.position = Vector3(cx, COL_HEIGHT * 0.5, z)
			cbody.add_child(cshape)
			_gen_root.add_child(cbody)

		# Primary Painted Suzhou Cross-Beam (苏式彩画大额枋)
		var beam_len := COL_X * 2.0 - COL_RADIUS * 1.6
		var beam_mi := MeshInstance3D.new()
		beam_mi.name = "SuzhouCrossBeam"
		beam_mi.mesh = _create_painted_beam_mesh(beam_len, 0.44, 0.24)
		beam_mi.material_override = _mat_suzhou_beam(alt_this)
		beam_mi.position = Vector3(0.0, 3.16, z)
		_gen_root.add_child(beam_mi)

		# Upper secondary cross-tie beam & curved truss post (月梁 / 瓜柱)
		_add_box(_gen_root, Vector3(0.0, 3.52, z), Vector3(beam_len * 0.92, 0.18, 0.20), _mat_dark_timber(), "UpperTieBeam")
		_add_box(_gen_root, Vector3(-0.88, 3.80, z), Vector3(0.16, 0.44, 0.16), verm, "TrussPostL")
		_add_box(_gen_root, Vector3(0.88, 3.80, z), Vector3(0.16, 0.44, 0.16), verm, "TrussPostR")
		_add_box(_gen_root, Vector3(0.0, 4.02, z), Vector3(2.05, 0.18, 0.18), _mat_dark_timber(), "TopCollarBeam")
		_add_box(_gen_root, Vector3(0.0, 4.24, z), Vector3(0.16, 0.34, 0.16), verm, "KingPost")

		# Optional front gable finish at corridor start (z = +4.0)
		if include_front_gable and idx == 0:
			_build_gable_end_ornaments(z)


func _build_gable_end_ornaments(z: float) -> void:
	# Hanging painted fascia board & upturned corner bargeboard at corridor start
	var verm := _mat_vermilion()
	var teal := _mat_teal_bracket()
	var roof_mat := _mat_roof_tile()
	var steps := 8
	for s: float in [-1.0, 1.0]:
		for i in range(steps):
			var t0 := float(i) / float(steps)
			var t1 := float(i + 1) / float(steps)
			var p0 := Vector2(s * lerpf(0.0, EAVE_X, t0), _roof_y_at_x(lerpf(0.0, EAVE_X, t0)))
			var p1 := Vector2(s * lerpf(0.0, EAVE_X, t1), _roof_y_at_x(lerpf(0.0, EAVE_X, t1)))
			var mid := (p0 + p1) * 0.5
			var seg_len := p0.distance_to(p1) + 0.04
			var ang := atan2(p1.y - p0.y, p1.x - p0.x)
			_add_box(_gen_root, Vector3(mid.x, mid.y - 0.08, z + 0.06), Vector3(seg_len, 0.16, 0.10), verm, "GableBargeboard", Vector3(0.0, 0.0, ang))
			_add_box(_gen_root, Vector3(mid.x, mid.y - 0.18, z + 0.03), Vector3(seg_len, 0.09, 0.08), teal, "GableTrim", Vector3(0.0, 0.0, ang))
		# Decorative miniature ridge beasts near eave tips (走兽)
		for b in range(4):
			var bx := s * (EAVE_X - 0.18 - float(b) * 0.22)
			var by := _roof_y_at_x(absf(bx)) + 0.16
			_add_box(_gen_root, Vector3(bx, by, z + 0.04), Vector3(0.09, 0.15 + (0.06 if b == 0 else 0.0), 0.11), roof_mat, "RidgeBeast")


func _build_bay_side_structures(_rng: RandomNumberGenerator) -> void:
	var span := BAY_LENGTH - COL_RADIUS * 2.0
	var verm := _mat_vermilion()
	var bench_mat := _mat_vermilion_bench()
	var jade := _mat_jade_lattice()
	var teal := _mat_teal_bracket()

	for s: float in [-1.0, 1.0]:
		var sx := s * COL_X
		var is_open := (s > 0.0 and open_right_side) or (s < 0.0 and open_left_side)

		# Longitudinal Suzhou painted architrave beam (檐枋) along Z
		var side_beam := MeshInstance3D.new()
		side_beam.name = "SideSuzhouBeam_%s" % ("R" if s > 0.0 else "L")
		side_beam.mesh = _create_painted_beam_mesh(span, 0.36, 0.20)
		side_beam.material_override = _mat_suzhou_beam(not use_alt_beam_texture)
		side_beam.position = Vector3(sx, 3.18, 0.0)
		side_beam.rotation.y = PI * 0.5
		_gen_root.add_child(side_beam)

		# Upper decorative openwork green lattice frieze (倒挂楣子 / 花罩, y = 2.66..3.00)
		_build_lattice_panel(
			Vector3(sx, 2.83, 0.0),
			span,
			0.34,
			0.055,
			verm,
			jade,
			4,
			"UpperFretwork_%s" % ("R" if s > 0.0 else "L")
		)
		# Small hanging carved lotus drops (垂莲柱) at upper lintel corners on open bays
		if is_open:
			for dz in [-span * 0.34, span * 0.34]:
				_add_cyl(_gen_root, Vector3(sx, 2.58, dz), 0.045, 0.06, 0.18, teal, 10, "HangingLotusDrop")

		# Lower Green Lattice Railing + Red Wooden Sitting Bench (美人靠, y = 0.0..0.68)
		if not is_open:
			# Top snow-dusted red bench seat / handrail cap (宽座板)
			_add_box(_gen_root, Vector3(sx, 0.62, 0.0), Vector3(0.36, 0.075, span + 0.04), bench_mat, "BenchSeatCap")
			# Outer back-lean rim molding (寻杖边条)
			_add_box(_gen_root, Vector3(sx + s * 0.14, 0.675, 0.0), Vector3(0.08, 0.055, span + 0.04), bench_mat, "BenchOuterRim")
			# Bottom red rail sill
			_add_box(_gen_root, Vector3(sx, 0.14, 0.0), Vector3(0.14, 0.08, span), verm, "RailingBottomRail")
			# Support legs underneath bench
			for lz in [-span * 0.32, 0.0, span * 0.32]:
				_add_box(_gen_root, Vector3(sx, 0.36, lz), Vector3(0.12, 0.50, 0.09), verm, "BenchLeg")
			# Green geometric Chinese latticework panels between rails (步步锦格心)
			_build_lattice_panel(
				Vector3(sx, 0.38, 0.0),
				span - 0.04,
				0.42,
				0.05,
				verm,
				jade,
				3,
				"LowerLattice_%s" % ("R" if s > 0.0 else "L")
			)
			# Solid bench/railing collider so player stays inside closed bays
			var rbody := StaticBody3D.new()
			rbody.name = "BenchRailingCollider_%s" % ("R" if s > 0.0 else "L")
			var rcol := CollisionShape3D.new()
			var rbox := BoxShape3D.new()
			rbox.size = Vector3(0.38, 0.85, span)
			rcol.shape = rbox
			rcol.position = Vector3(sx, 0.425, 0.0)
			rbody.add_child(rcol)
			_gen_root.add_child(rbody)


func _build_lattice_panel(
	center: Vector3,
	length_z: float,
	height_y: float,
	thickness_x: float,
	frame_mat: Material,
	lattice_mat: Material,
	sub_bays: int,
	panel_name: String
) -> void:
	var holder := Node3D.new()
	holder.name = panel_name
	holder.position = center
	_gen_root.add_child(holder)

	var bar := 0.032
	var hh := height_y * 0.5
	var hl := length_z * 0.5

	# Outer vermilion frame bars
	_add_box(holder, Vector3(0.0, hh - bar * 0.5, 0.0), Vector3(thickness_x, bar, length_z), frame_mat, "TopFrame")
	_add_box(holder, Vector3(0.0, -hh + bar * 0.5, 0.0), Vector3(thickness_x, bar, length_z), frame_mat, "BotFrame")

	# Interlocking jade-green Chinese stepped-key fretwork (冰裂/回纹格心)
	var cell_len := length_z / float(sub_bays)
	var inner_h := height_y - bar * 2.0
	var lat_t := thickness_x * 0.72
	var m_bar := 0.026

	for i in range(sub_bays):
		var cz := -hl + cell_len * (float(i) + 0.5)
		# Vertical divider stiles
		if i > 0:
			_add_box(holder, Vector3(0.0, 0.0, -hl + cell_len * float(i)), Vector3(thickness_x, inner_h, bar), frame_mat, "Stile")
		# Horizontal green center rail
		_add_box(holder, Vector3(0.0, 0.0, cz), Vector3(lat_t, m_bar, cell_len - bar), lattice_mat, "MidRail")
		# Inner rectangular green frame inset (回字纹)
		var inset_w := cell_len * 0.58
		var inset_h := inner_h * 0.58
		_add_box(holder, Vector3(0.0, inset_h * 0.5, cz), Vector3(lat_t, m_bar, inset_w), lattice_mat, "KeyTop")
		_add_box(holder, Vector3(0.0, -inset_h * 0.5, cz), Vector3(lat_t, m_bar, inset_w), lattice_mat, "KeyBot")
		_add_box(holder, Vector3(0.0, 0.0, cz - inset_w * 0.5), Vector3(lat_t, inset_h, m_bar), lattice_mat, "KeyL")
		_add_box(holder, Vector3(0.0, 0.0, cz + inset_w * 0.5), Vector3(lat_t, inset_h, m_bar), lattice_mat, "KeyR")
		# Vertical struts tying inset to outer frame
		_add_box(holder, Vector3(0.0, (inner_h + inset_h) * 0.25, cz), Vector3(lat_t, (inner_h - inset_h) * 0.5, m_bar), lattice_mat, "StrutTop")
		_add_box(holder, Vector3(0.0, -(inner_h + inset_h) * 0.25, cz), Vector3(lat_t, (inner_h - inset_h) * 0.5, m_bar), lattice_mat, "StrutBot")


# -------------------------------------------------------------------------
# Curved Qing Roof Profile (举折 concave curve) + Rafters + Corrugated Tiles + Snow
# -------------------------------------------------------------------------

static func _roof_y_at_x(abs_x: float) -> float:
	# Smooth concave Qing roof curve from ridge (x=0, y=4.62) down to upturned eave (x=2.86, y=3.22)
	var t := clampf(abs_x / EAVE_X, 0.0, 1.0)
	var base := lerpf(4.62, 3.22, pow(t, 0.82))
	# Gentle upturned flying-eave kick near drip edge
	var kick := pow(maxf(0.0, t - 0.72) / 0.28, 2.0) * 0.14
	return base + kick


func _build_bay_ceiling_and_rafters() -> void:
	var dark_wood := _mat_dark_timber()
	var teal := _mat_teal_bracket()

	# Longitudinal purlins (檩条) running along Z
	for px: float in [-2.05, -1.18, -0.35, 0.35, 1.18, 2.05]:
		var py := _roof_y_at_x(absf(px)) - 0.24
		_add_cyl(_gen_root, Vector3(px, py, 0.0), 0.09, 0.09, BAY_LENGTH + 0.04, dark_wood, 10, "Purlin", Vector3(PI * 0.5, 0.0, 0.0))

	# Closely spaced timber rafters (椽子) sloping from ridge to eaves every ~0.33m along Z
	var rafter_count := 12
	var st_r := SurfaceTool.new()
	st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rafter_count):
		var z := lerpf(-BAY_LENGTH * 0.5 + 0.16, BAY_LENGTH * 0.5 - 0.16, float(i) / float(rafter_count - 1))
		for s: float in [-1.0, 1.0]:
			var segs := 5
			for k in range(segs):
				var x0 := s * lerpf(0.04, EAVE_X - 0.04, float(k) / float(segs))
				var x1 := s * lerpf(0.04, EAVE_X - 0.04, float(k + 1) / float(segs))
				var y0 := _roof_y_at_x(absf(x0)) - 0.14
				var y1 := _roof_y_at_x(absf(x1)) - 0.14
				_append_beam_segment(st_r, Vector3(x0, y0, z), Vector3(x1, y1, z), 0.045, 0.055)
			# Teal painted flying rafter tip under outer eaves (飞椽头)
			var tip_x := s * (EAVE_X - 0.12)
			var tip_y := _roof_y_at_x(absf(tip_x)) - 0.14
			_add_box(_gen_root, Vector3(tip_x, tip_y, z), Vector3(0.24, 0.06, 0.055), teal, "EaveRafterTip")

	st_r.generate_normals()
	var rmi := MeshInstance3D.new()
	rmi.name = "TimberRafters"
	rmi.mesh = st_r.commit()
	rmi.material_override = dark_wood
	_gen_root.add_child(rmi)

	# Solid curved dark wood roof deck sheathing (望板) right above rafters so zero light leaks
	var st_deck := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var samples := 10
	var hl := BAY_LENGTH * 0.5 + 0.01
	var deck_slope_v: Array[float] = [0.0]
	var deck_slope_len := 0.0
	var prev_deck_x := -EAVE_X
	var prev_deck_y := _roof_y_at_x(EAVE_X) - 0.08
	for sample_i in range(1, samples + 1):
		var sx := lerpf(-EAVE_X, EAVE_X, float(sample_i) / float(samples))
		var sy := _roof_y_at_x(absf(sx)) - 0.08
		deck_slope_len += Vector2(sx - prev_deck_x, sy - prev_deck_y).length()
		deck_slope_v.append(deck_slope_len * TIMBER_UV_SCALE.y)
		prev_deck_x = sx
		prev_deck_y = sy
	for i in range(samples):
		var x0 := lerpf(-EAVE_X, EAVE_X, float(i) / float(samples))
		var x1 := lerpf(-EAVE_X, EAVE_X, float(i + 1) / float(samples))
		var y0 := _roof_y_at_x(absf(x0)) - 0.08
		var y1 := _roof_y_at_x(absf(x1)) - 0.08
		var uv_z0 := -hl * TIMBER_UV_SCALE.x
		var uv_z1 := hl * TIMBER_UV_SCALE.x
		var uv_v0 := deck_slope_v[i]
		var uv_v1 := deck_slope_v[i + 1]
		# Underside visible from inside corridor. Grain runs along the 4m bay (Z).
		add_quad_oriented(
			st_deck,
			Vector3(x0, y0, -hl), Vector3(x0, y0, hl),
			Vector3(x1, y1, hl), Vector3(x1, y1, -hl),
			Vector2(uv_z0, uv_v0), Vector2(uv_z1, uv_v0), Vector2(uv_z1, uv_v1), Vector2(uv_z0, uv_v1),
			Vector3(0.0, -1.0, 0.0)
		)
	st_deck.generate_normals()
	var dmi := MeshInstance3D.new()
	dmi.name = "RoofSheathing"
	dmi.mesh = st_deck.commit()
	dmi.material_override = dark_wood
	_gen_root.add_child(dmi)


static func _append_beam_segment(st: SurfaceTool, a: Vector3, b: Vector3, half_h: float, half_z: float) -> void:
	var dir := (b - a).normalized()
	var side := Vector3(0.0, 0.0, 1.0)
	var up := side.cross(dir).normalized()
	if up.y < 0.0:
		up = -up
	var a_tl := a + up * half_h - side * half_z
	var a_tr := a + up * half_h + side * half_z
	var a_bl := a - up * half_h - side * half_z
	var a_br := a - up * half_h + side * half_z
	var b_tl := b + up * half_h - side * half_z
	var b_tr := b + up * half_h + side * half_z
	var b_bl := b - up * half_h - side * half_z
	var b_br := b - up * half_h + side * half_z

	# Metric UVs keep grain aligned with each rafter and continuous across its slope segments.
	var u0 := absf(a.x) * TIMBER_UV_SCALE.x
	var u1 := absf(b.x) * TIMBER_UV_SCALE.x
	var vz := half_z * TIMBER_UV_SCALE.y
	var vh := half_h * TIMBER_UV_SCALE.y
	# Bottom, left, right, top faces
	add_quad_oriented(st, a_bl, b_bl, b_br, a_br, Vector2(u0, -vz), Vector2(u1, -vz), Vector2(u1, vz), Vector2(u0, vz), -up)
	add_quad_oriented(st, a_tl, b_tl, b_bl, a_bl, Vector2(u0, -vh), Vector2(u1, -vh), Vector2(u1, vh), Vector2(u0, vh), -side)
	add_quad_oriented(st, a_br, b_br, b_tr, a_tr, Vector2(u0, -vh), Vector2(u1, -vh), Vector2(u1, vh), Vector2(u0, vh), side)
	add_quad_oriented(st, a_tr, b_tr, b_tl, a_tl, Vector2(u0, -vz), Vector2(u1, -vz), Vector2(u1, vz), Vector2(u0, vz), up)


func _add_wadang_end_tile(pos: Vector3, roof_mat: Material, face_positive_x: bool) -> bool:
	if _wadang_lotus_scene == null and ResourceLoader.exists(WADANG_LOTUS_SCENE_PATH):
		_wadang_lotus_scene = load(WADANG_LOTUS_SCENE_PATH) as PackedScene
	if _wadang_lotus_scene == null:
		return false
	var inst := _wadang_lotus_scene.instantiate() as Node3D
	if inst == null:
		return false
	inst.name = "WadangEndTileLotus"
	inst.position = pos
	if not face_positive_x:
		inst.rotation = Vector3(0.0, PI, 0.0)
	_apply_wadang_material(inst, roof_mat)
	_gen_root.add_child(inst)
	return true


func _apply_wadang_material(node: Node, roof_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = roof_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_wadang_material(child, roof_mat)


func _build_bay_curved_tiled_roof(rng: RandomNumberGenerator) -> void:
	var roof_mat := _mat_roof_tile()
	var snow_mat := _mat_snow_drift()
	var hl := BAY_LENGTH * 0.5 + 0.01

	# 1. Corrugated grey tiled roof surface (curved Qing slope with raised cylindrical barrel tile ribs!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x_segs := 14
	var z_segs := 32 # 16 full tile corrugation waves across 4.0m (each tile ~0.25m pitch)
	var tile_slope_v: Array[float] = [0.0]
	var tile_slope_len := 0.0
	var prev_tile_x := -EAVE_X
	var prev_tile_y := _roof_y_at_x(EAVE_X)
	for slope_i in range(1, x_segs + 1):
		var slope_x := lerpf(-EAVE_X, EAVE_X, float(slope_i) / float(x_segs))
		var slope_y := _roof_y_at_x(absf(slope_x))
		tile_slope_len += Vector2(slope_x - prev_tile_x, slope_y - prev_tile_y).length()
		# 10 texture columns span 2.5m, matching the 0.25m geometric barrel-tile pitch.
		tile_slope_v.append(tile_slope_len / 2.0)
		prev_tile_x = slope_x
		prev_tile_y = slope_y

	var grid: Array = []
	for iz in range(z_segs + 1):
		var tz := float(iz) / float(z_segs)
		var z := lerpf(-hl, hl, tz)
		var tile_rib := pow(0.5 + 0.5 * cos(tz * TAU * 16.0), 1.6) * 0.055
		var row: Array = []
		for ix in range(x_segs + 1):
			var tx := float(ix) / float(x_segs)
			var x := lerpf(-EAVE_X, EAVE_X, tx)
			var y := _roof_y_at_x(absf(x)) + tile_rib
			row.append(Vector3(x, y, z))
		grid.append(row)

	for iz in range(z_segs):
		for ix in range(x_segs):
			var p0: Vector3 = grid[iz][ix]
			var p1: Vector3 = grid[iz][ix + 1]
			var p2: Vector3 = grid[iz + 1][ix + 1]
			var p3: Vector3 = grid[iz + 1][ix]
			var n := (p2 - p0).cross(p1 - p0).normalized()
			if n.y < 0.0:
				n = -n
			var tile_u0 := lerpf(-hl, hl, float(iz) / float(z_segs)) / 2.5
			var tile_u1 := lerpf(-hl, hl, float(iz + 1) / float(z_segs)) / 2.5
			var tile_v0 := tile_slope_v[ix]
			var tile_v1 := tile_slope_v[ix + 1]
			# Texture columns follow Z and tile rows follow the curved slope X-Y.
			add_quad_oriented(
				st, p0, p1, p2, p3,
				Vector2(tile_u0, tile_v0),
				Vector2(tile_u0, tile_v1),
				Vector2(tile_u1, tile_v1),
				Vector2(tile_u1, tile_v0),
				n
			)

	st.generate_normals()
	var tile_mi := MeshInstance3D.new()
	tile_mi.name = "CorrugatedTileRoof"
	tile_mi.mesh = st.commit()
	tile_mi.material_override = roof_mat
	_gen_root.add_child(tile_mi)

	# Ornate circular eave end tiles (瓦当) along both drip edges (peek cleanly under roof snow!)
	var wadang_count := 16
	for s: float in [-1.0, 1.0]:
		var ex := s * (EAVE_X + 0.01)
		var ey := _roof_y_at_x(EAVE_X) - 0.01
		for i in range(wadang_count):
			var wz := lerpf(-BAY_LENGTH * 0.5 + 0.125, BAY_LENGTH * 0.5 - 0.125, float(i) / float(wadang_count - 1))
			var wadang_pos := Vector3(ex, ey + 0.025, wz)
			if not _add_wadang_end_tile(wadang_pos, roof_mat, s > 0.0):
				_add_cyl(_gen_root, wadang_pos, 0.068, 0.068, 0.05, roof_mat, 8, "WadangEndTile", Vector3(0.0, 0.0, PI * 0.5))

	# 2. Central Roof Ridge (正脊) + Sculpted Snow Blanket over curved roof
	_add_box(_gen_root, Vector3(0.0, 4.72, 0.0), Vector3(0.24, 0.22, BAY_LENGTH + 0.02), roof_mat, "CentralRidge")

	var st_snow := SurfaceTool.new()
	st_snow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sx_segs := 14
	var sz_segs := 12
	var phase := rng.randf_range(0.0, TAU)
	var sgrid: Array = []
	for iz in range(sz_segs + 1):
		var tz := float(iz) / float(sz_segs)
		var z := lerpf(-hl, hl, tz)
		var row: Array = []
		for ix in range(sx_segs + 1):
			var tx := float(ix) / float(sx_segs)
			var x := lerpf(-(EAVE_X - 0.04), (EAVE_X - 0.04), tx)
			var edge_t := absf(x) / (EAVE_X - 0.04)
			var base_y := _roof_y_at_x(absf(x))
			var drift := 0.08 + 0.035 * sin(tz * TAU * 2.0 + phase + edge_t * 3.1)
			# Extra pillowy snow ridge right along crown and slight scalloped overhang near eaves
			var crown_boost := exp(-pow(edge_t * 5.0, 2.0)) * 0.14
			var eave_taper := 1.0 - pow(maxf(0.0, edge_t - 0.85) / 0.15, 2.0) * 0.55
			var y := base_y + (drift + crown_boost) * eave_taper + 0.035
			row.append(Vector3(x, y, z))
		sgrid.append(row)

	for iz in range(sz_segs):
		for ix in range(sx_segs):
			var p0: Vector3 = sgrid[iz][ix]
			var p1: Vector3 = sgrid[iz][ix + 1]
			var p2: Vector3 = sgrid[iz + 1][ix + 1]
			var p3: Vector3 = sgrid[iz + 1][ix]
			var n := (p2 - p0).cross(p1 - p0).normalized()
			if n.y < 0.0:
				n = -n
			add_quad_oriented(
				st_snow, p0, p1, p2, p3,
				Vector2(float(ix) / sx_segs, float(iz) / sz_segs),
				Vector2(float(ix + 1) / sx_segs, float(iz) / sz_segs),
				Vector2(float(ix + 1) / sx_segs, float(iz + 1) / sz_segs),
				Vector2(float(ix) / sx_segs, float(iz + 1) / sz_segs),
				n
			)

	st_snow.generate_normals()
	var smi := MeshInstance3D.new()
	smi.name = "RoofSnowBlanket"
	smi.mesh = st_snow.commit()
	smi.material_override = snow_mat
	_gen_root.add_child(smi)


func _build_bay_icicles(rng: RandomNumberGenerator) -> void:
	# Batched translucent glistening icicle clusters hanging unevenly along both eave drip edges
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ey := _roof_y_at_x(EAVE_X) - 0.05

	for s: float in [-1.0, 1.0]:
		var ex := s * (EAVE_X - 0.02)
		var count := rng.randi_range(9, 15)
		for _i in range(count):
			var iz := rng.randf_range(-BAY_LENGTH * 0.48, BAY_LENGTH * 0.48)
			var ilen := rng.randf_range(0.14, 0.46)
			var irad := rng.randf_range(0.012, 0.026)
			_append_icicle_cone(st, Vector3(ex, ey, iz), irad, ilen)

	st.generate_normals()
	var imi := MeshInstance3D.new()
	imi.name = "EaveIcicles"
	imi.mesh = st.commit()
	imi.material_override = _mat_icicle()
	imi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gen_root.add_child(imi)


static func _append_icicle_cone(st: SurfaceTool, top_pos: Vector3, radius: float, length: float) -> void:
	var segs := 5
	var tip := top_pos + Vector3(0.0, -length, 0.0)
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var p0 := top_pos + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := top_pos + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var mid_dir := Vector3(cos((a0 + a1) * 0.5), -0.15, sin((a0 + a1) * 0.5)).normalized()
		add_tri_oriented(st, p0, p1, tip, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 1.0), mid_dir)


# -------------------------------------------------------------------------
# Hanging Hexagonal Palace Lantern (宫灯)
# -------------------------------------------------------------------------

func _build_palace_lantern(anchor_pos: Vector3, scale_factor: float = 1.0) -> void:
	lantern_pivot = Node3D.new()
	lantern_pivot.name = "PalaceLanternPivot"
	lantern_pivot.position = anchor_pos
	_gen_root.add_child(lantern_pivot)

	var frame_mat := _mat_lantern_frame()
	var gold_mat := _mat_gold_accent()
	var tassel_mat := _mat_lantern_tassel()

	# Unique per-lantern glowing silk paper material so staggered lighting can control each bay independently
	lantern_paper_mat = StandardMaterial3D.new()
	lantern_paper_mat.albedo_color = Color(0.98, 0.80, 0.48)
	lantern_paper_mat.roughness = 0.65
	lantern_paper_mat.emission_enabled = true
	lantern_paper_mat.emission = Color(1.0, 0.64, 0.24)
	lantern_paper_mat.emission_energy_multiplier = 1.2

	var body_center_y := -0.74 * scale_factor
	var body_h := 0.40 * scale_factor
	var body_r := 0.165 * scale_factor

	# Suspension iron chain / rod + ceiling rosette
	_add_cyl(lantern_pivot, Vector3(0.0, -0.22 * scale_factor, 0.0), 0.012, 0.012, 0.44 * scale_factor, frame_mat, 6, "HangRod")
	_add_cyl(lantern_pivot, Vector3(0.0, -0.02, 0.0), 0.055 * scale_factor, 0.055 * scale_factor, 0.04, gold_mat, 8, "HangRosette")

	# Blender-cleaned reusable frame. Paper core, swing pivots, light, and tassels remain procedural.
	var has_detailed_frame := _add_palace_lantern_ornament(lantern_pivot, scale_factor, frame_mat, gold_mat)
	if not has_detailed_frame:
		_add_cyl(lantern_pivot, Vector3(0.0, body_center_y + body_h * 0.5 + 0.10 * scale_factor, 0.0), 0.04 * scale_factor, body_r * 1.18, 0.12 * scale_factor, frame_mat, 6, "LanternCapUpper")
		_add_cyl(lantern_pivot, Vector3(0.0, body_center_y + body_h * 0.5 + 0.025 * scale_factor, 0.0), body_r * 1.24, body_r * 1.06, 0.05 * scale_factor, frame_mat, 6, "LanternCapRim")

	# Glowing hexagonal amber silk/paper body
	_add_cyl(lantern_pivot, Vector3(0.0, body_center_y, 0.0), body_r * 0.96, body_r * 0.90, body_h, lantern_paper_mat, 6, "LanternPaperCore")

	for i in range(6):
		var ang := float(i) / 6.0 * TAU
		var ca := cos(ang)
		var sa := sin(ang)
		var cr := body_r * 1.03
		var spur_r := body_r * 1.28
		if not has_detailed_frame:
			_add_box(lantern_pivot, Vector3(ca * cr, body_center_y, sa * cr), Vector3(0.022 * scale_factor, body_h + 0.04 * scale_factor, 0.022 * scale_factor), frame_mat, "CornerMullion", Vector3(0.0, -ang, 0.0))
			_add_box(lantern_pivot, Vector3(ca * spur_r, body_center_y + body_h * 0.5 + 0.05 * scale_factor, sa * spur_r), Vector3(0.07 * scale_factor, 0.028 * scale_factor, 0.022 * scale_factor), gold_mat, "CornerSpur", Vector3(0.0, -ang, 0.35))
		_add_cyl(lantern_pivot, Vector3(ca * spur_r, body_center_y - 0.02 * scale_factor, sa * spur_r), 0.008 * scale_factor, 0.015 * scale_factor, 0.32 * scale_factor, tassel_mat, 5, "CornerTassel")

	if not has_detailed_frame:
		_add_cyl(lantern_pivot, Vector3(0.0, body_center_y + body_h * 0.45, 0.0), body_r * 1.04, body_r * 1.04, 0.025 * scale_factor, frame_mat, 6, "TopPaneRim")
		_add_cyl(lantern_pivot, Vector3(0.0, body_center_y - body_h * 0.45, 0.0), body_r * 0.99, body_r * 0.99, 0.025 * scale_factor, frame_mat, 6, "BotPaneRim")
		_add_cyl(lantern_pivot, Vector3(0.0, body_center_y - body_h * 0.5 - 0.04 * scale_factor, 0.0), body_r * 1.02, body_r * 0.62, 0.07 * scale_factor, frame_mat, 6, "LanternBottomCap")

	# Central crimson silk tassel with gold bead (垂穗)
	lantern_tassel_pivot = Node3D.new()
	lantern_tassel_pivot.name = "CentralTasselPivot"
	lantern_tassel_pivot.position = Vector3(0.0, body_center_y - body_h * 0.5 - 0.075 * scale_factor, 0.0)
	lantern_pivot.add_child(lantern_tassel_pivot)
	_add_cyl(lantern_tassel_pivot, Vector3(0.0, -0.02 * scale_factor, 0.0), 0.024 * scale_factor, 0.024 * scale_factor, 0.04 * scale_factor, gold_mat, 8, "TasselBead")
	_add_cyl(lantern_tassel_pivot, Vector3(0.0, -0.17 * scale_factor, 0.0), 0.016 * scale_factor, 0.032 * scale_factor, 0.28 * scale_factor, tassel_mat, 8, "TasselFringe")

	# Distance-managed warm amber OmniLight3D
	lantern_light = OmniLight3D.new()
	lantern_light.name = "LanternOmniLight"
	lantern_light.position = Vector3(0.0, body_center_y, 0.0)
	lantern_light.light_color = Color(1.0, 0.67, 0.30)
	lantern_light.light_energy = 1.0
	lantern_light.omni_range = 9.0 * scale_factor
	lantern_light.omni_attenuation = 1.55
	lantern_light.shadow_enabled = false
	lantern_light.distance_fade_enabled = true
	lantern_light.distance_fade_begin = 28.0
	lantern_light.distance_fade_length = 18.0
	lantern_pivot.add_child(lantern_light)

	# Batch the 24 static lantern frame/gold/tassel sub-meshes down to ~4 no-shadow meshes per lantern!
	var lantern_skips: Array[Node] = [lantern_tassel_pivot]
	var empty_skips: Array[Node] = []
	batch_subtree_meshes(lantern_pivot, lantern_skips, PackedStringArray(["a", "e", "i", "o", "u", "L", "H", "C", "T", "B"]), lantern_pivot, "LanternBatch")
	batch_subtree_meshes(lantern_tassel_pivot, empty_skips, PackedStringArray(["T"]), lantern_tassel_pivot, "TasselBatch")


func _add_palace_lantern_ornament(parent: Node3D, scale_factor: float, frame_mat: Material, gold_mat: Material) -> bool:
	if _palace_lantern_scene == null and ResourceLoader.exists(PALACE_LANTERN_SCENE_PATH):
		_palace_lantern_scene = load(PALACE_LANTERN_SCENE_PATH) as PackedScene
	if _palace_lantern_scene == null:
		return false
	var inst := _palace_lantern_scene.instantiate() as Node3D
	if inst == null:
		return false
	inst.name = "PalaceLanternBlenderFrame"
	inst.scale = Vector3.ONE * scale_factor
	parent.add_child(inst)
	_apply_lantern_frame_materials(inst, frame_mat, gold_mat)
	return true


func _apply_lantern_frame_materials(node: Node, frame_mat: Material, gold_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh := mi.mesh
		if mesh != null:
			for s in range(mesh.get_surface_count()):
				var src := mesh.surface_get_material(s)
				var mat_name := src.resource_name.to_lower() if src != null else ""
				mi.set_surface_override_material(s, gold_mat if "gold" in mat_name else frame_mat)
	for child in node.get_children():
		_apply_lantern_frame_materials(child, frame_mat, gold_mat)


func apply_lantern_state(intensity: float, flicker: float = 1.0) -> void:
	var lv := clampf(intensity, 0.0, 1.0)
	if lantern_paper_mat != null:
		# Subtle warm parchment even during daylight (0.0 -> 0.28), rich warm amber glow at night (1.0 -> 3.6)
		lantern_paper_mat.emission_energy_multiplier = lerpf(0.28, 3.6, pow(lv, 0.85)) * flicker
		lantern_paper_mat.emission = Color(1.0, 0.72, 0.36).lerp(Color(1.0, 0.60, 0.20), lv)
	if lantern_light != null:
		var energy := lerpf(0.05, 2.75, pow(lv, 1.05)) * flicker
		lantern_light.light_energy = energy
		lantern_light.visible = energy > 0.02
	if pavilion_eave_glow_mat != null:
		pavilion_eave_glow_mat.emission_energy_multiplier = lerpf(0.0, 2.2, pow(lv, 1.25)) * flicker


# -------------------------------------------------------------------------
# End Pavilion / Open Lakeside Gallery Transition (z = -52..-58, 5.6m x 6.0m)
# -------------------------------------------------------------------------

func _build_end_pavilion() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90917

	var pw := 5.6 # x in [-2.8, +2.8]
	var pd := 6.0 # z in [-3.0, +3.0] -> world z in [-52.0, -58.0] when placed at z = -55.0
	var col_h := 3.85
	var cx := 2.32
	var cz := 2.42

	var verm := _mat_vermilion()
	var plinth := _mat_stone_plinth()
	var teal := _mat_teal_bracket()
	var gold := _mat_gold_accent()
	var dark_wood := _mat_dark_timber()
	var roof_mat := _mat_roof_tile()
	var snow_mat := _mat_snow_drift()
	var jade := _mat_jade_lattice()
	var bench_mat := _mat_vermilion_bench()

	# 1. Pavilion Stone Flagstone Deck strictly at y = 0.0 + surface_type = "stone" collider
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_quad_oriented(
		st,
		Vector3(-pw * 0.5, 0.0, -pd * 0.5), Vector3(pw * 0.5, 0.0, -pd * 0.5),
		Vector3(pw * 0.5, 0.0, pd * 0.5), Vector3(-pw * 0.5, 0.0, pd * 0.5),
		Vector2(0.0, 0.0), Vector2(3.0, 0.0), Vector2(3.0, 3.2), Vector2(0.0, 3.2),
		Vector3.UP
	)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "PavilionStoneFloor"
	floor_mi.mesh = st.commit()
	floor_mi.material_override = _mat_stone_floor()
	_gen_root.add_child(floor_mi)

	_add_box(_gen_root, Vector3(0.0, -0.185, 0.0), Vector3(pw + 0.24, 0.36, pd + 0.24), plinth, "PavilionPlinth")

	var body := StaticBody3D.new()
	body.name = "PavilionFloorCollider"
	body.set_meta("surface_type", "stone")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(pw, 0.30, pd)
	col.shape = shape
	col.position = Vector3(0.0, -0.15, 0.0)
	body.add_child(col)
	_gen_root.add_child(body)

	# 2. Four Heavy Corner Vermilion Pavilion Columns + Carved Plinths + Bracket Capitals
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var px := sx * cx
			var pz := sz * cz
			_add_cyl(_gen_root, Vector3(px, 0.065, pz), 0.21, 0.26, 0.13, plinth, 16, "PavilionColBase")
			_add_cyl(_gen_root, Vector3(px, 0.13 + (col_h - 0.13) * 0.5, pz), 0.175, 0.185, col_h - 0.13, verm, 18, "PavilionColumn")
			_add_cyl(_gen_root, Vector3(px, col_h - 0.15, pz), 0.20, 0.20, 0.14, teal, 16, "PavilionCollar")
			_add_box(_gen_root, Vector3(px, col_h + 0.10, pz), Vector3(0.56, 0.18, 0.56), teal, "PavilionBracketL")
			_add_box(_gen_root, Vector3(px + sx * 0.12, col_h + 0.25, pz + sz * 0.12), Vector3(0.72, 0.16, 0.72), verm, "PavilionBracketU")

			var cbody := StaticBody3D.new()
			cbody.name = "PavilionColCollider"
			var ccol := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.22
			cyl.height = col_h
			ccol.shape = cyl
			ccol.position = Vector3(px, col_h * 0.5, pz)
			cbody.add_child(ccol)
			_gen_root.add_child(cbody)

	# 3. Four Rich Painted Suzhou Architrave Beams + Upper Openwork Fretwork on all 4 sides
	# Front/Back beams along X
	for sz: float in [-1.0, 1.0]:
		var b_mi := MeshInstance3D.new()
		b_mi.name = "PavilionBeamX"
		b_mi.mesh = _create_painted_beam_mesh(cx * 2.0 - 0.24, 0.46, 0.26)
		b_mi.material_override = _mat_suzhou_beam(sz < 0.0)
		b_mi.position = Vector3(0.0, col_h - 0.34, sz * cz)
		_gen_root.add_child(b_mi)

	# Clean upper fretwork along -Z, +X, -X (rotations properly aligned)
	for side_cfg in [
		[Vector3(0.0, col_h - 0.74, -cz), PI * 0.5, cx * 2.0 - 0.36],
		[Vector3(cx, col_h - 0.74, 0.0), 0.0, cz * 2.0 - 0.36],
		[Vector3(-cx, col_h - 0.74, 0.0), 0.0, cz * 2.0 - 0.36],
	]:
		var p_pos: Vector3 = side_cfg[0]
		var p_rot: float = side_cfg[1]
		var p_len: float = side_cfg[2]
		var wrap := Node3D.new()
		wrap.position = p_pos
		wrap.rotation.y = p_rot
		_gen_root.add_child(wrap)
		_build_lattice_panel_into(wrap, p_len, 0.34, 0.06, verm, jade, 4)

	# Side beams along Z (+X and -X)
	for sx: float in [-1.0, 1.0]:
		var b_mi := MeshInstance3D.new()
		b_mi.name = "PavilionBeamZ"
		b_mi.mesh = _create_painted_beam_mesh(cz * 2.0 - 0.24, 0.46, 0.26)
		b_mi.material_override = _mat_suzhou_beam(sx > 0.0)
		b_mi.position = Vector3(sx * cx, col_h - 0.34, 0.0)
		b_mi.rotation.y = PI * 0.5
		_gen_root.add_child(b_mi)

	# Short bench/railing ONLY on -X side (keeping +X and -Z 100% open to lakeside promenade & viewing terrace!)
	var west_span := cz * 2.0 - 0.42
	_add_box(_gen_root, Vector3(-cx, 0.62, 0.0), Vector3(0.38, 0.075, west_span), bench_mat, "PavilionWestBench")
	_add_box(_gen_root, Vector3(-cx, 0.14, 0.0), Vector3(0.14, 0.08, west_span), verm, "PavilionWestRailBot")
	_build_lattice_panel(Vector3(-cx, 0.38, 0.0), west_span - 0.06, 0.42, 0.055, verm, jade, 3, "PavilionWestLattice")
	var wb := StaticBody3D.new()
	wb.name = "PavilionWestBenchCol"
	var wc := CollisionShape3D.new()
	var wsh := BoxShape3D.new()
	wsh.size = Vector3(0.40, 0.85, west_span)
	wc.shape = wsh
	wc.position = Vector3(-cx, 0.425, 0.0)
	wb.add_child(wc)
	_gen_root.add_child(wb)

	# Scenic SeatAnchors along PavilionWestBench (facing +X/+Z-open toward Kunming Lake & Foxiangge)
	var seat_specs := [
		{
			"name": "PavilionWestSeatCenter",
			"id": "pavilion_west_center",
			"pos": Vector3(-2.20, 0.0, 0.0),
			"yaw": -PI * 0.5,
			"label": "尽头方亭 · 西栏观湖",
			"look": Vector3(165.0, 14.0, -220.0),
			"orbit": Vector3(1.10, 0.36, -1.98),
		},
		{
			"name": "PavilionWestSeatNorth",
			"id": "pavilion_west_north",
			"pos": Vector3(-2.20, 0.0, -1.30),
			"yaw": -PI * 0.44,
			"label": "尽头方亭 · 北隅望阁",
			"look": Vector3(185.0, 22.0, -310.0),
			"orbit": Vector3(-1.05, 0.36, -1.92),
		},
	]
	for spec in seat_specs:
		var sa := SeatAnchorScript.new()
		sa.name = String(spec["name"])
		sa.seat_id = String(spec["id"])
		sa.seat_label = String(spec["label"])
		sa.prompt_text = "[E] 坐在亭中赏雪 · 聆听《发如雪》"
		sa.seat_height = 0.6575
		sa.use_look_target_world = true
		sa.look_target_world = spec["look"]
		sa.camera_orbit_local = spec["orbit"]
		sa.is_pavilion = true
		sa.position = spec["pos"]
		sa.rotation.y = float(spec["yaw"])
		_gen_root.add_child(sa)

	# 4. Ornate Coffered Pavilion Ceiling (藻井) + Warm Night Eave Glow Accent Strip
	_add_box(_gen_root, Vector3(0.0, col_h + 0.14, 0.0), Vector3(cx * 2.1, 0.14, cz * 2.1), dark_wood, "PavilionCeilingDeck")
	_add_box(_gen_root, Vector3(0.0, col_h + 0.05, 0.0), Vector3(2.4, 0.12, 2.4), teal, "CofferedRingOuter")
	_add_box(_gen_root, Vector3(0.0, col_h + 0.09, 0.0), Vector3(1.5, 0.10, 1.5), gold, "CofferedRingInner")

	pavilion_eave_glow_mat = StandardMaterial3D.new()
	pavilion_eave_glow_mat.albedo_color = Color(0.95, 0.72, 0.35)
	pavilion_eave_glow_mat.emission_enabled = true
	pavilion_eave_glow_mat.emission = Color(1.0, 0.68, 0.28)
	pavilion_eave_glow_mat.emission_energy_multiplier = 0.0
	# Subtle recessed golden eaves uplight strip matching 07_night_foxiangge.jpeg
	for sz: float in [-1.0, 1.0]:
		_add_box(_gen_root, Vector3(0.0, col_h + 0.02, sz * (cz + 0.22)), Vector3(cx * 2.15, 0.05, 0.06), pavilion_eave_glow_mat, "EaveGlowStripX")
	for sx: float in [-1.0, 1.0]:
		_add_box(_gen_root, Vector3(sx * (cx + 0.22), col_h + 0.02, 0.0), Vector3(0.06, 0.05, cz * 2.15), pavilion_eave_glow_mat, "EaveGlowStripZ")

	# 5. Sweeping Curved Double-Eave Pyramidal/Hipped Qing Pavilion Roof (攒尖重檐顶) + Snow Blanket + Gold Finial
	_build_pavilion_tiered_roof(col_h + 0.28, 3.65, 3.85, 1.25, roof_mat, snow_mat, rng, "LowerTierRoof")
	# Upper lantern drum / clerestory neck between lower & upper eaves
	_add_box(_gen_root, Vector3(0.0, col_h + 1.48, 0.0), Vector3(3.15, 0.56, 3.30), verm, "UpperClerestoryDrum")
	_add_box(_gen_root, Vector3(0.0, col_h + 1.48, 0.0), Vector3(3.22, 0.22, 3.36), teal, "UpperClerestoryTrim")
	_build_pavilion_tiered_roof(col_h + 1.72, 2.55, 2.68, 1.55, roof_mat, snow_mat, rng, "UpperTierRoof")

	# Golden bronze lotus roof spire (鎏金宝顶)
	var peak_y := col_h + 1.72 + 1.55
	_add_cyl(_gen_root, Vector3(0.0, peak_y + 0.14, 0.0), 0.16, 0.28, 0.26, gold, 12, "FinialLotusBase")
	_add_cyl(_gen_root, Vector3(0.0, peak_y + 0.42, 0.0), 0.14, 0.18, 0.32, gold, 12, "FinialVase")
	_add_cyl(_gen_root, Vector3(0.0, peak_y + 0.70, 0.0), 0.015, 0.13, 0.28, gold, 12, "FinialSpire")

	# 6. Hero Centerpiece Palace Lantern (slightly larger scale 1.22)
	_build_palace_lantern(Vector3(0.0, col_h - 0.04, 0.0), 1.22)

	# 7. Glistening Icicles around lower pavilion flying eaves
	var st_ice := SurfaceTool.new()
	st_ice.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eave_y := col_h + 0.16
	for sx: float in [-1.0, 1.0]:
		for i in range(12):
			var iz := lerpf(-3.65, 3.65, float(i) / 11.0)
			_append_icicle_cone(st_ice, Vector3(sx * 3.55, eave_y, iz), rng.randf_range(0.014, 0.028), rng.randf_range(0.16, 0.48))
	for sz: float in [-1.0, 1.0]:
		for i in range(12):
			var ix := lerpf(-3.50, 3.50, float(i) / 11.0)
			_append_icicle_cone(st_ice, Vector3(ix, eave_y, sz * 3.72), rng.randf_range(0.014, 0.028), rng.randf_range(0.16, 0.48))
	st_ice.generate_normals()
	var ice_mi := MeshInstance3D.new()
	ice_mi.name = "PavilionIcicles"
	ice_mi.mesh = st_ice.commit()
	ice_mi.material_override = _mat_icicle()
	ice_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gen_root.add_child(ice_mi)


func _build_lattice_panel_into(
	holder: Node3D,
	length_z: float,
	height_y: float,
	thickness_x: float,
	frame_mat: Material,
	lattice_mat: Material,
	sub_bays: int
) -> void:
	var bar := 0.032
	var hh := height_y * 0.5
	var hl := length_z * 0.5
	_add_box(holder, Vector3(0.0, hh - bar * 0.5, 0.0), Vector3(thickness_x, bar, length_z), frame_mat, "TopFrame")
	_add_box(holder, Vector3(0.0, -hh + bar * 0.5, 0.0), Vector3(thickness_x, bar, length_z), frame_mat, "BotFrame")
	var cell_len := length_z / float(sub_bays)
	var inner_h := height_y - bar * 2.0
	var lat_t := thickness_x * 0.72
	var m_bar := 0.026
	for i in range(sub_bays):
		var cz := -hl + cell_len * (float(i) + 0.5)
		if i > 0:
			_add_box(holder, Vector3(0.0, 0.0, -hl + cell_len * float(i)), Vector3(thickness_x, inner_h, bar), frame_mat, "Stile")
		_add_box(holder, Vector3(0.0, 0.0, cz), Vector3(lat_t, m_bar, cell_len - bar), lattice_mat, "MidRail")
		var inset_w := cell_len * 0.56
		var inset_h := inner_h * 0.56
		_add_box(holder, Vector3(0.0, inset_h * 0.5, cz), Vector3(lat_t, m_bar, inset_w), lattice_mat, "KeyTop")
		_add_box(holder, Vector3(0.0, -inset_h * 0.5, cz), Vector3(lat_t, m_bar, inset_w), lattice_mat, "KeyBot")
		_add_box(holder, Vector3(0.0, 0.0, cz - inset_w * 0.5), Vector3(lat_t, inset_h, m_bar), lattice_mat, "KeyL")
		_add_box(holder, Vector3(0.0, 0.0, cz + inset_w * 0.5), Vector3(lat_t, inset_h, m_bar), lattice_mat, "KeyR")


func _build_pavilion_tiered_roof(
	base_y: float,
	half_w: float,
	half_d: float,
	rise_h: float,
	roof_mat: Material,
	snow_mat: Material,
	rng: RandomNumberGenerator,
	tier_name: String
) -> void:
	# Sweeping concave pyramidal roof with upturned flying corners (飞檐翘角)
	var st_tile := SurfaceTool.new()
	st_tile.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_snow := SurfaceTool.new()
	st_snow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rings := 8
	var side_segs := 10
	var phase := rng.randf_range(0.0, TAU)

	# 4 triangular/trapezoidal faces of the hipped roof
	var corners: Array[Vector2] = [
		Vector2(-1.0, -1.0),
		Vector2(1.0, -1.0),
		Vector2(1.0, 1.0),
		Vector2(-1.0, 1.0),
	]

	for face in range(4):
		var c0: Vector2 = corners[face]
		var c1: Vector2 = corners[(face + 1) % 4]
		var grid_t: Array = []
		var grid_s: Array = []

		for r in range(rings + 1):
			var tr := float(r) / float(rings) # 0 = peak, 1 = outer eave
			var row_t: Array = []
			var row_s: Array = []
			for s in range(side_segs + 1):
				var ts := float(s) / float(side_segs)
				var edge_dir := c0.lerp(c1, ts)
				# Extra flared flying corner lift (翘角) when near corners (ts near 0 or 1)
				var corner_weight := pow(absf(ts * 2.0 - 1.0), 2.4)
				var flare := 1.0 + corner_weight * tr * 0.09
				var x := edge_dir.x * half_w * tr * flare
				var z := edge_dir.y * half_d * tr * flare

				# Concave Qing roof slope + corner swoop upward
				var y_slope := base_y + rise_h * pow(1.0 - tr, 1.48)
				var corner_lift := corner_weight * pow(tr, 2.2) * 0.34
				# Corrugated tile rib wave along perimeter
				var rib := (0.5 + 0.5 * cos(ts * TAU * 8.0)) * 0.04 * tr
				var y := y_slope + corner_lift + rib
				row_t.append(Vector3(x, y, z))

				# Sculpted snow blanket resting cleanly atop tile slope
				var snow_thick := (0.07 + 0.03 * sin(ts * TAU * 2.0 + phase + float(face))) * (1.0 - pow(maxf(0.0, tr - 0.88) / 0.12, 2.0) * 0.6)
				row_s.append(Vector3(x * 0.985, y + snow_thick + 0.025, z * 0.985))
			grid_t.append(row_t)
			grid_s.append(row_s)

		for r in range(rings):
			for s in range(side_segs):
				# Tile face
				var tp0: Vector3 = grid_t[r][s]
				var tp1: Vector3 = grid_t[r][s + 1]
				var tp2: Vector3 = grid_t[r + 1][s + 1]
				var tp3: Vector3 = grid_t[r + 1][s]
				var out_hint := Vector3((c0.x + c1.x) * 0.5, 0.85, (c0.y + c1.y) * 0.5).normalized()
				add_quad_oriented(st_tile, tp0, tp1, tp2, tp3, Vector2(float(s) / side_segs, float(r) / rings), Vector2(float(s + 1) / side_segs, float(r) / rings), Vector2(float(s + 1) / side_segs, float(r + 1) / rings), Vector2(float(s) / side_segs, float(r + 1) / rings), out_hint)
				# Underside eave soffit so looking up under flying eaves is solid dark timber/tile
				add_quad_oriented(st_tile, tp0 - Vector3(0.0, 0.09, 0.0), tp3 - Vector3(0.0, 0.09, 0.0), tp2 - Vector3(0.0, 0.09, 0.0), tp1 - Vector3(0.0, 0.09, 0.0), Vector2.ZERO, Vector2.DOWN, Vector2.ONE, Vector2.RIGHT, -out_hint)

				# Snow face
				var sp0: Vector3 = grid_s[r][s]
				var sp1: Vector3 = grid_s[r][s + 1]
				var sp2: Vector3 = grid_s[r + 1][s + 1]
				var sp3: Vector3 = grid_s[r + 1][s]
				add_quad_oriented(st_snow, sp0, sp1, sp2, sp3, Vector2(float(s) / side_segs, float(r) / rings), Vector2(float(s + 1) / side_segs, float(r) / rings), Vector2(float(s + 1) / side_segs, float(r + 1) / rings), Vector2(float(s) / side_segs, float(r + 1) / rings), out_hint)

	st_tile.generate_normals()
	var tmi := MeshInstance3D.new()
	tmi.name = "%s_Tiles" % tier_name
	tmi.mesh = st_tile.commit()
	tmi.material_override = roof_mat
	_gen_root.add_child(tmi)

	st_snow.generate_normals()
	var smi := MeshInstance3D.new()
	smi.name = "%s_Snow" % tier_name
	smi.mesh = st_snow.commit()
	smi.material_override = snow_mat
	_gen_root.add_child(smi)

	# 4 Diagonal Hip Ridges + Corner Ridge Beasts (垂脊 + 走兽)
	for c: Vector2 in corners:
		for k in range(5):
			var tr := 0.2 + float(k) * 0.19
			var flare := 1.0 + tr * 0.09
			var x := c.x * half_w * tr * flare
			var z := c.y * half_d * tr * flare
			var y := base_y + rise_h * pow(1.0 - tr, 1.48) + pow(tr, 2.2) * 0.34 + 0.12
			if k >= 3:
				_add_box(_gen_root, Vector3(x, y + 0.08, z), Vector3(0.11, 0.18, 0.11), roof_mat, "PavilionRidgeBeast")
