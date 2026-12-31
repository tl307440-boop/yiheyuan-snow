extends Node3D
## Longevity Hill (万寿山) & Tower of Buddhist Incense (佛香阁) iconic silhouette across Kunming Lake.
## Positioned at (185.0, -1.2, -320.0) facing the Long Corridor promenade at (0, 0, -25).
## Exposes `set_night_lighting(level: float) -> void` for staggered warm golden night illumination.

const SNOW_SHADER_PATH := "res://assets/shaders/snow_accumulate.gdshader"
const SNOW_DIFF_PATH := "res://assets/textures/pbr/snow/snow_diff.jpg"
const SNOW_NOR_PATH := "res://assets/textures/pbr/snow/snow_nor_gl.png"
const SNOW_RGH_PATH := "res://assets/textures/pbr/snow/snow_rough.png"
const GRANITE_DIFF_PATH := "res://assets/textures/pbr/granite/granite_diff.jpg"
const GRANITE_NOR_PATH := "res://assets/textures/pbr/granite/granite_nor_gl.png"
const GRANITE_RGH_PATH := "res://assets/textures/pbr/granite/granite_rough.png"
const WOOD_NOR_PATH := "res://assets/textures/pbr/wood/wood_nor_gl.png"
const WOOD_RGH_PATH := "res://assets/textures/pbr/wood/wood_rough.png"
const FOREST_DIFF_PATH := "res://assets/textures/pbr/forest_ground/forest_ground_diff_2k.jpg"
const FOREST_NOR_PATH := "res://assets/textures/pbr/forest_ground/forest_ground_nor_gl_2k.jpg"
const FOREST_RGH_PATH := "res://assets/textures/pbr/forest_ground/forest_ground_rough_2k.jpg"
const ROCK_DIFF_PATH := "res://assets/textures/pbr/rock_cliff/rock_cliff_diff_2k.jpg"
const ROCK_NOR_PATH := "res://assets/textures/pbr/rock_cliff/rock_cliff_nor_gl_2k.jpg"
const ROCK_RGH_PATH := "res://assets/textures/pbr/rock_cliff/rock_cliff_rough_2k.jpg"
const SUZHOU_DIFF_PATH := "res://assets/textures/architecture/tex_suzhou_beam.jpeg"
const SUZHOU_NOR_PATH := "res://assets/textures/architecture/tex_suzhou_beam_normal.png"
const SUZHOU_RGH_PATH := "res://assets/textures/architecture/tex_suzhou_beam_roughness.png"
const ROOF_TILE_DIFF_PATH := "res://assets/textures/pbr/roof_tiles/roof_tiles_diff_2k.jpg"
const ROOF_TILE_NOR_PATH := "res://assets/textures/pbr/roof_tiles/roof_tiles_nor_gl_2k.jpg"
const ROOF_TILE_RGH_PATH := "res://assets/textures/pbr/roof_tiles/roof_tiles_rough_2k.jpg"

@onready var _terrain_root: Node3D = $TerrainRoot
@onready var _pine_root: Node3D = $PineForestRoot
@onready var _waterfront_root: Node3D = $WaterfrontRoot
@onready var _paiyun_root: Node3D = $PaiyunRoot
@onready var _pedestal_root: Node3D = $PedestalRoot
@onready var _foxiangge_root: Node3D = $FoxianggeRoot
@onready var _wisdom_root: Node3D = $WisdomSeaRoot
@onready var _lights_root: Node3D = $NightLightsRoot

var _snow_shader: Shader
var _tex_snow_diff: Texture2D
var _tex_snow_nor: Texture2D
var _tex_snow_rgh: Texture2D
var _tex_granite_diff: Texture2D
var _tex_granite_nor: Texture2D
var _tex_granite_rgh: Texture2D
var _tex_wood_nor: Texture2D
var _tex_wood_rgh: Texture2D
var _tex_forest_diff: Texture2D
var _tex_forest_nor: Texture2D
var _tex_forest_rgh: Texture2D
var _tex_rock_diff: Texture2D
var _tex_rock_nor: Texture2D
var _tex_rock_rgh: Texture2D
var _tex_suzhou_diff: Texture2D
var _tex_suzhou_nor: Texture2D
var _tex_suzhou_rgh: Texture2D
var _tex_roof_tile_diff: Texture2D
var _tex_roof_tile_nor: Texture2D
var _tex_roof_tile_rgh: Texture2D

# Shared architectural PBR / snow-accumulate materials
var _mat_hill_terrain: Material
var _mat_pine: Material
var _mat_stone_warm: Material
var _mat_marble_snow: Material
var _mat_vermilion: Material
var _mat_dark_wood: Material
var _mat_dougong: Material
var _mat_roof_grey: Material
var _mat_roof_imperial_gold: Material
var _mat_ochre_brick: Material
var _mat_spire_gold: StandardMaterial3D

# Dedicated architectural uplight wash materials (zero emission at day -> warm golden wash at night)
var _mat_wf_stone_lit: Material
var _mat_wf_red_lit: StandardMaterial3D
var _mat_paiyun_stone_lit: Material
var _mat_paiyun_red_lit: StandardMaterial3D
var _mat_pedestal_stone_lit: Material
var _mat_pedestal_marble_lit: Material
var _mat_fx_plinth_lit: Material
var _mat_fx_red_lit: StandardMaterial3D
var _mat_wisdom_body_lit: Material
var _mat_b1_pier_limestone: Material
var _mat_b1_pier_cap: Material

# Staggered lighting tier dictionaries:
# tier_name -> { "mats", "shader_washes", "std_washes", "lights", "range": Vector2(start, end) }
var _lighting_tiers: Dictionary = {}
var _current_night_level: float = 0.0
var _tiered_override_active: bool = false


func _ready() -> void:
	_snow_shader = load(SNOW_SHADER_PATH) as Shader
	_load_pbr_textures()
	_init_materials()
	_init_lighting_tiers()

	_clear_children(_terrain_root)
	_clear_children(_pine_root)
	_clear_children(_waterfront_root)
	_clear_children(_paiyun_root)
	_clear_children(_pedestal_root)
	_clear_children(_foxiangge_root)
	_clear_children(_wisdom_root)
	_clear_children(_lights_root)

	# Clear cached prototype refs each rebuild
	_foxiangge_eave_glow_nodes.clear()
	_hillside_pav_proto.clear()
	_paiyun_side_protos.clear()

	_build_hill_terrain()
	_build_waterfront_gallery()
	_build_paiyun_hall()
	_build_xumizuo_pedestal()
	_build_foxiangge()
	_build_wisdom_sea_and_flanks()
	_build_pine_forest()

	set_night_lighting(_current_night_level)


func set_tiered_illumination_override(active: bool, progress: float = 0.0) -> void:
	_tiered_override_active = active
	if active:
		_apply_night_lighting_internal(progress)


func get_current_night_level() -> float:
	return _current_night_level


func set_night_lighting(level: float) -> void:
	if _tiered_override_active:
		return
	_apply_night_lighting_internal(level)


func _apply_night_lighting_internal(level: float) -> void:
	_current_night_level = clampf(level, 0.0, 1.0)

	for tier_name in _lighting_tiers.keys():
		var tier: Dictionary = _lighting_tiers[tier_name]
		var r: Vector2 = tier["range"]
		var t := _smoothstep(r.x, r.y, _current_night_level)

		var mats: Array = tier["mats"]
		for entry in mats:
			var m: StandardMaterial3D = entry["mat"]
			var max_e: float = entry["max_energy"]
			if m != null:
				m.emission_enabled = t > 0.005
				m.emission_energy_multiplier = max_e * t
				# Keep unlit strips dark & inconspicuous during daytime
				var day_col: Color = entry["day_color"]
				var lit_col: Color = entry["lit_color"]
				m.albedo_color = day_col.lerp(lit_col, t)

		var lights: Array = tier["lights"]
		for l_entry in lights:
			var light: OmniLight3D = l_entry["light"]
			var max_le: float = l_entry["max_energy"]
			if light != null:
				light.visible = t > 0.01
				light.light_energy = max_le * t

		var shader_washes: Array = tier["shader_washes"]
		for sw_entry in shader_washes:
			var sm: ShaderMaterial = sw_entry["mat"]
			var max_se: float = sw_entry["max_energy"]
			if sm != null:
				sm.set_shader_parameter("emission_strength", max_se * t)

		var std_washes: Array = tier["std_washes"]
		for std_entry in std_washes:
			var stdm: StandardMaterial3D = std_entry["mat"]
			var max_stde: float = std_entry["max_energy"]
			if stdm != null:
				stdm.emission_enabled = t > 0.005
				stdm.emission_energy_multiplier = max_stde * t

	# Subtle warm highlight on Foxiangge's golden spire when upper tier illuminates
	if _mat_spire_gold != null:
		var spire_t := _smoothstep(0.76, 1.0, _current_night_level)
		_mat_spire_gold.emission_enabled = spire_t > 0.01
		_mat_spire_gold.emission = Color(1.0, 0.82, 0.42)
		_mat_spire_gold.emission_energy_multiplier = 2.0 * spire_t

	# Hide Foxiangge eave-glow strips completely during daytime (16:25) so zero dark bands appear
	for entry_e in _foxiangge_eave_glow_nodes:
		var tier_d: Dictionary = _lighting_tiers[String(entry_e["tier"])]
		var r_e: Vector2 = tier_d["range"]
		var te := _smoothstep(r_e.x, r_e.y, _current_night_level)
		var nd: Node3D = entry_e["node"]
		if nd != null:
			nd.visible = te > 0.005


# ------------------------------------------------------------------------------
# Materials & Staggered Lighting Tier Setup
# ------------------------------------------------------------------------------

