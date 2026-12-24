@tool
extends Node3D
class_name LakesideBuilder

## Modular architectural & natural-feature builder for the Summer Palace Lakeside Promenade:
## - Carved white marble balustrades (汉白玉望柱栏板) powering balustrade_segment.tscn
## - Hero Guardian Stone Lion finials (with automatic runtime upgrade if stone_lion.glb exists)
## - Granite embankment retaining walls (驳岸石墙)
## - Snow-dusted Taihu garden rocks (太湖石)
## - Gnarled snow-topped weeping willows with wind-swaying frosted willow curtains (垂柳)

const SHADER_SNOW_ACCUM := "res://assets/shaders/snow_accumulate.gdshader"
const SHADER_MARBLE_STONE := "res://assets/shaders/marble_stone.gdshader"
const SHADER_WILLOW_WIND := "res://assets/shaders/willow_wind.gdshader"
const MODEL_STONE_LION := "res://assets/models/props/stone_lion.glb"

@export var segment_length: float = 2.4
@export var include_start_post: bool = true
@export var include_end_post: bool = false
@export var start_post_lion: bool = false
@export var end_post_lion: bool = false
@export var lion_facing_yaw: float = 0.0
@export var build_collider: bool = true
@export var segment_seed: int = 0

var _gen_root: Node3D = null

static var _mat_cache: Dictionary = {}
static var _willow_veil_tex: ImageTexture = null
static var _willow_bark_tex: ImageTexture = null


static var LAKESIDE_NO_SHADOW_TOKENS: PackedStringArray = PackedStringArray([
	"WillowFrostedCurtains", "WillowVeil", "HandrailSnowCap", "BalustradeSnowDrift",
	"BaseSnowCollar", "WillowBaseSnow", "LotusSnowCap",
	"LionCrownSnow", "LionBackSnow", "CloudScroll", "CornerCloudBracket",
	"VaseBase", "VaseBelly", "VaseLotusCap",
	"ManeCurl", "Tail", "ChestBell", "NeckCollar",
	"LionEye", "LionEar", "BrowRidge", "MouthCavity",
	"PromenadeMainSnow", "TerraceEastApronSnow", "ViewingTerraceFrontSnow",
	"TerraceWestWingSnow", "NorthArrivalSnow", "WestCourtyardSnow",
])

@export var defer_lion_posts: bool = false


func _ready() -> void:
	rebuild()
	# Standalone balustrade_segment.tscn self-batches; LakesidePromenade batches the whole promenade together
	if not _is_inside_lakeside_promenade():
		batch_own_meshes()


func _is_inside_lakeside_promenade() -> bool:
	var p := get_parent()
	while p != null:
		if p is LakesidePromenade:
			return true
		p = p.get_parent()
	return false


func batch_own_meshes() -> void:
	if _gen_root == null or not is_instance_valid(_gen_root):
		return
	var empty_skips: Array[Node] = []
	CorridorBuilder.batch_subtree_meshes(_gen_root, empty_skips, LAKESIDE_NO_SHADOW_TOKENS, _gen_root, "BalustradeBatch")


func rebuild() -> void:
	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
		remove_child(_gen_root)
	_gen_root = Node3D.new()
	_gen_root.name = "GeneratedBalustradeSegment"
	add_child(_gen_root)

	build_balustrade_segment_into(
		_gen_root,
		segment_length,
		include_start_post,
		include_end_post,
		start_post_lion,
		end_post_lion,
		lion_facing_yaw,
		build_collider,
		segment_seed,
		defer_lion_posts
	)


# -------------------------------------------------------------------------
# Shared Materials (graceful shader detection + clean PBR fallbacks)
# -------------------------------------------------------------------------

static func _load_shader_safe(path: String) -> Shader:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Shader:
			return res
	return null


static func make_snow_material(
	key: String,
	base_color: Color,
	roughness_val: float,
	snow_amount: float,
	snow_threshold: float,
	snow_softness: float = 0.22,
	noise_scale: float = 0.50,
	glint_strength: float = 0.16,
	micro_bump: float = 0.16,
	pbr_dir: String = "",
	use_pbr_albedo: bool = false,
	uv_scale: Vector2 = Vector2.ONE,
	normal_scale: float = 0.75
) -> Material:
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is Material:
			return cached

	var alb_tex: Texture2D = null
	var nor_tex: Texture2D = null
	var rgh_tex: Texture2D = null
	if pbr_dir != "":
		var pbr_set := AssetCatalog.discover_pbr_set(pbr_dir)
		if use_pbr_albedo and pbr_set["albedo"] is Texture2D:
			alb_tex = pbr_set["albedo"] as Texture2D
		if pbr_set["normal"] is Texture2D:
			nor_tex = pbr_set["normal"] as Texture2D
		if pbr_set["roughness"] is Texture2D:
			rgh_tex = pbr_set["roughness"] as Texture2D

	var snow_set := AssetCatalog.discover_pbr_set("res://assets/textures/pbr/snow")
	var sh := _load_shader_safe(SHADER_SNOW_ACCUM)
	var mat: Material
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		var unames := AssetCatalog.get_shader_uniform_names(sh)
		if alb_tex != null:
			AssetCatalog.set_shader_param_safe(sm, unames, "albedo_texture", alb_tex)
		AssetCatalog.set_shader_param_safe(sm, unames, "albedo_color", base_color)
		AssetCatalog.set_shader_param_safe(sm, unames, "roughness_val", roughness_val)
		AssetCatalog.set_shader_param_safe(sm, unames, "uv_scale", uv_scale)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_amount", snow_amount)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_threshold", snow_threshold)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_softness", snow_softness)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_color", Vector3(0.92, 0.95, 0.99))
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_shadow_tint", Vector3(0.75, 0.84, 0.94))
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
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_normal_scale", 0.88)
		if snow_set["albedo"] is Texture2D:
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_albedo_texture", snow_set["albedo"])
		if snow_set["roughness"] is Texture2D:
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_roughness_texture", snow_set["roughness"])
		mat = sm
	else:
		var pbr := StandardMaterial3D.new()
		if alb_tex != null:
			pbr.albedo_texture = alb_tex
		if nor_tex != null:
			pbr.normal_enabled = true
			pbr.normal_texture = nor_tex
			pbr.normal_scale = normal_scale
		if rgh_tex != null:
			pbr.roughness_texture = rgh_tex
		pbr.albedo_color = base_color.lerp(Color(0.92, 0.95, 0.99), clampf(snow_amount * 0.24, 0.0, 0.55))
		pbr.roughness = roughness_val
		pbr.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
		mat = pbr

	_mat_cache[key] = mat
	return mat


static func make_marble_material(
	key: String,
	base_color: Color,
	roughness_val: float,
	snow_amount: float,
	snow_threshold: float,
	grime_strength: float = 0.55,
	triplanar_scale: float = 1.15,
	normal_scale: float = 0.85,
	snow_softness: float = 0.20
) -> Material:
	if _mat_cache.has(key):
		var cached: Variant = _mat_cache[key]
		if cached is Material:
			return cached

	var sh := _load_shader_safe(SHADER_MARBLE_STONE)
	if sh == null:
		return make_snow_material(key, base_color, roughness_val, snow_amount, snow_threshold, snow_softness, 0.72, 0.14, 0.12, "res://assets/textures/pbr/granite", false, Vector2(2.2, 2.2), 0.52)

	var sm := ShaderMaterial.new()
	sm.shader = sh
	var unames := AssetCatalog.get_shader_uniform_names(sh)
	var marble := AssetCatalog.discover_pbr_set("res://assets/textures/pbr/marble")
	var granite := AssetCatalog.discover_pbr_set("res://assets/textures/pbr/granite")
	var stone: Dictionary = marble if marble["albedo"] is Texture2D else granite
	var snow_set := AssetCatalog.discover_pbr_set("res://assets/textures/pbr/snow")
	if stone["albedo"] is Texture2D:
		AssetCatalog.set_shader_param_safe(sm, unames, "albedo_texture", stone["albedo"])
	AssetCatalog.set_shader_param_safe(sm, unames, "albedo_color", base_color)
	AssetCatalog.set_shader_param_safe(sm, unames, "roughness_val", roughness_val)
	AssetCatalog.set_shader_param_safe(sm, unames, "triplanar_scale", triplanar_scale)
	AssetCatalog.set_shader_param_safe(sm, unames, "normal_scale", normal_scale)
	if stone["normal"] is Texture2D:
		AssetCatalog.set_shader_param_safe(sm, unames, "normal_texture", stone["normal"])
	if stone["roughness"] is Texture2D:
		AssetCatalog.set_shader_param_safe(sm, unames, "roughness_texture", stone["roughness"])
	AssetCatalog.set_shader_param_safe(sm, unames, "grime_strength", grime_strength)
	AssetCatalog.set_shader_param_safe(sm, unames, "snow_amount", snow_amount)
	AssetCatalog.set_shader_param_safe(sm, unames, "snow_threshold", snow_threshold)
	AssetCatalog.set_shader_param_safe(sm, unames, "snow_softness", snow_softness)
	AssetCatalog.set_shader_param_safe(sm, unames, "snow_color", Vector3(0.92, 0.95, 0.99))
	AssetCatalog.set_shader_param_safe(sm, unames, "snow_shadow_tint", Vector3(0.75, 0.84, 0.94))
	if snow_set["normal"] is Texture2D:
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_normal_texture", snow_set["normal"])
	if snow_set["albedo"] is Texture2D:
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_albedo_texture", snow_set["albedo"])
	if snow_set["roughness"] is Texture2D:
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_roughness_texture", snow_set["roughness"])
	_mat_cache[key] = sm
	return sm


static func mat_marble() -> Material:
	# Weathered Beijing white marble: triplanar granite micro-grain + grime + top snow
	return make_marble_material(
		"lakeside_marble", Color(0.68, 0.66, 0.62), 0.70, 0.80, 0.54, 0.64, 1.25, 0.85, 0.18
	)


