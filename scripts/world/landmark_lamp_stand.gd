class_name LandmarkLampStand
extends Node3D
## Reusable carved white-marble hexagonal landmark lamp stand (LandmarkLampStand.glb).
## Supports smooth unlit (snow-dusted) <-> lit (warm glowing chamber) transitions via set_lit(),
## world-space snow accumulation, and fitted StaticBody3D/CylinderShape3D for collider_audit.gd.

const MODEL_RES_PATH := "res://TripoModels/LandmarkLampStand/LandmarkLampStand.glb"
const META_RES_PATH := "res://TripoModels/LandmarkLampStand/landmark_lamp_meta.json"
const SNOW_SHADER_PATH := "res://assets/shaders/snow_accumulate.gdshader"
const SNOW_DIFF_PATH := "res://assets/textures/pbr/snow/snow_diff.jpg"
const SNOW_NOR_PATH := "res://assets/textures/pbr/snow/snow_nor_gl.png"
const SNOW_RGH_PATH := "res://assets/textures/pbr/snow/snow_rough.png"
const WorldGrounding := preload("res://scripts/world/world_grounding.gd")

@export var initially_lit: bool = false
@export var ground_embed: float = 0.08
@export var add_snow_collar: bool = true

var _core_mat: StandardMaterial3D
var _omni: OmniLight3D
var _snow_mat: ShaderMaterial
var _tween: Tween
var _is_lit: bool = false


func _ready() -> void:
	_build_if_needed()
	set_lit(initially_lit, 0.0)


func _build_if_needed() -> void:
	if get_node_or_null("VisualRoot") != null:
		return

	var meta := _load_meta()
	var chamber_y := float(meta.get("chamber_y", 1.49))
	var chamber_r := clampf(float(meta.get("chamber_radius", 0.11)), 0.06, 0.22)
	var base_r := clampf(float(meta.get("base_radius", 0.36)), 0.26, 0.65)
	var total_h := clampf(float(meta.get("total_height", 2.35)), 1.6, 3.6)

	var vis := Node3D.new()
	vis.name = "VisualRoot"
	vis.position.y = -ground_embed
	add_child(vis)

	var model_root := _load_glb_root(MODEL_RES_PATH)
	if model_root != null:
		vis.add_child(model_root)
		_apply_snow_marble_materials(model_root)

	if add_snow_collar:
		WorldGrounding.add_snow_contact_collar(self, 0.0, base_r * 1.32, 0.11, "SnowContactCollar")

	# Glowing candle/core inside hollowed hexagonal marble lantern chamber
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.75, 0.70, 0.62)
	_core_mat.roughness = 0.38
	_core_mat.emission = Color(1.0, 0.72, 0.30)
	_core_mat.emission_enabled = false
	_core_mat.emission_energy_multiplier = 0.0

	var core_mesh := SphereMesh.new()
	core_mesh.radius = chamber_r
	core_mesh.height = chamber_r * 2.15
	core_mesh.radial_segments = 12
	core_mesh.rings = 8

	var core_mi := MeshInstance3D.new()
	core_mi.name = "LampChamberCore"
	core_mi.mesh = core_mesh
	core_mi.position = Vector3(0.0, chamber_y, 0.0)
	core_mi.material_override = _core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vis.add_child(core_mi)

	_omni = OmniLight3D.new()
	_omni.name = "LandmarkWarmLight"
	_omni.position = Vector3(0.0, chamber_y - ground_embed, 0.0)
	_omni.light_color = Color(1.0, 0.76, 0.36)
	_omni.light_energy = 0.0
	_omni.omni_range = 9.0
	_omni.omni_attenuation = 1.25
	_omni.shadow_enabled = false
	_omni.visible = false
	add_child(_omni)

	# Fitted StaticBody3D so collider_audit.gd passes with >= 95% coverage and player/board never clip
	var sb := StaticBody3D.new()
	sb.name = "LandmarkStandCollider"
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = base_r * 1.05
	cyl.height = total_h
	cs.shape = cyl
	cs.position = Vector3(0.0, total_h * 0.5 - ground_embed, 0.0)
	sb.add_child(cs)
	add_child(sb)