func _load_tex_safe(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _load_pbr_textures() -> void:
	_tex_snow_diff = _load_tex_safe(SNOW_DIFF_PATH)
	_tex_snow_nor = _load_tex_safe(SNOW_NOR_PATH)
	_tex_snow_rgh = _load_tex_safe(SNOW_RGH_PATH)
	_tex_granite_diff = _load_tex_safe(GRANITE_DIFF_PATH)
	_tex_granite_nor = _load_tex_safe(GRANITE_NOR_PATH)
	_tex_granite_rgh = _load_tex_safe(GRANITE_RGH_PATH)
	_tex_wood_nor = _load_tex_safe(WOOD_NOR_PATH)
	_tex_wood_rgh = _load_tex_safe(WOOD_RGH_PATH)
	_tex_forest_diff = _load_tex_safe(FOREST_DIFF_PATH)
	_tex_forest_nor = _load_tex_safe(FOREST_NOR_PATH)
	_tex_forest_rgh = _load_tex_safe(FOREST_RGH_PATH)
	_tex_rock_diff = _load_tex_safe(ROCK_DIFF_PATH)
	_tex_rock_nor = _load_tex_safe(ROCK_NOR_PATH)
	_tex_rock_rgh = _load_tex_safe(ROCK_RGH_PATH)
	_tex_suzhou_diff = _load_tex_safe(SUZHOU_DIFF_PATH)
	_tex_suzhou_nor = _load_tex_safe(SUZHOU_NOR_PATH)
	_tex_suzhou_rgh = _load_tex_safe(SUZHOU_RGH_PATH)
	_tex_roof_tile_diff = _load_tex_safe(ROOF_TILE_DIFF_PATH)
	_tex_roof_tile_nor = _load_tex_safe(ROOF_TILE_NOR_PATH)
	_tex_roof_tile_rgh = _load_tex_safe(ROOF_TILE_RGH_PATH)


func _init_materials() -> void:
	# Longevity Hill terrain: CC0 winter-forest ground PBR + world-space triplanar cliff rock on steep faces.
	_mat_hill_terrain = _make_snow_mat(
		Color(0.80, 0.80, 0.80), 0.94, 0.34, 0.80, 0.24, 0.13, 0.03,
		_tex_forest_diff, _tex_forest_nor, _tex_forest_rgh, Vector2(1.0, 1.0), 1.0, 0.10, 0.75
	)
	if _mat_hill_terrain is ShaderMaterial:
		var hm := _mat_hill_terrain as ShaderMaterial
		if _tex_rock_diff != null:
			hm.set_shader_parameter("cliff_texture", _tex_rock_diff)
		hm.set_shader_parameter("cliff_blend_strength", 0.90)
		hm.set_shader_parameter("cliff_slope_start", 0.76)
		hm.set_shader_parameter("cliff_slope_end", 0.97)
		hm.set_shader_parameter("cliff_world_scale", 0.035)
		hm.set_shader_parameter("noise_strength", 0.42)
	# Deep ink-green winter conifers; snow catches only the upper branch faces.
	_mat_pine = _make_snow_mat(
		Color(0.050, 0.098, 0.070), 0.88, 0.72, 0.80, 0.20, 0.55, 0.08,
		null, null, null, Vector2(1.0, 1.0), 0.0, 0.24, 0.45
	)
	if _mat_pine is ShaderMaterial:
		var pm := _mat_pine as ShaderMaterial
		pm.set_shader_parameter("noise_strength", 0.52)
		pm.set_shader_parameter("micro_bump_strength", 0.22)
		pm.set_shader_parameter("instance_tint_strength", 0.38)
		pm.set_shader_parameter("instance_snow_strength", 0.10)
	# Monumental Xumizuo limestone/granite masonry with Poly Haven 2K granite PBR + snow normal relief
	_mat_stone_warm = _make_snow_mat(
		Color(1.06, 0.98, 0.86), 0.92, 0.76, 0.58, 0.20, 0.24, 0.12,
		_tex_granite_diff, _tex_granite_nor, _tex_granite_rgh, Vector2(3.0, 2.0), 0.85, 0.20, 0.65
	)
	_mat_marble_snow = _make_snow_mat(
		Color(0.84, 0.82, 0.78), 0.82, 0.84, 0.50, 0.22, 0.30, 0.16,
		null, _tex_granite_nor, _tex_granite_rgh, Vector2(2.0, 1.0), 0.52, 0.24, 0.70
	)
	_mat_roof_grey = _make_snow_mat(
		Color(0.22, 0.26, 0.30), 0.58, 0.82, 0.36, 0.25, 0.26, 0.16,
		null, null, null, Vector2(1.0, 1.0), 0.0, 0.20, 0.65
	)
	_mat_roof_imperial_gold = _make_snow_mat(
		Color(0.76, 0.56, 0.20), 0.42, 0.74, 0.42, 0.24, 0.26, 0.16,
		null, null, null, Vector2(1.0, 1.0), 0.0, 0.20, 0.60
	)
	_mat_ochre_brick = _make_snow_mat(
		Color(0.95, 0.74, 0.44), 0.88, 0.68, 0.62, 0.20, 0.28, 0.10,
		_tex_granite_diff, _tex_granite_nor, _tex_granite_rgh, Vector2(3.0, 2.0), 0.70, 0.22, 0.60
	)

	var verm := StandardMaterial3D.new()
	verm.albedo_color = Color(0.47, 0.12, 0.10)
	verm.roughness = 0.74
	if _tex_wood_nor != null:
		verm.normal_enabled = true
		verm.normal_texture = _tex_wood_nor
		verm.normal_scale = 0.45
	if _tex_wood_rgh != null:
		verm.roughness_texture = _tex_wood_rgh
	_mat_vermilion = verm

	var dwood := StandardMaterial3D.new()
	dwood.albedo_color = Color(0.22, 0.11, 0.09)
	dwood.roughness = 0.82
	if _tex_wood_nor != null:
		dwood.normal_enabled = true
		dwood.normal_texture = _tex_wood_nor
		dwood.normal_scale = 0.45
	if _tex_wood_rgh != null:
		dwood.roughness_texture = _tex_wood_rgh
	_mat_dark_wood = dwood

	var dougong := StandardMaterial3D.new()
	dougong.albedo_color = Color(0.14, 0.32, 0.28)
	dougong.roughness = 0.66
	_mat_dougong = dougong

	_mat_spire_gold = StandardMaterial3D.new()
	_mat_spire_gold.albedo_color = Color(0.95, 0.77, 0.32)
	_mat_spire_gold.metallic = 0.86
	_mat_spire_gold.roughness = 0.24


func _init_lighting_tiers() -> void:
	# Staggered bottom-to-top night illumination matching 07_night_foxiangge.jpeg
	_lighting_tiers = {
		"waterfront": {"mats": [], "shader_washes": [], "std_washes": [], "lights": [], "range": Vector2(0.02, 0.36)},
		"paiyun": {"mats": [], "shader_washes": [], "std_washes": [], "lights": [], "range": Vector2(0.18, 0.52)},
		"pedestal": {"mats": [], "shader_washes": [], "std_washes": [], "lights": [], "range": Vector2(0.34, 0.68)},
		"foxiangge_1": {"mats": [], "shader_washes": [], "std_washes": [], "lights": [], "range": Vector2(0.50, 0.80)},
		"foxiangge_2": {"mats": [], "shader_washes": [], "std_washes": [], "lights": [], "range": Vector2(0.64, 0.90)},
		"foxiangge_3": {"mats": [], "shader_washes": [], "std_washes": [], "lights": [], "range": Vector2(0.76, 1.00)},
	}

	# Clone architectural snow/masonry materials for soft warm golden night floodlight washes
	_mat_wf_stone_lit = _register_snow_wash("waterfront", _mat_stone_warm, Color(1.0, 0.76, 0.40), 0.24)
	_mat_wf_red_lit = _register_std_wash("waterfront", _mat_vermilion as StandardMaterial3D, Color(1.0, 0.64, 0.28), 0.30)

	_mat_paiyun_stone_lit = _register_snow_wash("paiyun", _mat_stone_warm, Color(1.0, 0.78, 0.42), 0.50)
	_mat_paiyun_red_lit = _register_std_wash("paiyun", _mat_vermilion as StandardMaterial3D, Color(1.0, 0.68, 0.30), 0.34)

	# Monumental Xumizuo limestone bastion & angled twin stairs receive rich warm architectural uplighting
	_mat_pedestal_stone_lit = _register_snow_wash("pedestal", _mat_stone_warm, Color(1.0, 0.75, 0.36), 0.56)
	_mat_pedestal_marble_lit = _register_snow_wash("pedestal", _mat_marble_snow, Color(1.0, 0.79, 0.42), 0.38)

	_mat_fx_plinth_lit = _register_snow_wash("foxiangge_1", _mat_marble_snow, Color(1.0, 0.80, 0.44), 0.48)
	_mat_fx_red_lit = _register_std_wash("foxiangge_1", _mat_vermilion as StandardMaterial3D, Color(1.0, 0.68, 0.30), 0.36)
	_mat_wisdom_body_lit = _register_snow_wash("foxiangge_3", _mat_ochre_brick, Color(1.0, 0.78, 0.40), 0.42)

	# Cool desaturated silver-grey ashlar limestone retaining real stone-block texture & mortar joints!
	var pier_base := _make_snow_mat(
		Color(0.56, 0.61, 0.68), 0.88, 0.56, 0.68, 0.18, 0.28, 0.08,
		_tex_granite_diff, _tex_granite_nor, _tex_granite_rgh, Vector2(1.0, 1.0), 0.88, 0.22, 0.55
	)
	_mat_b1_pier_limestone = _register_snow_wash("pedestal", pier_base, Color(1.0, 0.76, 0.40), 0.16)
	var cap_base := _make_snow_mat(
		Color(0.88, 0.88, 0.87), 0.80, 0.76, 0.52, 0.22, 0.28, 0.12,
		null, _tex_granite_nor, _tex_granite_rgh, Vector2(1.0, 1.0), 0.42, 0.24, 0.62
	)
	_mat_b1_pier_cap = _register_snow_wash("pedestal", cap_base, Color(1.0, 0.80, 0.44), 0.22)


func _register_snow_wash(
	tier_name: String,
	base_mat: Material,
	emit_col: Color,
	max_energy: float
) -> Material:
	if base_mat is ShaderMaterial:
		var dup: ShaderMaterial = base_mat.duplicate() as ShaderMaterial
		dup.set_shader_parameter("emission_color", Vector3(emit_col.r, emit_col.g, emit_col.b))
		dup.set_shader_parameter("emission_strength", 0.0)
		var tier: Dictionary = _lighting_tiers[tier_name]
		tier["shader_washes"].append({"mat": dup, "max_energy": max_energy})
		return dup
	return base_mat


func _register_std_wash(
	tier_name: String,
	base_mat: StandardMaterial3D,
	emit_col: Color,
	max_energy: float
) -> StandardMaterial3D:
	var dup: StandardMaterial3D = base_mat.duplicate() as StandardMaterial3D
	dup.emission = emit_col
	dup.emission_enabled = false
	dup.emission_energy_multiplier = 0.0
	var tier: Dictionary = _lighting_tiers[tier_name]
	tier["std_washes"].append({"mat": dup, "max_energy": max_energy})
	return dup


func _register_tier_emissive(
	tier_name: String,
	emit_color: Color,
	max_energy: float,
	day_color: Color = Color(0.22, 0.16, 0.12)
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = day_color
	mat.roughness = 0.55
	mat.emission = emit_color
	mat.emission_enabled = false
	mat.emission_energy_multiplier = 0.0
	var tier: Dictionary = _lighting_tiers[tier_name]
	tier["mats"].append({
		"mat": mat,
		"max_energy": max_energy,
		"day_color": day_color,
		"lit_color": emit_color.lerp(Color(1.0, 0.92, 0.72), 0.35),
	})
	return mat


func _add_tier_light(
	tier_name: String,
	pos: Vector3,
	col: Color,
	max_energy: float,
	omni_range: float
) -> void:
	var l := OmniLight3D.new()
	l.name = "Glow_%s_%d" % [tier_name, _lights_root.get_child_count()]
	l.position = pos
	l.light_color = col
	l.light_energy = 0.0
	l.omni_range = omni_range
	l.omni_attenuation = 1.0
	l.shadow_enabled = false
	l.visible = false
	_lights_root.add_child(l)
	var tier: Dictionary = _lighting_tiers[tier_name]
	tier["lights"].append({"light": l, "max_energy": max_energy})


func _make_snow_mat(
	base_col: Color,
	roughness_v: float,
	snow_amt: float,
	snow_thresh: float = 0.45,
	snow_soft: float = 0.25,
	noise_sc: float = 0.25,
	glint: float = 0.14,
	albedo_tex: Texture2D = null,
	normal_tex: Texture2D = null,
	rough_tex: Texture2D = null,
	uv_sc: Vector2 = Vector2(1.0, 1.0),
	nor_sc: float = 0.85,
	snow_uv_sc: float = 0.22,
	snow_nor_sc: float = 0.65
) -> Material:
	if _snow_shader == null:
		var fb := StandardMaterial3D.new()
		fb.albedo_color = base_col
		fb.roughness = roughness_v
		return fb
	var m := ShaderMaterial.new()
	m.shader = _snow_shader
	m.set_shader_parameter("albedo_color", base_col)
	m.set_shader_parameter("roughness_val", roughness_v)
	m.set_shader_parameter("uv_scale", uv_sc)
	m.set_shader_parameter("snow_amount", snow_amt)
	m.set_shader_parameter("snow_threshold", snow_thresh)
	m.set_shader_parameter("snow_softness", snow_soft)
	m.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
	m.set_shader_parameter("glint_strength", glint)
	m.set_shader_parameter("noise_scale", noise_sc)
	if albedo_tex != null:
		m.set_shader_parameter("albedo_texture", albedo_tex)
	if normal_tex != null:
		m.set_shader_parameter("normal_texture", normal_tex)
		m.set_shader_parameter("normal_scale", nor_sc)
	if rough_tex != null:
		m.set_shader_parameter("roughness_texture", rough_tex)
	if _tex_snow_diff != null:
		m.set_shader_parameter("snow_albedo_texture", _tex_snow_diff)
	if _tex_snow_nor != null:
		m.set_shader_parameter("snow_normal_texture", _tex_snow_nor)
		m.set_shader_parameter("snow_normal_scale", snow_nor_sc)
		m.set_shader_parameter("snow_uv_scale", snow_uv_sc)
	if _tex_snow_rgh != null:
		m.set_shader_parameter("snow_roughness_texture", _tex_snow_rgh)
	return m


# ------------------------------------------------------------------------------
# 1. Snow-Covered Longevity Hill Terrain Mound
# ------------------------------------------------------------------------------

func _sample_hill_height(x: float, z: float) -> float:
	# Smooth broad Longevity Hill ridge silhouette (peaks ~53m behind Foxiangge, NEVER swallows
	# the monumental Xumizuo stone platform, diagonal /\ twin stairs, or Wisdom Sea!)
	var dx_main := (x - 8.0) / 138.0
	var dz_main := (z + 42.0) / 64.0
	var main_dome := 51.0 * exp(-(dx_main * dx_main + dz_main * dz_main))

	# Broad gently sloping wooded West shoulder ridge (viewer left, -X)
	var dx_w := (x + 98.0) / 98.0
	var dz_w := (z + 30.0) / 62.0
	var west_ridge := 26.0 * exp(-(dx_w * dx_w + dz_w * dz_w))

	# Broad wooded East shoulder ridge (viewer right, +X, rising gracefully behind Wisdom Sea)
	var dx_e := (x - 98.0) / 112.0
	var dz_e := (z + 40.0) / 66.0
	var east_ridge := 39.0 * exp(-(dx_e * dx_e + dz_e * dz_e))

	# Wisdom Sea summit knoll cleanly supporting its base at (x=+26.5, z=-35, y~54m)
	var dx_ws := (x - 26.5) / 42.0
	var dz_ws := (z + 35.0) / 30.0
	var ws_knoll := 53.5 * exp(-(dx_ws * dx_ws + dz_ws * dz_ws))

	# Smoothly blend ridges with soft-max so overlapping hills never inflate past 55m
	var ridge_base := maxf(main_dome, maxf(west_ridge, east_ridge))
	var blended_dome := maxf(ridge_base, ws_knoll)
	# Add subtle gentle organic hillside relief
	var undul := (
		1.8 * sin(x * 0.042 + z * 0.031)
		+ 1.0 * cos(x * 0.075 - z * 0.062)
		+ 0.5 * sin(x * 0.13 + z * 0.11)
	)
	var raw_h := blended_dome + undul

	# Taper smoothly down toward the waterfront shoreline (z = +50..+64) and outer edges
	var front_taper := _smoothstep(65.0, 26.0, z)
	var x_edge := _smoothstep(210.0, 152.0, absf(x))
	var back_edge := _smoothstep(-144.0, -96.0, z)
	var env := front_taper * x_edge * back_edge

	var h := lerpf(-2.8, maxf(2.0, raw_h), env)

	# Keep waterfront gallery apron gently graded around y = 2.0
	if z > 46.0 and z < 66.0 and absf(x) < 126.0:
		var wf_blend := _smoothstep(46.0, 56.0, z) * _smoothstep(66.0, 60.0, z) * _smoothstep(126.0, 110.0, absf(x))
		h = lerpf(h, 2.0, wf_blend * 0.90)

	# Carve clean imperial architectural terrace bay for Paiyun Hall + Xumizuo Pedestal + Twin Stairs
	# so the massive warm limestone bastion & /\ chevron stairs stand 100% boldly proud of the hillside!
	if absf(x) < 38.0 and z > -18.0 and z < 54.0:
		var x_mask := _smoothstep(38.0, 22.0, absf(x))
		var z_mask := _smoothstep(-18.0, -6.0, z) * _smoothstep(54.0, 44.0, z)
		var arch_t := clampf((z - (-8.0)) / 56.0, 0.0, 1.0)
		# Back of Xumizuo (z=-8) meets terrain smoothly at ~34m; front of bastion (z=+16) sits at ~15m;
		# Paiyun courtyard (z=+30..+46) sits at ~6..12m!
		var terrace_h := lerpf(36.0, 5.5, pow(arch_t, 0.85))
		h = minf(h, lerpf(h, terrace_h, x_mask * z_mask))

	# Keep Wisdom Sea terrace pad neatly leveled at y <= 55.5m so its facade & arched windows shine cleanly
	if x > 6.0 and x < 48.0 and z > -48.0 and z < -18.0:
		var ws_m := _smoothstep(6.0, 14.0, x) * _smoothstep(48.0, 40.0, x) * _smoothstep(-48.0, -40.0, z) * _smoothstep(-18.0, -26.0, z)
		h = lerpf(h, 54.2, ws_m * 0.88)

	return h


func _build_hill_terrain() -> void:
	var nx := 72
	var nz := 56
	var x_min := -210.0
	var x_max := 210.0
	var z_min := -145.0
	var z_max := 66.0

	var grid: Array = []
	for iz in range(nz + 1):
		var tz := float(iz) / float(nz)
		var pz := lerpf(z_min, z_max, tz)
		var row: Array[Vector3] = []
		for ix in range(nx + 1):
			var tx := float(ix) / float(nx)
			var px := lerpf(x_min, x_max, tx)
			var py := _sample_hill_height(px, pz)
			row.append(Vector3(px, py, pz))
		grid.append(row)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(nz):
		var row0: Array = grid[iz]
		var row1: Array = grid[iz + 1]
		for ix in range(nx):
			# row1 has larger Z (+Z), row0 has smaller Z (-Z):
			# bl=row1[ix], br=row1[ix+1], tr=row0[ix+1], tl=row0[ix] -> (+X) x (-Z) = +Y upward normal!
			_add_quad_world_uv(st, row1[ix], row1[ix + 1], row0[ix + 1], row0[ix], 0.045)
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.name = "LongevityHillTerrain"
	mi.mesh = st.commit()
	mi.material_override = _mat_hill_terrain
	_terrain_root.add_child(mi)


# ------------------------------------------------------------------------------
# 2. Waterfront Gallery Roofline Strip & Pavilions (Lighting Tier: "waterfront")
# ------------------------------------------------------------------------------

func _build_waterfront_gallery() -> void:
	# B2 Aesthetic Overhaul: Seamless parametric WaterfrontCorridorBay.glb kit (MultiMesh, 0 extra VRAM)
	# + upgraded PaiyunSideHall/HillsidePavilion landmarks + tapered cool-limestone quay + Taihu shore rockery.
	# Zero 212m LED glow strips — night warmth comes from point-like deep-amber hanging palace lanterns!
	var mat_lantern_glow := _register_tier_emissive("waterfront", Color(1.0, 0.68, 0.30), 2.6, Color(0.66, 0.34, 0.18))

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cap := SurfaceTool.new()
	st_cap.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tapered cool-limestone embankment (x in [-106..+106] full height + stepped descending wings to ±120)
	_append_box_world_uv(st_stone, Vector3(0.0, 0.30, 62.6), Vector3(212.0, 3.8, 12.6), 0.11)
	_append_box_world_uv(st_cap, Vector3(0.0, 2.28, 62.6), Vector3(212.8, 0.32, 13.1), 0.16)
	for side in [-1.0, 1.0]:
		_append_box_world_uv(st_stone, Vector3(side * 109.5, -0.15, 62.2), Vector3(8.0, 2.8, 10.6), 0.11)
		_append_box_world_uv(st_cap, Vector3(side * 109.5, 1.32, 62.2), Vector3(8.6, 0.28, 11.1), 0.16)
		_append_box_world_uv(st_stone, Vector3(side * 116.5, -0.65, 61.6), Vector3(7.0, 1.8, 8.2), 0.11)
		_append_box_world_uv(st_cap, Vector3(side * 116.5, 0.32, 61.6), Vector3(7.5, 0.24, 8.7), 0.16)

	# Ceremonial stone boat-landing steps descending to lake ice at x = -56.5, 0, +56.5
	for dock_x in [-56.5, 0.0, 56.5]:
		_append_box_world_uv(st_stone, Vector3(dock_x, 0.70, 70.0), Vector3(11.4, 2.2, 2.8), 0.12)
		_append_box_world_uv(st_cap, Vector3(dock_x, 1.84, 70.0), Vector3(11.8, 0.24, 3.0), 0.16)
		_append_box_world_uv(st_stone, Vector3(dock_x, -0.10, 72.1), Vector3(9.4, 1.4, 2.2), 0.12)
		_append_box_world_uv(st_cap, Vector3(dock_x, 0.64, 72.1), Vector3(9.8, 0.20, 2.4), 0.16)

	_commit_mesh(_waterfront_root, "WaterfrontEmbankment", st_stone, _mat_b1_pier_limestone)
	_commit_mesh(_waterfront_root, "WaterfrontCoping", st_cap, _mat_b1_pier_cap)

	# Seamless parametric 3-bay WaterfrontCorridorBay.glb tiled across the 4 colonnade stretches (1 MultiMesh!)
	_build_waterfront_corridor_multimesh(mat_lantern_glow)

	# 5 Upgraded B2/B1 Waterfront Landmarks (zero procedural boxes!)
	_spawn_paiyun_side_hall(_waterfront_root, "WfCenterGatehouse", Vector3(0.0, 2.25, 61.5), 1.15, 0.0, "waterfront")
	_spawn_paiyun_side_hall(_waterfront_root, "WfWestHall", Vector3(-56.5, 2.25, 62.0), 0.92, 0.0, "waterfront")
	_spawn_paiyun_side_hall(_waterfront_root, "WfEastHall", Vector3(56.5, 2.25, 62.0), 0.92, 0.0, "waterfront")
	_spawn_hillside_pavilion(_waterfront_root, "WfFarWestPav", Vector3(-100.5, 2.25, 62.0), 1.00, 0.0, "waterfront")
	_spawn_hillside_pavilion(_waterfront_root, "WfFarEastPav", Vector3(100.5, 2.25, 62.0), 1.00, 0.0, "waterfront")

	# Break "ruler shoreline" ends & landing flanks with clustered Taihu rockery + snow-laden shrubs
	_build_waterfront_shore_rocks()

	# Night lighting subtraction: subtle deep-amber pools tucked close under gallery eaves
	for lx in [-72.0, -26.0, 26.0, 72.0]:
		_add_tier_light("waterfront", Vector3(lx, 5.4, 65.5), Color(1.0, 0.70, 0.32), 5.0, 34.0)


func _build_waterfront_corridor_multimesh(mat_lantern_glow: StandardMaterial3D) -> void:
	var raw_scene := _load_glb_scene_disk_first(WATERFRONT_BAY_GLB_PATH)
	if raw_scene == null:
		push_warning("WaterfrontCorridorBay.glb missing at %s" % WATERFRONT_BAY_GLB_PATH)
		return
	var src_mesh: Mesh = null
	var stack: Array[Node] = [raw_scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			src_mesh = (cur as MeshInstance3D).mesh
			break
		for ch in cur.get_children():
			stack.append(ch)
	if src_mesh == null:
		raw_scene.free()
		return

	var bay_mesh := src_mesh.duplicate() as Mesh
	var mat_red := _register_std_wash("waterfront", _mat_vermilion as StandardMaterial3D, Color(1.0, 0.62, 0.28), 0.10)
	var mat_suzhou := _make_snow_mat(
		Color(0.95, 0.95, 0.95), 0.58, 0.0, 0.98, 0.05, 0.25, 0.04,
		_tex_suzhou_diff, _tex_suzhou_nor, _tex_suzhou_rgh, Vector2(1.0, 1.0), 0.75, 0.20, 0.20
	)
	mat_suzhou = _register_snow_wash("waterfront", mat_suzhou, Color(1.0, 0.72, 0.34), 0.12)
	var mat_roof := _make_snow_mat(
		Color(0.18, 0.21, 0.26), 0.56, 0.58, 0.88, 0.22, 0.36, 0.10,
		_tex_roof_tile_diff, _tex_roof_tile_nor, _tex_roof_tile_rgh, Vector2(1.0, 1.0), 1.15, 0.26, 0.55
	)
	if mat_roof is ShaderMaterial:
		(mat_roof as ShaderMaterial).set_shader_parameter("snow_max_opacity", 0.38)

	for s in range(bay_mesh.get_surface_count()):
		var smat := bay_mesh.surface_get_material(s)
		var mname := smat.resource_name.to_lower() if smat != null else ""
		if mname.contains("wf_stoneplinth"):
			bay_mesh.surface_set_material(s, _mat_b1_pier_limestone)
		elif mname.contains("wf_vermilionwood"):
			bay_mesh.surface_set_material(s, mat_red)
		elif mname.contains("wf_suzhoubeam"):
			bay_mesh.surface_set_material(s, mat_suzhou)
		elif mname.contains("wf_rooftiles"):
			bay_mesh.surface_set_material(s, mat_roof)
		elif mname.contains("wf_lanternwood"):
			bay_mesh.surface_set_material(s, _mat_dark_wood)
		elif mname.contains("wf_lanternpaper"):
			bay_mesh.surface_set_material(s, mat_lantern_glow)
	raw_scene.free()

	var xforms: Array[Transform3D] = []
	# Inner left/right stretches (±[9.0..49.32], 3 bays x 13.44m, sx=1.12)
	for side in [-1.0, 1.0]:
		var bs_in := Basis.IDENTITY.scaled(Vector3(1.12, 1.0, 1.0))
		for bx in [15.72, 29.16, 42.60]:
			xforms.append(Transform3D(bs_in, Vector3(side * bx, 2.15, 62.0)))
	# Outer left/right stretches (±[63.66..95.70], 3 bays x 10.68m, sx=0.89)
	for side in [-1.0, 1.0]:
		var bs_out := Basis.IDENTITY.scaled(Vector3(0.89, 1.0, 1.0))
		for bx in [69.00, 79.68, 90.36]:
			xforms.append(Transform3D(bs_out, Vector3(side * bx, 2.15, 62.0)))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bay_mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WaterfrontCorridor_MM"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_waterfront_root.add_child(mmi)


func _build_waterfront_shore_rocks() -> void:
	var rock_mesh := _get_taihu_rock_mesh()
	if rock_mesh == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260707
	var xforms: Array[Transform3D] = []
	var customs: Array[Color] = []

	# Naturalize both tapered shoreline ends (±104..±128) breaking the straight ruler cut
	for side in [-1.0, 1.0]:
		for i in range(9):
			var rx: float = side * rng.randf_range(103.5, 128.0)
			var rz := rng.randf_range(57.5, 72.5)
			var sx := rng.randf_range(1.15, 2.30)
			var sy := rng.randf_range(0.45, 0.92)
			var sz := rng.randf_range(1.10, 2.10)
			var bs := Basis.from_euler(Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(0.0, TAU), rng.randf_range(-0.10, 0.10))).scaled(Vector3(sx, sy, sz))
			xforms.append(Transform3D(bs, Vector3(rx, rng.randf_range(-1.9, -0.7), rz)))
			customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	# Subtle shore boulder accents flanking boat-landing aprons & corners
	for bx in [-64.0, -49.0, -10.5, 10.5, 49.0, 64.0]:
		var sx := rng.randf_range(0.95, 1.55)
		var sy := rng.randf_range(0.35, 0.62)
		var sz := rng.randf_range(0.95, 1.45)
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08))).scaled(Vector3(sx, sy, sz))
		xforms.append(Transform3D(bs, Vector3(bx, rng.randf_range(-1.8, -1.0), rng.randf_range(69.2, 72.2))))
		customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	# Extra rockery clothing the bare slope behind the far-east & far-west waterfront corridor ends
	for side in [-1.0, 1.0]:
		for _j in range(6):
			var rx2: float = side * rng.randf_range(76.0, 108.0)
			var rz2 := rng.randf_range(53.0, 58.2)
			var ry2 := _sample_hill_height(rx2, rz2)
			var sx2 := rng.randf_range(1.25, 2.20)
			var sy2 := rng.randf_range(0.55, 1.05)
			var sz2 := rng.randf_range(1.15, 1.85)
			var bs2 := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08))).scaled(Vector3(sx2, sy2, sz2))
			xforms.append(Transform3D(bs2, Vector3(rx2, ry2 - rng.randf_range(1.4, 2.2), rz2)))
			customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = rock_mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, customs[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WaterfrontShoreRocks_MM"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_waterfront_root.add_child(mmi)


# ------------------------------------------------------------------------------
# 3. Paiyun Hall Complex (排云殿) Tiered Curved Roofs (Lighting Tier: "paiyun")
# ------------------------------------------------------------------------------

func _build_paiyun_hall() -> void:
	# B2 Upgrade: PaiyunHall.glb + shared PaiyunSideHall.glb wings + RedWallModule.glb courtyard walls
	# Night lighting subtraction: warm amber daytime-hidden eave strips + gentle OmniLights (no white blowout!)
	var mat_eaves_glow := _register_tier_emissive("paiyun", Color(1.0, 0.72, 0.34), 2.2)
	var mat_stair_glow := _register_tier_emissive("paiyun", Color(1.0, 0.70, 0.32), 1.8)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cap := SurfaceTool.new()
	st_cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Grand axial ceremonial stone stairway ascending from waterfront -> Paiyun -> Xumizuo base
	for step_i in range(7):
		var sz := lerpf(53.0, 17.5, float(step_i) / 6.0)
		var sy := lerpf(3.2, 18.0, float(step_i) / 6.0)
		_append_box_world_uv(st_stone, Vector3(0.0, sy - 2.0, sz), Vector3(11.5, 4.5, 6.8), 0.14)
		_append_box(st_glow, Vector3(-5.9, sy + 0.55, sz), Vector3(0.32, 0.34, 6.2))
		_append_box(st_glow, Vector3(5.9, sy + 0.55, sz), Vector3(0.32, 0.34, 6.2))

	# Lower Terrace: Second Palace Gate Hall -> B1 ChevronGatePavilion.glb (shifted slightly forward for PaiyunHall clearance)
	_append_box_world_uv(st_stone, Vector3(0.0, 3.0, 46.5), Vector3(20.5, 4.2, 12.2), 0.14)
	_append_box_world_uv(st_cap, Vector3(0.0, 5.18, 46.5), Vector3(21.2, 0.32, 12.8), 0.18)
	var cg_meta := _load_json_meta(CHEVRON_GATE_META_PATH)
	var cg_scale := 0.68
	var cg_pos := Vector3(0.0, 5.25, 46.5)
	var cg_model := _load_glb_scene_disk_first(CHEVRON_GATE_GLB_PATH)
	if cg_model != null:
		var cg_node := Node3D.new()
		cg_node.name = "ChevronGatePavilionNode"
		cg_node.position = cg_pos
		cg_node.scale = Vector3.ONE * cg_scale
		_paiyun_root.add_child(cg_node)
		cg_model.name = "ChevronGatePavilionModel"
		cg_node.add_child(cg_model)
		_wrap_pbr_snow_model(cg_model, "paiyun", 0.18, 0.68, 0.54, 0.80)
		_add_box_collider(cg_node, "ChevronGateCollider", Vector3(0.0, 8.0, 0.0), Vector3(20.0, 16.0, 12.0))
		var cg_eave: Dictionary = cg_meta.get("eave", {"y": 13.46, "half_x": 7.5, "half_y": 5.19})
		var st_cg_g := SurfaceTool.new()
		st_cg_g.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_rect_ring_band(
			st_cg_g,
			float(cg_eave.get("y", 13.46)) - 0.10,
			float(cg_eave.get("half_x", 7.5)) * 0.94,
			float(cg_eave.get("half_y", 5.19)) * 0.94,
			0.40
		)
		var cg_glow_mi := _commit_mesh(cg_node, "ChevronGateEavesGlow", st_cg_g, mat_eaves_glow, false)
		cg_glow_mi.visible = false
		_foxiangge_eave_glow_nodes.append({"tier": "paiyun", "node": cg_glow_mi})

	# Upper Terrace: Grand Main Paiyun Hall (排云殿) -> B2 PaiyunHall.glb (z = 29.5, cool ashlar terrace)
	_append_box_world_uv(st_stone, Vector3(0.0, 9.2, 29.5), Vector3(33.5, 6.2, 20.5), 0.13)
	_append_box_world_uv(st_cap, Vector3(0.0, 12.38, 29.5), Vector3(34.2, 0.36, 21.2), 0.18)
	var ph_meta := _load_json_meta(PAIYUN_HALL_META_PATH)
	var ph_scale := 0.78
	var ph_pos := Vector3(0.0, 12.45, 29.5)
	var ph_model := _load_glb_scene_disk_first(PAIYUN_HALL_GLB_PATH)
	if ph_model != null:
		var ph_node := Node3D.new()
		ph_node.name = "PaiyunHallNode"
		ph_node.position = ph_pos
		ph_node.scale = Vector3.ONE * ph_scale
		_paiyun_root.add_child(ph_node)
		ph_model.name = "PaiyunHallModel"
		ph_node.add_child(ph_model)
		_wrap_pbr_snow_model(ph_model, "paiyun", 0.18, 0.66, 0.54, 0.80)
		_add_box_collider(ph_node, "PaiyunHallCollider", Vector3(0.0, 10.5, 0.0), Vector3(32.0, 21.0, 26.0))
		var ph_e1: Dictionary = ph_meta.get("eave1", {"y": 10.529, "half_x": 13.962, "half_y": 8.721})
		var ph_e2: Dictionary = ph_meta.get("eave2", {"y": 15.523, "half_x": 12.505, "half_y": 7.662})
		var st_ph_g := SurfaceTool.new()
		st_ph_g.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_rect_ring_band(st_ph_g, float(ph_e1.get("y", 10.529)) - 0.15, float(ph_e1.get("half_x", 13.962)) * 0.90, float(ph_e1.get("half_y", 8.721)) * 0.90, 0.42)
		_append_rect_ring_band(st_ph_g, float(ph_e2.get("y", 15.523)) - 0.15, float(ph_e2.get("half_x", 12.505)) * 0.90, float(ph_e2.get("half_y", 7.662)) * 0.90, 0.38)
		var ph_glow_mi := _commit_mesh(ph_node, "PaiyunHallEavesGlow", st_ph_g, mat_eaves_glow, false)
		ph_glow_mi.visible = false
		_foxiangge_eave_glow_nodes.append({"tier": "paiyun", "node": ph_glow_mi})

	# Symmetrical East & West Wing Pavilions -> shared B2 PaiyunSideHall.glb instances
	var wing_xs := [-26.5, 26.5]
	for wi in range(wing_xs.size()):
		var wx: float = wing_xs[wi]
		var wz := 36.0
		_append_box_world_uv(st_stone, Vector3(wx, 8.2, wz), Vector3(15.6, 5.8, 12.0), 0.14)
		_append_box_world_uv(st_cap, Vector3(wx, 11.18, wz), Vector3(16.2, 0.34, 12.6), 0.18)
		_spawn_paiyun_side_hall(_paiyun_root, "PaiyunSideHall_%d" % wi, Vector3(wx, 11.25, wz), 0.92, 0.0, "paiyun")

	_commit_mesh(_paiyun_root, "PaiyunStoneTerraces", st_stone, _mat_b1_pier_limestone)
	_commit_mesh(_paiyun_root, "PaiyunTerraceCaps", st_cap, _mat_b1_pier_cap)
	var stair_glow_mi := _commit_mesh(_paiyun_root, "PaiyunStairGlow", st_glow, mat_stair_glow, false)
	stair_glow_mi.visible = false
	_foxiangge_eave_glow_nodes.append({"tier": "paiyun", "node": stair_glow_mi})

	# Tiled B2 RedWallModule.glb framing the East/West Paiyun Courtyard flanks
	_build_paiyun_red_walls()

	# Night lighting subtraction: gentle warm amber pools (down from 26/24 white washout!)
	_add_tier_light("paiyun", Vector3(0.0, 18.0, 42.5), Color(1.0, 0.72, 0.34), 10.0, 48.0)
	_add_tier_light("paiyun", Vector3(0.0, 23.5, 36.0), Color(1.0, 0.72, 0.34), 9.0, 46.0)


func _build_paiyun_red_walls() -> void:
	var raw_scene := _load_glb_scene_disk_first(RED_WALL_GLB_PATH)
	if raw_scene == null:
		return
	var src_mesh: Mesh = null
	var stack: Array[Node] = [raw_scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			src_mesh = (cur as MeshInstance3D).mesh
			break
		for ch in cur.get_children():
			stack.append(ch)
	if src_mesh == null:
		raw_scene.free()
		return
	var wall_mesh := src_mesh.duplicate() as Mesh
	for s in range(wall_mesh.get_surface_count()):
		var smat := wall_mesh.surface_get_material(s)
		if smat is StandardMaterial3D:
			wall_mesh.surface_set_material(s, _build_b1_snow_shader_mat(smat as StandardMaterial3D, "paiyun", 0.14, 0.70, 0.56, 0.80))
	raw_scene.free()

	var xforms: Array[Transform3D] = []
	for side in [-1.0, 1.0]:
		# Flank walls running N-S enclosing Paiyun Courtyard (nested cleanly into hillside)
		for wz in [26.0, 38.0, 49.5]:
			var wx: float = side * 35.8
			var wy := maxf(2.6, _sample_hill_height(wx, wz) - 1.8)
			var bs := Basis(Vector3.UP, PI * 0.5).scaled(Vector3(1.02, 0.64, 0.90))
			xforms.append(Transform3D(bs, Vector3(wx, wy, wz)))
		# Front courtyard wing wall linking toward ChevronGate
		var fx: float = side * 22.8
		var fy := 3.2
		var fbs := Basis.IDENTITY.scaled(Vector3(1.30, 0.64, 0.90))
		xforms.append(Transform3D(fbs, Vector3(fx, fy, 51.6)))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = wall_mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PaiyunRedWalls_MM"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_paiyun_root.add_child(mmi)


# ------------------------------------------------------------------------------
# 4. Monumental Xumizuo Stone Platform + Twin Angled Diagonal Stairs ("pedestal")
# ------------------------------------------------------------------------------

func _build_xumizuo_pedestal() -> void:
	var mat_ped_glow := _register_tier_emissive("pedestal", Color(1.0, 0.80, 0.44), 3.1)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var xm_meta := _load_json_meta(XUMIZUO_META_PATH)
	var deck_y := float(xm_meta.get("deck_y", 30.539))
	var cornice_y := float(xm_meta.get("cornice_y", 29.639))
	var xm_pos := Vector3(0.0, 44.5 - deck_y, -0.8)
	var xm_model := _load_glb_scene_disk_first(XUMIZUO_GLB_PATH)
	if xm_model != null:
		var xm_node := Node3D.new()
		xm_node.name = "XumizuoBastionNode"
		xm_node.position = xm_pos
		_pedestal_root.add_child(xm_node)
		xm_model.name = "XumizuoBastionModel"
		xm_node.add_child(xm_model)
		_wrap_pbr_snow_model(xm_model, "pedestal", 0.28, 0.66, 0.56, 0.78)
		_add_box_collider(xm_node, "XumizuoCollider", Vector3(0.0, deck_y * 0.5, 0.0), Vector3(48.0, deck_y, 34.0))
	else:
		_append_tapered_box(st_stone, Vector3(0.0, 29.25, -1.0), Vector2(54.0, 30.0), Vector2(46.5, 25.5), 30.5)

	# Restrained daytime-hidden warm golden cornice uplight rim tucked below upper marble lip
	var glow_world_y := xm_pos.y + cornice_y - 0.15
	_append_box(st_glow, Vector3(0.0, glow_world_y, 14.5), Vector3(44.0, 0.48, 0.38))
	_append_box(st_glow, Vector3(0.0, 44.2, 15.2), Vector3(11.0, 0.44, 0.38))
	# Diagonal subtle warm handrail glow along the /\ twin switchback stair arms
	var z_stair := 17.1
	for side in [-1.0, 1.0]:
		var x_bot: float = side * 21.5
		_append_sloped_beam(
			st_glow,
			Vector3(x_bot, 22.8, z_stair),
			Vector3(0.0, 40.4, z_stair),
			0.40,
			0.28
		)

	var xm_glow_mi := _commit_mesh(_pedestal_root, "XumizuoNightGlow", st_glow, mat_ped_glow, false)
	xm_glow_mi.visible = false
	_foxiangge_eave_glow_nodes.append({"tier": "pedestal", "node": xm_glow_mi})

	# Flanking corner terrace watch pavilions (shared HillsidePavilion.glb on cool ashlar limestone wing piers + marble caps)
	var st_cap := SurfaceTool.new()
	st_cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner_pavs := [
		Vector3(-28.4, 39.8, -1.2),
		Vector3(28.4, 39.8, -1.2),
	]
	for i in range(corner_pavs.size()):
		var cp: Vector3 = corner_pavs[i]
		_append_box_world_uv(st_stone, cp + Vector3(0.0, -10.8, 0.0), Vector3(9.4, 21.2, 9.8), 0.14)
		_append_box_world_uv(st_cap, cp + Vector3(0.0, -0.05, 0.0), Vector3(10.3, 0.72, 10.6), 0.18)
		_spawn_hillside_pavilion(_pedestal_root, "XumizuoCornerPavilion_%d" % i, cp + Vector3(0.0, 0.28, 0.0), 0.86, 0.0 if i == 0 else PI, "pedestal")

	_commit_mesh(_pedestal_root, "XumizuoCornerPiers", st_stone, _mat_b1_pier_limestone)
	_commit_mesh(_pedestal_root, "XumizuoCornerPierCaps", st_cap, _mat_b1_pier_cap)

	# Restrained warm golden architectural floodlighting (preserves carving relief without white washout)
	_add_tier_light("pedestal", Vector3(0.0, 31.5, 26.2), Color(1.0, 0.78, 0.42), 26.0, 60.0)
	_add_tier_light("pedestal", Vector3(-18.0, 29.0, 23.5), Color(1.0, 0.76, 0.40), 15.0, 48.0)
	_add_tier_light("pedestal", Vector3(18.0, 29.0, 23.5), Color(1.0, 0.76, 0.40), 15.0, 48.0)


# ------------------------------------------------------------------------------
# 5. 3-Story Octagonal Tower of Buddhist Incense (佛香阁) ("foxiangge_1..3")
#    Replaced with refined Tripo/Blender Foxiangge.glb + measured eave lighting
# ------------------------------------------------------------------------------

const FOXIANGGE_GLB_PATH := "res://TripoModels/Foxiangge/Foxiangge.glb"
const FOXIANGGE_META_PATH := "res://TripoModels/Foxiangge/foxiangge_meta.json"
const WISDOM_SEA_GLB_PATH := "res://TripoModels/WisdomSea/WisdomSea.glb"
const WISDOM_SEA_META_PATH := "res://TripoModels/WisdomSea/wisdom_sea_meta.json"
const HILLSIDE_PAV_GLB_PATH := "res://TripoModels/HillsidePavilion/HillsidePavilion.glb"
const HILLSIDE_PAV_META_PATH := "res://TripoModels/HillsidePavilion/hillside_pavilion_meta.json"
const CHEVRON_GATE_GLB_PATH := "res://TripoModels/ChevronGatePavilion/ChevronGatePavilion.glb"
const CHEVRON_GATE_META_PATH := "res://TripoModels/ChevronGatePavilion/chevron_gate_pavilion_meta.json"
const XUMIZUO_GLB_PATH := "res://TripoModels/XumizuoBastion/XumizuoBastion.glb"
const XUMIZUO_META_PATH := "res://TripoModels/XumizuoBastion/xumizuo_bastion_meta.json"
const TAIHU_CLIFF_GLB_PATH := "res://TripoModels/TaihuCliff/TaihuCliff.glb"
const PAIYUN_HALL_GLB_PATH := "res://TripoModels/PaiyunHall/PaiyunHall.glb"
const PAIYUN_HALL_META_PATH := "res://TripoModels/PaiyunHall/paiyun_hall_meta.json"
const PAIYUN_SIDE_GLB_PATH := "res://TripoModels/PaiyunSideHall/PaiyunSideHall.glb"
const PAIYUN_SIDE_META_PATH := "res://TripoModels/PaiyunSideHall/paiyun_side_hall_meta.json"
const RED_WALL_GLB_PATH := "res://TripoModels/RedWallModule/RedWallModule.glb"
const WATERFRONT_BAY_GLB_PATH := "res://assets/models/architecture/WaterfrontCorridorBay.glb"
const FLORA_PINE_PATH := "res://assets/models/foliage/PineAncient_LOD.glb"
const FLORA_CYPRESS_PATH := "res://assets/models/foliage/CypressAncient_LOD.glb"
const FLORA_DECID_PATH := "res://assets/models/foliage/WinterDeciduous_LOD.glb"
const FLORA_SHRUB_PATH := "res://assets/models/foliage/SlopeShrubCluster_LOD.glb"

var _foxiangge_eave_glow_nodes: Array[Dictionary] = []
var _hillside_pav_proto: Dictionary = {}
var _paiyun_side_protos: Dictionary = {}


func _build_foxiangge() -> void:
	_foxiangge_eave_glow_nodes.clear()
	var fx_pos := Vector3(0.0, 44.55, -5.2)
	var tower := Node3D.new()
	tower.name = "FoxianggeTower"
	tower.position = fx_pos
	_foxiangge_root.add_child(tower)

	var meta := _load_json_meta(FOXIANGGE_META_PATH)
	var y1 := float(meta.get("y1", 15.6))
	var y2 := float(meta.get("y2", 26.8))
	var y3 := float(meta.get("y3", 36.2))
	var r1 := float(meta.get("r1", 12.2))
	var r2 := float(meta.get("r2", 10.6))
	var r3 := float(meta.get("r3", 9.0))
	var plinth_r := clampf(float(meta.get("plinth_radius", 13.5)), 9.0, 18.0)

	var fx_model := _load_glb_scene_disk_first(FOXIANGGE_GLB_PATH)
	if fx_model != null:
		fx_model.name = "FoxianggeModel"
		tower.add_child(fx_model)
		_apply_foxiangge_snow_materials(fx_model)
	else:
		push_warning("Foxiangge.glb missing at %s; using minimal stone plinth placeholder" % FOXIANGGE_GLB_PATH)
		var st_fb := SurfaceTool.new()
		st_fb.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_oct_prism(st_fb, Vector3(0.0, 18.0, 0.0), 14.0, 9.0, 36.0)
		_commit_mesh(tower, "FoxianggeFallback", st_fb, _mat_fx_plinth_lit)

	# Fitted StaticBody3D octagon approximation around the base plinth
	var sb := StaticBody3D.new()
	sb.name = "FoxianggeCollider"
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = plinth_r * 0.92
	cyl.height = 42.0
	cs.shape = cyl
	cs.position = Vector3(0.0, 21.0, 0.0)
	sb.add_child(cs)
	tower.add_child(sb)

	# Octagonal warm golden eave-light strips aligned strictly under real measured y1/y2/y3.
	# Unlit strips stay hidden in daytime (16:25) via visible = (t > 0.005) inside _apply_night_lighting_internal.
	var mat_f1_eave := _register_tier_emissive("foxiangge_1", Color(1.0, 0.80, 0.42), 3.6)
	var mat_f2_eave := _register_tier_emissive("foxiangge_2", Color(1.0, 0.81, 0.44), 3.85)
	var mat_f3_eave := _register_tier_emissive("foxiangge_3", Color(1.0, 0.82, 0.46), 4.15)
	var mat_f1_core := _register_tier_emissive("foxiangge_1", Color(1.0, 0.64, 0.26), 1.95, Color(0.22, 0.09, 0.07))
	var mat_f2_core := _register_tier_emissive("foxiangge_2", Color(1.0, 0.66, 0.28), 2.05, Color(0.22, 0.09, 0.07))
	var mat_f3_core := _register_tier_emissive("foxiangge_3", Color(1.0, 0.70, 0.30), 2.20, Color(0.22, 0.09, 0.07))

	var specs := [
		["foxiangge_1", "Foxiangge1_EavesGlow", y1, r1, 0.56, mat_f1_eave, y1 - 3.6, r1 * 0.74, 2.2, mat_f1_core],
		["foxiangge_2", "Foxiangge2_EavesGlow", y2, r2, 0.52, mat_f2_eave, y2 - 3.2, r2 * 0.74, 2.0, mat_f2_core],
		["foxiangge_3", "Foxiangge3_EavesGlow", y3, r3, 0.48, mat_f3_eave, y3 - 2.8, r3 * 0.72, 1.8, mat_f3_core],
	]
	for sp in specs:
		var t_name: String = sp[0]
		var st_ring := SurfaceTool.new()
		st_ring.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_oct_ring_band(st_ring, float(sp[2]), float(sp[3]), float(sp[4]))
		var mi_e := _commit_mesh(tower, String(sp[1]), st_ring, sp[5], false)
		mi_e.visible = false
		_foxiangge_eave_glow_nodes.append({"tier": t_name, "node": mi_e})

		var st_core := SurfaceTool.new()
		st_core.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_oct_ring_band(st_core, float(sp[6]), float(sp[7]), float(sp[8]))
		var mi_c := _commit_mesh(tower, String(sp[1]).replace("Eaves", "Core"), st_core, sp[9], false)
		mi_c.visible = false
		_foxiangge_eave_glow_nodes.append({"tier": t_name, "node": mi_c})

	# Shadowless warm golden architectural uplights outside viewer-facing side of each story
	_add_tier_light("foxiangge_1", fx_pos + Vector3(0.0, y1 - 1.5, r1 + 8.5), Color(1.0, 0.78, 0.40), 32.0, 56.0)
	_add_tier_light("foxiangge_2", fx_pos + Vector3(0.0, y2 - 1.2, r2 + 8.0), Color(1.0, 0.80, 0.42), 28.0, 52.0)
	_add_tier_light("foxiangge_3", fx_pos + Vector3(0.0, y3 - 1.0, r3 + 7.5), Color(1.0, 0.82, 0.44), 26.0, 48.0)


func _apply_foxiangge_snow_materials(model_root: Node) -> void:
	var stack: Array[Node] = [model_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			for s in range(mesh.get_surface_count()):
				var src := mesh.surface_get_material(s)
				if src is StandardMaterial3D:
					var std := src as StandardMaterial3D
					# Keep gleaming gilded finial lightning rod pure bare metal (no snow crust!)
					if std.resource_name.to_lower().contains("goldenfinial") or std.metallic > 0.75:
						_mat_spire_gold = std
						continue
					var sm := ShaderMaterial.new()
					sm.shader = _snow_shader
					sm.set_shader_parameter("albedo_color", std.albedo_color)
					sm.set_shader_parameter("roughness_val", 0.78)
					sm.set_shader_parameter("metallic_val", 1.0 if std.roughness_texture != null else std.metallic)
					sm.set_shader_parameter("orm_packed", std.roughness_texture != null)
					# 65%-75% upward-normal snow coverage revealing imperial yellow tiles & green eaves!
					sm.set_shader_parameter("snow_amount", 0.80)
					sm.set_shader_parameter("snow_max_opacity", 0.70)
					sm.set_shader_parameter("snow_threshold", 0.54)
					sm.set_shader_parameter("snow_softness", 0.22)
					sm.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
					sm.set_shader_parameter("glint_strength", 0.14)
					sm.set_shader_parameter("noise_scale", 0.30)
					sm.set_shader_parameter("snow_uv_scale", 0.24)
					sm.set_shader_parameter("emission_color", Vector3(1.0, 0.78, 0.42))
					sm.set_shader_parameter("emission_strength", 0.0)
					if std.albedo_texture != null:
						sm.set_shader_parameter("albedo_texture", std.albedo_texture)
					if std.normal_texture != null:
						sm.set_shader_parameter("normal_texture", std.normal_texture)
						sm.set_shader_parameter("normal_scale", 0.85)
					if std.roughness_texture != null:
						sm.set_shader_parameter("roughness_texture", std.roughness_texture)
					if _tex_snow_diff != null:
						sm.set_shader_parameter("snow_albedo_texture", _tex_snow_diff)
					if _tex_snow_nor != null:
						sm.set_shader_parameter("snow_normal_texture", _tex_snow_nor)
						sm.set_shader_parameter("snow_normal_scale", 0.60)
					if _tex_snow_rgh != null:
						sm.set_shader_parameter("snow_roughness_texture", _tex_snow_rgh)
					mi.set_surface_override_material(s, sm)
					var tier: Dictionary = _lighting_tiers["foxiangge_1"]
					tier["shader_washes"].append({"mat": sm, "max_energy": 0.22})
		for ch in cur.get_children():
			stack.append(ch)


func _wrap_pbr_snow_model(
	model_root: Node,
	tier_name: String,
	wash_energy: float,
	snow_max_op: float,
	snow_thresh: float,
	snow_amt: float,
	tint_col: Color = Color.WHITE
) -> void:
	var stack: Array[Node] = [model_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			for s in range(mesh.get_surface_count()):
				var src := mesh.surface_get_material(s)
				if src is StandardMaterial3D:
					var std := src as StandardMaterial3D
					var mlow := std.resource_name.to_lower()
					if mlow.contains("goldenfinial") or std.metallic > 0.75:
						continue
					var sm := _build_b1_snow_shader_mat(std, tier_name, wash_energy, snow_max_op, snow_thresh, snow_amt, tint_col)
					mi.set_surface_override_material(s, sm)
		for ch in cur.get_children():
			stack.append(ch)


func _build_b1_snow_shader_mat(
	std: StandardMaterial3D,
	tier_name: String,
	wash_energy: float,
	snow_max_op: float,
	snow_thresh: float,
	snow_amt: float,
	tint_col: Color = Color.WHITE
) -> ShaderMaterial:
	var mlow := std.resource_name.to_lower()
	var sm := ShaderMaterial.new()
	sm.shader = _snow_shader
	var eff_tint := tint_col
	var eff_snow_amt := snow_amt
	var eff_snow_op := snow_max_op
	var eff_snow_thr := snow_thresh
	var eff_rough := 0.78
	var eff_noise_str := 0.22

	if mlow.contains("b1_wisdomdoordark"):
		eff_snow_amt = 0.0
		eff_snow_op = 0.0
		eff_rough = 0.76
	elif mlow.contains("b1_wisdomfriezeteal"):
		eff_tint = Color(0.84, 0.90, 0.88)
		eff_snow_op = 0.34
		eff_snow_thr = 0.74
		eff_rough = 0.68
		eff_noise_str = 0.16
	elif mlow.contains("b1_wisdomroofgold"):
		eff_tint = Color(0.88, 0.66, 0.34)
		eff_snow_op = 0.56
		eff_snow_thr = 0.64
		eff_rough = 0.46
	elif mlow.contains("b1_footlimestone"):
		eff_snow_op = 0.74
		eff_rough = 0.88

	sm.set_shader_parameter("albedo_color", std.albedo_color * eff_tint)
	sm.set_shader_parameter("roughness_val", eff_rough)
	sm.set_shader_parameter("metallic_val", 1.0 if std.roughness_texture != null else std.metallic)
	sm.set_shader_parameter("orm_packed", std.roughness_texture != null)
	sm.set_shader_parameter("snow_amount", eff_snow_amt)
	sm.set_shader_parameter("snow_max_opacity", eff_snow_op)
	sm.set_shader_parameter("snow_threshold", eff_snow_thr)
	sm.set_shader_parameter("snow_softness", 0.22)
	sm.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
	sm.set_shader_parameter("glint_strength", 0.14)
	sm.set_shader_parameter("noise_scale", 0.30)
	sm.set_shader_parameter("noise_strength", eff_noise_str)
	sm.set_shader_parameter("snow_uv_scale", 0.24)
	sm.set_shader_parameter("emission_color", Vector3(1.0, 0.78, 0.42))
	sm.set_shader_parameter("emission_strength", 0.0)
	if std.albedo_texture != null:
		sm.set_shader_parameter("albedo_texture", std.albedo_texture)
	if std.normal_texture != null:
		sm.set_shader_parameter("normal_texture", std.normal_texture)
		sm.set_shader_parameter("normal_scale", 0.85)
	if std.roughness_texture != null:
		sm.set_shader_parameter("roughness_texture", std.roughness_texture)
	if _tex_snow_diff != null:
		sm.set_shader_parameter("snow_albedo_texture", _tex_snow_diff)
	if _tex_snow_nor != null:
		sm.set_shader_parameter("snow_normal_texture", _tex_snow_nor)
		sm.set_shader_parameter("snow_normal_scale", 0.60)
	if _tex_snow_rgh != null:
		sm.set_shader_parameter("snow_roughness_texture", _tex_snow_rgh)
	if tier_name != "" and _lighting_tiers.has(tier_name) and wash_energy > 0.001:
		var tier: Dictionary = _lighting_tiers[tier_name]
		tier["shader_washes"].append({"mat": sm, "max_energy": wash_energy})
	return sm


func _append_rect_ring_band(st: SurfaceTool, y_center: float, hx: float, hz: float, height: float) -> void:
	var hy := height * 0.5
	# Front (+Z), Right (+X), Back (-Z), Left (-X)
	_add_quad(st, Vector3(-hx, y_center - hy, hz), Vector3(hx, y_center - hy, hz), Vector3(hx, y_center + hy, hz), Vector3(-hx, y_center + hy, hz))
	_add_quad(st, Vector3(hx, y_center - hy, hz), Vector3(hx, y_center - hy, -hz), Vector3(hx, y_center + hy, -hz), Vector3(hx, y_center + hy, hz))
	_add_quad(st, Vector3(hx, y_center - hy, -hz), Vector3(-hx, y_center - hy, -hz), Vector3(-hx, y_center + hy, -hz), Vector3(hx, y_center + hy, -hz))
	_add_quad(st, Vector3(-hx, y_center - hy, -hz), Vector3(-hx, y_center - hy, hz), Vector3(-hx, y_center + hy, hz), Vector3(-hx, y_center + hy, -hz))


func _add_box_collider(parent: Node3D, col_name: String, center: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.name = col_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	sb.add_child(cs)
	parent.add_child(sb)


func _ensure_hillside_pav_proto(tier_name: String) -> Dictionary:
	if not _hillside_pav_proto.is_empty():
		return _hillside_pav_proto
	var proto_scene := _load_glb_scene_disk_first(HILLSIDE_PAV_GLB_PATH)
	if proto_scene == null:
		return {}
	var entries: Array[Dictionary] = []
	var stack: Array[Node] = [proto_scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			var mats: Array[Material] = []
			for s in range(mesh.get_surface_count()):
				var src := mesh.surface_get_material(s)
				if src is StandardMaterial3D:
					var std := src as StandardMaterial3D
					if std.resource_name.to_lower().contains("goldenfinial") or std.metallic > 0.75:
						mats.append(std)
					else:
						mats.append(_build_b1_snow_shader_mat(std, tier_name, 0.28, 0.70, 0.54, 0.80))
				else:
					mats.append(src)
			entries.append({"mesh": mesh, "mats": mats})
		for ch in cur.get_children():
			stack.append(ch)
	proto_scene.free()
	var meta := _load_json_meta(HILLSIDE_PAV_META_PATH)
	var mat_eave := _register_tier_emissive(tier_name, Color(1.0, 0.80, 0.42), 2.8)
	_hillside_pav_proto = {"parts": entries, "meta": meta, "mat_eave": mat_eave}
	return _hillside_pav_proto


func _spawn_hillside_pavilion(parent: Node3D, node_name: String, pos: Vector3, scale_v: float, yaw: float, tier_name: String) -> Node3D:
	var proto := _ensure_hillside_pav_proto(tier_name)
	if proto.is_empty():
		return null
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = pos
	root_n.rotation.y = yaw
	root_n.scale = Vector3.ONE * scale_v
	parent.add_child(root_n)

	var parts: Array = proto["parts"]
	for idx in range(parts.size()):
		var pe: Dictionary = parts[idx]
		var mi := MeshInstance3D.new()
		mi.name = "PavMesh_%d" % idx
		mi.mesh = pe["mesh"]
		var mats: Array = pe["mats"]
		for s in range(mats.size()):
			mi.set_surface_override_material(s, mats[s])
		root_n.add_child(mi)

	var pmeta: Dictionary = proto["meta"]
	var ev1: Dictionary = pmeta.get("eave1", {"y": 5.915, "half_x": 4.38, "half_y": 3.91})
	var st_g := SurfaceTool.new()
	st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_rect_ring_band(
		st_g,
		float(ev1.get("y", 5.915)) - 0.12,
		float(ev1.get("half_x", 4.38)) * 0.88,
		float(ev1.get("half_y", 3.91)) * 0.88,
		0.36
	)
	var glow_mi := _commit_mesh(root_n, "PavEavesGlow", st_g, proto["mat_eave"], false)
	glow_mi.visible = false
	_foxiangge_eave_glow_nodes.append({"tier": tier_name, "node": glow_mi})
	_add_box_collider(root_n, "PavCollider", Vector3(0.0, 5.2, 0.0), Vector3(8.2, 10.4, 8.2))
	return root_n


func _append_oct_ring_band(st: SurfaceTool, y_center: float, radius: float, height: float) -> void:
	var hy := height * 0.5
	for i in range(8):
		var a0 := float(i) / 8.0 * TAU + PI / 8.0
		var a1 := float(i + 1) / 8.0 * TAU + PI / 8.0
		var b0 := Vector3(cos(a0) * radius, y_center - hy, sin(a0) * radius)
		var b1 := Vector3(cos(a1) * radius, y_center - hy, sin(a1) * radius)
		var t1 := Vector3(cos(a1) * radius, y_center + hy, sin(a1) * radius)
		var t0 := Vector3(cos(a0) * radius, y_center + hy, sin(a0) * radius)
		_add_quad(st, b1, b0, t0, t1)


func _load_json_meta(res_path: String) -> Dictionary:
	var abs_p := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_p))
	return parsed if parsed is Dictionary else {}


func _load_glb_scene_disk_first(res_path: String) -> Node3D:
	# Prefer pre-imported VRAM-compressed PackedScene for fast startup & S3TC/BPTC VRAM savings;
	# fall back to GLTFDocument only if un-imported.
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


func _extract_mesh_disk_first(res_path: String) -> Mesh:
	var n := _load_glb_scene_disk_first(res_path)
	if n == null:
		return null
	var found: Mesh = null
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			found = (cur as MeshInstance3D).mesh
			break
		for ch in cur.get_children():
			stack.append(ch)
	n.free()
	return found


func _add_foxiangge_story(
	st_red: SurfaceTool,
	st_dark: SurfaceTool,
	st_dougong: SurfaceTool,
	st_roof: SurfaceTool,
	st_eave_glow: SurfaceTool,
	st_core_glow: SurfaceTool,
	y_base: float,
	story_h: float,
	r_core: float,
	r_col: float,
	r_eave_out: float,
	r_eave_in: float,
	roof_h: float,
	is_crown_pyramid: bool = false
) -> void:
	# Inner dark octagonal hall core
	_append_oct_prism(st_dark, Vector3(0.0, y_base + story_h * 0.5, 0.0), r_core, r_core, story_h)

	# Warm amber illuminated interior gallery window band wrapping the core behind the columns
	_append_oct_prism(st_core_glow, Vector3(0.0, y_base + story_h * 0.48, 0.0), r_core + 0.14, r_core + 0.14, story_h * 0.52)

	# Lower red balcony veranda balustrade & 16 vermilion columns (8 corners + 8 mid-bay columns)
	_append_oct_ring_wall(st_red, y_base, r_col + 0.35, r_col - 0.15, 1.25)
	for i in range(8):
		var a0 := float(i) / 8.0 * TAU + PI / 8.0
		var a1 := float(i + 1) / 8.0 * TAU + PI / 8.0
		var am := (a0 + a1) * 0.5
		var p_corner := Vector3(cos(a0) * r_col, y_base + story_h * 0.5, sin(a0) * r_col)
		_append_box(st_red, p_corner, Vector3(0.68, story_h, 0.68))
		var p_mid := Vector3(cos(am) * (r_col * 0.94), y_base + story_h * 0.5, sin(am) * (r_col * 0.94))
		_append_box(st_red, p_mid, Vector3(0.46, story_h, 0.46))

	# Painted green-teal dougong bracket frieze directly under the overhanging roof eave
	_append_oct_prism(st_dougong, Vector3(0.0, y_base + story_h - 0.75, 0.0), r_col + 0.75, r_col + 1.35, 1.35)

	# Softer, wider warm golden octagonal cornice soffit glow tucked directly under the curved eave
	_append_oct_prism(st_eave_glow, Vector3(0.0, y_base + story_h - 0.35, 0.0), r_eave_out * 0.87, r_eave_out * 0.95, 1.12)

	# Sweeping concave upturned octagonal roof (pyramidal spire roof on Story 3, wide flared eave skirt on Stories 1-2)
	_append_curved_oct_roof(
		st_roof,
		y_base + story_h,
		r_eave_out,
		r_eave_in,
		roof_h,
		1.0 if is_crown_pyramid else 0.72
	)


# ------------------------------------------------------------------------------
# 6. Rear Wisdom Sea (智慧海) & Hillside Flanking Pavilions
# ------------------------------------------------------------------------------

func _build_wisdom_sea_and_flanks() -> void:
	var mat_ws_glow := _register_tier_emissive("foxiangge_3", Color(1.0, 0.80, 0.42), 3.1)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ws_glow := SurfaceTool.new()
	st_ws_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Rear Wisdom Sea (智慧海) perched high on the snow-pine crest behind & right of Foxiangge
	var ws_pos := Vector3(26.5, 53.8, -34.5)
	var st_cap := SurfaceTool.new()
	st_cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box_world_uv(st_stone, ws_pos + Vector3(0.0, -3.5, 0.0), Vector3(26.5, 7.2, 23.0), 0.12)
	_append_box_world_uv(st_cap, ws_pos + Vector3(0.0, -0.15, 0.0), Vector3(27.2, 0.55, 23.6), 0.16)

	var ws_meta := _load_json_meta(WISDOM_SEA_META_PATH)
	var ws_model := _load_glb_scene_disk_first(WISDOM_SEA_GLB_PATH)
	if ws_model != null:
		var ws_node := Node3D.new()
		ws_node.name = "WisdomSeaNode"
		ws_node.position = ws_pos
		_wisdom_root.add_child(ws_node)
		ws_model.name = "WisdomSeaModel"
		ws_node.add_child(ws_model)
		_wrap_pbr_snow_model(ws_model, "foxiangge_3", 0.24, 0.70, 0.54, 0.80)
		_add_box_collider(ws_node, "WisdomSeaCollider", Vector3(0.0, 10.5, 0.0), Vector3(21.0, 21.0, 18.0))

		var ev1: Dictionary = ws_meta.get("eave1", {"y": 11.443, "half_x": 9.545, "half_y": 8.43})
		var ev2: Dictionary = ws_meta.get("eave2", {"y": 16.372, "half_x": 8.126, "half_y": 7.011})
		_append_rect_ring_band(
			st_ws_glow,
			float(ev1.get("y", 11.443)) - 0.14,
			float(ev1.get("half_x", 9.545)) * 0.90,
			float(ev1.get("half_y", 8.43)) * 0.90,
			0.48
		)
		_append_rect_ring_band(
			st_ws_glow,
			float(ev2.get("y", 16.372)) - 0.14,
			float(ev2.get("half_x", 8.126)) * 0.90,
			float(ev2.get("half_y", 7.011)) * 0.90,
			0.42
		)
		var ws_glow_mi := _commit_mesh(ws_node, "WisdomSeaNightGlow", st_ws_glow, mat_ws_glow, false)
		ws_glow_mi.visible = false
		_foxiangge_eave_glow_nodes.append({"tier": "foxiangge_3", "node": ws_glow_mi})

	# 4 Hillside Flanking Pavilions (shared HillsidePavilion.glb, nestled into slopes)
	var flank_pavilions: Array = [
		[44.0, 10.0, 1.04, 0.22],
		[62.0, 18.0, 0.92, -0.35],
		[-44.0, 14.0, 1.00, 0.30],
		[-28.0, 20.0, 0.88, -0.18],
	]
	for idx in range(flank_pavilions.size()):
		var fp: Array = flank_pavilions[idx]
		var fx: float = fp[0]
		var fz: float = fp[1]
		var fsc: float = fp[2]
		var fyaw: float = fp[3]
		var fy := _sample_hill_height(fx, fz) - 0.15
		_append_box_world_uv(st_stone, Vector3(fx, fy - 2.9, fz), Vector3(10.0 * fsc, 6.2, 10.0 * fsc), 0.14)
		_append_box_world_uv(st_cap, Vector3(fx, fy - 0.02, fz), Vector3(10.8 * fsc, 0.55, 10.8 * fsc), 0.18)
		_spawn_hillside_pavilion(_wisdom_root, "HillsidePavilion_%d" % idx, Vector3(fx, fy + 0.22, fz), fsc, fyaw, "pedestal")

	_commit_mesh(_wisdom_root, "WisdomSeaBase", st_stone, _mat_b1_pier_limestone)
	_commit_mesh(_wisdom_root, "WisdomSeaBaseCaps", st_cap, _mat_b1_pier_cap)

	# Clustered Taihu Limestone Cliff Rockery (MultiMeshInstance3D, replaces bare dirt slope & old red walls)
	_build_taihu_cliff_rockery()

	_add_tier_light("foxiangge_3", ws_pos + Vector3(0.0, 12.0, 13.5), Color(1.0, 0.80, 0.42), 14.0, 40.0)


func _ensure_paiyun_side_proto(tier_name: String) -> Dictionary:
	if _paiyun_side_protos.has(tier_name):
		return _paiyun_side_protos[tier_name]
	var proto_scene := _load_glb_scene_disk_first(PAIYUN_SIDE_GLB_PATH)
	if proto_scene == null:
		return {}
	var wash := 0.16 if tier_name == "paiyun" else 0.12
	var entries: Array[Dictionary] = []
	var stack: Array[Node] = [proto_scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			var mats: Array[Material] = []
			for s in range(mesh.get_surface_count()):
				var src := mesh.surface_get_material(s)
				if src is StandardMaterial3D:
					var std := src as StandardMaterial3D
					if std.resource_name.to_lower().contains("goldenfinial") or std.metallic > 0.75:
						mats.append(std)
					else:
						mats.append(_build_b1_snow_shader_mat(std, tier_name, wash, 0.68, 0.54, 0.80))
				else:
					mats.append(src)
			entries.append({"mesh": mesh, "mats": mats})
		for ch in cur.get_children():
			stack.append(ch)
	proto_scene.free()
	var meta := _load_json_meta(PAIYUN_SIDE_META_PATH)
	var mat_eave := _register_tier_emissive(tier_name, Color(1.0, 0.72, 0.34), 1.9 if tier_name == "paiyun" else 1.4)
	var proto := {"parts": entries, "meta": meta, "mat_eave": mat_eave}
	_paiyun_side_protos[tier_name] = proto
	return proto


func _spawn_paiyun_side_hall(parent: Node3D, node_name: String, pos: Vector3, scale_v: float, yaw: float, tier_name: String) -> Node3D:
	var proto := _ensure_paiyun_side_proto(tier_name)
	if proto.is_empty():
		return null
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.position = pos
	root_n.rotation.y = yaw
	root_n.scale = Vector3.ONE * scale_v
	parent.add_child(root_n)

	var parts: Array = proto["parts"]
	for idx in range(parts.size()):
		var pe: Dictionary = parts[idx]
		var mi := MeshInstance3D.new()
		mi.name = "SideHallMesh_%d" % idx
		mi.mesh = pe["mesh"]
		var mats: Array = pe["mats"]
		for s in range(mats.size()):
			mi.set_surface_override_material(s, mats[s])
		root_n.add_child(mi)

	var pmeta: Dictionary = proto["meta"]
	var ev: Dictionary = pmeta.get("eave", {"y": 4.589, "half_x": 6.769, "half_y": 4.821})
	var st_g := SurfaceTool.new()
	st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_rect_ring_band(
		st_g,
		float(ev.get("y", 4.589)) - 0.14,
		float(ev.get("half_x", 6.769)) * 0.90,
		float(ev.get("half_y", 4.821)) * 0.90,
		0.34
	)
	var glow_mi := _commit_mesh(root_n, "SideHallEavesGlow", st_g, proto["mat_eave"], false)
	glow_mi.visible = false
	_foxiangge_eave_glow_nodes.append({"tier": tier_name, "node": glow_mi})
	_add_box_collider(root_n, "SideHallCollider", Vector3(0.0, 4.2, 0.0), Vector3(14.5, 8.4, 10.5))
	return root_n


func _get_taihu_rock_mesh() -> Mesh:
	var raw_scene := _load_glb_scene_disk_first(TAIHU_CLIFF_GLB_PATH)
	if raw_scene == null:
		return null
	var src_mesh: Mesh = null
	var stack: Array[Node] = [raw_scene]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			src_mesh = (cur as MeshInstance3D).mesh
			break
		for ch in cur.get_children():
			stack.append(ch)
	if src_mesh == null:
		raw_scene.free()
		return null
	var rock_mesh := src_mesh.duplicate() as Mesh
	for s in range(rock_mesh.get_surface_count()):
		var smat := rock_mesh.surface_get_material(s)
		if smat is StandardMaterial3D:
			var rsm := _build_b1_snow_shader_mat(smat as StandardMaterial3D, "", 0.0, 0.72, 0.56, 0.78, Color(0.86, 0.87, 0.89))
			rsm.set_shader_parameter("instance_tint_strength", 0.24)
			rsm.set_shader_parameter("instance_snow_strength", 0.14)
			rock_mesh.surface_set_material(s, rsm)
	raw_scene.free()
	return rock_mesh


func _build_taihu_cliff_rockery() -> void:
	var rock_mesh := _get_taihu_rock_mesh()
	if rock_mesh == null:
		push_warning("TaihuCliff.glb missing at %s" % TAIHU_CLIFF_GLB_PATH)
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260418
	var xforms: Array[Transform3D] = []
	var customs: Array[Color] = []

	# Zone A: Rugged cliff bank directly beneath WisdomSea hiding the bare brown dirt slope
	# Keep front marble stairs & 3 red arches (x in [16..34], z < -20.5) clear and legible!
	for _i in range(18):
		var rx := rng.randf_range(12.5, 43.0)
		var rz := rng.randf_range(-21.0, -7.5)
		var ry := _sample_hill_height(rx, rz)
		var sx := rng.randf_range(1.25, 2.35)
		var sy := rng.randf_range(0.72, 1.32)
		var sz := rng.randf_range(1.20, 2.15)
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(0.0, TAU), rng.randf_range(-0.10, 0.10))).scaled(Vector3(sx, sy, sz))
		xforms.append(Transform3D(bs, Vector3(rx, ry - rng.randf_range(1.5, 2.8), rz)))
		customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	# Zone A2: Explicit filler ridge closing the raw dirt gap directly between Xumizuo right pier & WisdomSea
	var gap_fill := [
		Vector2(14.5, -14.0), Vector2(18.0, -11.5), Vector2(21.5, -15.5),
		Vector2(24.5, -12.0), Vector2(17.5, -17.5), Vector2(22.0, -19.2),
		Vector2(27.5, -15.0), Vector2(31.5, -13.5), Vector2(35.0, -17.5),
	]
	for gp: Vector2 in gap_fill:
		var gy := _sample_hill_height(gp.x, gp.y)
		var sx := rng.randf_range(1.45, 2.25)
		var sy := rng.randf_range(0.75, 1.25)
		var sz := rng.randf_range(1.35, 2.10)
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08))).scaled(Vector3(sx, sy, sz))
		xforms.append(Transform3D(bs, Vector3(gp.x, gy - rng.randf_range(1.6, 2.6), gp.y)))
		customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	# Zone B: Right ridge shoulder behind WisdomSea replacing the 5 old red dirt walls
	for i in range(6):
		var wx := lerpf(39.0, 67.0, float(i) / 5.0) + rng.randf_range(-2.2, 2.2)
		var wz := lerpf(-23.0, -7.5, float(i) / 5.0) + rng.randf_range(-2.5, 2.5)
		var wy := _sample_hill_height(wx, wz)
		var sx := rng.randf_range(1.30, 2.35)
		var sy := rng.randf_range(0.68, 1.25)
		var sz := rng.randf_range(1.20, 2.10)
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.0, TAU), rng.randf_range(-0.12, 0.12))).scaled(Vector3(sx, sy, sz))
		xforms.append(Transform3D(bs, Vector3(wx, wy - rng.randf_range(1.6, 3.0), wz)))
		customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	# Zone C: Flanking Xumizuo side shoulders grounding the stone wing piers naturally into the rocky ridge
	for side in [-1.0, 1.0]:
		for _k in range(5):
			var cx: float = side * rng.randf_range(26.5, 36.5)
			var cz := rng.randf_range(-12.0, 8.5)
			var cy := _sample_hill_height(cx, cz)
			var sx := rng.randf_range(1.15, 2.10)
			var sy := rng.randf_range(0.70, 1.28)
			var sz := rng.randf_range(1.10, 1.95)
			var bs := Basis.from_euler(Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(0.0, TAU), rng.randf_range(-0.10, 0.10))).scaled(Vector3(sx, sy, sz))
			xforms.append(Transform3D(bs, Vector3(cx, cy - rng.randf_range(1.4, 2.6), cz)))
			customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = rock_mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, customs[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "HillsideTaihuCliffs_MM"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_wisdom_root.add_child(mmi)


# ------------------------------------------------------------------------------
# 7. MultiMeshInstance3D Ancient Chinese Flora across Longevity Hill
#    Replaces single-cone pine with 4 solid low-poly species (1 Draw Call each)
# ------------------------------------------------------------------------------

func _build_pine_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260119

	var mat_flora := _make_snow_mat(
		Color(0.92, 0.94, 0.94), 0.90, 0.68, 0.56, 0.24, 0.34, 0.06,
		null, null, null, Vector2(1.0, 1.0), 0.0, 0.22, 0.40
	)
	if mat_flora is ShaderMaterial:
		var fm := mat_flora as ShaderMaterial
		fm.set_shader_parameter("vertex_color_strength", 1.0)
		fm.set_shader_parameter("noise_strength", 0.36)
		fm.set_shader_parameter("micro_bump_strength", 0.16)
		fm.set_shader_parameter("instance_tint_strength", 0.34)
		fm.set_shader_parameter("instance_snow_strength", 0.14)

	var mat_decid := _make_snow_mat(
		Color(0.92, 0.90, 0.88), 0.92, 0.42, 0.68, 0.22, 0.38, 0.04,
		null, null, null, Vector2(1.0, 1.0), 0.0, 0.24, 0.35
	)
	if mat_decid is ShaderMaterial:
		var dm := mat_decid as ShaderMaterial
		dm.set_shader_parameter("vertex_color_strength", 1.0)
		dm.set_shader_parameter("instance_tint_strength", 0.28)
		dm.set_shader_parameter("instance_snow_strength", 0.10)

	# Build grove cluster centers for natural Chinese hill forest patches
	var grove_centers: Array[Vector2] = []
	for _i in range(44):
		for _tries in range(30):
			var gx := rng.randf_range(-170.0, 170.0)
			var gz := rng.randf_range(-104.0, 48.0)
			var gell := (gx / 176.0) * (gx / 176.0) + ((gz + 22.0) / 88.0) * ((gz + 22.0) / 88.0)
			if gell < 0.92 and not _is_inside_building_exclusion(gx, gz) and _sample_hill_height(gx, gz) > 2.4:
				grove_centers.append(Vector2(gx, gz))
				break

	var pine_xf: Array[Transform3D] = []
	var pine_cu: Array[Color] = []
	var cypress_xf: Array[Transform3D] = []
	var cypress_cu: Array[Color] = []
	var decid_xf: Array[Transform3D] = []
	var decid_cu: Array[Color] = []
	var shrub_xf: Array[Transform3D] = []
	var shrub_cu: Array[Color] = []

	var attempts := 0
	var total_target := 980
	while (pine_xf.size() + cypress_xf.size() + decid_xf.size()) < total_target and attempts < 24000:
		attempts += 1
		var px: float
		var pz: float
		if rng.randf() < 0.72 and not grove_centers.is_empty():
			var gc := grove_centers[rng.randi_range(0, grove_centers.size() - 1)]
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(0.0, 1.0)
			rad = rad * rad * 18.0 + 2.0
			px = gc.x + cos(ang) * rad
			pz = gc.y + sin(ang) * rad * 0.80
		else:
			px = rng.randf_range(-174.0, 174.0)
			pz = rng.randf_range(-106.0, 52.0)

		var ell := (px / 176.0) * (px / 176.0) + ((pz + 22.0) / 88.0) * ((pz + 22.0) / 88.0)
		if ell > 1.0 or _is_inside_building_exclusion(px, pz):
			continue
		var py := _sample_hill_height(px, pz)
		if py < 1.8:
			continue

		var dist_center := Vector2(px, pz).length()
		var base_scale := lerpf(1.38, 0.94, clampf(dist_center / 160.0, 0.0, 1.0))
		var sx := base_scale * rng.randf_range(0.76, 1.34)
		var sy := base_scale * rng.randf_range(0.78, 1.36)
		var sz := sx * rng.randf_range(0.84, 1.18)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(0.0, TAU), rng.randf_range(-0.07, 0.07))).scaled(Vector3(sx, sy, sz))
		var xf := Transform3D(basis, Vector3(px, py - 0.35, pz))
		var cu := Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())

		var pick := rng.randf()
		if pick < 0.50:
			pine_xf.append(xf)
			pine_cu.append(cu)
		elif pick < 0.82:
			cypress_xf.append(xf)
			cypress_cu.append(cu)
		else:
			decid_xf.append(xf)
			decid_cu.append(cu)

	# Seam-hiding shrub clusters concentrated behind waterfront gallery, Paiyun flanks, Xumizuo skirt & WisdomSea dirt bank
	var seam_attempts := 0
	while shrub_xf.size() < 275 and seam_attempts < 10500:
		seam_attempts += 1
		var sx_p: float
		var sz_p: float
		var mode := rng.randf()
		if mode < 0.36:
			# Behind waterfront gallery roof edge
			sx_p = rng.randf_range(-114.0, 114.0)
			sz_p = rng.randf_range(44.0, 56.5)
		elif mode < 0.64:
			# Flanking Xumizuo stone platform & Paiyun Hall sides
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			sx_p = side * rng.randf_range(26.0, 58.0)
			sz_p = rng.randf_range(-18.0, 48.0)
		elif mode < 0.80:
			# Below WisdomSea / Xumizuo right shoulder rockery seam
			sx_p = rng.randf_range(13.0, 40.0)
			sz_p = rng.randf_range(-20.0, -7.0)
		else:
			# Broad hillside shrub underlayer
			sx_p = rng.randf_range(-158.0, 158.0)
			sz_p = rng.randf_range(-88.0, 42.0)

		if _is_inside_building_exclusion(sx_p, sz_p):
			continue
		var py_s := _sample_hill_height(sx_p, sz_p)
		if py_s < 1.6:
			continue
		var b_sc := rng.randf_range(0.85, 1.48)
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08))).scaled(
			Vector3(b_sc * rng.randf_range(0.90, 1.35), b_sc * rng.randf_range(0.75, 1.32), b_sc * rng.randf_range(0.85, 1.25))
		)
		shrub_xf.append(Transform3D(bs, Vector3(sx_p, py_s - 0.35, sz_p)))
		shrub_cu.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	_spawn_flora_multimesh("HillsideAncientPines_MM", FLORA_PINE_PATH, pine_xf, pine_cu, mat_flora)
	_spawn_flora_multimesh("HillsideAncientCypress_MM", FLORA_CYPRESS_PATH, cypress_xf, cypress_cu, mat_flora)
	_spawn_flora_multimesh("HillsideWinterDeciduous_MM", FLORA_DECID_PATH, decid_xf, decid_cu, mat_decid)
	_spawn_flora_multimesh("HillsideShrubClusters_MM", FLORA_SHRUB_PATH, shrub_xf, shrub_cu, mat_flora)