static func mat_marble_coping() -> Material:
	# Ice-foot grind coping: worn 汉白玉 crest, readable grain, ice-level dirt.
	var mat := make_marble_material(
		"lakeside_marble_coping_v24", Color(0.96, 0.94, 0.90), 0.88, 0.00, 0.46, 0.02, 2.15, 1.22, 0.00
	)
	_bind_ice_floor_dirt(mat)
	_bind_polish(mat, 0.0)
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("grind_wear", 1.0)
		(mat as ShaderMaterial).set_shader_parameter("grind_top_y", -0.616)
		(mat as ShaderMaterial).set_shader_parameter("polish", 0.38)
		(mat as ShaderMaterial).set_shader_parameter("snow_amount", 0.00)
		(mat as ShaderMaterial).set_shader_parameter("roughness_val", 0.64)
		(mat as ShaderMaterial).set_shader_parameter("grime_strength", 0.12)
		(mat as ShaderMaterial).set_shader_parameter("normal_scale", 1.05)
		(mat as ShaderMaterial).set_shader_parameter("micro_normal_strength", 0.62)
		(mat as ShaderMaterial).set_shader_parameter("glint_strength", 0.0)
		(mat as ShaderMaterial).set_shader_parameter("drip_strength", 0.08)
		(mat as ShaderMaterial).set_shader_parameter("albedo_color", Color(0.98, 0.97, 0.94))
		(mat as ShaderMaterial).set_shader_parameter("roughness_val", 0.46)
		(mat as ShaderMaterial).set_shader_parameter("grime_strength", 0.08)
	return mat


static func mat_marble_ice_foot() -> Material:
	# Ice-level 望柱 / coping body: 汉白玉, dirt referenced to lake ice rather than promenade y=0.
	var mat := make_marble_material(
		"lakeside_marble_ice_foot_v4", Color(0.93, 0.91, 0.86), 0.56, 0.00, 0.94, 0.16, 2.65, 1.48, 0.05
	)
	_bind_ice_floor_dirt(mat)
	_bind_polish(mat, 0.08)
	return mat


static func mat_marble_ice_relief() -> Material:
	var mat := make_marble_material(
		"lakeside_marble_ice_relief", Color(0.93, 0.91, 0.85), 0.34, 0.02, 0.90, 0.08, 2.05, 1.18, 0.06
	)
	_bind_ice_floor_dirt(mat)
	_bind_polish(mat, 0.22)
	return mat


static func _bind_ice_floor_dirt(mat: Material) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("dirt_floor_y", -1.2)
		(mat as ShaderMaterial).set_shader_parameter("dirt_span", 0.34)


static func _bind_polish(mat: Material, amount: float) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("polish", amount)


static func mat_marble_relief() -> Material:
	# Aged recessed carved marble tone: deeper grime in relief grooves + rougher stone
	return make_marble_material(
		"lakeside_marble_relief", Color(0.54, 0.52, 0.48), 0.78, 0.62, 0.66, 0.82, 1.55, 0.95, 0.20
	)


static func mat_snow_thick() -> Material:
	# Thick powdery lakeside snow with Poly Haven snow normal/roughness/albedo PBR detail
	return make_snow_material("lakeside_snow_thick_v2", Color(0.93, 0.95, 0.99), 0.88, 0.98, -0.42, 0.28, 0.34, 0.28, 0.24)


static func mat_snow_ice_patch() -> Material:
	# Packed ice-zone snow: slightly cooler and less blown-out than promenade drifts,
	# with stronger snow normals so mounds read as powder rather than white cardboard.
	var mat := make_snow_material("lakeside_snow_ice_patch_v6", Color(0.93, 0.95, 0.99), 0.90, 1.0, -0.52, 0.30, 0.62, 0.26, 0.46)
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("snow_color", Vector3(0.93, 0.95, 0.99))
		(mat as ShaderMaterial).set_shader_parameter("snow_shadow_tint", Vector3(0.72, 0.80, 0.90))
		(mat as ShaderMaterial).set_shader_parameter("snow_normal_scale", 1.85)
		(mat as ShaderMaterial).set_shader_parameter("glint_strength", 0.48)
		(mat as ShaderMaterial).set_shader_parameter("roughness_val", 0.90)
		(mat as ShaderMaterial).set_shader_parameter("micro_bump_strength", 0.22)
	return mat


static func mat_granite_wall() -> Material:
	return make_snow_material(
		"lakeside_granite_wall", Color(0.74, 0.73, 0.70), 0.84, 0.68, 0.64, 0.20, 0.55, 0.12, 0.14,
		"res://assets/textures/pbr/granite", true, Vector2(1.5, 1.5), 1.0
	)


static func mat_granite_mortar() -> Material:
	return make_snow_material(
		"lakeside_granite_mortar", Color(0.32, 0.31, 0.30), 0.90, 0.40, 0.75, 0.20, 0.70, 0.06, 0.08,
		"res://assets/textures/pbr/granite", false, Vector2(2.0, 2.0), 0.75
	)


static func mat_taihu_rock() -> Material:
	return make_snow_material(
		"lakeside_taihu_rock", Color(0.56, 0.54, 0.50), 0.88, 0.84, 0.44, 0.22, 0.68, 0.14, 0.16,
		"res://assets/textures/pbr/granite", true, Vector2(2.0, 2.0), 0.95
	)


static func mat_willow_bark() -> Material:
	if _mat_cache.has("lakeside_willow_bark"):
		var cached: Variant = _mat_cache["lakeside_willow_bark"]
		if cached is Material:
			return cached

	# Prefer Poly Haven bark PBR set when available; fall back cleanly to procedural furrowed bark
	var bark_pbr := AssetCatalog.discover_pbr_set("res://assets/textures/pbr/bark")
	var bark_tex: Texture2D = bark_pbr["albedo"] if (bark_pbr["albedo"] is Texture2D) else _get_or_build_willow_bark_texture()
	var bark_nor: Texture2D = bark_pbr["normal"] if (bark_pbr["normal"] is Texture2D) else null
	var bark_rgh: Texture2D = bark_pbr["roughness"] if (bark_pbr["roughness"] is Texture2D) else null
	var snow_set := AssetCatalog.discover_pbr_set("res://assets/textures/pbr/snow")
	# Lift Poly Haven bark gently so blue-hour shadows never crush to black
	var bark_tint := Color(1.18, 1.15, 1.12, 1.0) if (bark_pbr["albedo"] is Texture2D) else Color(0.95, 0.93, 0.90, 1.0)

	var sh := _load_shader_safe(SHADER_SNOW_ACCUM)
	var mat: Material
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		var unames := AssetCatalog.get_shader_uniform_names(sh)
		AssetCatalog.set_shader_param_safe(sm, unames, "albedo_texture", bark_tex)
		AssetCatalog.set_shader_param_safe(sm, unames, "albedo_color", bark_tint)
		AssetCatalog.set_shader_param_safe(sm, unames, "roughness_val", 0.92)
		AssetCatalog.set_shader_param_safe(sm, unames, "uv_scale", Vector2(2.5, 5.0))
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_amount", 0.72)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_threshold", 0.48)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_softness", 0.44)
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_color", Vector3(0.92, 0.95, 0.99))
		AssetCatalog.set_shader_param_safe(sm, unames, "snow_shadow_tint", Vector3(0.75, 0.84, 0.94))
		AssetCatalog.set_shader_param_safe(sm, unames, "glint_strength", 0.12)
		AssetCatalog.set_shader_param_safe(sm, unames, "noise_scale", 1.35)
		AssetCatalog.set_shader_param_safe(sm, unames, "noise_strength", 0.34)
		AssetCatalog.set_shader_param_safe(sm, unames, "micro_bump_strength", 0.14)
		if bark_nor != null:
			AssetCatalog.set_shader_param_safe(sm, unames, "normal_texture", bark_nor)
			AssetCatalog.set_shader_param_safe(sm, unames, "normal_scale", 1.05)
		if bark_rgh != null:
			AssetCatalog.set_shader_param_safe(sm, unames, "roughness_texture", bark_rgh)
		if snow_set["normal"] is Texture2D:
			AssetCatalog.set_shader_param_safe(sm, unames, "snow_normal_texture", snow_set["normal"])
		mat = sm
	else:
		var pbr := StandardMaterial3D.new()
		pbr.albedo_texture = bark_tex
		if bark_nor != null:
			pbr.normal_enabled = true
			pbr.normal_texture = bark_nor
		if bark_rgh != null:
			pbr.roughness_texture = bark_rgh
		pbr.albedo_color = bark_tint
		pbr.roughness = 0.92
		pbr.uv1_scale = Vector3(2.5, 5.0, 1.0)
		mat = pbr

	_mat_cache["lakeside_willow_bark"] = mat
	return mat


static func _get_or_build_willow_bark_texture() -> ImageTexture:
	if _willow_bark_tex != null:
		return _willow_bark_tex

	# Seamless tileable weathered winter willow bark texture (256x256 RGB)
	# Vertical fissured frost-grey-brown ridges (~0.34..0.44) with subtle rime dust in cracks
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for py in range(h):
		var v := float(py) / float(h) * TAU
		for px in range(w):
			var u := float(px) / float(w) * TAU
			var warp := sin(v * 2.0 + sin(u * 3.0) * 0.8) * 0.45 + cos(v * 5.0 - u * 2.0) * 0.22
			var ridge1 := 0.5 + 0.5 * sin(u * 11.0 + warp * 2.4)
			var ridge2 := 0.5 + 0.5 * sin(u * 23.0 - warp * 1.9 + sin(v * 4.0) * 0.6)
			var grain := 0.5 + 0.5 * sin(u * 37.0 + v * 9.0) * cos(v * 13.0 - u * 7.0)
			var bark_h := clampf(ridge1 * 0.52 + ridge2 * 0.32 + grain * 0.16, 0.0, 1.0)
			# Deep weathered fissure vs warm frost-grey-brown ridge
			var dark_fissure := Color(0.24, 0.22, 0.20)
			var mid_bark := Color(0.39, 0.35, 0.31)
			var frost_ridge := Color(0.56, 0.55, 0.54)
			var col := dark_fissure.lerp(mid_bark, smoothstep(0.18, 0.62, bark_h))
			col = col.lerp(frost_ridge, smoothstep(0.68, 0.96, bark_h) * 0.65)
			img.set_pixel(px, py, col)

	img.generate_mipmaps()
	_willow_bark_tex = ImageTexture.create_from_image(img)
	return _willow_bark_tex


