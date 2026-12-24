@tool
extends RefCounted
class_name AssetCatalog

## Unified .glb hot-swap loader & PBR map discovery helper for Summer Palace Snow (V2.1).
## Features:
## - Canonical slot mapping for drop-in .glb assets (props, foliage, landmarks, characters)
## - Automatic target-height normalization + bottom-center grounding to y = 0.0
## - Optional collision body generation matching normalized AABB
## - Automatic snow_accumulate.gdshader wrapping:
##   * Preserves .glb embedded diffuse / normal / roughness textures when present
##   * Falls back to Poly Haven granite/marble PBR + snow for untextured sculpted .glbs (e.g. stone_lion.glb)
## - Cached normalized ArrayMesh extraction for ultra-fast MultiMeshInstance3D GPU instancing

const SHADER_SNOW_ACCUM := "res://assets/shaders/snow_accumulate.gdshader"
const SHADER_MARBLE_STONE := "res://assets/shaders/marble_stone.gdshader"
const SHADER_WILLOW_WIND := "res://assets/shaders/willow_wind.gdshader"

static var SLOT_PATHS: Dictionary = {
	"stone_lion": "res://assets/models/props/stone_lion.glb",
	"taihu_rock": "res://assets/models/props/taihu_rock.glb",
	"rock_garden_01": "res://assets/models/props/rock_garden_01.glb",
	"rock_boulder_01": "res://assets/models/props/rock_boulder_01.glb",
	"rock_shore_01": "res://assets/models/props/rock_shore_01.glb",
	"palace_lantern": "res://assets/models/props/palace_lantern.glb",
	"weeping_willow": "res://assets/models/foliage/weeping_willow.glb",
	"snow_pine": "res://assets/models/foliage/snow_pine.glb",
	"marble_boat": "res://assets/models/landmarks/marble_boat.glb",
	"winter_walker": "res://assets/models/characters/winter_walker.glb",
}

static var _scene_cache: Dictionary = {}
static var _mesh_data_cache: Dictionary = {}
static var _pbr_dir_cache: Dictionary = {}
static var _shader_uniform_cache: Dictionary = {}


static func resolve_path(slot_or_path: String) -> String:
	if SLOT_PATHS.has(slot_or_path):
		return String(SLOT_PATHS[slot_or_path])
	return slot_or_path


static func has_asset(slot_or_path: String) -> bool:
	var path := resolve_path(slot_or_path)
	if path == "":
		return false
	if ResourceLoader.exists(path):
		return true
	var abs_path := ProjectSettings.globalize_path(path)
	return FileAccess.file_exists(abs_path)


static func _load_packed_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		var cached: Variant = _scene_cache[path]
		if cached is PackedScene:
			return cached
	if not ResourceLoader.exists(path):
		return null
	var res := load(path)
	if res is PackedScene:
		_scene_cache[path] = res
		return res as PackedScene
	return null


static func _get_snow_shader() -> Shader:
	if ResourceLoader.exists(SHADER_SNOW_ACCUM):
		var res := load(SHADER_SNOW_ACCUM)
		if res is Shader:
			return res as Shader
	return null


static func _get_marble_shader() -> Shader:
	if ResourceLoader.exists(SHADER_MARBLE_STONE):
		var res := load(SHADER_MARBLE_STONE)
		if res is Shader:
			return res as Shader
	return null


static func _get_willow_shader() -> Shader:
	if ResourceLoader.exists(SHADER_WILLOW_WIND):
		var res := load(SHADER_WILLOW_WIND)
		if res is Shader:
			return res as Shader
	return null