func set_lit(lit: bool, tween_duration: float = 0.85) -> void:
	_build_if_needed()
	_is_lit = lit
	if _tween != null and _tween.is_valid():
		_tween.kill()

	var target_core_em := 4.4 if lit else 0.0
	var target_core_col := Color(1.0, 0.88, 0.60) if lit else Color(0.55, 0.52, 0.48)
	var target_omni := 2.4 if lit else 0.0
	var target_snow := 0.28 if lit else 0.72
	var target_wash := 0.05 if lit else 0.0

	if lit and _omni != null:
		_omni.visible = true
	if _core_mat != null:
		_core_mat.emission_enabled = lit or _core_mat.emission_energy_multiplier > 0.01

	if tween_duration <= 0.01:
		if _core_mat != null:
			_core_mat.albedo_color = target_core_col
			_core_mat.emission_energy_multiplier = target_core_em
			_core_mat.emission_enabled = lit
		if _omni != null:
			_omni.light_energy = target_omni
			_omni.visible = lit
		if _snow_mat != null:
			_snow_mat.set_shader_parameter("snow_amount", target_snow)
			_snow_mat.set_shader_parameter("emission_strength", target_wash)
		return

	_tween = create_tween().set_parallel(true)
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _core_mat != null:
		_tween.tween_property(_core_mat, "albedo_color", target_core_col, tween_duration)
		_tween.tween_property(_core_mat, "emission_energy_multiplier", target_core_em, tween_duration)
	if _omni != null:
		_tween.tween_property(_omni, "light_energy", target_omni, tween_duration)
	if _snow_mat != null:
		_tween.tween_method(func(v: float) -> void:
			if _snow_mat != null:
				_snow_mat.set_shader_parameter("snow_amount", v),
			float(_snow_mat.get_shader_parameter("snow_amount")), target_snow, tween_duration)
		_tween.tween_method(func(v: float) -> void:
			if _snow_mat != null:
				_snow_mat.set_shader_parameter("emission_strength", v),
			float(_snow_mat.get_shader_parameter("emission_strength")), target_wash, tween_duration)
	if not lit:
		_tween.chain().tween_callback(func() -> void:
			if not _is_lit:
				if _omni != null:
					_omni.visible = false
				if _core_mat != null:
					_core_mat.emission_enabled = false
		)


func is_lit() -> bool:
	return _is_lit


func _apply_snow_marble_materials(root_n: Node) -> void:
	var snow_shader := load(SNOW_SHADER_PATH) as Shader
	if snow_shader == null:
		return
	var s_diff := load(SNOW_DIFF_PATH) as Texture2D if ResourceLoader.exists(SNOW_DIFF_PATH) else null
	var s_nor := load(SNOW_NOR_PATH) as Texture2D if ResourceLoader.exists(SNOW_NOR_PATH) else null
	var s_rgh := load(SNOW_RGH_PATH) as Texture2D if ResourceLoader.exists(SNOW_RGH_PATH) else null

	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			var src_mat := mi.get_active_material(0)
			if src_mat is StandardMaterial3D:
				var std := src_mat as StandardMaterial3D
				var sm := ShaderMaterial.new()
				sm.shader = snow_shader
				sm.set_shader_parameter("albedo_color", std.albedo_color)
				sm.set_shader_parameter("roughness_val", 0.80)
				sm.set_shader_parameter("metallic_val", std.metallic)
				sm.set_shader_parameter("orm_packed", std.roughness_texture != null)
				sm.set_shader_parameter("snow_amount", 0.72)
				sm.set_shader_parameter("snow_max_opacity", 0.86)
				sm.set_shader_parameter("snow_threshold", 0.50)
				sm.set_shader_parameter("snow_softness", 0.24)
				sm.set_shader_parameter("glint_strength", 0.16)
				sm.set_shader_parameter("noise_scale", 1.8)
				sm.set_shader_parameter("snow_uv_scale", 0.65)
				sm.set_shader_parameter("emission_color", Vector3(1.0, 0.76, 0.36))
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
				if s_rgh != null:
					sm.set_shader_parameter("snow_roughness_texture", s_rgh)
				mi.material_override = sm
				_snow_mat = sm
		for ch in cur.get_children():
			stack.append(ch)


func _load_meta() -> Dictionary:
	var abs_p := ProjectSettings.globalize_path(META_RES_PATH)
	if not FileAccess.file_exists(abs_p):
		return {}
	var txt := FileAccess.get_file_as_string(abs_p)
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


func _load_glb_root(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var pk := ResourceLoader.load(res_path) as PackedScene
		if pk != null:
			return pk.instantiate() as Node3D
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_p, st) == OK:
			var n := doc.generate_scene(st) as Node3D
			if n != null:
				return n
	return null