static func mat_courtyard_wall() -> Material:
	return make_snow_material("lakeside_courtyard_wall", Color(0.56, 0.56, 0.55), 0.84, 0.72, 0.58, 0.20, 0.45, 0.12, 0.14)


static func mat_willow_strands() -> Material:
	if _mat_cache.has("lakeside_willow_strands"):
		var cached: Variant = _mat_cache["lakeside_willow_strands"]
		if cached is Material:
			return cached

	var tex := _get_or_build_willow_veil_texture()
	var sh := _load_shader_safe(SHADER_WILLOW_WIND)
	var mat: Material
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("albedo_texture", tex)
		sm.set_shader_parameter("albedo_color", Color(0.56, 0.54, 0.50, 1.0))
		sm.set_shader_parameter("frost_color", Vector3(0.92, 0.95, 1.0))
		sm.set_shader_parameter("frost_amount", 0.76)
		sm.set_shader_parameter("tip_frost_boost", 0.36)
		sm.set_shader_parameter("wind_strength", 0.16)
		sm.set_shader_parameter("wind_speed", 1.05)
		sm.set_shader_parameter("wind_direction", Vector2(0.82, 0.57))
		sm.set_shader_parameter("sway_uv_power", 1.45)
		sm.set_shader_parameter("use_vertex_color_mask", false)
		sm.set_shader_parameter("roughness_val", 0.82)
		sm.set_shader_parameter("alpha_scissor_threshold", 0.20)
		sm.set_shader_parameter("backlight_strength", 0.30)
		mat = sm
	else:
		var pbr := StandardMaterial3D.new()
		pbr.albedo_texture = tex
		pbr.albedo_color = Color(0.82, 0.86, 0.90, 1.0)
		pbr.roughness = 0.82
		pbr.cull_mode = BaseMaterial3D.CULL_DISABLED
		pbr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		pbr.alpha_scissor_threshold = 0.20
		mat = pbr

	_mat_cache["lakeside_willow_strands"] = mat
	return mat


static func _get_or_build_willow_veil_texture() -> ImageTexture:
	if _willow_veil_tex != null:
		return _willow_veil_tex

	# Airy, see-through winter weeping willow whip twigs (512x512 RGBA, ~85% open sky!)
	# Widely spaced individual drooping filaments (no solid cone buildup at top!)
	var w := 512
	var h := 512
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260207

	var strand_count := 6
	for s in range(strand_count):
		# Evenly separated across top edge with wide sky gaps (no merged triangle/umbrella top)
		var base_x := lerpf(58.0, float(w - 58), float(s) / float(strand_count - 1)) + rng.randf_range(-18.0, 18.0)
		var start_y := rng.randf_range(0.0, 24.0)
		var max_y := rng.randf_range(float(h) * 0.48, float(h) * 0.98)
		var sway_amp := rng.randf_range(-20.0, 20.0)
		var drift_end := rng.randf_range(-26.0, 26.0)
		var base_thick := rng.randf_range(2.2, 2.9)

		var steps := int(max_y - start_y)
		for k in range(steps):
			var tk := float(k) / float(maxi(1, steps))
			var yi := start_y + float(k)
			var cx := base_x + drift_end * (tk * tk) + sin(tk * PI * 1.35 + float(s) * 1.7) * sway_amp * tk
			# Slender crisp winter twig (~2.4px -> 1.55px so mipmaps keep airy filaments clean without thickening)
			var thick := maxf(1.55, base_thick * (1.0 - tk * 0.38))
			var frost_mix := clampf(0.42 + tk * 0.42 + sin(yi * 0.09 + float(s)) * 0.14, 0.0, 1.0)
			var col := Color(0.42, 0.38, 0.34, 1.0).lerp(Color(0.92, 0.95, 1.0, 1.0), frost_mix)
			_paint_disc(img, w, h, cx, yi, thick, col)

			# Sparse delicate frosted winter twig spurs
			if k > 38 and k % 54 == (s * 13) % 54:
				var dir := -1.0 if ((k + s) % 2 == 0) else 1.0
				var sub_len := rng.randf_range(18.0, 44.0) * (1.0 - tk * 0.25)
				for m in range(int(sub_len)):
					var tm := float(m) / sub_len
					var sx := cx + dir * float(m) * 0.26 * (1.0 - tm * 0.40)
					var sy := yi + float(m) * 0.96
					var scol := Color(0.50, 0.48, 0.46, 1.0).lerp(Color(0.94, 0.97, 1.0, 1.0), 0.58 + tm * 0.32)
					_paint_disc(img, w, h, sx, sy, maxf(1.25, 1.75 * (1.0 - tm * 0.32)), scol)

	img.generate_mipmaps()
	_willow_veil_tex = ImageTexture.create_from_image(img)
	return _willow_veil_tex


static func _paint_disc(img: Image, w: int, h: int, cx: float, cy: float, r: float, col: Color) -> void:
	var x0 := maxi(0, int(floor(cx - r)))
	var x1 := mini(w - 1, int(ceil(cx + r)))
	var y0 := maxi(0, int(floor(cy - r)))
	var y1 := mini(h - 1, int(ceil(cy + r)))
	var r2 := r * r
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var dx := float(px) - cx
			var dy := float(py) - cy
			if dx * dx + dy * dy <= r2:
				img.set_pixel(px, py, col)


# -------------------------------------------------------------------------
# Helper Primitives
# -------------------------------------------------------------------------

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


static func _add_chamfered_box(
	parent: Node3D,
	pos: Vector3,
	sz: Vector3,
	mat: Material,
	node_name: String = "ChamferBox",
	bevel: float = 0.018,
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = _build_chamfered_box_mesh(sz, bevel)
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _build_chamfered_box_mesh(sz: Vector3, bevel: float) -> ArrayMesh:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var b := minf(bevel, minf(hx, minf(hy, hz)) * 0.45)
	var ix := hx - b
	var iy := hy - b
	var iz := hz - b

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u0 := Vector2(0.0, 0.0)
	var u1 := Vector2(1.0, 0.0)
	var u2 := Vector2(1.0, 1.0)
	var u3 := Vector2(0.0, 1.0)

	# 6 inset main faces (normals authored explicitly; no smooth generate_normals)
	_add_quad_oriented(st, Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector3(-ix, hy, iz), u0, u1, u2, u3, Vector3.UP)
	_add_quad_oriented(st, Vector3(-ix, -hy, -iz), Vector3(ix, -hy, -iz), Vector3(ix, -hy, iz), Vector3(-ix, -hy, iz), u0, u1, u2, u3, Vector3.DOWN)
	_add_quad_oriented(st, Vector3(-ix, -iy, hz), Vector3(ix, -iy, hz), Vector3(ix, iy, hz), Vector3(-ix, iy, hz), u0, u1, u2, u3, Vector3(0.0, 0.0, 1.0))
	_add_quad_oriented(st, Vector3(-ix, -iy, -hz), Vector3(ix, -iy, -hz), Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), u0, u1, u2, u3, Vector3(0.0, 0.0, -1.0))
	_add_quad_oriented(st, Vector3(hx, -iy, -iz), Vector3(hx, -iy, iz), Vector3(hx, iy, iz), Vector3(hx, iy, -iz), u0, u1, u2, u3, Vector3.RIGHT)
	_add_quad_oriented(st, Vector3(-hx, -iy, -iz), Vector3(-hx, -iy, iz), Vector3(-hx, iy, iz), Vector3(-hx, iy, -iz), u0, u1, u2, u3, Vector3.LEFT)

	# 12 edge chamfer quads
	_add_quad_oriented(st, Vector3(-ix, hy, iz), Vector3(ix, hy, iz), Vector3(ix, iy, hz), Vector3(-ix, iy, hz), u0, u1, u2, u3, Vector3(0.0, 1.0, 1.0))
	_add_quad_oriented(st, Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), u0, u1, u2, u3, Vector3(0.0, 1.0, -1.0))
	_add_quad_oriented(st, Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(ix, -iy, hz), Vector3(-ix, -iy, hz), u0, u1, u2, u3, Vector3(0.0, -1.0, 1.0))
	_add_quad_oriented(st, Vector3(-ix, -hy, -iz), Vector3(ix, -hy, -iz), Vector3(ix, -iy, -hz), Vector3(-ix, -iy, -hz), u0, u1, u2, u3, Vector3(0.0, -1.0, -1.0))
	_add_quad_oriented(st, Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector3(hx, iy, iz), Vector3(hx, iy, -iz), u0, u1, u2, u3, Vector3(1.0, 1.0, 0.0))
	_add_quad_oriented(st, Vector3(-ix, hy, -iz), Vector3(-ix, hy, iz), Vector3(-hx, iy, iz), Vector3(-hx, iy, -iz), u0, u1, u2, u3, Vector3(-1.0, 1.0, 0.0))
	_add_quad_oriented(st, Vector3(ix, -hy, -iz), Vector3(ix, -hy, iz), Vector3(hx, -iy, iz), Vector3(hx, -iy, -iz), u0, u1, u2, u3, Vector3(1.0, -1.0, 0.0))
	_add_quad_oriented(st, Vector3(-ix, -hy, -iz), Vector3(-ix, -hy, iz), Vector3(-hx, -iy, iz), Vector3(-hx, -iy, -iz), u0, u1, u2, u3, Vector3(-1.0, -1.0, 0.0))
	_add_quad_oriented(st, Vector3(ix, -iy, hz), Vector3(ix, iy, hz), Vector3(hx, iy, iz), Vector3(hx, -iy, iz), u0, u1, u2, u3, Vector3(1.0, 0.0, 1.0))
	_add_quad_oriented(st, Vector3(-ix, -iy, hz), Vector3(-ix, iy, hz), Vector3(-hx, iy, iz), Vector3(-hx, -iy, iz), u0, u1, u2, u3, Vector3(-1.0, 0.0, 1.0))
	_add_quad_oriented(st, Vector3(ix, -iy, -hz), Vector3(ix, iy, -hz), Vector3(hx, iy, -iz), Vector3(hx, -iy, -iz), u0, u1, u2, u3, Vector3(1.0, 0.0, -1.0))
	_add_quad_oriented(st, Vector3(-ix, -iy, -hz), Vector3(-ix, iy, -hz), Vector3(-hx, iy, -iz), Vector3(-hx, -iy, -iz), u0, u1, u2, u3, Vector3(-1.0, 0.0, -1.0))

	# 8 corner triangles
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz_s: float in [-1.0, 1.0]:
				var ca := Vector3(sx * hx, sy * iy, sz_s * iz)
				var cb := Vector3(sx * ix, sy * hy, sz_s * iz)
				var cc := Vector3(sx * ix, sy * iy, sz_s * hz)
				_add_tri_oriented(st, ca, cb, cc, u0, u1, u3, Vector3(sx, sy, sz_s).normalized())

	return st.commit()