static func build_willow_veil_material(src_mat: Material, options: Dictionary = {}) -> Material:
	var tex: Texture2D = null
	var base_col := Color(0.48, 0.45, 0.40, 1.0)
	if src_mat is BaseMaterial3D:
		var bm := src_mat as BaseMaterial3D
		if bm.albedo_texture != null:
			tex = bm.albedo_texture
		base_col = bm.albedo_color

	var alpha_scissor := float(options.get("alpha_scissor", 0.22))
	# Untextured 3D sculpted twig strands (like Blender weeping_willow.glb WillowVeil) must stay opaque!
	if tex == null:
		alpha_scissor = 0.0

	var sh := _get_willow_shader()
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		var unames := get_shader_uniform_names(sh)
		if tex != null:
			set_shader_param_safe(sm, unames, "albedo_texture", tex)
		set_shader_param_safe(sm, unames, "albedo_color", base_col)
		set_shader_param_safe(sm, unames, "frost_color", Vector3(0.92, 0.95, 1.0))
		set_shader_param_safe(sm, unames, "frost_amount", float(options.get("frost_amount", 0.66)))
		set_shader_param_safe(sm, unames, "tip_frost_boost", 0.34)
		set_shader_param_safe(sm, unames, "wind_strength", float(options.get("wind_strength", 0.14)))
		set_shader_param_safe(sm, unames, "wind_speed", 1.05)
		set_shader_param_safe(sm, unames, "wind_direction", Vector2(0.82, 0.57))
		set_shader_param_safe(sm, unames, "sway_uv_power", 1.35)
		set_shader_param_safe(sm, unames, "use_vertex_color_mask", false)
		set_shader_param_safe(sm, unames, "roughness_val", 0.80)
		set_shader_param_safe(sm, unames, "alpha_scissor_threshold", alpha_scissor)
		set_shader_param_safe(sm, unames, "backlight_strength", 0.26)
		return sm

	var pbr := StandardMaterial3D.new()
	if tex != null:
		pbr.albedo_texture = tex
		pbr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		pbr.alpha_scissor_threshold = alpha_scissor
	pbr.albedo_color = base_col
	pbr.roughness = 0.80
	pbr.cull_mode = BaseMaterial3D.CULL_DISABLED
	return pbr


static func _is_willow_veil_surface(mi: MeshInstance3D, src_mat: Material) -> bool:
	var n_low := String(mi.name).to_lower()
	if n_low.find("veil") != -1 or n_low.find("strand") != -1 or n_low.find("foliage") != -1:
		return true
	if src_mat != null:
		var m_low := String(src_mat.resource_name).to_lower()
		if m_low.find("veil") != -1 or m_low.find("strand") != -1 or m_low.find("foliage") != -1:
			return true
	return false


static func get_shader_uniform_names(sh: Shader) -> Dictionary:
	if sh == null:
		return {}
	var sid := sh.get_instance_id()
	if _shader_uniform_cache.has(sid):
		return _shader_uniform_cache[sid]
	var names: Dictionary = {}
	for u in sh.get_shader_uniform_list():
		if u is Dictionary and u.has("name"):
			names[String(u["name"])] = true
	_shader_uniform_cache[sid] = names
	return names


static func set_shader_param_safe(sm: ShaderMaterial, uniform_names: Dictionary, param: String, value: Variant) -> void:
	if sm == null or value == null:
		return
	if uniform_names.is_empty() or uniform_names.has(param):
		sm.set_shader_parameter(param, value)


# -------------------------------------------------------------------------
# PBR Texture Discovery (safe standalone + auto-picks up @shaders-world maps)
# -------------------------------------------------------------------------

## Finds companion normal/roughness maps next to a texture, e.g. tex_stone_floor.jpeg -> tex_stone_floor_normal.png
static func find_companion_texture(base_tex_path: String, suffix: String) -> Texture2D:
	if base_tex_path == "":
		return null
	var base_no_ext := base_tex_path.get_basename()
	for ext in [".png", ".jpg", ".jpeg", ".webp"]:
		var candidate := "%s_%s%s" % [base_no_ext, suffix, ext]
		if ResourceLoader.exists(candidate):
			var loaded := load(candidate)
			if loaded is Texture2D:
				return loaded as Texture2D
	return null