func _spawn_flora_multimesh(
	node_name: String,
	glb_path: String,
	xforms: Array[Transform3D],
	customs: Array[Color],
	mat: Material
) -> void:
	if xforms.is_empty():
		return
	var mesh := _extract_mesh_disk_first(glb_path)
	if mesh == null:
		push_warning("Flora GLB missing: %s" % glb_path)
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, customs[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_pine_root.add_child(mmi)


func _is_inside_building_exclusion(x: float, z: float) -> bool:
	# Waterfront gallery strip
	if z > 52.5:
		return true
	# Paiyun Hall central courtyard & wing pavilions
	if absf(x) < 34.5 and z > 20.0 and z < 53.0:
		return true
	# Monumental Xumizuo stone platform, diagonal stairs, & Foxiangge base
	if absf(x) < 30.5 and z > -18.5 and z < 20.5:
		return true
	# Rear Wisdom Sea hall & unobstructed front stairway vista
	if x > 10.5 and x < 42.5 and z > -45.0 and z < -17.5:
		return true
	# Flanking hillside pavilions
	if (Vector2(x - 44.0, z - 10.0).length() < 9.5) or (Vector2(x - 62.0, z - 18.0).length() < 8.5):
		return true
	if (Vector2(x + 44.0, z - 14.0).length() < 9.0) or (Vector2(x + 28.0, z - 20.0).length() < 8.0):
		return true
	return false


# ------------------------------------------------------------------------------
# Reusable Chinese Architectural Mesh Primitives (Godot CW Front-Face Winding)
# ------------------------------------------------------------------------------

func _commit_mesh(
	parent: Node3D,
	node_name: String,
	st: SurfaceTool,
	mat: Material,
	cast_shadows: bool = true
) -> MeshInstance3D:
	st.generate_normals()
	if mat is StandardMaterial3D and (mat as StandardMaterial3D).normal_enabled:
		st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _clear_children(node: Node) -> void:
	if node == null:
		return
	for c in node.get_children():
		c.queue_free()


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	# CW winding for Godot 4 front faces: caller passes (bl, br, tr, tl) -> normal = (p1 - p0) x (p3 - p0)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(p3)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p2)

	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p2)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(p1)