static func _add_cyl(
	parent: Node3D,
	pos: Vector3,
	r_top: float,
	r_bot: float,
	h: float,
	mat: Material,
	segs: int = 12,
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


static func _add_sphere(
	parent: Node3D,
	pos: Vector3,
	radius: float,
	scale_vec: Vector3,
	mat: Material,
	node_name: String = "Sphere",
	segs: int = 14,
	rings: int = 8
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = segs
	sm.rings = rings
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_vec
	parent.add_child(mi)
	return mi


static func _add_tri_oriented(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	desired_normal: Vector3,
	c0: Color = Color.WHITE,
	c1: Color = Color.WHITE,
	c2: Color = Color.WHITE
) -> void:
	var n := (v2 - v0).cross(v1 - v0)
	if n.length_squared() < 1e-10:
		return
	var out_n := desired_normal.normalized()
	if n.dot(out_n) < 0.0:
		st.set_color(c0); st.set_normal(out_n); st.set_uv(uv0); st.add_vertex(v0)
		st.set_color(c2); st.set_normal(out_n); st.set_uv(uv2); st.add_vertex(v2)
		st.set_color(c1); st.set_normal(out_n); st.set_uv(uv1); st.add_vertex(v1)
	else:
		st.set_color(c0); st.set_normal(out_n); st.set_uv(uv0); st.add_vertex(v0)
		st.set_color(c1); st.set_normal(out_n); st.set_uv(uv1); st.add_vertex(v1)
		st.set_color(c2); st.set_normal(out_n); st.set_uv(uv2); st.add_vertex(v2)


static func _add_quad_oriented(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	desired_normal: Vector3,
	c0: Color = Color.WHITE,
	c1: Color = Color.WHITE,
	c2: Color = Color.WHITE,
	c3: Color = Color.WHITE
) -> void:
	_add_tri_oriented(st, p0, p1, p2, uv0, uv1, uv2, desired_normal, c0, c1, c2)
	_add_tri_oriented(st, p0, p2, p3, uv0, uv2, uv3, desired_normal, c0, c2, c3)


# -------------------------------------------------------------------------
# 1. Carved White Marble Balustrade Segment (汉白玉望柱栏板, local X in [-L/2, +L/2])
# -------------------------------------------------------------------------

static func build_balustrade_segment_into(
	parent: Node3D,
	length: float,
	with_start_post: bool,
	with_end_post: bool,
	with_start_lion: bool,
	with_end_lion: bool,
	lion_yaw: float,
	with_collider: bool,
	seed_val: int = 0,
	skip_glb_lion_posts: bool = false
) -> void:
	var marble := mat_marble()
	var relief := mat_marble_relief()
	var snow := mat_snow_thick()
	var hl := length * 0.5
	var inner_span := maxf(0.4, length - 0.26)

	# Base curb plinth (地栿, y = 0.0..0.16)
	_add_chamfered_box(parent, Vector3(0.0, 0.08, 0.0), Vector3(length, 0.16, 0.30), marble, "BasePlinth", 0.022)
	_add_chamfered_box(parent, Vector3(0.0, 0.17, 0.0), Vector3(inner_span, 0.04, 0.24), relief, "PlinthMolding", 0.012)

	# Lower solid carved relief panel (寻杖下栏板, y = 0.19..0.55)
	_add_chamfered_box(parent, Vector3(0.0, 0.37, 0.0), Vector3(inner_span, 0.36, 0.12), marble, "LowerPanelCore", 0.014)
	# Recessed decorative frame + raised central cloud-cartouche (海棠池) on both faces
	_add_chamfered_box(parent, Vector3(0.0, 0.37, 0.0), Vector3(inner_span - 0.18, 0.24, 0.145), relief, "ReliefBorder", 0.010)
	_add_chamfered_box(parent, Vector3(0.0, 0.37, 0.0), Vector3(inner_span - 0.30, 0.17, 0.165), marble, "ReliefCartouche", 0.012)
	_add_chamfered_box(parent, Vector3(0.0, 0.56, 0.0), Vector3(inner_span, 0.055, 0.18), marble, "MidWaistRail", 0.016)

	# Openwork gallery slot (华板, y = 0.585..0.82) with lean carved vase balusters (净瓶) & cloud scrolls (云拱)
	var baluster_count := maxi(1, int(round(inner_span / 0.95)))
	for i in range(baluster_count):
		var bx := lerpf(-inner_span * 0.30, inner_span * 0.30, 0.5 if baluster_count == 1 else float(i) / float(baluster_count - 1))
		_add_cyl(parent, Vector3(bx, 0.625, 0.0), 0.055, 0.075, 0.07, marble, 6, "VaseBase")
		_add_sphere(parent, Vector3(bx, 0.695, 0.0), 0.078, Vector3(1.0, 0.92, 0.78), marble, "VaseBelly", 8, 4)
		_add_cyl(parent, Vector3(bx, 0.77, 0.0), 0.075, 0.048, 0.08, marble, 6, "VaseLotusCap")
		_add_box(parent, Vector3(bx - 0.115, 0.765, 0.0), Vector3(0.125, 0.068, 0.095), relief, "CloudScrollL", Vector3(0.0, 0.0, -0.18))
		_add_box(parent, Vector3(bx + 0.115, 0.765, 0.0), Vector3(0.125, 0.068, 0.095), relief, "CloudScrollR", Vector3(0.0, 0.0, 0.18))

	# End cloud corner brackets meeting the posts
	for s: float in [-1.0, 1.0]:
		_add_box(parent, Vector3(s * (inner_span * 0.5 - 0.07), 0.74, 0.0), Vector3(0.14, 0.13, 0.11), relief, "CornerCloudBracket")

	# Top sculpted marble handrail (寻杖, y = 0.82..0.94)
	_add_chamfered_box(parent, Vector3(0.0, 0.875, 0.0), Vector3(inner_span + 0.04, 0.115, 0.22), marble, "TopHandrail", 0.026)
	# Pillowy sculpted snow cap perched atop handrail (lean 4x2 grid -> crisp curve, 4x fewer tris!)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7731 + seed_val * 131
	var cap_mi := MeshInstance3D.new()
	cap_mi.name = "HandrailSnowCap"
	cap_mi.mesh = _create_pillow_snow_cap(inner_span - 0.02, 0.21, 0.072, rng)
	cap_mi.material_override = snow
	cap_mi.position = Vector3(0.0, 0.93, 0.0)
	parent.add_child(cap_mi)

	# Carved marble end pillars (望柱) with Lotus Bud OR Hero Guardian Stone Lion finials
	var has_glb_lion := AssetCatalog.has_asset("stone_lion")
	if with_start_post:
		if not (with_start_lion and has_glb_lion and skip_glb_lion_posts):
			_build_balustrade_post(parent, Vector3(-hl, 0.0, 0.0), with_start_lion, lion_yaw, marble, relief, snow, "StartPost")
	if with_end_post:
		if not (with_end_lion and has_glb_lion and skip_glb_lion_posts):
			_build_balustrade_post(parent, Vector3(hl, 0.0, 0.0), with_end_lion, lion_yaw, marble, relief, snow, "EndPost")

	if with_collider:
		var body := StaticBody3D.new()
		body.name = "BalustradeCollider"
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(length + 0.18, 1.15, 0.34)
		col.shape = box
		col.position = Vector3(0.0, 0.575, 0.0)
		body.add_child(col)
		parent.add_child(body)


static func _create_pillow_snow_cap(length: float, width: float, height: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg_x := 4
	var seg_z := 2
	var phase := rng.randf_range(0.0, TAU)
	var grid: Array = []

	for iz in range(seg_z + 1):
		var tz := float(iz) / float(seg_z)
		var z := lerpf(-width * 0.5, width * 0.5, tz)
		var profile_z := sin(tz * PI)
		var row: Array = []
		for ix in range(seg_x + 1):
			var tx := float(ix) / float(seg_x)
			var x := lerpf(-length * 0.5, length * 0.5, tx)
			var profile_x := pow(sin(tx * PI), 0.35)
			var wave := 0.82 + 0.18 * sin(tx * TAU * 1.5 + phase)
			var y := height * profile_z * profile_x * wave
			row.append(Vector3(x, y, z))
		grid.append(row)

	for iz in range(seg_z):
		for ix in range(seg_x):
			var p0: Vector3 = grid[iz][ix]
			var p1: Vector3 = grid[iz][ix + 1]
			var p2: Vector3 = grid[iz + 1][ix + 1]
			var p3: Vector3 = grid[iz + 1][ix]
			var n := (p2 - p0).cross(p1 - p0).normalized()
			if n.y < 0.0:
				n = -n
			_add_quad_oriented(st, p0, p1, p2, p3, Vector2(float(ix) / seg_x, float(iz) / seg_z), Vector2(float(ix + 1) / seg_x, float(iz) / seg_z), Vector2(float(ix + 1) / seg_x, float(iz + 1) / seg_z), Vector2(float(ix) / seg_x, float(iz + 1) / seg_z), n)

	st.generate_normals()
	return st.commit()


static func _build_balustrade_post(
	parent: Node3D,
	pos: Vector3,
	use_lion: bool,
	lion_yaw: float,
	marble: Material,
	relief: Material,
	snow: Material,
	post_name: String
) -> void:
	# Standalone balustrade_segment.tscn: if full-pillar Tripo stone_lion.glb exists, mount it grounded at y=0!
	if use_lion and AssetCatalog.has_asset("stone_lion"):
		var lion_pillar := AssetCatalog.instantiate_normalized("stone_lion", 1.78, {
			"node_name": post_name,
			"pbr_preset": "marble",
			"fallback_color": Color(0.84, 0.82, 0.78),
			"albedo_tint": Color(1.24, 1.22, 1.18),
			"snow_amount": 0.76,
			"snow_threshold": 0.56,
			"snow_softness": 0.22,
			"yaw_offset": lion_yaw - PI * 0.5,
			"cast_shadow": true,
		})
		if lion_pillar != null:
			lion_pillar.position = pos
			parent.add_child(lion_pillar)
			return

	var post := Node3D.new()
	post.name = post_name
	post.position = pos
	parent.add_child(post)

	# Carved stepped lotus pedestal foot (y = 0.0..0.14)
	_add_chamfered_box(post, Vector3(0.0, 0.05, 0.0), Vector3(0.34, 0.10, 0.34), marble, "PostFootLower", 0.018)
	_add_chamfered_box(post, Vector3(0.0, 0.12, 0.0), Vector3(0.30, 0.06, 0.30), relief, "PostFootMolding", 0.012)

	# Square carved marble pillar shaft (望柱身, y = 0.15..1.04) with relief borders on all 4 sides
	_add_chamfered_box(post, Vector3(0.0, 0.595, 0.0), Vector3(0.25, 0.89, 0.25), marble, "PostShaft", 0.020)
	_add_box(post, Vector3(0.0, 0.595, 0.0), Vector3(0.27, 0.68, 0.16), relief, "ShaftReliefX")
	_add_box(post, Vector3(0.0, 0.595, 0.0), Vector3(0.16, 0.68, 0.27), relief, "ShaftReliefZ")

	# Ornate double-lotus square capital (仰覆莲柱头, y = 1.04..1.20)
	_add_box(post, Vector3(0.0, 1.07, 0.0), Vector3(0.31, 0.065, 0.31), relief, "CapitalLowerPetal")
	_add_chamfered_box(post, Vector3(0.0, 1.13, 0.0), Vector3(0.34, 0.065, 0.34), marble, "CapitalMidLotus", 0.014)
	_add_chamfered_box(post, Vector3(0.0, 1.185, 0.0), Vector3(0.30, 0.05, 0.30), marble, "CapitalTopAbacus", 0.012)

	if use_lion:
		_build_hero_stone_lion_finial(post, Vector3(0.0, 1.21, 0.0), lion_yaw, marble, relief, snow)
	else:
		# Classic Summer Palace carved lotus-bud / pomegranate finial (lean tessellation, crisp silhouette!)
		_add_cyl(post, Vector3(0.0, 1.255, 0.0), 0.115, 0.135, 0.09, relief, 8, "LotusPetalRing")
		_add_sphere(post, Vector3(0.0, 1.335, 0.0), 0.115, Vector3(1.0, 1.12, 1.0), marble, "LotusBudBody", 8, 5)
		_add_sphere(post, Vector3(0.0, 1.445, 0.0), 0.042, Vector3(1.0, 1.35, 1.0), marble, "LotusTipPearl", 6, 3)
		_add_sphere(post, Vector3(0.0, 1.395, 0.0), 0.105, Vector3(1.04, 0.45, 1.04), snow, "LotusSnowCap", 8, 4)


# -------------------------------------------------------------------------
# 2. Hero Carved Guardian Stone Lion Finial (石狮望柱 — GLB auto-load + rich procedural fallback)
# -------------------------------------------------------------------------

static func _build_hero_stone_lion_finial(
	parent: Node3D,
	base_pos: Vector3,
	facing_yaw: float,
	marble: Material,
	relief: Material,
	snow: Material
) -> void:
	var holder := Node3D.new()
	holder.name = "HeroStoneLion"
	holder.position = base_pos
	holder.rotation.y = facing_yaw
	parent.add_child(holder)

	# Automatic seamless upgrade if a Tripo-generated GLB exists in assets/models/props/stone_lion.glb
	if ResourceLoader.exists(MODEL_STONE_LION):
		var glb_res := load(MODEL_STONE_LION)
		if glb_res is PackedScene:
			var inst := (glb_res as PackedScene).instantiate()
			if inst is Node3D:
				(inst as Node3D).scale = Vector3(0.42, 0.42, 0.42)
				(inst as Node3D).position = Vector3(0.0, 0.0, 0.0)
				holder.add_child(inst)
				return

	# Procedural high-craft seated Qing guardian stone lion (matching prop_stone_lion_whitebg.jpeg & 02.jpeg)
	# Facing +Z in local holder space
	# 1. Carved square pedestal plinth molding
	_add_box(holder, Vector3(0.0, 0.025, 0.0), Vector3(0.28, 0.05, 0.28), relief, "LionPedestalPad")

	# 2. Seated muscular haunches & torso (angled proud posture)
	_add_sphere(holder, Vector3(0.0, 0.155, -0.045), 0.115, Vector3(1.02, 1.15, 1.12), marble, "LionHaunches", 14, 10)
	_add_sphere(holder, Vector3(0.0, 0.245, 0.015), 0.118, Vector3(1.06, 1.08, 1.02), marble, "LionChest", 14, 10)

	# Hind folded thighs & paws
	for sx: float in [-1.0, 1.0]:
		_add_sphere(holder, Vector3(sx * 0.095, 0.125, -0.055), 0.068, Vector3(0.78, 1.10, 1.18), marble, "HindThigh", 10, 8)
		_add_sphere(holder, Vector3(sx * 0.095, 0.068, 0.005), 0.045, Vector3(0.95, 0.65, 1.25), marble, "HindPaw", 10, 6)

	# Front planted forelegs & sculpted paws (right paw resting on carved brocade ball 绣球!)
	# Left foreleg planted on pedestal
	_add_cyl(holder, Vector3(-0.075, 0.145, 0.075), 0.042, 0.036, 0.17, marble, 10, "LeftForeleg", Vector3(0.14, 0.0, 0.06))
	_add_sphere(holder, Vector3(-0.082, 0.068, 0.095), 0.044, Vector3(1.0, 0.68, 1.22), marble, "LeftForepaw", 10, 6)

	# Right foreleg lifted slightly onto carved brocade ball (绣球)
	_add_sphere(holder, Vector3(0.065, 0.092, 0.095), 0.050, Vector3(1.0, 1.0, 1.0), relief, "BrocadeBall", 12, 8)
	_add_cyl(holder, Vector3(0.072, 0.185, 0.070), 0.043, 0.037, 0.14, marble, 10, "RightForeleg", Vector3(0.24, 0.0, -0.08))
	_add_sphere(holder, Vector3(0.068, 0.135, 0.095), 0.040, Vector3(1.0, 0.62, 1.18), marble, "RightForepaw", 10, 6)

	# Ornate carved neck collar & hanging chest bell (颈铃)
	_add_cyl(holder, Vector3(0.0, 0.285, 0.035), 0.105, 0.118, 0.045, relief, 14, "NeckCollar", Vector3(0.32, 0.0, 0.0))
	_add_sphere(holder, Vector3(0.0, 0.248, 0.122), 0.032, Vector3(1.0, 1.08, 0.92), relief, "ChestBell", 10, 8)

	# 3. Expressive Sculpted Lion Head (head, broad snout, roaring jaw, deep brow, ears)
	var head_c := Vector3(0.0, 0.365, 0.042)
	_add_sphere(holder, head_c, 0.102, Vector3(1.06, 0.98, 1.04), marble, "LionCranium", 14, 10)
	# Broad sculpted muzzle / upper snout & lower roaring jaw
	_add_sphere(holder, head_c + Vector3(0.0, -0.015, 0.088), 0.056, Vector3(1.22, 0.72, 0.85), marble, "LionSnoutUpper", 12, 8)
	_add_sphere(holder, head_c + Vector3(0.0, -0.058, 0.076), 0.044, Vector3(1.12, 0.56, 0.82), marble, "LionLowerJaw", 10, 6)
	# Deep carved mouth cavity accent
	_add_box(holder, head_c + Vector3(0.0, -0.036, 0.092), Vector3(0.072, 0.022, 0.045), relief, "MouthCavity")
	# Pronounced royal brow ridge & eyes
	for sx: float in [-1.0, 1.0]:
		_add_sphere(holder, head_c + Vector3(sx * 0.046, 0.032, 0.076), 0.028, Vector3(1.15, 0.75, 0.85), marble, "BrowRidge", 8, 6)
		_add_sphere(holder, head_c + Vector3(sx * 0.044, 0.015, 0.086), 0.016, Vector3(1.0, 0.9, 0.9), relief, "LionEye", 8, 6)
		# Rounded stone ears
		_add_sphere(holder, head_c + Vector3(sx * 0.082, 0.078, 0.018), 0.028, Vector3(0.85, 1.05, 0.72), marble, "LionEar", 8, 6)

	# 4. Sculpted Spiral Mane Curls (螺髻) crowning and cascading behind head
	for i in range(9):
		var a := lerpf(-2.1, 2.1, float(i) / 8.0)
		var mx := sin(a) * 0.105
		var mz := -cos(a) * 0.095 + 0.035
		_add_sphere(holder, Vector3(mx, 0.355 + cos(a * 0.7) * 0.035, mz), 0.038, Vector3(1.0, 1.0, 1.0), relief, "ManeCurlUpper", 8, 6)
	for i in range(7):
		var a := lerpf(-1.7, 1.7, float(i) / 6.0)
		var mx := sin(a) * 0.112
		var mz := -cos(a) * 0.102 + 0.020
		_add_sphere(holder, Vector3(mx, 0.285, mz), 0.040, Vector3(1.0, 1.0, 1.0), marble, "ManeCurlLower", 8, 6)

	# 5. Sweeping Curled Tail climbing the back
	_add_sphere(holder, Vector3(0.0, 0.175, -0.145), 0.042, Vector3(0.85, 1.35, 0.85), relief, "TailMid", 8, 6)
	_add_sphere(holder, Vector3(0.0, 0.245, -0.132), 0.036, Vector3(1.05, 1.05, 0.90), marble, "TailTipCurl", 8, 6)

	# 6. Pillowy white snow cap perched atop the lion's crown & haunches (matching 02.jpeg!)
	_add_sphere(holder, head_c + Vector3(0.0, 0.072, 0.008), 0.098, Vector3(1.08, 0.44, 1.05), snow, "LionCrownSnow", 12, 6)
	_add_sphere(holder, Vector3(0.0, 0.235, -0.075), 0.088, Vector3(1.02, 0.42, 0.95), snow, "LionBackSnow", 10, 6)


# -------------------------------------------------------------------------
# 3. Granite Stone Embankment Retaining Wall (驳岸石墙, y = 0.0 down to y = -1.38)
# -------------------------------------------------------------------------

static func build_granite_embankment_strip(
	parent: Node3D,
	start_xz: Vector2,
	end_xz: Vector2,
	outward_normal_xz: Vector2,
	top_y: float = 0.0,
	bottom_y: float = -1.38,
	strip_name: String = "EmbankmentWall"
) -> void:
	var holder := Node3D.new()
	holder.name = strip_name
	parent.add_child(holder)

	var dir := end_xz - start_xz
	var length := dir.length()
	if length < 0.05:
		return
	var mid := (start_xz + end_xz) * 0.5
	var wall_h := top_y - bottom_y
	var yaw := atan2(-dir.y, dir.x) # aligns local +X with dir

	holder.position = Vector3(mid.x, 0.0, mid.y)
	holder.rotation.y = yaw

	# Determine which local Z sign corresponds to outward_normal_xz
	var local_z_world := Vector2(sin(yaw), cos(yaw))
	var out_sign := 1.0 if local_z_world.dot(outward_normal_xz) >= 0.0 else -1.0

	var granite := mat_granite_wall()
	var mortar := mat_granite_mortar()

	# Solid recessed dark mortar core
	_add_box(holder, Vector3(0.0, (top_y + bottom_y) * 0.5, -out_sign * 0.24), Vector3(length + 0.16, wall_h, 0.48), mortar, "EmbankmentCore")

	# 4 Staggered horizontal courses of dressed Qing granite ashlar blocks + proud overhanging coping stone
	var courses := 4
	var course_h := (wall_h - 0.16) / float(courses)
	var block_w := 1.45
	var n_blocks := maxi(1, int(ceil(length / block_w)))
	var actual_w := length / float(n_blocks)

	# Batched ashlar stone face mesh for optimal draw-call performance
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in range(courses):
		var cy0 := top_y - 0.16 - float(c + 1) * course_h + 0.012
		var cy1 := top_y - 0.16 - float(c) * course_h - 0.012
		var stagger := (actual_w * 0.5) if (c % 2 == 1) else 0.0
		var face_z := out_sign * (0.015 + float(c) * 0.012) # slight masonry batter widening toward ice
		var back_z := -out_sign * 0.14
		for b in range(n_blocks + 1):
			var bx0 := maxf(-length * 0.5, -length * 0.5 - stagger + float(b) * actual_w + 0.012)
			var bx1 := minf(length * 0.5, -length * 0.5 - stagger + float(b + 1) * actual_w - 0.012)
			if bx1 - bx0 < 0.08:
				continue
			# Subtle block projection variance for authentic stone courses
			var jut := out_sign * (0.018 * sin(float(b * 7 + c * 13)))
			var fz := face_z + jut
			# Front face
			_add_quad_oriented(
				st,
				Vector3(bx0, cy1, fz), Vector3(bx1, cy1, fz),
				Vector3(bx1, cy0, fz), Vector3(bx0, cy0, fz),
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0),
				Vector3(0.0, 0.0, out_sign)
			)
			# Top bevel ledge
			_add_quad_oriented(
				st,
				Vector3(bx0, cy1, back_z), Vector3(bx1, cy1, back_z),
				Vector3(bx1, cy1, fz), Vector3(bx0, cy1, fz),
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0),
				Vector3.UP
			)

	st.generate_normals()
	var wall_mi := MeshInstance3D.new()
	wall_mi.name = "AshlarGraniteCourses"
	wall_mi.mesh = st.commit()
	wall_mi.material_override = granite
	holder.add_child(wall_mi)

	# Heavy dressed granite overhanging coping stone cap (压顶石, y = -0.16..0.0)
	_add_box(holder, Vector3(0.0, top_y - 0.08, -out_sign * 0.12), Vector3(length + 0.24, 0.16, 0.56), granite, "GraniteCopingCap")


# -------------------------------------------------------------------------
# 4. Sculpted Snow-Dusted Taihu Garden Rocks (太湖石)
# -------------------------------------------------------------------------

static func build_taihu_rock_cluster(
	parent: Node3D,
	world_pos: Vector3,
	base_scale: Vector3,
	seed_val: int,
	rock_name: String = "TaihuRock",
	add_collider: bool = true
) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55103 + seed_val * 271

	var rock_node := Node3D.new()
	rock_node.name = rock_name
	rock_node.position = world_pos
	rock_node.rotation.y = rng.randf_range(0.0, TAU)
	parent.add_child(rock_node)

	# Compose 3-4 fused craggy displaced stone lobes with characteristic Taihu hollows & ledges
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lobes := [
		[Vector3(0.0, 0.45, 0.0), Vector3(0.62, 0.58, 0.50)],
		[Vector3(0.36, 0.24, 0.14), Vector3(0.45, 0.34, 0.38)],
		[Vector3(-0.34, 0.32, -0.12), Vector3(0.42, 0.46, 0.36)],
		[Vector3(0.08, 0.82, -0.06), Vector3(0.38, 0.40, 0.32)],
	]

	for lobe_idx in range(lobes.size()):
		var l_center: Vector3 = lobes[lobe_idx][0]
		var l_rad: Vector3 = lobes[lobe_idx][1]
		_append_displaced_rock_lobe(st, l_center, l_rad, base_scale, rng, lobe_idx)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "TaihuMesh"
	mi.mesh = st.commit()
	mi.material_override = mat_taihu_rock()
	rock_node.add_child(mi)

	# Soft snowy mound seamlessly sunk into ground (zero sharp circular pancake rim!)
	_add_sphere(rock_node, Vector3(0.0, -0.14, 0.0), 0.92, Vector3(base_scale.x * 1.18, 0.26, base_scale.z * 1.18), mat_snow_thick(), "BaseSnowCollar", 14, 8)

	if add_collider:
		var body := StaticBody3D.new()
		body.name = "TaihuCollider"
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = maxf(base_scale.x, base_scale.z) * 0.62
		col.shape = sph
		col.position = Vector3(0.0, base_scale.y * 0.42, 0.0)
		body.add_child(col)
		rock_node.add_child(body)

	return rock_node


static func _append_displaced_rock_lobe(
	st: SurfaceTool,
	center: Vector3,
	rad: Vector3,
	sc: Vector3,
	rng: RandomNumberGenerator,
	lobe_idx: int
) -> void:
	var rings := 18
	var segs := 24
	var p1 := rng.randf_range(0.0, TAU)
	var p2 := rng.randf_range(0.0, TAU)
	var p3 := rng.randf_range(0.0, TAU)

	var grid: Array = []
	for r in range(rings + 1):
		var v := float(r) / float(rings)
		var phi := v * PI # 0 = top pole, PI = bottom pole
		var row: Array = []
		for s in range(segs + 1):
			var u := float(s) / float(segs)
			var theta := u * TAU
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			# Sharp stratified limestone crags & Taihu weathered hollows
			var crag := (
				0.22 * sin(dir.x * 4.2 + p1) * cos(dir.y * 5.1 + p2)
				+ 0.15 * sin(dir.z * 6.4 + dir.y * 4.2 + p3)
				+ 0.09 * cos(dir.x * 10.2 - dir.z * 9.4 + float(lobe_idx))
				+ 0.05 * sin(dir.y * 14.0 + dir.x * 6.0)
			)
			# Carve characteristic Taihu hollowed waist pockets
			var hollow := -0.24 * exp(-pow((dir.y - 0.05) * 3.4, 2.0)) * maxf(0.0, cos(theta * 2.0 + p1))
			var disp := clampf(1.0 + crag + hollow, 0.50, 1.42)
			var pt := (center + Vector3(dir.x * rad.x, dir.y * rad.y, dir.z * rad.z) * disp) * sc
			pt.y = maxf(-0.10, pt.y) # seat cleanly into snow ground
			row.append(pt)
		grid.append(row)

	for r in range(rings):
		for s in range(segs):
			var p0: Vector3 = grid[r][s]
			var p1v: Vector3 = grid[r][s + 1]
			var p2v: Vector3 = grid[r + 1][s + 1]
			var p3v: Vector3 = grid[r + 1][s]
			var out_n := ((p0 + p1v + p2v + p3v) * 0.25 - center * sc).normalized()
			if out_n.length_squared() < 0.01:
				out_n = Vector3.UP
			_add_quad_oriented(
				st, p0, p1v, p2v, p3v,
				Vector2(float(s) / segs, float(r) / rings),
				Vector2(float(s + 1) / segs, float(r) / rings),
				Vector2(float(s + 1) / segs, float(r + 1) / rings),
				Vector2(float(s) / segs, float(r + 1) / rings),
				out_n
			)


# -------------------------------------------------------------------------
# 5. Hero Gnarled Snow-Topped Weeping Willow Tree (垂柳)
# -------------------------------------------------------------------------

static func build_weeping_willow(
	parent: Node3D,
	world_pos: Vector3,
	lean_dir_xz: Vector2,
	tree_scale: float,
	seed_val: int,
	tree_name: String = "HeroWeepingWillow",
	with_strands: bool = true
) -> Node3D:
	var ldir := lean_dir_xz.normalized()
	var sc := tree_scale

	# Hot-swap to Blender weeping_willow.glb when present (applying bark_willow_02 + snow to wood, willow_wind to WillowVeil)
	if AssetCatalog.has_asset("weeping_willow"):
		var glb_tree := AssetCatalog.instantiate_normalized("weeping_willow", 7.0 * sc, {
			"node_name": tree_name,
			"ground_only_no_xz_shift": true,
			"pbr_preset": "bark",
			"fallback_color": Color(0.95, 0.93, 0.90),
			"albedo_tint": Color(1.18, 1.15, 1.12),
			"uv_scale": Vector2(2.5, 5.0),
			"snow_amount": 0.72,
			"snow_threshold": 0.48,
			"snow_softness": 0.44,
			"noise_scale": 1.35,
			"glint_strength": 0.12,
			"normal_scale": 1.05,
			"roughness_val": 0.92,
			"willow_veil_shader": true,
			"cast_shadow": true,
		})
		if glb_tree != null:
			glb_tree.position = world_pos
			glb_tree.rotation.y = atan2(-ldir.y, ldir.x)
			parent.add_child(glb_tree)
			_add_sphere(glb_tree, Vector3(0.0, -0.25 * sc, 0.0), 1.25 * sc, Vector3(1.18, 0.32, 1.18), mat_snow_thick(), "WillowBaseSnow", 14, 6)
			var g_body := StaticBody3D.new()
			g_body.name = "WillowTrunkCollider"
			var g_col := CollisionShape3D.new()
			var g_cyl := CylinderShape3D.new()
			g_cyl.radius = 0.45 * sc
			g_cyl.height = 2.6 * sc
			g_col.shape = g_cyl
			g_col.position = Vector3(0.18 * sc, 1.3 * sc, 0.0)
			g_body.add_child(g_col)
			glb_tree.add_child(g_body)
			return glb_tree

	var rng := RandomNumberGenerator.new()
	rng.seed = 81307 + seed_val * 541

	var tree := Node3D.new()
	tree.name = tree_name
	tree.position = world_pos
	# Orient local +X along lean_dir_xz so the trunk leans gracefully out over the frozen lake!
	tree.rotation.y = atan2(-ldir.y, ldir.x)
	parent.add_child(tree)

	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_strands := SurfaceTool.new()
	st_strands.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Gnarled Leaning Main Trunk (starts vertical enough to clear the balustrade 1.0m away at y=0..1.15,
	#    then leans gracefully out +X over the frozen lake!)
	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.15, 0.0) * sc,
		Vector3(0.10, 0.65, 0.04) * sc,
		Vector3(0.32, 1.45, -0.06) * sc,
		Vector3(0.85, 2.35, -0.02) * sc,
		Vector3(1.55, 3.25, 0.08) * sc,
		Vector3(2.35, 4.10, 0.14) * sc,
		Vector3(3.15, 4.85, 0.06) * sc,
	]
	var trunk_rads: Array[float] = [0.46 * sc, 0.37 * sc, 0.32 * sc, 0.28 * sc, 0.23 * sc, 0.18 * sc, 0.13 * sc]
	_append_curved_branch_tube(st_wood, trunk_pts, trunk_rads, 11, rng, 0.11)

	# Flared gripping root buttresses at snowy bank base
	for r_idx in range(4):
		var a := float(r_idx) * PI * 0.5 + 0.35
		var rpts: Array[Vector3] = [
			Vector3(cos(a) * 0.12, 0.62, sin(a) * 0.12) * sc,
			Vector3(cos(a) * 0.45, 0.18, sin(a) * 0.45) * sc,
			Vector3(cos(a) * 0.78, -0.10, sin(a) * 0.78) * sc,
		]
		var rrads: Array[float] = [0.18 * sc, 0.13 * sc, 0.06 * sc]
		_append_curved_branch_tube(st_wood, rpts, rrads, 7, rng, 0.06)

	# 2. Six Smooth Sweeping Primary Boughs reaching organically over the lake & sky (airy winter silhouette!)
	var bough_specs := [
		# [start_pt_idx, dir_vec, reach, rise, base_r, strand_density]
		[3, Vector3(1.0, 0.34, -0.58), 5.2, 1.45, 0.17, 7],  # Low-mid lake-sweeping bough (-Z)
		[4, Vector3(1.0, 0.48, 0.56), 4.9, 1.85, 0.16, 7],   # Low-mid lake-sweeping bough (+Z)
		[5, Vector3(0.95, 0.58, -0.10), 5.8, 2.40, 0.15, 8], # Longest hero lakeside reaching bough!
		[5, Vector3(-0.30, 0.84, -0.78), 3.8, 2.55, 0.13, 5],# High back-balancing canopy bough
		[6, Vector3(0.45, 0.88, 0.42), 4.1, 2.65, 0.12, 6],  # Crown sweeping bough
		[4, Vector3(-0.58, 0.72, 0.46), 3.3, 2.15, 0.13, 5], # Shoreward counter-balance bough
	]

	for b_idx in range(bough_specs.size()):
		var spec: Array = bough_specs[b_idx]
		var anchor: Vector3 = trunk_pts[int(spec[0])]
		var bdir: Vector3 = (spec[1] as Vector3).normalized()
		var reach: float = float(spec[2]) * sc
		var rise: float = float(spec[3]) * sc
		var base_r: float = float(spec[4]) * sc
		var n_strands: int = int(spec[5])

		# Smooth 10-segment parabolic arch with natural weeping tip droop (no angular kinks!)
		var bpts: Array[Vector3] = []
		var brads: Array[float] = []
		var b_segs := 10
		for k in range(b_segs + 1):
			var t := float(k) / float(b_segs)
			var arch_y := rise * sin(t * PI * 0.78) + t * 0.35 * sc - pow(maxf(0.0, t - 0.65), 2.0) * 1.15 * sc
			var wobble := Vector3(0.0, sin(t * PI * 2.0 + float(b_idx)) * 0.08, cos(t * PI * 1.6 + float(b_idx)) * 0.20) * t * sc
			var pt := anchor + Vector3(bdir.x * reach * t, arch_y, bdir.z * reach * t) + wobble
			bpts.append(pt)
			brads.append(lerpf(base_r, 0.022 * sc, pow(t, 0.82)))
		_append_curved_branch_tube(st_wood, bpts, brads, 9, rng, 0.08)

		# Secondary forked limbs + fine bare tertiary winter twigs (calligraphy silhouette like 04.jpeg!)
		for sub in range(4):
			var s_idx := 3 + sub * 2
			var s_anchor: Vector3 = bpts[mini(s_idx, bpts.size() - 1)]
			var side_sign := -1.0 if ((sub + b_idx) % 2 == 0) else 1.0
			var side_vec := Vector3(-bdir.z * side_sign, 0.0, bdir.x * side_sign).normalized()
			var sub_dir := (bdir * 0.62 + side_vec * 0.78 + Vector3(0.0, 0.34, 0.0)).normalized()
			var sub_len := rng.randf_range(1.7, 2.9) * sc
			var spts: Array[Vector3] = []
			var srads: Array[float] = []
			for m in range(7):
				var tm := float(m) / 6.0
				var sy := sin(tm * PI * 0.80) * 0.85 * sc - pow(tm, 2.2) * 0.55 * sc
				spts.append(s_anchor + Vector3(sub_dir.x, 0.0, sub_dir.z) * (sub_len * tm) + Vector3(0.0, sy, 0.0))
				srads.append(lerpf(brads[mini(s_idx, brads.size() - 1)] * 0.68, 0.011 * sc, tm))
			_append_curved_branch_tube(st_wood, spts, srads, 6, rng, 0.05)

			# Fine bare arching tertiary winter twig sprouting off secondary limb
			var t_anchor: Vector3 = spts[3]
			var t_dir := (sub_dir * 0.55 - side_vec * 0.65 + Vector3(0.0, 0.42, 0.0)).normalized()
			var t_len := rng.randf_range(0.95, 1.55) * sc
			var tpts: Array[Vector3] = []
			var trads: Array[float] = []
			for q in range(5):
				var tq := float(q) / 4.0
				var ty := sin(tq * PI * 0.82) * 0.45 * sc - pow(tq, 2.0) * 0.42 * sc
				tpts.append(t_anchor + Vector3(t_dir.x, 0.0, t_dir.z) * (t_len * tq) + Vector3(0.0, ty, 0.0))
				trads.append(lerpf(srads[3] * 0.65, 0.006 * sc, tq))
			_append_curved_branch_tube(st_wood, tpts, trads, 5, rng, 0.03)

			if with_strands:
				# Sparse airy drooping willow whips anchored cleanly ON secondary limbs (varied lengths, zero float!)
				for st_i in range(2):
					var ts := lerpf(0.45, 0.95, float(st_i))
					var attach := _sample_polyline(spts, ts) + Vector3(rng.randf_range(-0.04, 0.04), -0.01, rng.randf_range(-0.04, 0.04)) * sc
					var max_drop := clampf(attach.y - 1.05, 1.1, 3.3 * sc)
					var drop_len := rng.randf_range(max_drop * 0.42, max_drop * 0.88)
					_append_willow_veil_ribbon(st_strands, attach, drop_len, rng.randf_range(0.40, 0.66) * sc, rng, false)

		# Attach sparse cascading frosted willow whips directly along main arching bough
		if with_strands:
			for st_i in range(n_strands):
				var ts := lerpf(0.36, 0.98, float(st_i) / float(maxi(1, n_strands - 1)))
				var attach := _sample_polyline(bpts, ts) + Vector3(rng.randf_range(-0.05, 0.05), -0.02, rng.randf_range(-0.05, 0.05)) * sc
				var floor_clearance := 1.25 if attach.x < 1.3 * sc else 0.15
				var max_drop := clampf(attach.y - floor_clearance, 1.3, 3.8 * sc)
				var drop_len := rng.randf_range(max_drop * 0.38, max_drop * 0.90)
				_append_willow_veil_ribbon(st_strands, attach, drop_len, rng.randf_range(0.44, 0.72) * sc, rng, (st_i % 2 == 0))

	st_wood.generate_normals()
	var wood_mi := MeshInstance3D.new()
	wood_mi.name = "WillowTrunkAndBoughs"
	wood_mi.mesh = st_wood.commit()
	wood_mi.material_override = mat_willow_bark()
	tree.add_child(wood_mi)

	if with_strands:
		st_strands.generate_normals()
		var strand_mi := MeshInstance3D.new()
		strand_mi.name = "WillowFrostedCurtains"
		strand_mi.mesh = st_strands.commit()
		strand_mi.material_override = mat_willow_strands()
		strand_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tree.add_child(strand_mi)

	# Soft snow mound deeply blended into ground around roots (zero hard saucer contour!)
	_add_sphere(tree, Vector3(0.0, -0.25 * sc, 0.0), 1.25 * sc, Vector3(1.18, 0.32, 1.18), mat_snow_thick(), "WillowBaseSnow", 16, 8)

	var body := StaticBody3D.new()
	body.name = "WillowTrunkCollider"
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.45 * sc
	cyl.height = 2.6 * sc
	col.shape = cyl
	col.position = Vector3(0.18 * sc, 1.3 * sc, 0.0)
	body.add_child(col)
	tree.add_child(body)

	return tree


