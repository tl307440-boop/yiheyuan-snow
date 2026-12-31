extends Node3D
## Frozen Kunming Lake, 17-Arch Bridge (十七孔桥) silhouette, and encircling Western Hills (西山).
## Exposes `set_atmosphere_tint(sun_color: Color, night_factor: float) -> void` for AtmosphereController.

const SNOW_SHADER_PATH := "res://assets/shaders/snow_accumulate.gdshader"
const LAKE_SHADER_PATH := "res://assets/shaders/frozen_lake.gdshader"
const ICE_TEX_PATH := "res://assets/textures/environment/tex_kunming_ice.jpeg"
const ICE_NOR_PATH := "res://assets/textures/environment/tex_kunming_ice_normal.png"
const ICE_RGH_PATH := "res://assets/textures/environment/tex_kunming_ice_roughness.png"
const SNOW_DIFF_PATH := "res://assets/textures/pbr/snow/snow_diff.jpg"
const SNOW_NOR_PATH := "res://assets/textures/pbr/snow/snow_nor_gl.png"
const SNOW_RGH_PATH := "res://assets/textures/pbr/snow/snow_rough.png"
const GRANITE_DIFF_PATH := "res://assets/textures/pbr/granite/granite_diff.jpg"
const GRANITE_NOR_PATH := "res://assets/textures/pbr/granite/granite_nor_gl.png"
const GRANITE_RGH_PATH := "res://assets/textures/pbr/granite/granite_rough.png"
const FOREST_DIFF_PATH := "res://assets/textures/pbr/forest_ground/forest_ground_diff_2k.jpg"
const FOREST_NOR_PATH := "res://assets/textures/pbr/forest_ground/forest_ground_nor_gl_2k.jpg"
const FOREST_RGH_PATH := "res://assets/textures/pbr/forest_ground/forest_ground_rough_2k.jpg"
const ROCK_DIFF_PATH := "res://assets/textures/pbr/rock_cliff/rock_cliff_diff_2k.jpg"
const ROCK_NOR_PATH := "res://assets/textures/pbr/rock_cliff/rock_cliff_nor_gl_2k.jpg"
const ROCK_RGH_PATH := "res://assets/textures/pbr/rock_cliff/rock_cliff_rough_2k.jpg"
const KUORU_PAV_GLB_PATH := "res://TripoModels/KuoruPavilion/KuoruPavilion.glb"
const KUORU_PAV_META_PATH := "res://TripoModels/KuoruPavilion/kuoru_pavilion_meta.json"
const BRIDGE_17_GLB_PATH := "res://TripoModels/SeventeenArchBridge/SeventeenArchBridge.glb"
const BRIDGE_17_META_PATH := "res://TripoModels/SeventeenArchBridge/seventeen_arch_bridge_meta.json"
const TAIHU_CLIFF_GLB_PATH := "res://TripoModels/TaihuCliff/TaihuCliff.glb"

@onready var _lake_surface: MeshInstance3D = $LakeSurface
@onready var _lake_collision: StaticBody3D = $LakeCollision
@onready var _bridge_root: Node3D = $SeventeenArchBridge
@onready var _hills_root: Node3D = $WesternHills

var _lake_mat: ShaderMaterial
var _snow_shader: Shader
var _tex_snow_diff: Texture2D
var _tex_snow_nor: Texture2D
var _tex_snow_rgh: Texture2D
var _tex_granite_diff: Texture2D
var _tex_granite_nor: Texture2D
var _tex_granite_rgh: Texture2D
var _tex_forest_diff: Texture2D
var _tex_forest_nor: Texture2D
var _tex_forest_rgh: Texture2D
var _tex_rock_diff: Texture2D
var _tex_rock_nor: Texture2D
var _tex_rock_rgh: Texture2D
var _hill_materials: Array[ShaderMaterial] = []
var _bridge_glow_mat: StandardMaterial3D
var _pavilion_glow_mat: StandardMaterial3D
var _kuoru_glow_nodes: Array[Node3D] = []
var _bridge_lights: Array[OmniLight3D] = []
var _bridge_light_base_energies: Array[float] = []

var _current_sun_color: Color = Color(1.0, 0.86, 0.70)
var _current_night_factor: float = 0.0


func _ready() -> void:
	if _lake_collision != null:
		_lake_collision.set_meta("surface_type", "snow")
		_lake_collision.set_meta("ice_surface", true)
		_lake_collision.add_to_group("ice_surface")

	_snow_shader = load(SNOW_SHADER_PATH) as Shader
	_load_pbr_textures()
	_setup_lake_material()
	_build_seventeen_arch_bridge()
	_build_western_hills()
	set_atmosphere_tint(_current_sun_color, _current_night_factor)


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
	_tex_forest_diff = _load_tex_safe(FOREST_DIFF_PATH)
	_tex_forest_nor = _load_tex_safe(FOREST_NOR_PATH)
	_tex_forest_rgh = _load_tex_safe(FOREST_RGH_PATH)
	_tex_rock_diff = _load_tex_safe(ROCK_DIFF_PATH)
	_tex_rock_nor = _load_tex_safe(ROCK_NOR_PATH)
	_tex_rock_rgh = _load_tex_safe(ROCK_RGH_PATH)


func set_atmosphere_tint(sun_color: Color, night_factor: float) -> void:
	_current_sun_color = sun_color
	_current_night_factor = clampf(night_factor, 0.0, 1.0)

	if _lake_mat != null:
		_lake_mat.set_shader_parameter("sun_tint", Vector3(sun_color.r, sun_color.g, sun_color.b))
		_lake_mat.set_shader_parameter("night_factor", _current_night_factor)
	var detail := get_parent().find_child("PlayIceDetail", true, false) as MeshInstance3D if get_parent() != null else null
	if detail != null and detail.material_override is ShaderMaterial:
		(detail.material_override as ShaderMaterial).set_shader_parameter("sun_tint", Vector3(sun_color.r, sun_color.g, sun_color.b))
		(detail.material_override as ShaderMaterial).set_shader_parameter("night_factor", _current_night_factor)

	# Harmonize distant Western Hills snow & slope hue with time of day
	var day_snow := Color(0.90, 0.93, 0.98).lerp(Color(
		clampf(sun_color.r * 0.96, 0.4, 1.0),
		clampf(sun_color.g * 0.93, 0.4, 1.0),
		clampf(sun_color.b * 0.94, 0.4, 1.0)
	), 0.28)
	var night_snow := Color(0.30, 0.39, 0.54)
	var hill_snow := day_snow.lerp(night_snow, _current_night_factor)
	for hmat in _hill_materials:
		if hmat != null:
			hmat.set_shader_parameter("snow_color", Vector3(hill_snow.r, hill_snow.g, hill_snow.b))

	# Subtle warm amber glow tucked inside 17-Arch Bridge vaults & end Kuoru pavilions at night
	var glow_t := _smoothstep(0.30, 0.94, _current_night_factor)
	if _bridge_glow_mat != null:
		_bridge_glow_mat.emission_enabled = glow_t > 0.005
		_bridge_glow_mat.emission_energy_multiplier = lerpf(0.0, 1.35, glow_t)
	if _pavilion_glow_mat != null:
		_pavilion_glow_mat.emission_enabled = glow_t > 0.005
		_pavilion_glow_mat.emission_energy_multiplier = lerpf(0.0, 1.9, glow_t)
	for gn in _kuoru_glow_nodes:
		if gn != null:
			gn.visible = glow_t > 0.005

	for i in range(_bridge_lights.size()):
		var light := _bridge_lights[i]
		if light != null:
			light.visible = glow_t > 0.01
			light.light_energy = _bridge_light_base_energies[i] * glow_t


func _setup_lake_material() -> void:
	if _lake_surface == null:
		return
	var existing := _lake_surface.get_surface_override_material(0)
	if existing is ShaderMaterial:
		_lake_mat = existing as ShaderMaterial
	else:
		_lake_mat = ShaderMaterial.new()
		_lake_mat.shader = load(LAKE_SHADER_PATH) as Shader
		_lake_mat.set_shader_parameter("ice_texture", load(ICE_TEX_PATH) as Texture2D)
		_lake_surface.set_surface_override_material(0, _lake_mat)

	# Ensure V2.1 PBR normal/roughness/snow maps are wired onto the lake shader
	var ice_nor := _load_tex_safe(ICE_NOR_PATH)
	var ice_rgh := _load_tex_safe(ICE_RGH_PATH)
	if ice_nor != null:
		_lake_mat.set_shader_parameter("normal_texture", ice_nor)
		_lake_mat.set_shader_parameter("normal_scale", 0.62)
	if ice_rgh != null:
		_lake_mat.set_shader_parameter("roughness_texture", ice_rgh)
	if _tex_snow_nor != null:
		_lake_mat.set_shader_parameter("snow_normal_texture", _tex_snow_nor)
		_lake_mat.set_shader_parameter("snow_normal_scale", 1.72)
		_lake_mat.set_shader_parameter("snow_detail_scale", 0.22)
		_lake_mat.set_shader_parameter("ice_roughness", 0.034)
		_lake_mat.set_shader_parameter("snow_roughness", 0.97)
		_lake_mat.set_shader_parameter("ice_scale", 0.118)
		_lake_mat.set_shader_parameter("macro_ice_scale", 0.034)
		_lake_mat.set_shader_parameter("snow_coverage", 0.28)
		_lake_mat.set_shader_parameter("ice_contrast", 1.82)
		_lake_mat.set_shader_parameter("snow_softness", 0.042)
		_lake_mat.set_shader_parameter("snow_normal_scale", 1.92)
		_lake_mat.set_shader_parameter("snow_glint_strength", 0.92)
		_lake_mat.set_shader_parameter("shore_snow_strength", 0.82)
		_lake_mat.set_shader_parameter("shore_snow_width", 4.6)
		_lake_mat.set_shader_parameter("crack_visibility", 0.92)
		_lake_mat.set_shader_parameter("deep_ice_color", Color(0.001, 0.006, 0.018))
		_lake_mat.set_shader_parameter("shallow_ice_color", Color(0.006, 0.022, 0.052))
		_lake_mat.set_shader_parameter("snow_roughness", 0.97)
		_lake_mat.set_shader_parameter("ice_roughness", 0.034)
	if _tex_snow_diff != null:
		_lake_mat.set_shader_parameter("snow_albedo_texture", _tex_snow_diff)
	if _tex_snow_rgh != null:
		_lake_mat.set_shader_parameter("snow_roughness_texture", _tex_snow_rgh)