## Discovers Poly Haven / PBR texture set inside a directory:
## Returns { "albedo": Texture2D?, "normal": Texture2D?, "roughness": Texture2D?, "arm": Texture2D? }
static func discover_pbr_set(dir_path: String) -> Dictionary:
	if _pbr_dir_cache.has(dir_path):
		return _pbr_dir_cache[dir_path]

	var result: Dictionary = {
		"albedo": null,
		"normal": null,
		"roughness": null,
		"arm": null,
	}

	var dir := DirAccess.open(dir_path)
	if dir == null:
		_pbr_dir_cache[dir_path] = result
		return result

	var files: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir():
			var low := fname.to_lower()
			if low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg") or low.ends_with(".webp"):
				files.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	files.sort()

	for f in files:
		var low := f.to_lower()
		var full := dir_path.path_join(f)
		if not ResourceLoader.exists(full):
			continue
		if result["albedo"] == null and (low.find("diff") != -1 or low.find("albedo") != -1 or low.find("color") != -1 or low.find("base") != -1):
			var tex := load(full)
			if tex is Texture2D:
				result["albedo"] = tex
		elif result["normal"] == null and (low.find("nor_gl") != -1 or low.find("normal") != -1 or low.find("_nor") != -1):
			var tex := load(full)
			if tex is Texture2D:
				result["normal"] = tex
		elif result["roughness"] == null and (low.find("rough") != -1):
			var tex := load(full)
			if tex is Texture2D:
				result["roughness"] = tex
		elif result["arm"] == null and (low.find("_arm") != -1 or low.find("orm") != -1):
			var tex := load(full)
			if tex is Texture2D:
				result["arm"] = tex

	# If no dedicated roughness map exists, ARM texture's green channel works as fallback roughness texture
	if result["roughness"] == null and result["arm"] != null:
		result["roughness"] = result["arm"]

	_pbr_dir_cache[dir_path] = result
	return result


static func get_snow_normal_texture() -> Texture2D:
	var snow_set := discover_pbr_set("res://assets/textures/pbr/snow")
	if snow_set["normal"] is Texture2D:
		return snow_set["normal"] as Texture2D
	return null


# -------------------------------------------------------------------------
# Snow Shader Wrapper for Imported .glb Materials
# -------------------------------------------------------------------------