static func _sample_polyline(pts: Array[Vector3], t: float) -> Vector3:
	if pts.is_empty():
		return Vector3.ZERO
	if pts.size() == 1:
		return pts[0]
	var scaled := clampf(t, 0.0, 1.0) * float(pts.size() - 1)
	var i0 := mini(int(floor(scaled)), pts.size() - 2)
	var frac := scaled - float(i0)
	return pts[i0].lerp(pts[i0 + 1], frac)


static func _append_curved_branch_tube(
	st: SurfaceTool,
	pts: Array[Vector3],
	rads: Array[float],
	radial_segs: int,
	rng: RandomNumberGenerator,
	bark_roughness: float
) -> void:
	if pts.size() < 2:
		return

	var rings: Array = []
	var prev_up := Vector3.UP
	var bark_phase := rng.randf_range(0.0, TAU)

	for i in range(pts.size()):
		var p := pts[i]
		var tangent: Vector3
		if i == 0:
			tangent = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			tangent = (pts[i] - pts[i - 1]).normalized()
		else:
			tangent = (pts[i + 1] - pts[i - 1]).normalized()

		var side := tangent.cross(prev_up)
		if side.length_squared() < 0.001:
			side = tangent.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(tangent).normalized()
		prev_up = up

		var r := rads[i]
		var ring: Array = []
		for s in range(radial_segs + 1):
			var u := float(s) / float(radial_segs)
			var ang := u * TAU
			# Gnarled bark furrows along trunk/boughs
			var furrow := 1.0 + bark_roughness * sin(ang * 5.0 + float(i) * 0.8 + bark_phase)
			var offset := (side * cos(ang) + up * sin(ang)) * (r * furrow)
			ring.append(p + offset)
		rings.append(ring)

	for i in range(pts.size() - 1):
		var v0 := float(i) / float(pts.size() - 1)
		var v1 := float(i + 1) / float(pts.size() - 1)
		var center_mid := (pts[i] + pts[i + 1]) * 0.5
		for s in range(radial_segs):
			var u0 := float(s) / float(radial_segs)
			var u1 := float(s + 1) / float(radial_segs)
			var p0: Vector3 = rings[i][s]
			var p1: Vector3 = rings[i][s + 1]
			var p2: Vector3 = rings[i + 1][s + 1]
			var p3: Vector3 = rings[i + 1][s]
			var out_n := ((p0 + p1 + p2 + p3) * 0.25 - center_mid).normalized()
			_add_quad_oriented(st, p0, p1, p2, p3, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1), out_n)