func _make_snow_material(
	base_col: Color,
	roughness_v: float,
	snow_amt: float,
	snow_thresh: float = 0.48,
	snow_soft: float = 0.24,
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
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = base_col
		fallback.roughness = roughness_v
		return fallback
	var mat := ShaderMaterial.new()
	mat.shader = _snow_shader
	mat.set_shader_parameter("albedo_color", base_col)
	mat.set_shader_parameter("roughness_val", roughness_v)
	mat.set_shader_parameter("uv_scale", uv_sc)
	mat.set_shader_parameter("snow_amount", snow_amt)
	mat.set_shader_parameter("snow_threshold", snow_thresh)
	mat.set_shader_parameter("snow_softness", snow_soft)
	mat.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
	mat.set_shader_parameter("glint_strength", glint)
	mat.set_shader_parameter("noise_scale", noise_sc)
	if albedo_tex != null:
		mat.set_shader_parameter("albedo_texture", albedo_tex)
	if normal_tex != null:
		mat.set_shader_parameter("normal_texture", normal_tex)
		mat.set_shader_parameter("normal_scale", nor_sc)
	if rough_tex != null:
		mat.set_shader_parameter("roughness_texture", rough_tex)
	if _tex_snow_diff != null:
		mat.set_shader_parameter("snow_albedo_texture", _tex_snow_diff)
	if _tex_snow_nor != null:
		mat.set_shader_parameter("snow_normal_texture", _tex_snow_nor)
		mat.set_shader_parameter("snow_normal_scale", snow_nor_sc)
		mat.set_shader_parameter("snow_uv_scale", snow_uv_sc)
	if _tex_snow_rgh != null:
		mat.set_shader_parameter("snow_roughness_texture", _tex_snow_rgh)
	return mat


# ------------------------------------------------------------------------------
# 17-Arch Bridge (十七孔桥) + End Abutment Islets & Kuoru-style Pavilion
# ------------------------------------------------------------------------------

func _bridge_deck_y(x: float, half_len: float) -> float:
	var nx := clampf(absf(x) / half_len, 0.0, 1.0)
	return 2.5 + 5.7 * pow(cos(nx * PI * 0.5), 1.32)


func _build_seventeen_arch_bridge() -> void:
	if _bridge_root == null:
		return
	for c in _bridge_root.get_children():
		c.queue_free()
	_bridge_lights.clear()
	_bridge_light_base_energies.clear()
	_kuoru_glow_nodes.clear()

	# Warm weathered granite-limestone PBR masonry for 17-Arch Bridge arches & balustrades
	var stone_mat := _make_snow_material(
		Color(1.06, 1.02, 0.94), 0.92, 0.78, 0.56, 0.22, 0.34, 0.16,
		_tex_granite_diff, _tex_granite_nor, _tex_granite_rgh, Vector2(2.0, 2.0), 0.80, 0.26, 0.65
	)
	var deck_mat := _make_snow_material(
		Color(0.95, 0.93, 0.89), 0.92, 0.92, 0.40, 0.25, 0.28, 0.20,
		_tex_granite_diff, _tex_granite_nor, _tex_granite_rgh, Vector2(2.0, 2.0), 0.65, 0.24, 0.75
	)
	var vault_mat := StandardMaterial3D.new()
	vault_mat.albedo_color = Color(0.94, 0.88, 0.78)
	vault_mat.roughness = 0.92
	if _tex_granite_diff != null:
		vault_mat.albedo_texture = _tex_granite_diff
		vault_mat.uv1_scale = Vector3(2.0, 2.0, 2.0)
	if _tex_granite_nor != null:
		vault_mat.normal_enabled = true
		vault_mat.normal_texture = _tex_granite_nor
		vault_mat.normal_scale = 0.75
	if _tex_granite_rgh != null:
		vault_mat.roughness_texture = _tex_granite_rgh

	_bridge_glow_mat = StandardMaterial3D.new()
	_bridge_glow_mat.albedo_color = Color(0.32, 0.24, 0.16)
	_bridge_glow_mat.roughness = 0.6
	_bridge_glow_mat.emission = Color(1.0, 0.78, 0.40)
	_bridge_glow_mat.emission_enabled = false
	_bridge_glow_mat.emission_energy_multiplier = 0.0

	_pavilion_glow_mat = StandardMaterial3D.new()
	_pavilion_glow_mat.albedo_color = Color(0.38, 0.22, 0.12)
	_pavilion_glow_mat.roughness = 0.5
	_pavilion_glow_mat.emission = Color(1.0, 0.72, 0.34)
	_pavilion_glow_mat.emission_enabled = false
	_pavilion_glow_mat.emission_energy_multiplier = 0.0

	var half_len := 74.0
	var b17_model := _load_glb_disk_first(BRIDGE_17_GLB_PATH)
	if b17_model != null:
		b17_model.name = "SeventeenArchBridgeGLB"
		_wrap_b2_snow_model(b17_model, 0.68, 0.54, 0.82, Color(0.84, 0.87, 0.92), 0.86)
		_bridge_root.add_child(b17_model)

		var b17_meta: Dictionary = {}
		var b17_meta_abs := ProjectSettings.globalize_path(BRIDGE_17_META_PATH)
		if FileAccess.file_exists(b17_meta_abs):
			var parsed_b: Variant = JSON.parse_string(FileAccess.get_file_as_string(b17_meta_abs))
			if parsed_b is Dictionary:
				b17_meta = parsed_b as Dictionary

		# Grounded ice-contact snow/slush collars hugging all 18 piers at lake ice level
		_build_bridge_pier_ice_collars(b17_meta)
		# Continuous walkable/skateable roadway slab & guard rails stopping cleanly at ±74m bridge ends
		var deck_end_y := _build_bridge_walkable_collider(b17_meta, half_len)

		# Subtle restrained warm deep-amber arch-vault night lights (2.2 / 3.4 / 2.2)
		var b_xs: Array[float] = [-30.0, 0.0, 30.0]
		var b_es: Array[float] = [2.2, 3.4, 2.2]
		for li in range(b_xs.size()):
			var lx := b_xs[li]
			var l := OmniLight3D.new()
			l.name = "BridgeArchLight_%d" % li
			l.position = Vector3(lx, _bridge_deck_y(lx, half_len) - 2.6, 0.0)
			l.light_color = Color(1.0, 0.70, 0.30)
			l.light_energy = 0.0
			l.omni_range = 36.0
			l.omni_attenuation = 1.05
			l.shadow_enabled = false
			l.visible = false
			_bridge_root.add_child(l)
			_bridge_lights.append(l)
			_bridge_light_base_energies.append(b_es[li])

		_build_bridge_end_transitions(half_len, deck_end_y, float(b17_meta.get("deck_half_w", 3.10)), stone_mat, deck_mat)
		_build_bridge_end_islets(half_len, deck_end_y, stone_mat)
		return

	# Compute exact positions & spans for 17 symmetric arches (i = -8 .. +8)
	var spans: Array[float] = []
	var piers: Array[float] = []
	for idx in range(17):
		var dist_center := absi(idx - 8)
		spans.append(6.1 - 0.28 * float(dist_center))
	for p in range(18):
		var dist_center_p := absf(float(p) - 8.5)
		piers.append(1.36 - 0.032 * dist_center_p)

	var total_arch_run := 0.0
	for s in spans:
		total_arch_run += s
	for pw in piers:
		total_arch_run += pw

	var abutment_len := 7.5
	var total_len := total_arch_run + abutment_len * 2.0
	half_len = total_len * 0.5
	var half_w := 3.6 # Bridge total width = 7.2m

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_vault := SurfaceTool.new()
	st_vault.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_deck := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var x_cursor := -total_arch_run * 0.5

	# Build left & right stone abutments sloping smoothly down to islets
	_add_bridge_abutment(st_stone, st_deck, -half_len, x_cursor, half_len, half_w)
	_add_bridge_abutment(st_stone, st_deck, total_arch_run * 0.5, half_len, half_len, half_w)

	# Build 18 stone piers and 17 semicircular stone arches + inner vaults
	for idx in range(17):
		var pw := piers[idx]
		var pier_x0 := x_cursor
		var pier_x1 := x_cursor + pw
		_add_bridge_pier(st_stone, st_deck, pier_x0, pier_x1, half_len, half_w)
		x_cursor = pier_x1

		var sp := spans[idx]
		var ax0 := x_cursor
		var ax1 := x_cursor + sp
		var a_mid := (ax0 + ax1) * 0.5
		var deck_mid := _bridge_deck_y(a_mid, half_len)
		var arch_r := sp * 0.5
		var arch_crown := clampf(deck_mid - 1.15, 1.85, deck_mid - 0.85)
		var spring_y := maxf(arch_crown - arch_r * 0.96, 0.15)
		var ellipse_ry := maxf(arch_crown - spring_y, 1.1)

		_add_bridge_arch_bay(
			st_stone, st_vault, st_deck, st_glow,
			ax0, ax1, spring_y, ellipse_ry, half_len, half_w
		)
		x_cursor = ax1

	# Final pier (index 17)
	_add_bridge_pier(st_stone, st_deck, x_cursor, x_cursor + piers[17], half_len, half_w)

	# Build twin arched marble parapet balustrades along both bridge edges
	_add_bridge_balustrades(st_stone, half_len, half_w)

	st_stone.generate_normals()
	st_vault.generate_normals()
	st_vault.generate_tangents()
	st_deck.generate_normals()
	st_glow.generate_normals()

	var stone_mi := MeshInstance3D.new()
	stone_mi.name = "BridgeMasonry"
	stone_mi.mesh = st_stone.commit()
	stone_mi.material_override = stone_mat
	_bridge_root.add_child(stone_mi)

	var vault_mi := MeshInstance3D.new()
	vault_mi.name = "BridgeArchVaults"
	vault_mi.mesh = st_vault.commit()
	vault_mi.material_override = vault_mat
	_bridge_root.add_child(vault_mi)

	var deck_mi := MeshInstance3D.new()
	deck_mi.name = "BridgeSnowDeck"
	deck_mi.mesh = st_deck.commit()
	deck_mi.material_override = deck_mat
	_bridge_root.add_child(deck_mi)

	var glow_mi := MeshInstance3D.new()
	glow_mi.name = "BridgeArchNightGlow"
	glow_mi.mesh = st_glow.commit()
	glow_mi.material_override = _bridge_glow_mat
	glow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bridge_root.add_child(glow_mi)

	# Rhythmic row of snow-capped marble balustrade posts with lotus/lion finials (MultiMesh)
	_build_bridge_post_multimesh(half_len, half_w, stone_mat)

	# 3 subtle shadowless warm night lights beneath the central & flanking arches
	var light_xs: Array[float] = [-28.0, 0.0, 28.0]
	var light_energies: Array[float] = [2.4, 3.6, 2.4]
	for li in range(light_xs.size()):
		var lx := light_xs[li]
		var l := OmniLight3D.new()
		l.name = "BridgeArchLight_%d" % li
		l.position = Vector3(lx, _bridge_deck_y(lx, half_len) - 2.6, 0.0)
		l.light_color = Color(1.0, 0.78, 0.40)
		l.light_energy = 0.0
		l.omni_range = 38.0
		l.omni_attenuation = 1.0
		l.shadow_enabled = false
		l.visible = false
		_bridge_root.add_child(l)
		_bridge_lights.append(l)
		_bridge_light_base_energies.append(light_energies[li])

	# Ground both ends of the 17-Arch Bridge with snow-capped rocky shore islets, pavilion, and pines
	var fallback_end_y := _bridge_deck_y(-half_len, half_len)
	_build_bridge_end_transitions(half_len, fallback_end_y, half_w - 0.5, stone_mat, deck_mat)
	_build_bridge_end_islets(half_len, fallback_end_y, stone_mat)


func _add_bridge_abutment(
	st_stone: SurfaceTool,
	st_deck: SurfaceTool,
	x0: float,
	x1: float,
	half_len: float,
	half_w: float
) -> void:
	var segs := 4
	for s in range(segs):
		var xa := lerpf(x0, x1, float(s) / float(segs))
		var xb := lerpf(x0, x1, float(s + 1) / float(segs))
		var ya := _bridge_deck_y(xa, half_len)
		var yb := _bridge_deck_y(xb, half_len)
		var y_bot := -1.8
		# Front wall (+Z)
		_add_quad(st_stone, Vector3(xa, y_bot, half_w), Vector3(xb, y_bot, half_w), Vector3(xb, yb, half_w), Vector3(xa, ya, half_w))
		# Back wall (-Z)
		_add_quad(st_stone, Vector3(xb, y_bot, -half_w), Vector3(xa, y_bot, -half_w), Vector3(xa, ya, -half_w), Vector3(xb, yb, -half_w))
		# Top roadway deck
		_add_quad(st_deck, Vector3(xa, ya, half_w), Vector3(xb, yb, half_w), Vector3(xb, yb, -half_w), Vector3(xa, ya, -half_w))


func _add_bridge_pier(
	st_stone: SurfaceTool,
	st_deck: SurfaceTool,
	x0: float,
	x1: float,
	half_len: float,
	half_w: float
) -> void:
	var y0 := _bridge_deck_y(x0, half_len)
	var y1 := _bridge_deck_y(x1, half_len)
	var y_bot := -1.8
	# Slight cutwater base flaring outward in Z by 0.35m near waterline
	var fw := half_w + 0.25
	var y_cut := 1.4
	# Lower pier base
	_add_quad(st_stone, Vector3(x0, y_bot, fw), Vector3(x1, y_bot, fw), Vector3(x1, y_cut, half_w), Vector3(x0, y_cut, half_w))
	_add_quad(st_stone, Vector3(x1, y_bot, -fw), Vector3(x0, y_bot, -fw), Vector3(x0, y_cut, -half_w), Vector3(x1, y_cut, -half_w))
	# Upper pier faces (+Z / -Z)
	_add_quad(st_stone, Vector3(x0, y_cut, half_w), Vector3(x1, y_cut, half_w), Vector3(x1, y1, half_w), Vector3(x0, y0, half_w))
	_add_quad(st_stone, Vector3(x1, y_cut, -half_w), Vector3(x0, y_cut, -half_w), Vector3(x0, y0, -half_w), Vector3(x1, y1, -half_w))
	# Inner pier walls facing adjacent arches (-X and +X) up to springline
	_add_quad(st_stone, Vector3(x0, y_bot, -half_w), Vector3(x0, y_bot, half_w), Vector3(x0, y0 - 1.2, half_w), Vector3(x0, y0 - 1.2, -half_w))
	_add_quad(st_stone, Vector3(x1, y_bot, half_w), Vector3(x1, y_bot, -half_w), Vector3(x1, y1 - 1.2, -half_w), Vector3(x1, y1 - 1.2, half_w))
	# Top roadway strip over pier
	_add_quad(st_deck, Vector3(x0, y0, half_w), Vector3(x1, y1, half_w), Vector3(x1, y1, -half_w), Vector3(x0, y0, -half_w))


func _add_bridge_arch_bay(
	st_stone: SurfaceTool,
	st_vault: SurfaceTool,
	st_deck: SurfaceTool,
	st_glow: SurfaceTool,
	ax0: float,
	ax1: float,
	spring_y: float,
	ellipse_ry: float,
	half_len: float,
	half_w: float
) -> void:
	var cx := (ax0 + ax1) * 0.5
	var rx := (ax1 - ax0) * 0.5
	var segs := 14

	for s in range(segs):
		var a0 := PI * (1.0 - float(s) / float(segs))
		var a1 := PI * (1.0 - float(s + 1) / float(segs))

		var x_a := cx + cos(a0) * rx
		var x_b := cx + cos(a1) * rx
		var ay_a := spring_y + sin(a0) * ellipse_ry
		var ay_b := spring_y + sin(a1) * ellipse_ry
		var dy_a := _bridge_deck_y(x_a, half_len)
		var dy_b := _bridge_deck_y(x_b, half_len)

		# Front spandrel masonry above arch (+Z)
		_add_quad(st_stone, Vector3(x_a, ay_a, half_w), Vector3(x_b, ay_b, half_w), Vector3(x_b, dy_b, half_w), Vector3(x_a, dy_a, half_w))
		# Back spandrel masonry above arch (-Z)
		_add_quad(st_stone, Vector3(x_b, ay_b, -half_w), Vector3(x_a, ay_a, -half_w), Vector3(x_a, dy_a, -half_w), Vector3(x_b, dy_b, -half_w))

		# Raised stone voussoir arch ring molding (+Z and -Z)
		var trim_r_out := 0.28
		var trim_z := half_w + 0.10
		var vx_a := cx + cos(a0) * (rx + trim_r_out)
		var vx_b := cx + cos(a1) * (rx + trim_r_out)
		var vy_a := minf(spring_y + sin(a0) * (ellipse_ry + trim_r_out), dy_a - 0.15)
		var vy_b := minf(spring_y + sin(a1) * (ellipse_ry + trim_r_out), dy_b - 0.15)
		_add_quad(st_stone, Vector3(x_a, ay_a, trim_z), Vector3(x_b, ay_b, trim_z), Vector3(vx_b, vy_b, trim_z), Vector3(vx_a, vy_a, trim_z))
		_add_quad(st_stone, Vector3(x_b, ay_b, -trim_z), Vector3(x_a, ay_a, -trim_z), Vector3(vx_a, vy_a, -trim_z), Vector3(vx_b, vy_b, -trim_z))

		# Curved inner arch vault (faces downward into arch opening)
		_add_quad(st_vault, Vector3(x_a, ay_a, -half_w), Vector3(x_b, ay_b, -half_w), Vector3(x_b, ay_b, half_w), Vector3(x_a, ay_a, half_w))

		# Subtle warm night arch-crown liner along upper inner 60% of each vault
		if s >= 3 and s <= segs - 4:
			var gz := half_w - 0.45
			var gy_a := ay_a - 0.06
			var gy_b := ay_b - 0.06
			_add_quad(st_glow, Vector3(x_a, gy_a, -gz), Vector3(x_b, gy_b, -gz), Vector3(x_b, gy_b, gz), Vector3(x_a, gy_a, gz))

		# Roadway deck top
		_add_quad(st_deck, Vector3(x_a, dy_a, half_w), Vector3(x_b, dy_b, half_w), Vector3(x_b, dy_b, -half_w), Vector3(x_a, dy_a, -half_w))


func _add_bridge_balustrades(st_stone: SurfaceTool, half_len: float, half_w: float) -> void:
	var segs := 48
	var rail_h := 1.05
	var rail_thick := 0.28
	for side in [-1.0, 1.0]:
		var z_c: float = side * (half_w - 0.22)
		var z_in := z_c - rail_thick * 0.5
		var z_out := z_c + rail_thick * 0.5
		for s in range(segs):
			var xa := lerpf(-half_len, half_len, float(s) / float(segs))
			var xb := lerpf(-half_len, half_len, float(s + 1) / float(segs))
			var ya := _bridge_deck_y(xa, half_len)
			var yb := _bridge_deck_y(xb, half_len)
			# Solid low curb + open-feel carved parapet slab (base + top rail)
			_add_quad(st_stone, Vector3(xa, ya, z_out), Vector3(xb, yb, z_out), Vector3(xb, yb + rail_h, z_out), Vector3(xa, ya + rail_h, z_out))
			_add_quad(st_stone, Vector3(xb, yb, z_in), Vector3(xa, ya, z_in), Vector3(xa, ya + rail_h, z_in), Vector3(xb, yb + rail_h, z_in))
			_add_quad(st_stone, Vector3(xa, ya + rail_h, z_out), Vector3(xb, yb + rail_h, z_out), Vector3(xb, yb + rail_h, z_in), Vector3(xa, ya + rail_h, z_in))


func _build_bridge_post_multimesh(half_len: float, half_w: float, mat: Material) -> void:
	# Build one crisp carved marble post + lotus-lion finial compound mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.72, 0.0), Vector3(0.32, 1.44, 0.32))
	_append_box(st, Vector3(0.0, 1.50, 0.0), Vector3(0.40, 0.14, 0.40))
	_append_oct_prism(st, Vector3(0.0, 1.72, 0.0), 0.18, 0.10, 0.36)
	st.generate_normals()
	var post_mesh := st.commit()

	var count_per_side := 62
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = post_mesh
	mm.instance_count = count_per_side * 2

	var idx := 0
	for side in [-1.0, 1.0]:
		var z_c: float = side * (half_w - 0.22)
		for i in range(count_per_side):
			var t := float(i) / float(count_per_side - 1)
			var px := lerpf(-half_len + 0.5, half_len - 0.5, t)
			var py := _bridge_deck_y(px, half_len)
			var xf := Transform3D(Basis.IDENTITY, Vector3(px, py, z_c))
			mm.set_instance_transform(idx, xf)
			idx += 1

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BridgeBalustradePosts"
	mmi.multimesh = mm
	mmi.material_override = mat
	_bridge_root.add_child(mmi)


func _build_bridge_end_transitions(
	half_len: float,
	deck_end_y: float,
	_deck_hw: float,
	stone_mat: Material,
	deck_mat: Material
) -> void:
	var trans_root := Node3D.new()
	trans_root.name = "BridgeEndTransitions"
	_bridge_root.add_child(trans_root)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_deck := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_marble := SurfaceTool.new()
	st_marble.begin(Mesh.PRIMITIVE_TRIANGLES)

	var body := StaticBody3D.new()
	body.name = "BridgeEndTransitionCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface_type", "stone")
	trans_root.add_child(body)

	var y_found := -1.80
	var plaza_z0 := -4.60
	var plaza_z1 := 4.60
	var rail_h := 1.08
	var rail_t := 0.34
	var stair_hw := 2.50
	var stair_z0 := plaza_z1
	var stair_z1 := 17.80
	var n_steps := 16
	var curb_w := 0.36
	var curb_h := 0.88

	for side_sign in [-1.0, 1.0]:
		var side_tag := "West" if side_sign < 0.0 else "East"
		var x_in: float = side_sign * (half_len - 0.45)
		var x_out: float = side_sign * (half_len + 9.20)
		var x0 := minf(x_in, x_out)
		var x1 := maxf(x_in, x_out)
		var plaza_cx := 0.5 * (x0 + x1)
		var plaza_len := x1 - x0
		var plaza_cz := 0.5 * (plaza_z0 + plaza_z1)
		var plaza_w := plaza_z1 - plaza_z0
		var x_stair: float = side_sign * (half_len + 4.40)

		# Solid granite bridgehead foundation rising from lake floor (-1.80) to exact deck_end_y
		var base_h := deck_end_y - y_found
		_append_box(st_stone, Vector3(plaza_cx, y_found + base_h * 0.5, plaza_cz), Vector3(plaza_len, base_h, plaza_w))
		# Crisp snow-dusted marble coping lip around plaza top edge
		_append_box(st_marble, Vector3(plaza_cx, deck_end_y - 0.10, plaza_cz), Vector3(plaza_len + 0.24, 0.20, plaza_w + 0.24))
		# Top walkable stone deck flush at deck_end_y
		_add_quad(
			st_deck,
			Vector3(x0, deck_end_y + 0.004, plaza_z1),
			Vector3(x1, deck_end_y + 0.004, plaza_z1),
			Vector3(x1, deck_end_y + 0.004, plaza_z0),
			Vector3(x0, deck_end_y + 0.004, plaza_z0)
		)

		var plaza_cs := CollisionShape3D.new()
		plaza_cs.name = "%sPlazaSlabCol" % side_tag
		var pbox := BoxShape3D.new()
		pbox.size = Vector3(plaza_len, base_h, plaza_w)
		plaza_cs.shape = pbox
		plaza_cs.position = Vector3(plaza_cx, y_found + base_h * 0.5, plaza_cz)
		body.add_child(plaza_cs)

		# Parapet walls:
		# 1) Full -Z edge
		var rail_segs: Array = [
			[Vector3(plaza_cx, deck_end_y + rail_h * 0.5, plaza_z0 + rail_t * 0.5), Vector3(plaza_len, rail_h, rail_t), "NorthRail"],
			# 2) Outer islet end wings (leave z in [-2.6, +2.6] wide open onto island!)
			[Vector3(x_out - side_sign * rail_t * 0.5, deck_end_y + rail_h * 0.5, -3.60), Vector3(rail_t, rail_h, 2.00), "OuterWingN"],
			[Vector3(x_out - side_sign * rail_t * 0.5, deck_end_y + rail_h * 0.5, 3.60), Vector3(rail_t, rail_h, 2.00), "OuterWingS"],
		]
		# 3) +Z lakeside wings flanking wide staircase opening [x_stair - (stair_hw+curb_w) .. x_stair + (stair_hw+curb_w)]
		var open_l := x_stair - (stair_hw + curb_w * 0.6)
		var open_r := x_stair + (stair_hw + curb_w * 0.6)
		if open_l - x0 > 0.4:
			rail_segs.append([Vector3(0.5 * (x0 + open_l), deck_end_y + rail_h * 0.5, plaza_z1 - rail_t * 0.5), Vector3(open_l - x0, rail_h, rail_t), "SouthWingL"])
		if x1 - open_r > 0.4:
			rail_segs.append([Vector3(0.5 * (open_r + x1), deck_end_y + rail_h * 0.5, plaza_z1 - rail_t * 0.5), Vector3(x1 - open_r, rail_h, rail_t), "SouthWingR"])

		for rdef in rail_segs:
			var rpos: Vector3 = rdef[0]
			var rsz: Vector3 = rdef[1]
			var rtag: String = String(rdef[2])
			_append_box(st_marble, rpos, rsz)
			_append_box(st_deck, rpos + Vector3(0.0, rsz.y * 0.5 + 0.03, 0.0), Vector3(rsz.x + 0.06, 0.06, rsz.z + 0.06))
			var rcs := CollisionShape3D.new()
			rcs.name = "%s_%sCol" % [side_tag, rtag]
			var rbox := BoxShape3D.new()
			rbox.size = rsz
			rcs.shape = rbox
			rcs.position = rpos
			body.add_child(rcs)

		# Corner finial posts framing plaza & stair head
		var post_pts := [
			Vector2(x0 + 0.22, plaza_z0 + 0.22), Vector2(x1 - 0.22, plaza_z0 + 0.22),
			Vector2(x_out - side_sign * 0.22, -2.65), Vector2(x_out - side_sign * 0.22, 2.65),
			Vector2(x_stair - stair_hw - curb_w * 0.5, plaza_z1 - 0.16),
			Vector2(x_stair + stair_hw + curb_w * 0.5, plaza_z1 - 0.16),
		]
		for pp in post_pts:
			_append_box(st_marble, Vector3(pp.x, deck_end_y + 0.72, pp.y), Vector3(0.42, 1.44, 0.42))
			_append_oct_prism(st_marble, Vector3(pp.x, deck_end_y + 1.56, pp.y), 0.22, 0.10, 0.28)

		# Sweeping 16-step carved stone staircase descending +Z to open lake ice (y=0.0 local)
		var tread_d := (stair_z1 - stair_z0) / float(n_steps)
		for si in range(n_steps):
			var top_y := lerpf(deck_end_y, 0.06, float(si) / float(n_steps - 1))
			var z_a := stair_z0 + tread_d * float(si)
			var z_b := z_a + tread_d
			var h_step := top_y - y_found
			var cz_step := 0.5 * (z_a + z_b)
			_append_box(st_stone, Vector3(x_stair, y_found + h_step * 0.5, cz_step), Vector3(stair_hw * 2.0, h_step, tread_d + 0.04))
			_add_quad(
				st_deck,
				Vector3(x_stair - stair_hw, top_y + 0.004, z_b),
				Vector3(x_stair + stair_hw, top_y + 0.004, z_b),
				Vector3(x_stair + stair_hw, top_y + 0.004, z_a),
				Vector3(x_stair - stair_hw, top_y + 0.004, z_a)
			)

		# Continuous walkable smooth stair ramp collider flush with tread noses
		var stair_cs := CollisionShape3D.new()
		stair_cs.name = "%sStairRampCol" % side_tag
		var convex := ConvexPolygonShape3D.new()
		convex.points = PackedVector3Array([
			Vector3(x_stair - stair_hw, deck_end_y, stair_z0 - 0.15),
			Vector3(x_stair + stair_hw, deck_end_y, stair_z0 - 0.15),
			Vector3(x_stair - stair_hw, 0.0, stair_z1),
			Vector3(x_stair + stair_hw, 0.0, stair_z1),
			Vector3(x_stair - stair_hw, y_found, stair_z0 - 0.15),
			Vector3(x_stair + stair_hw, y_found, stair_z0 - 0.15),
			Vector3(x_stair - stair_hw, y_found, stair_z1),
			Vector3(x_stair + stair_hw, y_found, stair_z1),
		])
		stair_cs.shape = convex
		body.add_child(stair_cs)

		# Twin sloped carved marble cheek-walls & grounded bottom newel posts on lake ice
		var run_z := stair_z1 - stair_z0
		var slope_len := sqrt(run_z * run_z + deck_end_y * deck_end_y) + 0.30
		var slope_ang := atan2(deck_end_y, run_z)
		var curb_z_mid := 0.5 * (stair_z0 + stair_z1)
		var curb_y_mid := 0.5 * deck_end_y
		for lr in [-1.0, 1.0]:
			var cx_c: float = x_stair + lr * (stair_hw + curb_w * 0.5)
			# Solid stepped wedge curtain wall beneath cheek curb down to y_found
			for ws in range(4):
				var f0 := float(ws) / 4.0
				var f1 := float(ws + 1) / 4.0
				var zw0 := lerpf(stair_z0, stair_z1, f0)
				var zw1 := lerpf(stair_z0, stair_z1, f1)
				var yw_top := lerpf(deck_end_y, 0.12, 0.5 * (f0 + f1)) + curb_h * 0.45
				var hw_h := yw_top - y_found
				_append_box(st_marble, Vector3(cx_c, y_found + hw_h * 0.5, 0.5 * (zw0 + zw1)), Vector3(curb_w, hw_h, (zw1 - zw0) + 0.06))

			# Bottom newel post seated solidly below ice
			_append_box(st_marble, Vector3(cx_c, 0.42, stair_z1 + 0.18), Vector3(0.46, 1.56, 0.46))
			_append_oct_prism(st_marble, Vector3(cx_c, 1.32, stair_z1 + 0.18), 0.24, 0.10, 0.28)

			# Sloped cheek rail collider
			var c_cs := CollisionShape3D.new()
			c_cs.name = "%sStairCurb_%sCol" % [side_tag, "R" if lr > 0.0 else "L"]
			var cbox := BoxShape3D.new()
			cbox.size = Vector3(curb_w + 0.06, curb_h + 0.45, slope_len)
			c_cs.shape = cbox
			c_cs.position = Vector3(cx_c, curb_y_mid + curb_h * 0.35, curb_z_mid)
			c_cs.rotation.x = slope_ang
			body.add_child(c_cs)

	st_stone.generate_normals()
	st_deck.generate_normals()
	st_marble.generate_normals()

	var stone_mi := MeshInstance3D.new()
	stone_mi.name = "BridgeEndGranitePlazas"
	stone_mi.mesh = st_stone.commit()
	stone_mi.material_override = stone_mat
	trans_root.add_child(stone_mi)

	var marble_mi := MeshInstance3D.new()
	marble_mi.name = "BridgeEndMarbleParapets"
	marble_mi.mesh = st_marble.commit()
	marble_mi.material_override = stone_mat
	trans_root.add_child(marble_mi)

	var deck_mi := MeshInstance3D.new()
	deck_mi.name = "BridgeEndSnowDecks"
	deck_mi.mesh = st_deck.commit()
	deck_mi.material_override = deck_mat
	trans_root.add_child(deck_mi)