static func build_snow_material_for_surface(src_mat: Material, options: Dictionary = {}) -> Material:
	var sh := _get_snow_shader()
	var preset: String = String(options.get("pbr_preset", "auto"))
	var tint: Color = options.get("albedo_tint", Color.WHITE)
	var default_color: Color = options.get("fallback_color", Color(0.76, 0.74, 0.70, 1.0))
	var snow_amount: float = float(options.get("snow_amount", 0.74))
	var snow_threshold: float = float(options.get("snow_threshold", 0.50))
	var snow_softness: float = float(options.get("snow_softness", 0.24))
	var noise_scale: float = float(options.get("noise_scale", 0.72))
	var glint_strength: float = float(options.get("glint_strength", 0.14))
	var uv_scale: Vector2 = options.get("uv_scale", Vector2.ONE)
	var normal_scale: float = float(options.get("normal_scale", 1.0))
	var roughness_val: float = float(options.get("roughness_val", 0.76))

	var alb_tex: Texture2D = null
	var nor_tex: Texture2D = null
	var rgh_tex: Texture2D = null
	var base_col := default_color

	if src_mat is BaseMaterial3D:
		var bm := src_mat as BaseMaterial3D
		if bm.albedo_texture != null:
			alb_tex = bm.albedo_texture
			base_col = bm.albedo_color * tint
		else:
			base_col = default_color * tint
		if bm.normal_texture != null:
			nor_tex = bm.normal_texture
			normal_scale = bm.normal_scale if bm.normal_enabled else normal_scale
		if bm.roughness_texture != null:
			rgh_tex = bm.roughness_texture
		roughness_val = bm.roughness

	# Bare/untextured sculpted .glb (such as Tripo stone_lion.glb) -> attach Poly Haven granite/marble PBR if available!
	var force_pbr: bool = bool(options.get("force_pbr_if_untextured", true))
	if alb_tex == null and force_pbr:
		var pbr_dir := "res://assets/textures/pbr/granite"
		if preset == "wood":
			pbr_dir = "res://assets/textures/pbr/wood"
		elif preset == "bark":
			pbr_dir = "res://assets/textures/pbr/bark"
		var pbr_set := discover_pbr_set(pbr_dir)
		if preset == "marble":
			# Match carved Beijing white marble (汉白玉) balustrade albedo cleanly while adding real granite normal + roughness micro-grain!
			base_col = default_color * tint
			uv_scale = Vector2(2.4, 2.4)
		elif pbr_set["albedo"] is Texture2D:
			alb_tex = pbr_set["albedo"] as Texture2D
			base_col = default_color * tint
		if nor_tex == null and pbr_set["normal"] is Texture2D:
			nor_tex = pbr_set["normal"] as Texture2D
		if rgh_tex == null and pbr_set["roughness"] is Texture2D:
			rgh_tex = pbr_set["roughness"] as Texture2D

	# Carved white marble / stone (stone lions, balustrade): dedicated triplanar weathering shader
	if preset == "marble":
		var msh := _get_marble_shader()
		if msh != null:
			var mm := ShaderMaterial.new()
			mm.shader = msh
			var munames := get_shader_uniform_names(msh)
			var marble_set := discover_pbr_set("res://assets/textures/pbr/marble")
			var granite_set := discover_pbr_set("res://assets/textures/pbr/granite")
			var stone_set: Dictionary = marble_set if marble_set["albedo"] is Texture2D else granite_set
			var snow_set_m := discover_pbr_set("res://assets/textures/pbr/snow")
			if stone_set["albedo"] is Texture2D:
				set_shader_param_safe(mm, munames, "albedo_texture", stone_set["albedo"])
			if stone_set["normal"] is Texture2D:
				set_shader_param_safe(mm, munames, "normal_texture", stone_set["normal"])
			if stone_set["roughness"] is Texture2D:
				set_shader_param_safe(mm, munames, "roughness_texture", stone_set["roughness"])
			if snow_set_m["normal"] is Texture2D:
				set_shader_param_safe(mm, munames, "snow_normal_texture", snow_set_m["normal"])
			if snow_set_m["albedo"] is Texture2D:
				set_shader_param_safe(mm, munames, "snow_albedo_texture", snow_set_m["albedo"])
			if snow_set_m["roughness"] is Texture2D:
				set_shader_param_safe(mm, munames, "snow_roughness_texture", snow_set_m["roughness"])
			set_shader_param_safe(mm, munames, "albedo_color", base_col)
			set_shader_param_safe(mm, munames, "roughness_val", roughness_val)
			set_shader_param_safe(mm, munames, "normal_scale", normal_scale)
			set_shader_param_safe(mm, munames, "triplanar_scale", float(options.get("triplanar_scale", 1.25)))
			set_shader_param_safe(mm, munames, "grime_strength", float(options.get("grime_strength", 0.55)))
			set_shader_param_safe(mm, munames, "snow_amount", snow_amount)
			set_shader_param_safe(mm, munames, "snow_threshold", snow_threshold)
			set_shader_param_safe(mm, munames, "snow_softness", snow_softness)
			set_shader_param_safe(mm, munames, "snow_color", Vector3(0.92, 0.95, 0.99))
			set_shader_param_safe(mm, munames, "snow_shadow_tint", Vector3(0.76, 0.84, 0.94))
			set_shader_param_safe(mm, munames, "glint_strength", glint_strength)
			set_shader_param_safe(mm, munames, "noise_scale", noise_scale)
			set_shader_param_safe(mm, munames, "micro_bump_strength", float(options.get("micro_bump", 0.14)))
			set_shader_param_safe(mm, munames, "instance_tint_strength", float(options.get("instance_tint_strength", 0.18)))
			set_shader_param_safe(mm, munames, "instance_snow_strength", float(options.get("instance_snow_strength", 0.10)))
			set_shader_param_safe(mm, munames, "instance_rough_strength", float(options.get("instance_rough_strength", 0.10)))
			return mm

	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		var unames := get_shader_uniform_names(sh)
		if alb_tex != null:
			set_shader_param_safe(sm, unames, "albedo_texture", alb_tex)
		set_shader_param_safe(sm, unames, "albedo_color", base_col)
		set_shader_param_safe(sm, unames, "roughness_val", roughness_val)
		set_shader_param_safe(sm, unames, "uv_scale", uv_scale)
		set_shader_param_safe(sm, unames, "snow_amount", snow_amount)
		set_shader_param_safe(sm, unames, "snow_threshold", snow_threshold)
		set_shader_param_safe(sm, unames, "snow_softness", snow_softness)
		set_shader_param_safe(sm, unames, "snow_color", Vector3(0.92, 0.95, 0.99))
		set_shader_param_safe(sm, unames, "snow_shadow_tint", Vector3(0.76, 0.84, 0.94))
		set_shader_param_safe(sm, unames, "glint_strength", glint_strength)
		set_shader_param_safe(sm, unames, "noise_scale", noise_scale)
		set_shader_param_safe(sm, unames, "micro_bump_strength", float(options.get("micro_bump", 0.14)))
		if nor_tex != null:
			set_shader_param_safe(sm, unames, "normal_texture", nor_tex)
			set_shader_param_safe(sm, unames, "normal_scale", normal_scale)
		if rgh_tex != null:
			set_shader_param_safe(sm, unames, "roughness_texture", rgh_tex)
		var snow_set := discover_pbr_set("res://assets/textures/pbr/snow")
		if snow_set["normal"] is Texture2D:
			set_shader_param_safe(sm, unames, "snow_normal_texture", snow_set["normal"])
			set_shader_param_safe(sm, unames, "snow_normal_scale", 0.85)
		if snow_set["albedo"] is Texture2D:
			set_shader_param_safe(sm, unames, "snow_albedo_texture", snow_set["albedo"])
		if snow_set["roughness"] is Texture2D:
			set_shader_param_safe(sm, unames, "snow_roughness_texture", snow_set["roughness"])
		return sm

	# Clean PBR fallback when snow_accumulate.gdshader is absent
	var pbr := StandardMaterial3D.new()
	pbr.albedo_color = base_col
	pbr.roughness = roughness_val
	if alb_tex != null:
		pbr.albedo_texture = alb_tex
	if nor_tex != null:
		pbr.normal_enabled = true
		pbr.normal_texture = nor_tex
		pbr.normal_scale = normal_scale
	if rgh_tex != null:
		pbr.roughness_texture = rgh_tex
	pbr.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
	return pbr