func _add_quad_world_uv(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, uv_scale: float) -> void:
	var u0 := Vector2(p0.x * uv_scale, p0.z * uv_scale)
	var u1 := Vector2(p1.x * uv_scale, p1.z * uv_scale)
	var u2 := Vector2(p2.x * uv_scale, p2.z * uv_scale)
	var u3 := Vector2(p3.x * uv_scale, p3.z * uv_scale)
	st.set_uv(u0)
	st.add_vertex(p0)
	st.set_uv(u3)
	st.add_vertex(p3)
	st.set_uv(u2)
	st.add_vertex(p2)

	st.set_uv(u0)
	st.add_vertex(p0)
	st.set_uv(u2)
	st.add_vertex(p2)
	st.set_uv(u1)
	st.add_vertex(p1)


func _append_box_world_uv(st: SurfaceTool, center: Vector3, size: Vector3, uv_scale: float) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := center
	var add_face := func(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u0: Vector2, u1: Vector2, u2: Vector2, u3: Vector2) -> void:
		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u3); st.add_vertex(p3)
		st.set_uv(u2); st.add_vertex(p2)
		st.set_uv(u0); st.add_vertex(p0)
		st.set_uv(u2); st.add_vertex(p2)
		st.set_uv(u1); st.add_vertex(p1)
	var wx := size.x * uv_scale
	var wy := size.y * uv_scale
	var wz := size.z * uv_scale
	add_face.call(c + Vector3(-hx, -hy, hz), c + Vector3(hx, -hy, hz), c + Vector3(hx, hy, hz), c + Vector3(-hx, hy, hz), Vector2(0, 0), Vector2(wx, 0), Vector2(wx, wy), Vector2(0, wy))
	add_face.call(c + Vector3(hx, -hy, -hz), c + Vector3(-hx, -hy, -hz), c + Vector3(-hx, hy, -hz), c + Vector3(hx, hy, -hz), Vector2(0, 0), Vector2(wx, 0), Vector2(wx, wy), Vector2(0, wy))
	add_face.call(c + Vector3(hx, -hy, hz), c + Vector3(hx, -hy, -hz), c + Vector3(hx, hy, -hz), c + Vector3(hx, hy, hz), Vector2(0, 0), Vector2(wz, 0), Vector2(wz, wy), Vector2(0, wy))
	add_face.call(c + Vector3(-hx, -hy, -hz), c + Vector3(-hx, -hy, hz), c + Vector3(-hx, hy, hz), c + Vector3(-hx, hy, -hz), Vector2(0, 0), Vector2(wz, 0), Vector2(wz, wy), Vector2(0, wy))
	add_face.call(c + Vector3(-hx, hy, hz), c + Vector3(hx, hy, hz), c + Vector3(hx, hy, -hz), c + Vector3(-hx, hy, -hz), Vector2(0, 0), Vector2(wx, 0), Vector2(wx, wz), Vector2(0, wz))
	add_face.call(c + Vector3(-hx, -hy, -hz), c + Vector3(hx, -hy, -hz), c + Vector3(hx, -hy, hz), c + Vector3(-hx, -hy, hz), Vector2(0, 0), Vector2(wx, 0), Vector2(wx, wz), Vector2(0, wz))