func _build_bridge_end_islets(half_len: float, deck_end_y: float, stone_mat: Material) -> void:
	var mound_mat := _make_snow_material(Color(0.28, 0.30, 0.31), 0.86, 0.88, 0.34, 0.28, 0.22, 0.15)
	var roof_mat := _make_snow_material(Color(0.24, 0.28, 0.32), 0.62, 0.82, 0.38, 0.24, 0.35, 0.18)
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.46, 0.13, 0.11)
	pillar_mat.roughness = 0.65
	var pine_mat := _make_snow_material(Color(0.92, 0.94, 0.94), 0.90, 0.68, 0.56, 0.24, 0.34, 0.06)
	if pine_mat is ShaderMaterial:
		var ipm := pine_mat as ShaderMaterial
		ipm.set_shader_parameter("vertex_color_strength", 1.0)
		ipm.set_shader_parameter("noise_strength", 0.36)
		ipm.set_shader_parameter("micro_bump_strength", 0.16)
		ipm.set_shader_parameter("instance_tint_strength", 0.34)
		ipm.set_shader_parameter("instance_snow_strength", 0.14)

	# Left abutment islet (walkable snowy terrace seamlessly meeting West Bridgehead Plaza at y=deck_end_y)
	var left_center := Vector3(-half_len - 15.0, 0.0, -3.0)
	var left_islet := Node3D.new()
	left_islet.name = "WestAbutmentIslet"
	left_islet.position = left_center
	_bridge_root.add_child(left_islet)

	var left_mesh := _make_islet_mound_mesh(left_center, -1.0, half_len, deck_end_y, 21.0, 16.0, 4.08, 7)
	var left_mound := MeshInstance3D.new()
	left_mound.name = "WestIsletMoundMesh"
	left_mound.mesh = left_mesh
	left_mound.material_override = mound_mat
	left_islet.add_child(left_mound)
	_attach_islet_trimesh_collider(left_islet, left_mesh, "WestIsletCollider")

	var lpav_local := Vector3(-6.2, 0.0, -3.5)
	lpav_local.y = _sample_islet_world_y(left_center, -1.0, half_len, deck_end_y, 21.0, 16.0, 4.08, 7, left_center.x + lpav_local.x, left_center.z + lpav_local.z)
	_add_lakeside_pavilion(left_islet, lpav_local, 4.6, 5.2, pillar_mat, roof_mat, stone_mat)
	_dress_islet_shore_rocks(left_islet, 18.8, 13.8, 5, 81101)

	# Right abutment islet (Nanhu Island rocky snowy mound meeting East Bridgehead Plaza cleanly)
	var right_center := Vector3(half_len + 20.0, 0.0, -3.5)
	var right_islet := Node3D.new()
	right_islet.name = "NanhuIslet"
	right_islet.position = right_center
	_bridge_root.add_child(right_islet)

	var right_mesh := _make_islet_mound_mesh(right_center, 1.0, half_len, deck_end_y, 26.0, 19.5, 5.25, 13)
	var right_mound := MeshInstance3D.new()
	right_mound.name = "NanhuIsletMoundMesh"
	right_mound.mesh = right_mesh
	right_mound.material_override = mound_mat
	right_islet.add_child(right_mound)
	_attach_islet_trimesh_collider(right_islet, right_mesh, "NanhuIsletCollider")

	var rpav_local := Vector3(4.0, 0.0, -1.5)
	rpav_local.y = _sample_islet_world_y(right_center, 1.0, half_len, deck_end_y, 26.0, 19.5, 5.25, 13, right_center.x + rpav_local.x, right_center.z + rpav_local.z)
	_add_lakeside_pavilion(right_islet, rpav_local, 5.2, 6.0, pillar_mat, roof_mat, stone_mat)
	_dress_islet_shore_rocks(right_islet, 23.0, 17.2, 6, 81102)

	# Snow-flocked ancient Chinese oil pines on both islets (sampled on exact sculpted terrain, clear of plazas/stairs)
	var pine_mesh: Mesh = null
	var pscene := _load_glb_disk_first("res://assets/models/foliage/PineAncient_LOD.glb")
	if pscene != null:
		var stack_p: Array[Node] = [pscene]
		while not stack_p.is_empty():
			var cn: Node = stack_p.pop_back()
			if cn is MeshInstance3D and (cn as MeshInstance3D).mesh != null:
				pine_mesh = (cn as MeshInstance3D).mesh
				break
			for ch in cn.get_children():
				stack_p.append(ch)
		pscene.free()
	if pine_mesh == null:
		pine_mesh = _make_stylized_pine_mesh()
	var pine_transforms: Array[Transform3D] = []
	var pine_customs: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 171707

	# Pines around left islet
	for i in range(7):
		var ang := deg_to_rad(105.0 + float(i) * 30.0)
		var rad := rng.randf_range(9.0, 14.5)
		var wx := left_center.x + cos(ang) * rad
		var wz := left_center.z + sin(ang) * rad * 0.78
		if _is_in_bridge_clearance(wx, wz, half_len):
			continue
		var wy := _sample_islet_world_y(left_center, -1.0, half_len, deck_end_y, 21.0, 16.0, 4.08, 7, wx, wz)
		if wy < 0.35:
			continue
		var sc := rng.randf_range(0.68, 1.02)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.88, 1.15), sc))
		pine_transforms.append(Transform3D(b, Vector3(wx, wy - 0.18, wz)))
		pine_customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	# Pines around Nanhu islet
	for i in range(14):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(8.5, 19.5)
		var wx := right_center.x + cos(ang) * rad
		var wz := right_center.z + sin(ang) * rad * 0.78
		if _is_in_bridge_clearance(wx, wz, half_len):
			continue
		var wy := _sample_islet_world_y(right_center, 1.0, half_len, deck_end_y, 26.0, 19.5, 5.25, 13, wx, wz)
		if wy < 0.35:
			continue
		var sc := rng.randf_range(0.75, 1.22)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.90, 1.20), sc))
		pine_transforms.append(Transform3D(b, Vector3(wx, wy - 0.18, wz)))
		pine_customs.append(Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = pine_mesh
	mm.instance_count = pine_transforms.size()
	for i in range(pine_transforms.size()):
		mm.set_instance_transform(i, pine_transforms[i])
		mm.set_instance_custom_data(i, pine_customs[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BridgeIsletPines"
	mmi.multimesh = mm
	mmi.material_override = pine_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bridge_root.add_child(mmi)


func _is_in_bridge_clearance(wx: float, wz: float, half_len: float) -> bool:
	var ax := absf(wx)
	# Bridge deck & landing terrace clearance
	if ax >= half_len - 2.0 and ax <= half_len + 11.2 and absf(wz) <= 6.8:
		return true
	# +Z sweeping staircase clearance
	if ax >= half_len - 1.0 and ax <= half_len + 10.5 and wz >= 2.5 and wz <= 20.5:
		return true
	# Keep pavilion footprints clear
	if Vector2(wx + half_len + 21.2, wz + 6.5).length() < 5.6:
		return true
	if Vector2(wx - (half_len + 24.0), wz + 5.0).length() < 6.2:
		return true
	return false


func _attach_islet_trimesh_collider(parent: Node3D, mesh: ArrayMesh, col_name: String) -> void:
	if mesh == null:
		return
	var sb := StaticBody3D.new()
	sb.name = col_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surface_type", "snow")
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	parent.add_child(sb)


func _make_islet_mound_mesh(
	islet_center: Vector3,
	side_sign: float,
	half_len: float,
	deck_end_y: float,
	rx: float,
	rz: float,
	peak_h: float,
	seed_val: int
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 14
	var segs := 32
	for r in range(rings):
		var f0 := float(r) / float(rings)
		var f1 := float(r + 1) / float(rings)
		for s in range(segs):
			var a0 := float(s) / float(segs) * TAU
			var a1 := float(s + 1) / float(segs) * TAU
			var p00 := _sample_islet_pt(islet_center, side_sign, half_len, deck_end_y, rx, rz, peak_h, f0, a0, seed_val)
			var p10 := _sample_islet_pt(islet_center, side_sign, half_len, deck_end_y, rx, rz, peak_h, f1, a0, seed_val)
			var p11 := _sample_islet_pt(islet_center, side_sign, half_len, deck_end_y, rx, rz, peak_h, f1, a1, seed_val)
			var p01 := _sample_islet_pt(islet_center, side_sign, half_len, deck_end_y, rx, rz, peak_h, f0, a1, seed_val)
			_add_quad(st, p00, p01, p11, p10)
	st.generate_normals()
	return st.commit()


func _sample_islet_pt(
	islet_center: Vector3,
	side_sign: float,
	half_len: float,
	deck_end_y: float,
	rx: float,
	rz: float,
	peak_h: float,
	f: float,
	ang: float,
	seed_val: int
) -> Vector3:
	var wobble := 1.0 + 0.10 * sin(ang * 3.0 + float(seed_val)) + 0.06 * cos(ang * 5.0 - float(seed_val) * 0.7)
	var lx := cos(ang) * rx * f * wobble
	var lz := sin(ang) * rz * f * wobble
	var wx := islet_center.x + lx
	var wz := islet_center.z + lz
	var y: float
	if f >= 0.99:
		y = -1.6
	else:
		y = _sample_islet_world_y(islet_center, side_sign, half_len, deck_end_y, rx, rz, peak_h, seed_val, wx, wz)
	return Vector3(lx, y, lz)


func _sample_islet_world_y(
	islet_center: Vector3,
	side_sign: float,
	half_len: float,
	deck_end_y: float,
	rx: float,
	rz: float,
	peak_h: float,
	seed_val: int,
	wx: float,
	wz: float
) -> float:
	var lx := wx - islet_center.x
	var lz := wz - islet_center.z
	var ang := atan2(lz, lx)
	var wobble := 1.0 + 0.10 * sin(ang * 3.0 + float(seed_val)) + 0.06 * cos(ang * 5.0 - float(seed_val) * 0.7)
	var f := Vector2(lx / maxf(rx * wobble, 0.01), lz / maxf(rz * wobble, 0.01)).length()
	if f >= 1.0:
		return -1.6
	var base_y := lerpf(peak_h, -0.35, pow(clampf(f, 0.0, 1.0), 1.75)) + 0.20 * sin(ang * 2.0 + f * 3.0) * (1.0 - f)
	# Smooth flat walkable terrace blend right outside the bridgehead plaza opening (x=±83.2..±92, z in [-5..+5])
	var outer_x: float = side_sign * (half_len + 9.20)
	var dist_into_island: float = (wx - outer_x) * side_sign
	if dist_into_island >= -0.8 and dist_into_island <= 9.5 and absf(wz) <= 6.2:
		var bw_x := _smoothstep(-0.8, 1.2, dist_into_island) * (1.0 - _smoothstep(4.5, 9.5, dist_into_island))
		var bw_z := 1.0 - _smoothstep(2.6, 6.2, absf(wz))
		base_y = lerpf(base_y, deck_end_y - 0.04, bw_x * bw_z)

	# Depress cleanly below bridge deck corridor (|wx| <= 75.5) and plaza/+Z staircase footprint so zero snow pokes through!
	var ax := absf(wx)
	if ax <= half_len + 1.8 and absf(wz) <= 5.5:
		var dep_x := 1.0 - _smoothstep(half_len - 0.5, half_len + 1.8, ax)
		var dep_z := 1.0 - _smoothstep(4.2, 5.5, absf(wz))
		base_y = lerpf(base_y, -0.95, maxf(dep_x * dep_z, 0.0))
	if ax >= half_len - 1.5 and ax <= half_len + 9.6 and wz >= 3.2 and wz <= 20.5:
		var sdep_x := _smoothstep(half_len - 1.5, half_len + 0.5, ax) * (1.0 - _smoothstep(half_len + 7.6, half_len + 9.6, ax))
		var sdep_z := _smoothstep(3.2, 4.8, wz) * (1.0 - _smoothstep(17.5, 20.5, wz))
		base_y = lerpf(base_y, -0.95, sdep_x * sdep_z)
	return base_y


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


func _build_bridge_pier_ice_collars(b17_meta: Dictionary) -> void:
	var pier_xs: Array[float] = []
	var raw_xs: Variant = b17_meta.get("pier_x_positions", [])
	if raw_xs is Array and (raw_xs as Array).size() > 0:
		for xv in (raw_xs as Array):
			pier_xs.append(float(xv))
	else:
		for i in range(18):
			pier_xs.append(lerpf(-68.0, 68.0, float(i) / 17.0))

	# Single tapered octagonal wet-slush/snow collar mesh instanced across all piers (1 draw call)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	var rx_top := 1.45
	var rz_top := 4.85
	var rx_bot := 2.35
	var rz_bot := 5.75
	var y_top := 0.24
	var y_bot := -0.10
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU + PI / float(segs)
		var a1 := float(i + 1) / float(segs) * TAU + PI / float(segs)
		var b0 := Vector3(cos(a0) * rx_bot, y_bot, sin(a0) * rz_bot)
		var b1 := Vector3(cos(a1) * rx_bot, y_bot, sin(a1) * rz_bot)
		var t1 := Vector3(cos(a1) * rx_top, y_top, sin(a1) * rz_top)
		var t0 := Vector3(cos(a0) * rx_top, y_top, sin(a0) * rz_top)
		_add_quad(st, b1, b0, t0, t1)
	st.generate_normals()

	var collar_mat := _make_snow_material(
		Color(0.32, 0.37, 0.44), 0.92, 0.86, 0.36, 0.26, 0.35, 0.12,
		_tex_snow_diff, _tex_snow_nor, _tex_snow_rgh, Vector2(1.0, 1.0), 0.45, 0.32, 0.70
	)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = pier_xs.size()
	for i in range(pier_xs.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(pier_xs[i], 0.0, 0.0)))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BridgePierIceCollars"
	mmi.multimesh = mm
	mmi.material_override = collar_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bridge_root.add_child(mmi)


func _build_bridge_walkable_collider(b17_meta: Dictionary, half_len: float) -> float:
	var samples: Array[Vector2] = []
	var raw_s: Variant = b17_meta.get("deck_samples", [])
	if raw_s is Array and (raw_s as Array).size() >= 3:
		for item in (raw_s as Array):
			if item is Array and (item as Array).size() >= 2:
				samples.append(Vector2(float(item[0]), float(item[1])))
	else:
		for i in range(37):
			var px := lerpf(-half_len, half_len, float(i) / 36.0)
			samples.append(Vector2(px, _bridge_deck_y(px, half_len)))

	var deck_end_y := samples[0].y if samples.size() > 0 else _bridge_deck_y(-half_len, half_len)
	var deck_hw := float(b17_meta.get("deck_half_w", 3.10))
	var slab_h := 0.45
	var rail_h := 1.15
	var rail_thick := 0.45

	var body := StaticBody3D.new()
	body.name = "BridgeDeckWalkableCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface_type", "stone")
	_bridge_root.add_child(body)

	for i in range(samples.size() - 1):
		var p0 := Vector3(samples[i].x, samples[i].y, 0.0)
		var p1 := Vector3(samples[i + 1].x, samples[i + 1].y, 0.0)
		var chord := p1 - p0
		var seg_len := chord.length()
		if seg_len < 0.05:
			continue
		var slope_ang := atan2(chord.y, chord.x)
		var bs := Basis(Vector3.BACK, slope_ang)
		var up_v := (bs * Vector3.UP).normalized()
		var mid := (p0 + p1) * 0.5

		var deck_col := CollisionShape3D.new()
		deck_col.name = "BridgeDeckSeg_%02d" % i
		var box := BoxShape3D.new()
		box.size = Vector3(seg_len + 0.16, slab_h, deck_hw * 2.0)
		deck_col.shape = box
		deck_col.transform = Transform3D(bs, mid - up_v * (slab_h * 0.5))
		body.add_child(deck_col)

		# Twin parapet guard walls along full bridge span (plazas pick up seamlessly at ±74m!)
		for side in [-1.0, 1.0]:
			var rc := CollisionShape3D.new()
			rc.name = "BridgeRail_%02d_%s" % [i, "S" if side > 0 else "N"]
			var rbox := BoxShape3D.new()
			rbox.size = Vector3(seg_len + 0.12, rail_h, rail_thick)
			rc.shape = rbox
			rc.transform = Transform3D(bs, mid + up_v * (rail_h * 0.5) + Vector3(0.0, 0.0, side * (deck_hw + rail_thick * 0.5)))
			body.add_child(rc)
	return deck_end_y


func _wrap_b2_snow_model(
	model_root: Node,
	snow_max_op: float,
	snow_thresh: float,
	snow_amt: float,
	albedo_tint: Color = Color.WHITE,
	rough_v: float = 0.78
) -> void:
	if _snow_shader == null:
		return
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
					if std.resource_name.to_lower().contains("goldenfinial") or std.metallic > 0.75:
						continue
					var sm := ShaderMaterial.new()
					sm.shader = _snow_shader
					sm.set_shader_parameter("albedo_color", std.albedo_color * albedo_tint)
					sm.set_shader_parameter("roughness_val", rough_v)
					sm.set_shader_parameter("metallic_val", 1.0 if std.roughness_texture != null else std.metallic)
					sm.set_shader_parameter("orm_packed", std.roughness_texture != null)
					sm.set_shader_parameter("snow_amount", snow_amt)
					sm.set_shader_parameter("snow_max_opacity", snow_max_op)
					sm.set_shader_parameter("snow_threshold", snow_thresh)
					sm.set_shader_parameter("snow_softness", 0.22)
					sm.set_shader_parameter("snow_color", Vector3(0.92, 0.95, 0.99))
					sm.set_shader_parameter("glint_strength", 0.14)
					sm.set_shader_parameter("noise_scale", 0.30)
					sm.set_shader_parameter("snow_uv_scale", 0.24)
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
		for ch in cur.get_children():
			stack.append(ch)


func _dress_islet_shore_rocks(islet: Node3D, rx: float, rz: float, count: int, seed_v: int) -> void:
	var raw := _load_glb_disk_first(TAIHU_CLIFF_GLB_PATH)
	if raw == null:
		return
	var rmesh: Mesh = null
	var stack: Array[Node] = [raw]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			rmesh = (cur as MeshInstance3D).mesh.duplicate() as Mesh
			break
		for ch in cur.get_children():
			stack.append(ch)
	raw.free()
	if rmesh == null:
		return
	for s in range(rmesh.get_surface_count()):
		var sm := rmesh.surface_get_material(s)
		if sm is StandardMaterial3D:
			var std := sm as StandardMaterial3D
			var sh := _make_snow_material(Color(0.86, 0.87, 0.89) * std.albedo_color, 0.86, 0.78, 0.56, 0.22, 0.30, 0.12, std.albedo_texture, std.normal_texture, std.roughness_texture)
			if sh is ShaderMaterial:
				(sh as ShaderMaterial).set_shader_parameter("orm_packed", std.roughness_texture != null)
				(sh as ShaderMaterial).set_shader_parameter("metallic_val", 1.0 if std.roughness_texture != null else std.metallic)
				(sh as ShaderMaterial).set_shader_parameter("snow_max_opacity", 0.72)
			rmesh.surface_set_material(s, sh)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rmesh
	mm.instance_count = count
	for i in range(count):
		var ang := float(i) / float(count) * TAU + rng.randf_range(-0.35, 0.35)
		var px := cos(ang) * rx * rng.randf_range(0.82, 1.05)
		var pz := sin(ang) * rz * rng.randf_range(0.82, 1.05)
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(0.0, TAU), rng.randf_range(-0.1, 0.1))).scaled(Vector3(rng.randf_range(0.9, 1.6), rng.randf_range(0.32, 0.58), rng.randf_range(0.9, 1.5)))
		mm.set_instance_transform(i, Transform3D(bs, Vector3(px, rng.randf_range(-0.9, -0.35), pz)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "IsletShoreRocks_MM"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	islet.add_child(mmi)


func _add_lakeside_pavilion(
	parent: Node3D,
	pos: Vector3,
	radius: float,
	height: float,
	pillar_mat: Material,
	roof_mat: Material,
	stone_mat: Material
) -> void:
	var pav := Node3D.new()
	pav.position = pos
	parent.add_child(pav)

	var kuoru := _load_glb_disk_first(KUORU_PAV_GLB_PATH)
	if kuoru != null:
		# Grounded octagonal granite foundation plinth extending -1.8m down into sculpted islet
		var k_plinth := MeshInstance3D.new()
		k_plinth.name = "KuoruFoundationPlinth"
		var kc := CylinderMesh.new()
		kc.top_radius = radius * 0.86
		kc.bottom_radius = radius * 0.96
		kc.height = 1.88
		kc.radial_segments = 8
		k_plinth.mesh = kc
		k_plinth.position = Vector3(0.0, -0.86, 0.0)
		k_plinth.material_override = stone_mat
		pav.add_child(k_plinth)

		var k_sb := StaticBody3D.new()
		k_sb.name = "KuoruPavilionCollider"
		k_sb.collision_layer = 1
		k_sb.collision_mask = 0
		k_sb.set_meta("surface_type", "stone")
		var k_cs := CollisionShape3D.new()
		var k_cyl := CylinderShape3D.new()
		k_cyl.radius = radius * 0.82
		k_cyl.height = 6.5
		k_cs.shape = k_cyl
		k_cs.position = Vector3(0.0, 2.4, 0.0)
		k_sb.add_child(k_cs)
		pav.add_child(k_sb)

		kuoru.name = "KuoruPavilionGLB"
		kuoru.scale = Vector3.ONE * (radius / 5.1)
		_wrap_b2_snow_model(kuoru, 0.68, 0.54, 0.80)
		pav.add_child(kuoru)

		var kmeta_abs := ProjectSettings.globalize_path(KUORU_PAV_META_PATH)
		var e1_y := 4.21
		var e1_r := 3.6
		var e2_y := 6.30
		var e2_r := 2.7
		if FileAccess.file_exists(kmeta_abs):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(kmeta_abs))
			if parsed is Dictionary:
				var e1: Dictionary = (parsed as Dictionary).get("eave1", {})
				var e2: Dictionary = (parsed as Dictionary).get("eave2", {})
				e1_y = float(e1.get("y", e1_y))
				e1_r = (float(e1.get("half_x", e1_r)) + float(e1.get("half_y", e1_r))) * 0.44
				e2_y = float(e2.get("y", e2_y))
				e2_r = (float(e2.get("half_x", e2_r)) + float(e2.get("half_y", e2_r))) * 0.44
		var st_kg := SurfaceTool.new()
		st_kg.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ring in [[e1_y, e1_r, 0.34], [e2_y, e2_r, 0.28]]:
			var ry: float = ring[0]
			var rr: float = ring[1]
			var rh: float = ring[2]
			for i in range(8):
				var a0 := float(i) / 8.0 * TAU + PI / 8.0
				var a1 := float(i + 1) / 8.0 * TAU + PI / 8.0
				_add_quad(st_kg, Vector3(cos(a1) * rr, ry - rh * 0.5, sin(a1) * rr), Vector3(cos(a0) * rr, ry - rh * 0.5, sin(a0) * rr), Vector3(cos(a0) * rr, ry + rh * 0.5, sin(a0) * rr), Vector3(cos(a1) * rr, ry + rh * 0.5, sin(a1) * rr))
		st_kg.generate_normals()
		var glow_mi := MeshInstance3D.new()
		glow_mi.name = "KuoruEavesGlow"
		glow_mi.mesh = st_kg.commit()
		glow_mi.material_override = _pavilion_glow_mat
		glow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow_mi.visible = false
		kuoru.add_child(glow_mi)
		_kuoru_glow_nodes.append(glow_mi)
		return

	# Fallback procedural octagonal pavilion (only if KuoruPavilion.glb missing)

	# Stone plinth
	var st_plinth := SurfaceTool.new()
	st_plinth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_oct_prism(st_plinth, Vector3(0.0, 0.3, 0.0), radius * 0.92, radius * 0.88, 1.2)
	st_plinth.generate_normals()
	var plinth_mi := MeshInstance3D.new()
	plinth_mi.mesh = st_plinth.commit()
	plinth_mi.material_override = stone_mat
	pav.add_child(plinth_mi)

	# 8 vermilion columns
	var st_col := SurfaceTool.new()
	st_col.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_h := height * 0.56
	for i in range(8):
		var ang := float(i) / 8.0 * TAU + PI / 8.0
		var cp := Vector3(cos(ang) * radius * 0.68, 0.9 + col_h * 0.5, sin(ang) * radius * 0.68)
		_append_box(st_col, cp, Vector3(0.28, col_h, 0.28))
	st_col.generate_normals()
	var col_mi := MeshInstance3D.new()
	col_mi.mesh = st_col.commit()
	col_mi.material_override = pillar_mat
	pav.add_child(col_mi)

	# Swept upturned octagonal snow roof
	var st_roof := SurfaceTool.new()
	st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_curved_oct_roof(st_roof, 0.9 + col_h, radius * 1.18, 0.15, height * 0.58)
	st_roof.generate_normals()
	var roof_mi := MeshInstance3D.new()
	roof_mi.mesh = st_roof.commit()
	roof_mi.material_override = roof_mat
	pav.add_child(roof_mi)

	# Subtle warm night lantern glow band tucked under the eaves
	var st_g := SurfaceTool.new()
	st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_oct_prism(st_g, Vector3(0.0, 0.9 + col_h - 0.25, 0.0), radius * 0.74, radius * 0.74, 0.42)
	st_g.generate_normals()
	var glow_mi := MeshInstance3D.new()
	glow_mi.mesh = st_g.commit()
	glow_mi.material_override = _pavilion_glow_mat
	glow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pav.add_child(glow_mi)


# ------------------------------------------------------------------------------
# Western Hills (西山) Encircling Distant Mountain Ridges & Far Lake Shoreline
# ------------------------------------------------------------------------------

func _build_western_hills() -> void:
	if _hills_root == null:
		return
	for c in _hills_root.get_children():
		c.queue_free()
	_hill_materials.clear()

	# Center ridges around mid-lake so the whole 360-degree horizon is gracefully framed
	var center := Vector2(110.0, -140.0)

	# Layer 1: Mid-far snow-covered foothills & far lake shoreline (winter-forest PBR + cliff rock on steep slopes)
	var mat_near := _make_snow_material(
		Color(0.78, 0.78, 0.78), 0.94, 0.52, 0.78, 0.26, 0.09, 0.0,
		_tex_forest_diff, _tex_forest_nor, _tex_forest_rgh, Vector2(1.0, 1.0), 1.0, 0.06, 0.75
	)
	if mat_near is ShaderMaterial:
		var mn := mat_near as ShaderMaterial
		if _tex_rock_diff != null:
			mn.set_shader_parameter("cliff_texture", _tex_rock_diff)
		mn.set_shader_parameter("cliff_blend_strength", 0.90)
		mn.set_shader_parameter("cliff_slope_start", 0.68)
		mn.set_shader_parameter("cliff_slope_end", 0.94)
		mn.set_shader_parameter("cliff_world_scale", 0.022)
		mn.set_shader_parameter("noise_strength", 0.44)
		_hill_materials.append(mn)
	var mesh_near := _build_horizon_ridge_ring(center, 455.0, 565.0, 18.0, 48.0, 128, 1.0)
	var mi_near := MeshInstance3D.new()
	mi_near.name = "WesternFoothillsRing"
	mi_near.mesh = mesh_near
	mi_near.material_override = mat_near
	mi_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hills_root.add_child(mi_near)

	# Layer 2: Majestic far Western Hills misty mountain ridge silhouette
	var mat_far := _make_snow_material(
		Color(0.80, 0.80, 0.80), 0.95, 0.60, 0.80, 0.28, 0.055, 0.0,
		_tex_forest_diff, _tex_forest_nor, _tex_forest_rgh, Vector2(1.0, 1.0), 0.8, 0.035, 0.55
	)
	if mat_far is ShaderMaterial:
		var mf := mat_far as ShaderMaterial
		if _tex_rock_diff != null:
			mf.set_shader_parameter("cliff_texture", _tex_rock_diff)
		mf.set_shader_parameter("cliff_blend_strength", 0.86)
		mf.set_shader_parameter("cliff_slope_start", 0.70)
		mf.set_shader_parameter("cliff_slope_end", 0.96)
		mf.set_shader_parameter("cliff_world_scale", 0.014)
		mf.set_shader_parameter("noise_strength", 0.38)
		_hill_materials.append(mf)
	var mesh_far := _build_horizon_ridge_ring(center, 585.0, 810.0, 46.0, 152.0, 144, 2.3)
	var mi_far := MeshInstance3D.new()
	mi_far.name = "WesternHillsFarRange"
	mi_far.mesh = mesh_far
	mi_far.material_override = mat_far
	mi_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hills_root.add_child(mi_far)


func _build_horizon_ridge_ring(
	center: Vector2,
	r_inner: float,
	r_outer: float,
	h_min: float,
	h_max: float,
	ang_segs: int,
	phase_seed: float
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Radial cross-section: inner base below ice -> rising slope -> ridge crest -> back slope below ice
	var rad_steps := 5
	var rad_fracs: Array[float] = [0.0, 0.24, 0.52, 0.78, 1.0]
	var height_prof: Array[float] = [-4.0, 0.38, 1.0, 0.52, -6.0]

	var grid: Array = []
	for a_i in range(ang_segs + 1):
		var u := float(a_i) / float(ang_segs)
		var ang := u * TAU
		var dir_x := sin(ang)
		var dir_z := -cos(ang)

		# Azimuthal artistic envelope:
		# - Keep a graceful lower saddle directly behind Longevity Hill (~24..46 deg)
		#   so Foxiangge's spire cuts cleanly into the sky (matching 05/06/07 refs).
		# - Build picturesque multi-peak Western Hills along the West/NW (-110..+12 deg)
		#   and East (+55..+145 deg) horizons.
		var deg := rad_to_deg(ang)
		if deg > 180.0:
			deg -= 360.0

		var saddle_dist := absf(deg - 33.0)
		var foxiangge_saddle := _smoothstep(8.0, 28.0, saddle_dist)
		var west_boost := 0.55 + 0.45 * exp(-pow((deg + 35.0) / 52.0, 2.0))
		var east_boost := 0.35 * exp(-pow((deg - 78.0) / 42.0, 2.0))
		var back_damp := 0.48 + 0.52 * _smoothstep(105.0, 65.0, absf(deg))

		# Layered deterministic harmonic mountain silhouette
		var n := (
			0.44 * sin(ang * 5.0 + phase_seed * 1.7)
			+ 0.26 * sin(ang * 11.0 - phase_seed * 2.3)
			+ 0.18 * cos(ang * 19.0 + phase_seed * 0.9)
			+ 0.12 * sin(ang * 31.0 + phase_seed * 3.1)
		)
		var ridge_t := clampf(0.5 + 0.5 * n, 0.0, 1.0)
		var env := (0.28 + 0.72 * foxiangge_saddle) * clampf(west_boost + east_boost, 0.45, 1.15) * back_damp
		var peak_h := lerpf(h_min, h_max, ridge_t) * env

		var r_wobble := 1.0 + 0.06 * sin(ang * 7.0 + phase_seed) + 0.03 * cos(ang * 13.0)
		var row: Array[Vector3] = []
		for r_i in range(rad_steps):
			var rr := lerpf(r_inner, r_outer, rad_fracs[r_i]) * r_wobble
			var py: float
			if r_i == 0 or r_i == rad_steps - 1:
				py = height_prof[r_i]
			else:
				var slope_var := 1.0 + 0.12 * sin(ang * 17.0 + float(r_i) * 1.9 + phase_seed)
				py = maxf(2.0, peak_h * height_prof[r_i] * slope_var)
			row.append(Vector3(center.x + dir_x * rr, py, center.y + dir_z * rr))
		grid.append(row)

	for a_i in range(ang_segs):
		var row0: Array = grid[a_i]
		var row1: Array = grid[a_i + 1]
		for r_i in range(rad_steps - 1):
			# Winding so normals point inward/upward toward the lake & viewer
			_add_quad_world_uv(st, row0[r_i], row1[r_i], row1[r_i + 1], row0[r_i + 1], 0.03)

	st.generate_normals()
	return st.commit()


# ------------------------------------------------------------------------------
# Geometry Helpers
# ------------------------------------------------------------------------------

func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	# Godot 4 front faces use clockwise (CW) winding when viewed from outside:
	# caller supplies (bottom-left, bottom-right, top-right, top-left) -> normal = (p1 - p0) x (p3 - p0)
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


func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := center
	# +Z
	_add_quad(st, c + Vector3(-hx, -hy, hz), c + Vector3(hx, -hy, hz), c + Vector3(hx, hy, hz), c + Vector3(-hx, hy, hz))
	# -Z
	_add_quad(st, c + Vector3(hx, -hy, -hz), c + Vector3(-hx, -hy, -hz), c + Vector3(-hx, hy, -hz), c + Vector3(hx, hy, -hz))
	# +X
	_add_quad(st, c + Vector3(hx, -hy, hz), c + Vector3(hx, -hy, -hz), c + Vector3(hx, hy, -hz), c + Vector3(hx, hy, hz))
	# -X
	_add_quad(st, c + Vector3(-hx, -hy, -hz), c + Vector3(-hx, -hy, hz), c + Vector3(-hx, hy, hz), c + Vector3(-hx, hy, -hz))
	# +Y
	_add_quad(st, c + Vector3(-hx, hy, hz), c + Vector3(hx, hy, hz), c + Vector3(hx, hy, -hz), c + Vector3(-hx, hy, -hz))
	# -Y
	_add_quad(st, c + Vector3(-hx, -hy, -hz), c + Vector3(hx, -hy, -hz), c + Vector3(hx, -hy, hz), c + Vector3(-hx, -hy, hz))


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
		# Top cap fan (CW when viewed from +Y -> upward normal)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(center + Vector3(0.0, hy, 0.0))
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(t0)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(t1)


func _append_curved_oct_roof(
	st: SurfaceTool,
	base_y: float,
	r_outer: float,
	r_inner: float,
	height: float
) -> void:
	var rings := 5
	for r in range(rings):
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		# Concave swept imperial curve with slight upturned eave tip
		var rad0 := lerpf(r_outer, r_inner, t0)
		var rad1 := lerpf(r_outer, r_inner, t1)
		var y0 := base_y + height * pow(t0, 1.55) + (0.28 * pow(1.0 - t0, 3.0))
		var y1 := base_y + height * pow(t1, 1.55) + (0.28 * pow(1.0 - t1, 3.0))
		for i in range(8):
			var a0 := float(i) / 8.0 * TAU + PI / 8.0
			var a1 := float(i + 1) / 8.0 * TAU + PI / 8.0
			var p00 := Vector3(cos(a0) * rad0, y0, sin(a0) * rad0)
			var p10 := Vector3(cos(a1) * rad0, y0, sin(a1) * rad0)
			var p11 := Vector3(cos(a1) * rad1, y1, sin(a1) * rad1)
			var p01 := Vector3(cos(a0) * rad1, y1, sin(a0) * rad1)
			_add_quad(st, p10, p00, p01, p11)


func _make_stylized_pine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 171707
	# Flared, ragged Chinese winter pine canopy tiers (matching the hillside pine silhouette)
	var tiers: Array = [
		[1.10, 2.55, 0.85, 1.60],
		[2.10, 2.25, 0.70, 1.55],
		[3.05, 1.85, 0.52, 1.48],
		[3.95, 1.35, 0.34, 1.40],
		[4.80, 0.85, 0.18, 1.25],
	]
	for t_info in tiers:
		var y_base: float = t_info[0]
		var r_bot: float = t_info[1]
		var r_top: float = t_info[2]
		var h: float = t_info[3]
		var segs := 9
		var rot_off := rng.randf_range(0.0, TAU)
		for s in range(segs):
			var a0 := float(s) / float(segs) * TAU + rot_off
			var a1 := float(s + 1) / float(segs) * TAU + rot_off
			var jag0 := 0.80 + 0.32 * absf(sin(a0 * 2.5 + y_base * 1.7))
			var jag1 := 0.80 + 0.32 * absf(sin(a1 * 2.5 + y_base * 1.7))
			var droop0 := -0.18 + 0.34 * rng.randf()
			var droop1 := -0.18 + 0.34 * rng.randf()
			var b0 := Vector3(cos(a0) * r_bot * jag0, y_base + droop0, sin(a0) * r_bot * jag0)
			var b1 := Vector3(cos(a1) * r_bot * jag1, y_base + droop1, sin(a1) * r_bot * jag1)
			var t0 := Vector3(cos(a0) * r_top, y_base + h, sin(a0) * r_top)
			var t1 := Vector3(cos(a1) * r_top, y_base + h, sin(a1) * r_top)
			_add_quad(st, b1, b0, t0, t1)
	# Trunk
	_append_oct_prism(st, Vector3(0.0, 1.2, 0.0), 0.34, 0.18, 2.8)
	st.generate_normals()
	return st.commit()


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if is_equal_approx(edge0, edge1):
		return 0.0 if x < edge0 else 1.0
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