# -------------------------------------------------------------------------
# Normalized Instantiation & Grounding (bottom-center -> (0, 0, 0), height -> target_height)
# -------------------------------------------------------------------------

static func _collect_mesh_instances_with_xform(node: Node, parent_xform: Transform3D, out_list: Array[Dictionary]) -> void:
	var cur_xform := parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out_list.append({"mi": mi, "xform": cur_xform})
	for ch in node.get_children():
		_collect_mesh_instances_with_xform(ch, cur_xform, out_list)


static func _compute_combined_aabb(entries: Array[Dictionary]) -> AABB:
	var first := true
	var combined := AABB()
	for entry in entries:
		var mi: MeshInstance3D = entry["mi"]
		var xf: Transform3D = entry["xform"]
		var local_aabb: AABB = mi.mesh.get_aabb()
		# Transform all 8 corners of mesh AABB into root space
		for corner_i in range(8):
			var c := local_aabb.get_endpoint(corner_i)
			var wc: Vector3 = xf * c
			if first:
				combined = AABB(wc, Vector3.ZERO)
				first = false
			else:
				combined = combined.expand(wc)
	return combined


## Loads a .glb asset, scales to `target_height` (if > 0), grounds bottom-center at (0, 0, 0),
## applies snow_accumulate.gdshader, and optionally attaches a StaticBody3D collider.
static func instantiate_normalized(
	slot_or_path: String,
	target_height: float,
	options: Dictionary = {}
) -> Node3D:
	var path := resolve_path(slot_or_path)
	var ps := _load_packed_scene(path)
	if ps == null:
		return null

	var raw := ps.instantiate()
	if not (raw is Node3D):
		if raw != null:
			raw.free()
		return null

	var raw_node := raw as Node3D
	var entries: Array[Dictionary] = []
	_collect_mesh_instances_with_xform(raw_node, Transform3D.IDENTITY, entries)
	if entries.is_empty():
		raw_node.free()
		return null

	var aabb := _compute_combined_aabb(entries)
	var src_h := maxf(aabb.size.y, 0.0001)
	var scale_f := (target_height / src_h) if target_height > 0.0 else 1.0
	var ground_only := bool(options.get("ground_only_no_xz_shift", false))
	var bottom_center := Vector3(
		0.0 if ground_only else (aabb.position.x + aabb.size.x * 0.5),
		aabb.position.y,
		0.0 if ground_only else (aabb.position.z + aabb.size.z * 0.5)
	)

	var wrapper := Node3D.new()
	wrapper.name = String(options.get("node_name", path.get_file().get_basename()))

	var pivot := Node3D.new()
	pivot.name = "NormalizedPivot"
	pivot.scale = Vector3.ONE * scale_f
	pivot.position = -bottom_center * scale_f
	pivot.add_child(raw_node)
	wrapper.add_child(pivot)

	var yaw_offset: float = float(options.get("yaw_offset", 0.0))
	if absf(yaw_offset) > 0.0001:
		wrapper.rotation.y = yaw_offset

	var apply_snow: bool = bool(options.get("apply_snow", true))
	var cast_shadow_on: bool = bool(options.get("cast_shadow", true))
	var use_willow_veil: bool = bool(options.get("willow_veil_shader", false))

	for entry in entries:
		var mi: MeshInstance3D = entry["mi"]
		var surf_count := mi.mesh.get_surface_count()
		var has_veil_surface := false
		for s in range(surf_count):
			var src_mat: Material = mi.material_override
			if src_mat == null:
				src_mat = mi.get_surface_override_material(s)
			if src_mat == null:
				src_mat = mi.mesh.surface_get_material(s)
			if use_willow_veil and _is_willow_veil_surface(mi, src_mat):
				has_veil_surface = true
				mi.set_surface_override_material(s, build_willow_veil_material(src_mat, options))
			elif apply_snow:
				var snow_mat := build_snow_material_for_surface(src_mat, options)
				mi.set_surface_override_material(s, snow_mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (has_veil_surface or not cast_shadow_on) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	if bool(options.get("add_collider", false)):
		var norm_size := aabb.size * scale_f
		var col_scale: float = float(options.get("collider_shrink", 0.85))
		var body := StaticBody3D.new()
		body.name = "AssetCollider"
		var surf_type: String = String(options.get("surface_type", ""))
		if surf_type != "":
			body.set_meta("surface_type", surf_type)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(
			maxf(0.15, norm_size.x * col_scale),
			maxf(0.15, norm_size.y * 0.95),
			maxf(0.15, norm_size.z * col_scale)
		)
		col.shape = box
		col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
		body.add_child(col)
		wrapper.add_child(body)

	return wrapper


## Extracts and caches a normalized, bottom-centered ArrayMesh + snow-wrapped Material from a .glb,
## ideal for zero-overhead MultiMeshInstance3D GPU instancing (1 draw call for all stone lions / boulders!).
static func extract_normalized_mesh_data(
	slot_or_path: String,
	target_height: float,
	options: Dictionary = {}
) -> Dictionary:
	var path := resolve_path(slot_or_path)
	var cache_key := "%s_%.3f_%s_%.2f" % [
		path,
		target_height,
		String(options.get("pbr_preset", "auto")),
		float(options.get("snow_amount", 0.74)),
	]
	if _mesh_data_cache.has(cache_key):
		return _mesh_data_cache[cache_key]

	var ps := _load_packed_scene(path)
	if ps == null:
		return {}

	var raw := ps.instantiate()
	if not (raw is Node3D):
		if raw != null:
			raw.free()
		return {}

	var raw_node := raw as Node3D
	var entries: Array[Dictionary] = []
	_collect_mesh_instances_with_xform(raw_node, Transform3D.IDENTITY, entries)
	if entries.is_empty():
		raw_node.free()
		return {}

	var aabb := _compute_combined_aabb(entries)
	var src_h := maxf(aabb.size.y, 0.0001)
	var scale_f := (target_height / src_h) if target_height > 0.0 else 1.0
	var ground_only := bool(options.get("ground_only_no_xz_shift", false))
	var bottom_center := Vector3(
		0.0 if ground_only else (aabb.position.x + aabb.size.x * 0.5),
		aabb.position.y,
		0.0 if ground_only else (aabb.position.z + aabb.size.z * 0.5)
	)

	var norm_root_xf := Transform3D(Basis.from_scale(Vector3.ONE * scale_f), -bottom_center * scale_f)
	var out_mesh := ArrayMesh.new()
	var resolved_mats: Array[Material] = []

	for entry in entries:
		var mi: MeshInstance3D = entry["mi"]
		var local_xf: Transform3D = norm_root_xf * (entry["xform"] as Transform3D)
		var flip_winding := local_xf.basis.determinant() < 0.0
		var norm_basis := local_xf.basis.inverse().transposed()
		var surf_count := mi.mesh.get_surface_count()

		for s in range(surf_count):
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var src_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var v_count := src_verts.size()
			if v_count == 0:
				continue

			var dst_verts := PackedVector3Array()
			dst_verts.resize(v_count)
			var dst_norms := PackedVector3Array()
			dst_norms.resize(v_count)

			var has_norms: bool = arrays[Mesh.ARRAY_NORMAL] != null and (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == v_count
			var src_norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if has_norms else PackedVector3Array()

			for vi in range(v_count):
				dst_verts[vi] = local_xf * src_verts[vi]
				if has_norms:
					var tn: Vector3 = norm_basis * src_norms[vi]
					dst_norms[vi] = tn.normalized() if tn.length_squared() > 1e-10 else Vector3.UP
				else:
					dst_norms[vi] = Vector3.UP

			var out_arrays := []
			out_arrays.resize(Mesh.ARRAY_MAX)
			out_arrays[Mesh.ARRAY_VERTEX] = dst_verts
			out_arrays[Mesh.ARRAY_NORMAL] = dst_norms

			if arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == v_count:
				out_arrays[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV]
			if arrays[Mesh.ARRAY_TANGENT] != null and (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size() == v_count * 4:
				var src_tan: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				var dst_tan := PackedFloat32Array()
				dst_tan.resize(v_count * 4)
				for vi in range(v_count):
					var o := vi * 4
					var tv := (norm_basis * Vector3(src_tan[o], src_tan[o + 1], src_tan[o + 2])).normalized()
					dst_tan[o] = tv.x
					dst_tan[o + 1] = tv.y
					dst_tan[o + 2] = tv.z
					dst_tan[o + 3] = -src_tan[o + 3] if flip_winding else src_tan[o + 3]
				out_arrays[Mesh.ARRAY_TANGENT] = dst_tan

			if arrays[Mesh.ARRAY_INDEX] != null:
				var src_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				if flip_winding:
					var flipped := PackedInt32Array()
					flipped.resize(src_idx.size())
					var tri_count := src_idx.size() / 3
					for ti in range(tri_count):
						var o := ti * 3
						flipped[o] = src_idx[o]
						flipped[o + 1] = src_idx[o + 2]
						flipped[o + 2] = src_idx[o + 1]
					out_arrays[Mesh.ARRAY_INDEX] = flipped
				else:
					out_arrays[Mesh.ARRAY_INDEX] = src_idx

			var src_mat: Material = mi.material_override
			if src_mat == null:
				src_mat = mi.get_surface_override_material(s)
			if src_mat == null:
				src_mat = mi.mesh.surface_get_material(s)

			var final_mat := build_snow_material_for_surface(src_mat, options) if bool(options.get("apply_snow", true)) else src_mat
			var surf_idx := out_mesh.get_surface_count()
			out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
			if final_mat != null:
				out_mesh.surface_set_material(surf_idx, final_mat)
			resolved_mats.append(final_mat)

	raw_node.free()

	var norm_aabb := AABB(
		Vector3(-aabb.size.x * 0.5 * scale_f, 0.0, -aabb.size.z * 0.5 * scale_f),
		aabb.size * scale_f
	)
	var data := {
		"mesh": out_mesh,
		"materials": resolved_mats,
		"aabb": norm_aabb,
	}
	_mesh_data_cache[cache_key] = data
	return data