func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := center
	_add_quad(st, c + Vector3(-hx, -hy, hz), c + Vector3(hx, -hy, hz), c + Vector3(hx, hy, hz), c + Vector3(-hx, hy, hz))
	_add_quad(st, c + Vector3(hx, -hy, -hz), c + Vector3(-hx, -hy, -hz), c + Vector3(-hx, hy, -hz), c + Vector3(hx, hy, -hz))
	_add_quad(st, c + Vector3(hx, -hy, hz), c + Vector3(hx, -hy, -hz), c + Vector3(hx, hy, -hz), c + Vector3(hx, hy, hz))
	_add_quad(st, c + Vector3(-hx, -hy, -hz), c + Vector3(-hx, -hy, hz), c + Vector3(-hx, hy, hz), c + Vector3(-hx, hy, -hz))
	_add_quad(st, c + Vector3(-hx, hy, hz), c + Vector3(hx, hy, hz), c + Vector3(hx, hy, -hz), c + Vector3(-hx, hy, -hz))
	_add_quad(st, c + Vector3(-hx, -hy, -hz), c + Vector3(hx, -hy, -hz), c + Vector3(hx, -hy, hz), c + Vector3(-hx, -hy, hz))


func _append_tapered_box(
	st: SurfaceTool,
	center: Vector3,
	bot_xz: Vector2,
	top_xz: Vector2,
	h: float
) -> void:
	var hy := h * 0.5
	var bx := bot_xz.x * 0.5
	var bz := bot_xz.y * 0.5
	var tx := top_xz.x * 0.5
	var tz := top_xz.y * 0.5
	var c := center
	# +Z
	_add_quad(st, c + Vector3(-bx, -hy, bz), c + Vector3(bx, -hy, bz), c + Vector3(tx, hy, tz), c + Vector3(-tx, hy, tz))
	# -Z
	_add_quad(st, c + Vector3(bx, -hy, -bz), c + Vector3(-bx, -hy, -bz), c + Vector3(-tx, hy, -tz), c + Vector3(tx, hy, -tz))
	# +X
	_add_quad(st, c + Vector3(bx, -hy, bz), c + Vector3(bx, -hy, -bz), c + Vector3(tx, hy, -tz), c + Vector3(tx, hy, tz))
	# -X
	_add_quad(st, c + Vector3(-bx, -hy, -bz), c + Vector3(-bx, -hy, bz), c + Vector3(-tx, hy, tz), c + Vector3(-tx, hy, -tz))
	# +Y top deck
	_add_quad(st, c + Vector3(-tx, hy, tz), c + Vector3(tx, hy, tz), c + Vector3(tx, hy, -tz), c + Vector3(-tx, hy, -tz))