static func _append_willow_veil_ribbon(
	st: SurfaceTool,
	top_anchor: Vector3,
	drop_len: float,
	width: float,
	rng: RandomNumberGenerator,
	crossed: bool = true
) -> void:
	# Airy vertical drooping willow veil ribbon(s) (UV.y = 0 at top -> 1 at bottom tip for willow_wind.gdshader!)
	var base_yaw := rng.randf_range(0.0, TAU)
	var drift_x := rng.randf_range(-0.10, 0.18)
	var drift_z := rng.randf_range(-0.10, 0.10)
	var v_segs := 4
	var card_count := 2 if crossed else 1

	for card in range(card_count):
		var yaw := base_yaw + float(card) * PI * 0.5
		var right := Vector3(cos(yaw), 0.0, sin(yaw))
		var normal := Vector3(-sin(yaw), 0.28, cos(yaw)).normalized()

		for k in range(v_segs):
			var t0 := float(k) / float(v_segs)
			var t1 := float(k + 1) / float(v_segs)
			var w0 := width * 0.5 * (1.0 - t0 * 0.15)
			var w1 := width * 0.5 * (1.0 - t1 * 0.15)
			var c0 := top_anchor + Vector3(drift_x * t0 * t0, -drop_len * t0, drift_z * t0 * t0)
			var c1 := top_anchor + Vector3(drift_x * t1 * t1, -drop_len * t1, drift_z * t1 * t1)

			var col0 := Color(t0, 1.0, 1.0, 1.0)
			var col1 := Color(t1, 1.0, 1.0, 1.0)

			_add_quad_oriented(
				st,
				c0 - right * w0, c0 + right * w0,
				c1 + right * w1, c1 - right * w1,
				Vector2(0.0, t0), Vector2(1.0, t0),
				Vector2(1.0, t1), Vector2(0.0, t1),
				normal,
				col0, col0, col1, col1
			)