func _append_oct_prism(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, h: float) -> void:
	var hy := h * 0.5
	for i in range(8):
		var a0 := float(i) / 8.0 * TAU + PI / 8.0
		var a1 := float(i + 1) / 8.0 * TAU + PI / 8.0
		var b0 := center + Vector3(cos(a0) * r_bot, -hy, sin(a0) * r_bot)
		var b1 := center + Vector3(cos(a1) * r_bot, -hy, sin(a1) * r_bot)
		var t1 := center + Vector3(cos(a1) * r_top, hy, sin(a1) * r_top)
		var t0 := center + Vector3(cos(a0) * r_top, hy, sin(a0) * r_top)
		_add_quad(st, b1, b0, t0, t1)
		# Top cap fan (CW from +Y)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(center + Vector3(0.0, hy, 0.0))
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(t0)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(t1)


func _append_oct_ring_wall(st: SurfaceTool, base_y: float, r_out: float, r_in: float, h: float) -> void:
	for i in range(8):
		var a0 := float(i) / 8.0 * TAU + PI / 8.0
		var a1 := float(i + 1) / 8.0 * TAU + PI / 8.0
		var bo0 := Vector3(cos(a0) * r_out, base_y, sin(a0) * r_out)
		var bo1 := Vector3(cos(a1) * r_out, base_y, sin(a1) * r_out)
		var to1 := Vector3(cos(a1) * r_out, base_y + h, sin(a1) * r_out)
		var to0 := Vector3(cos(a0) * r_out, base_y + h, sin(a0) * r_out)
		var ti1 := Vector3(cos(a1) * r_in, base_y + h, sin(a1) * r_in)
		var ti0 := Vector3(cos(a0) * r_in, base_y + h, sin(a0) * r_in)
		_add_quad(st, bo1, bo0, to0, to1)
		_add_quad(st, to1, to0, ti0, ti1)