# -------------------------------------------------------------------------
# 6. Traditional Snow-Topped Grey Brick Garden Wall (for left courtyard framing like 04.jpeg)
# -------------------------------------------------------------------------

static func build_courtyard_garden_wall(
	parent: Node3D,
	x_pos: float,
	z_start: float,
	z_end: float,
	wall_height: float = 2.45
) -> void:
	var holder := Node3D.new()
	holder.name = "CourtyardGardenWall"
	parent.add_child(holder)

	var length := absf(z_end - z_start)
	var z_mid := (z_start + z_end) * 0.5
	var wall_mat := mat_courtyard_wall()
	var tile_mat := make_snow_material("courtyard_wall_tile", Color(0.24, 0.26, 0.30), 0.60, 0.88, 0.35, 0.22, 0.45, 0.16, 0.14)
	var snow_mat := mat_snow_thick()

	# Wall body & stone plinth
	_add_box(holder, Vector3(x_pos, 0.22, z_mid), Vector3(0.46, 0.48, length), mat_granite_wall(), "WallPlinth")
	_add_box(holder, Vector3(x_pos, wall_height * 0.5 + 0.12, z_mid), Vector3(0.36, wall_height - 0.24, length), wall_mat, "WallBody")
	# Double-sloped tiled coping cap topped with snow
	_add_box(holder, Vector3(x_pos + 0.18, wall_height + 0.08, z_mid), Vector3(0.46, 0.14, length + 0.2), tile_mat, "WallCopingR", Vector3(0.0, 0.0, -0.34))
	_add_box(holder, Vector3(x_pos - 0.18, wall_height + 0.08, z_mid), Vector3(0.46, 0.14, length + 0.2), tile_mat, "WallCopingL", Vector3(0.0, 0.0, 0.34))
	_add_box(holder, Vector3(x_pos, wall_height + 0.22, z_mid), Vector3(0.22, 0.16, length + 0.2), snow_mat, "WallSnowRidge")

	# Regular wall pilasters every 6m
	var pilaster_count := maxi(2, int(length / 6.0) + 1)
	for i in range(pilaster_count):
		var pz := lerpf(z_start, z_end, float(i) / float(pilaster_count - 1))
		_add_box(holder, Vector3(x_pos, wall_height * 0.5 + 0.05, pz), Vector3(0.50, wall_height, 0.42), wall_mat, "WallPilaster")