func _append_curved_oct_roof(
	st: SurfaceTool,
	base_y: float,
	r_outer: float,
	r_inner: float,
	height: float,
	upturn_scale: float = 0.85
) -> void:
	var rings := 6
	for r in range(rings):
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		var rad0 := lerpf(r_outer, r_inner, t0)
		var rad1 := lerpf(r_outer, r_inner, t1)
		var y0 := base_y + height * pow(t0, 1.62) + (0.65 * upturn_scale * pow(1.0 - t0, 3.0))
		var y1 := base_y + height * pow(t1, 1.62) + (0.65 * upturn_scale * pow(1.0 - t1, 3.0))
		for i in range(8):
			var a0 := float(i) / 8.0 * TAU + PI / 8.0
			var a1 := float(i + 1) / 8.0 * TAU + PI / 8.0
			# Corner ribs flare slightly higher at the outer eave edge (classic upturned Chinese wing eaves!)
			var p00 := Vector3(cos(a0) * rad0, y0, sin(a0) * rad0)
			var p10 := Vector3(cos(a1) * rad0, y0, sin(a1) * rad0)
			var p11 := Vector3(cos(a1) * rad1, y1, sin(a1) * rad1)
			var p01 := Vector3(cos(a0) * rad1, y1, sin(a0) * rad1)
			_add_quad(st, p10, p00, p01, p11)
			# Underside soffit on lowest eave ring so overhanging eaves read solidly from below
			if r == 0:
				var u00 := Vector3(cos(a0) * rad0, y0 - 0.16, sin(a0) * rad0)
				var u10 := Vector3(cos(a1) * rad0, y0 - 0.16, sin(a1) * rad0)
				var u11 := Vector3(cos(a1) * r_inner, base_y - 0.12, sin(a1) * r_inner)
				var u01 := Vector3(cos(a0) * r_inner, base_y - 0.12, sin(a0) * r_inner)
				_add_quad(st, u00, u10, u11, u01)


func _append_curved_gable_roof(
	st: SurfaceTool,
	base_center: Vector3,
	width: float,
	depth: float,
	height: float
) -> void:
	# Authentic concave Chinese hip-and-gable (xieshan) swept roof with upturned eaves & snow ridge
	var hw := width * 0.5
	var hd := depth * 0.5
	var ridge_hw := maxf(hw - hd * 0.42, hw * 0.55)
	var rings := 5

	for r in range(rings):
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		var x0 := lerpf(hw, ridge_hw, t0)
		var x1 := lerpf(hw, ridge_hw, t1)
		var z0 := lerpf(hd, 0.18, t0)
		var z1 := lerpf(hd, 0.18, t1)
		var y0 := base_center.y + height * pow(t0, 1.55) + 0.36 * pow(1.0 - t0, 3.0)
		var y1 := base_center.y + height * pow(t1, 1.55) + 0.36 * pow(1.0 - t1, 3.0)

		var cx := base_center.x
		var cz := base_center.z
		# Front slope (+Z)
		_add_quad(
			st,
			Vector3(cx - x0, y0, cz + z0),
			Vector3(cx + x0, y0, cz + z0),
			Vector3(cx + x1, y1, cz + z1),
			Vector3(cx - x1, y1, cz + z1)
		)
		# Back slope (-Z)
		_add_quad(
			st,
			Vector3(cx + x0, y0, cz - z0),
			Vector3(cx - x0, y0, cz - z0),
			Vector3(cx - x1, y1, cz - z1),
			Vector3(cx + x1, y1, cz - z1)
		)
		# Right hip slope (+X)
		_add_quad(
			st,
			Vector3(cx + x0, y0, cz + z0),
			Vector3(cx + x0, y0, cz - z0),
			Vector3(cx + x1, y1, cz - z1),
			Vector3(cx + x1, y1, cz + z1)
		)
		# Left hip slope (-X)
		_add_quad(
			st,
			Vector3(cx - x0, y0, cz - z0),
			Vector3(cx - x0, y0, cz + z0),
			Vector3(cx - x1, y1, cz + z1),
			Vector3(cx - x1, y1, cz - z1)
		)

	# Crown ridge beam catching crisp horizontal snow crest
	_append_box(
		st,
		Vector3(base_center.x, base_center.y + height + 0.22, base_center.z),
		Vector3(ridge_hw * 2.0 + 0.4, 0.48, 0.55)
	)


func _append_sloped_beam(
	st: SurfaceTool,
	p_start: Vector3,
	p_end: Vector3,
	height: float,
	depth_z: float
) -> void:
	# Ensure left-to-right ordering in X so front/top/back quad normals always point outward
	var a := p_start if p_start.x <= p_end.x else p_end
	var b := p_end if p_start.x <= p_end.x else p_start
	var hy := height * 0.5
	var hz := depth_z * 0.5
	var af_b := a + Vector3(0.0, -hy, hz)
	var bf_b := b + Vector3(0.0, -hy, hz)
	var bf_t := b + Vector3(0.0, hy, hz)
	var af_t := a + Vector3(0.0, hy, hz)
	var ab_b := a + Vector3(0.0, -hy, -hz)
	var bb_b := b + Vector3(0.0, -hy, -hz)
	var bb_t := b + Vector3(0.0, hy, -hz)
	var ab_t := a + Vector3(0.0, hy, -hz)
	# Front (+Z), Back (-Z), Top (+Y), Bottom (-Y)
	_add_quad(st, af_b, bf_b, bf_t, af_t)
	_add_quad(st, bb_b, ab_b, ab_t, bb_t)
	_add_quad(st, af_t, bf_t, bb_t, ab_t)
	_add_quad(st, ab_b, bb_b, bf_b, af_b)


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 0.0 if x < edge0 else 1.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
