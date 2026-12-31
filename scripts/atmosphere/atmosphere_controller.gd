class_name AtmosphereController
extends Node3D
## Dynamic time-of-day, lighting, AgX atmosphere, and snow weather controller
## for Yiheyuan Snow (V1).
##
## Presets:
##   1 (index 0): 16:25 暮雪     — Warm golden low winter sun & blue shadows (ref 05.jpeg)
##   2 (index 1): 17:45 蓝调飘雪 — Cold Prussian blue dusk, denser snow & haze (ref 04.jpeg)
##   3 (index 2): 19:41 雪夜亮灯 — Deep snowy night & warm amber lantern bloom (ref 07_night_foxiangge.jpeg)
## Continuous scrub: [ / ] smoothly scrubs time between 16:00 and 20:30.

signal preset_changed(time_label: String, weather_label: String, preset_index: int)
signal lamps_ignited()
signal snow_intensity_changed(intensity: float)

const TIME_MIN_HOURS := 16.0
const TIME_MAX_HOURS := 20.5
const PRESET_HOURS: Array[float] = [16.4167, 17.75, 19.6833] # 16:25, 17:45, 19:41

@export var long_corridor_path: NodePath
@export var longevity_hill_path: NodePath
@export var kunming_lake_path: NodePath
@export var marble_boat_pier_path: NodePath
@export var hdri_dir: String = "res://assets/hdri"
@export var use_hdri_sky: bool = true
@export_range(0, 2, 1) var initial_preset: int = 0
@export var transition_speed: float = 3.4
@export var scrub_hours_per_sec: float = 0.85

var current_preset_index: int = 0
var current_time_hours: float = 16.4167
var target_time_hours: float = 16.4167
var current_time_label: String = "16:25"
var current_weather_label: String = "暮雪"
var current_snow_intensity: float = 0.48
var lake_wind := Vector3(.42, 0, .16)
var _prevailing := Vector3(.42, 0, .16)
var _wind_clock := 0.0
var _using_preset_label: bool = true

@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _sun_light: DirectionalLight3D = $SunLight
@onready var _snow_weather: SnowWeather = $SnowWeather

var _sky_mat: ProceduralSkyMaterial
var _pano_sky_mat: PanoramaSkyMaterial
var _hdri_slots: Array[Texture2D] = [null, null, null]
var _hdri_names: Array[String] = ["", "", ""]
var _active_sky_mode: String = "procedural"
var _env: Environment

var _long_corridor: Node
var _longevity_hill: Node
var _kunming_lake: Node
var _marble_boat_pier: Node

var _presets: Array[Dictionary] = []
var _last_emitted_label: String = ""
var _last_lantern_level: float = 0.0
var _base_shadow_opacity: float = 0.88
var _local_lamp_shadow_relief: float = 0.0
var _dbg_sun_dir_world: Vector3 = Vector3(-0.66, 0.34, 0.67)
var _dbg_lantern_glint_intensity: float = 0.15


func _ready() -> void:
	add_to_group("atmosphere_controller")
	_init_presets()
	_ensure_environment_setup()
	refresh_hdri_assets()
	_resolve_world_targets()
	set_preset(initial_preset, true)
	# Re-resolve deferred in case sibling world scenes finish _ready later
	call_deferred("_deferred_target_sync")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_1:
			set_preset(0, false)
			get_viewport().set_input_as_handled()
		elif kc == KEY_2:
			set_preset(1, false)
			get_viewport().set_input_as_handled()
		elif kc == KEY_3:
			set_preset(2, false)
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_wind_clock += delta
	var gust := .94 + .22 * sin(_wind_clock * .89) + .36 * pow(.5 + .5 * sin(_wind_clock * .51), 4)
	lake_wind = _prevailing.rotated(Vector3.UP, .24 * sin(_wind_clock * .46)) * gust
	RenderingServer.global_shader_parameter_set("lake_breeze", Vector2(lake_wind.x, lake_wind.z))
	if _snow_weather:
		_snow_weather.set_wind(lake_wind)
	if _long_corridor is LongCorridor:
		_long_corridor.breeze = lake_wind
	var scrubbing := false
	if Input.is_key_pressed(KEY_BRACKETLEFT):
		target_time_hours = clampf(target_time_hours - scrub_hours_per_sec * delta, TIME_MIN_HOURS, TIME_MAX_HOURS)
		scrubbing = true
	if Input.is_key_pressed(KEY_BRACKETRIGHT):
		target_time_hours = clampf(target_time_hours + scrub_hours_per_sec * delta, TIME_MIN_HOURS, TIME_MAX_HOURS)
		scrubbing = true

	if scrubbing:
		_using_preset_label = false

	var diff := absf(target_time_hours - current_time_hours)
	if diff > 0.0005 or scrubbing:
		var w := 1.0 - exp(-transition_speed * delta)
		if scrubbing:
			w = 1.0 - exp(-9.0 * delta)
		current_time_hours = lerpf(current_time_hours, target_time_hours, w)
		if absf(target_time_hours - current_time_hours) < 0.0008 and not scrubbing:
			current_time_hours = target_time_hours
		_apply_time_state(current_time_hours, false)


func register_world_targets(corridor: Node, hill: Node, lake: Node, pier: Node = null) -> void:
	if corridor != null:
		_long_corridor = corridor
	if hill != null:
		_longevity_hill = hill
	if lake != null:
		_kunming_lake = lake
	if pier != null:
		_marble_boat_pier = pier
	_apply_time_state(current_time_hours, true)


func set_preset(index: int, instant: bool = false) -> void:
	var clamped := clampi(index, 0, 2)
	current_preset_index = clamped
	target_time_hours = PRESET_HOURS[clamped]
	_using_preset_label = true
	if instant:
		current_time_hours = target_time_hours
		_apply_time_state(current_time_hours, true)
	else:
		_apply_time_state(current_time_hours, true)


func apply_preset_number(preset_num_1_to_3: int, instant: bool = false) -> void:
	set_preset(preset_num_1_to_3 - 1, instant)


func set_time_hours(hours: float, instant: bool = false) -> void:
	_using_preset_label = false
	target_time_hours = clampf(hours, TIME_MIN_HOURS, TIME_MAX_HOURS)
	if instant:
		current_time_hours = target_time_hours
		_apply_time_state(current_time_hours, true)


func get_display_summary() -> Dictionary:
	return {
		"time_label": current_time_label,
		"weather_label": current_weather_label,
		"preset_index": current_preset_index,
		"time_hours": current_time_hours,
		"snow_intensity": current_snow_intensity,
		"sky_mode": _active_sky_mode,
	}


func get_active_sky_mode() -> String:
	return _active_sky_mode


func get_sun_direction() -> Vector3:
	var st := _sample_state_at_hours(current_time_hours)
	return (st["sun_dir_sky"] as Vector3).normalized()


func get_sun_color() -> Color:
	var st := _sample_state_at_hours(current_time_hours)
	return st["sun_color"] as Color


func get_night_factor() -> float:
	var st := _sample_state_at_hours(current_time_hours)
	return clampf(float(st["night_lighting"]), 0.0, 1.0)


func set_local_lamp_shadow_relief(relief: float) -> void:
	_local_lamp_shadow_relief = clampf(relief, 0.0, 1.0)
	if _sun_light != null:
		_sun_light.shadow_opacity = lerpf(_base_shadow_opacity, _base_shadow_opacity * 0.36, _local_lamp_shadow_relief)


func get_glitter_debug_params() -> Dictionary:
	return {
		"sun_dir_world": _dbg_sun_dir_world,
		"lantern_glint_intensity": _dbg_lantern_glint_intensity,
	}


func refresh_hdri_assets() -> int:
	_hdri_slots = [null, null, null]
	_hdri_names = ["", "", ""]

	var abs_dir := ProjectSettings.globalize_path(hdri_dir) if hdri_dir.begins_with("res://") else hdri_dir
	if not DirAccess.dir_exists_absolute(abs_dir):
		return 0

	var dir := DirAccess.open(hdri_dir)
	if dir == null:
		dir = DirAccess.open(abs_dir)
	if dir == null:
		return 0

	var found_files: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and not fname.ends_with(".import"):
			var low := fname.to_lower()
			if low.ends_with(".hdr") or low.ends_with(".exr"):
				found_files.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	found_files.sort()

	var loaded_count := 0
	var fallback_day_tex: Texture2D = null
	var fallback_day_name := ""

	for file_name in found_files:
		var full_path := hdri_dir.path_join(file_name)
		var tex := _load_hdri_texture(full_path)
		if tex == null:
			continue
		loaded_count += 1
		var low := file_name.to_lower()
		var is_night := low.contains("night") or low.contains("moon") or low.contains("star") or low.contains("midnight") or low.contains("dark")
		var is_overcast := low.contains("overcast") or low.contains("snow_field") or low.contains("snowy") or low.contains("cloud") or low.contains("mist")
		var is_blue := low.contains("bluehour") or low.contains("blue_hour") or low.contains("blue") or low.contains("winter") or low.contains("cold")
		var is_dusk := low.contains("dusk") or low.contains("sunset") or low.contains("golden") or low.contains("evening") or low.contains("sun") or low.contains("warm") or low.contains("dawn")

		if is_night:
			if _hdri_slots[2] == null:
				_hdri_slots[2] = tex
				_hdri_names[2] = file_name
		elif is_dusk:
			# Prefer dusk HDRI for 16:25 sunset/snow slot over generic overcast HDRI
			_hdri_slots[0] = tex
			_hdri_names[0] = file_name
			if fallback_day_tex == null:
				fallback_day_tex = tex
				fallback_day_name = file_name
		elif is_overcast:
			if _hdri_slots[0] == null:
				_hdri_slots[0] = tex
				_hdri_names[0] = file_name
			if fallback_day_tex == null:
				fallback_day_tex = tex
				fallback_day_name = file_name
		elif is_blue:
			if _hdri_slots[1] == null:
				_hdri_slots[1] = tex
				_hdri_names[1] = file_name
			if fallback_day_tex == null:
				fallback_day_tex = tex
				fallback_day_name = file_name
		else:

			if fallback_day_tex == null:
				fallback_day_tex = tex
				fallback_day_name = file_name

	# Fill dusk/blue-hour slots with general winter HDRI if only 1-2 daytime HDRIs exist
	# (Never force a bright daytime HDRI onto 19:41 night — keep ProceduralSkyMaterial night fallback!)
	if _hdri_slots[0] == null and fallback_day_tex != null:
		_hdri_slots[0] = fallback_day_tex
		_hdri_names[0] = fallback_day_name
	if _hdri_slots[1] == null and fallback_day_tex != null:
		_hdri_slots[1] = fallback_day_tex
		_hdri_names[1] = fallback_day_name

	return loaded_count


func _load_hdri_texture(res_path: String) -> Texture2D:
	if res_path.begins_with("res://") and ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path)
		if res is Texture2D:
			var t := res as Texture2D
			if t.get_width() > 0 and t.get_height() > 0:
				return t
	var abs_p := ProjectSettings.globalize_path(res_path) if res_path.begins_with("res://") else res_path
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _deferred_target_sync() -> void:
	_resolve_world_targets()
	_apply_time_state(current_time_hours, true)


func _resolve_world_targets() -> void:
	if _long_corridor == null and not long_corridor_path.is_empty():
		_long_corridor = get_node_or_null(long_corridor_path)
	if _longevity_hill == null and not longevity_hill_path.is_empty():
		_longevity_hill = get_node_or_null(longevity_hill_path)
	if _kunming_lake == null and not kunming_lake_path.is_empty():
		_kunming_lake = get_node_or_null(kunming_lake_path)
	if _marble_boat_pier == null and not marble_boat_pier_path.is_empty():
		_marble_boat_pier = get_node_or_null(marble_boat_pier_path)

	var root := get_tree().current_scene
	if root == null:
		root = get_parent()
	if root == null:
		return

	if _long_corridor == null:
		_long_corridor = _find_node_with_method(root, "set_lantern_intensity")
	if _longevity_hill == null:
		_longevity_hill = root.get_node_or_null("LongevityHill")
		if _longevity_hill == null:
			_longevity_hill = _find_node_with_method(root, "set_night_lighting")
	if _kunming_lake == null:
		_kunming_lake = _find_node_with_method(root, "set_atmosphere_tint")
	if _marble_boat_pier == null:
		_marble_boat_pier = root.get_node_or_null("MarbleBoatPier")
		if _marble_boat_pier == null:
			_marble_boat_pier = _find_node_with_method(root, "set_night_lighting", _longevity_hill)


func _find_node_with_method(node: Node, method_name: String, exclude_node: Node = null) -> Node:
	if node == self or node == exclude_node:
		return null
	if node.has_method(method_name):
		return node
	for child in node.get_children():
		var found := _find_node_with_method(child, method_name, exclude_node)
		if found != null:
			return found
	return null


func _ensure_environment_setup() -> void:
	if _world_env == null:
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	_env = _world_env.environment
	if _env == null:
		_env = Environment.new()
		_world_env.environment = _env

	_env.background_mode = Environment.BG_SKY
	var sky := _env.sky
	if sky == null:
		sky = Sky.new()
		_env.sky = sky

	if sky.sky_material is ProceduralSkyMaterial:
		_sky_mat = sky.sky_material as ProceduralSkyMaterial
	else:
		_sky_mat = ProceduralSkyMaterial.new()
		sky.sky_material = _sky_mat

	_pano_sky_mat = PanoramaSkyMaterial.new()
	_pano_sky_mat.filter = true

	# AgX filmic tonemapping (4 = TONE_MAPPER_AGX in Godot 4.3+)
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 0.92
	_env.tonemap_white = 6.0

	# Ambient light balanced from sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY

	# Depth fog + Volumetric fog (optimized 90m length + temporal reprojection)
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_temporal_reprojection_enabled = true
	_env.volumetric_fog_temporal_reprojection_amount = 0.90

	# Streamlined warm-preserving Glow (levels 1-3 only; linear upscale in project.godot)
	_env.glow_enabled = true
	_env.glow_normalized = false
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_env.set_glow_level(0, 0.0)
	_env.set_glow_level(1, 0.45)
	_env.set_glow_level(2, 0.95)
	_env.set_glow_level(3, 0.68)
	_env.set_glow_level(4, 0.0)
	_env.set_glow_level(5, 0.0)
	_env.set_glow_level(6, 0.0)

	# --- Realistic winter sun/shadow GI, contact AO & reflections (RTX 3060 Ti, Forward+) ---
	_env.ssao_enabled = true
	_env.ssao_radius = 0.95
	_env.ssao_intensity = 3.4
	_env.ssao_power = 2.2
	_env.ssao_detail = 0.85
	_env.ssao_horizon = 0.06
	_env.ssao_sharpness = 0.98
	_env.ssao_light_affect = 0.42
	_env.ssao_ao_channel_affect = 0.0

	_env.ssil_enabled = true
	_env.ssil_radius = 4.5
	_env.ssil_intensity = 1.25
	_env.ssil_sharpness = 0.98
	_env.ssil_normal_rejection = 0.94

	_env.ssr_enabled = true
	_env.ssr_max_steps = 64
	_env.ssr_fade_in = 0.15
	_env.ssr_fade_out = 2.0
	_env.ssr_depth_tolerance = 0.2

	_env.sdfgi_enabled = true
	_env.sdfgi_cascades = 2
	_env.sdfgi_min_cell_size = 0.40
	_env.sdfgi_use_occlusion = true
	_env.sdfgi_read_sky_light = true
	_env.sdfgi_energy = 0.72

	_env.adjustment_enabled = true
	_env.adjustment_brightness = 1.0
	_env.adjustment_contrast = 1.12
	_env.adjustment_saturation = 1.04

	if _sun_light != null:
		_sun_light.shadow_enabled = true
		_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun_light.directional_shadow_split_1 = 0.08
		_sun_light.directional_shadow_split_2 = 0.22
		_sun_light.directional_shadow_split_3 = 0.50
		_sun_light.directional_shadow_max_distance = 160.0
		_sun_light.directional_shadow_blend_splits = true
		_sun_light.shadow_bias = 0.025
		_sun_light.shadow_normal_bias = 1.1
		_sun_light.shadow_blur = 1.0


func _init_presets() -> void:
	_presets = [
		# 0: 16:25 暮雪 — Ref 05.jpeg (crisp low-angle warm winter sun vs cool blue shadows)
		{
			"time_label": "16:25",
			"weather_label": "暮雪",
			"sun_dir_sky": Vector3(-0.66, 0.34, 0.67).normalized(),
			"sun_color": Color(1.0, 0.90, 0.76),
			"sun_energy": 2.05,
			"shadow_opacity": 0.88,
			"sky_top": Color(0.38, 0.48, 0.62),
			"sky_horizon": Color(0.84, 0.84, 0.87),
			"sky_curve": 0.22,
			"ground_bottom": Color(0.28, 0.33, 0.41),
			"ground_horizon": Color(0.60, 0.65, 0.72),
			"sky_energy": 1.05,
			"hdri_energy": 0.82,
			"sun_angle_max": 30.0,
			"ambient_color": Color(0.32, 0.44, 0.64),
			"ambient_energy": 0.24,
			"ambient_sky_contrib": 0.36,
			"fog_color": Color(0.72, 0.76, 0.83),
			"fog_density": 0.00024,
			"fog_aerial": 0.28,
			"fog_sun_scatter": 0.16,
			"vfog_density": 0.0014,
			"vfog_albedo": Color(0.84, 0.88, 0.95),
			"vfog_anisotropy": 0.46,
			"vfog_length": 75.0,
			"vfog_sky_affect": 0.14,
			"glow_intensity": 0.18,
			"glow_strength": 0.52,
			"glow_bloom": 0.02,
			"glow_threshold": 1.28,
			"exposure": 0.92,
			"snow_intensity": 0.34,
			"flake_tint": Color(1.0, 0.98, 0.96, 0.55),
			"wind_vec": Vector3(0.42, 0.0, 0.16),
			"lantern_intensity": 0.20,
			"night_lighting": 0.0,
			"lake_sun_tint": Color(0.92, 0.90, 0.88),
			"lake_night_factor": 0.0,
		},
		# 1: 17:45 蓝调飘雪 — Ref 04.jpeg (cold Prussian blue dusk, clear distant silhouette & drifting snow)
		{
			"time_label": "17:45",
			"weather_label": "蓝调飘雪",
			"sun_dir_sky": Vector3(-0.74, 0.18, 0.65).normalized(),
			"sun_color": Color(0.84, 0.86, 0.98),
			"sun_energy": 1.15,
			"shadow_opacity": 0.86,
			"sky_top": Color(0.24, 0.34, 0.49),
			"sky_horizon": Color(0.66, 0.74, 0.84),
			"sky_curve": 0.28,
			"ground_bottom": Color(0.28, 0.36, 0.48),
			"ground_horizon": Color(0.62, 0.69, 0.79),
			"sky_energy": 0.92,
			"hdri_energy": 0.45,
			"sun_angle_max": 34.0,
			"ambient_color": Color(0.44, 0.58, 0.80),
			"ambient_energy": 0.44,
			"ambient_sky_contrib": 0.48,
			"fog_color": Color(0.64, 0.73, 0.84),
			"fog_density": 0.0014,
			"fog_aerial": 0.42,
			"fog_sun_scatter": 0.10,
			"vfog_density": 0.0042,
			"vfog_albedo": Color(0.74, 0.82, 0.92),
			"vfog_anisotropy": 0.28,
			"vfog_length": 90.0,
			"vfog_sky_affect": 0.20,
			"glow_intensity": 0.46,
			"glow_strength": 0.82,
			"glow_bloom": 0.08,
			"glow_threshold": 1.05,
			"exposure": 0.98,
			"snow_intensity": 0.92,
			"flake_tint": Color(0.92, 0.96, 1.0, 0.74),
			"wind_vec": Vector3(0.68, 0.0, 0.28),
			"lantern_intensity": 0.82,
			"night_lighting": 0.34,
			"lake_sun_tint": Color(0.68, 0.78, 0.93),
			"lake_night_factor": 0.45,
		},
		# 2: 19:41 雪夜亮灯 — Ref 07_night_foxiangge.jpeg (deep luminous Prussian winter night & soft golden bloom)
		{
			"time_label": "19:41",
			"weather_label": "雪夜亮灯",
			"sun_dir_sky": Vector3(-0.58, 0.42, 0.69).normalized(),
			"sun_color": Color(0.54, 0.70, 1.0),
			"sun_energy": 0.44,
			"shadow_opacity": 0.50,
			"sky_top": Color(0.036, 0.072, 0.145),
			"sky_horizon": Color(0.115, 0.185, 0.305),
			"sky_curve": 0.24,
			"ground_bottom": Color(0.10, 0.16, 0.27),
			"ground_horizon": Color(0.16, 0.24, 0.38),
			"sky_energy": 0.72,
			"hdri_energy": 0.26,
			"sun_angle_max": 18.0,
			"ambient_color": Color(0.30, 0.44, 0.70),
			"ambient_energy": 0.42,
			"ambient_sky_contrib": 0.36,
			"fog_color": Color(0.12, 0.19, 0.31),
			"fog_density": 0.0014,
			"fog_aerial": 0.36,
			"fog_sun_scatter": 0.06,
			"vfog_density": 0.0046,
			"vfog_albedo": Color(0.28, 0.38, 0.54),
			"vfog_anisotropy": 0.36,
			"vfog_length": 90.0,
			"vfog_sky_affect": 0.16,
			"glow_intensity": 0.62,
			"glow_strength": 0.92,
			"glow_bloom": 0.14,
			"glow_threshold": 0.96,
			"exposure": 1.04,
			"snow_intensity": 0.60,
			"flake_tint": Color(0.76, 0.86, 0.99, 0.50),
			"wind_vec": Vector3(0.56, 0.0, 0.22),
			"lantern_intensity": 1.0,
			"night_lighting": 1.0,
			"lake_sun_tint": Color(0.36, 0.50, 0.74),
			"lake_night_factor": 1.0,
		},
	]


func _sample_state_at_hours(hours: float) -> Dictionary:
	if hours <= PRESET_HOURS[0]:
		return _presets[0]
	if hours >= PRESET_HOURS[2]:
		return _presets[2]
	if hours <= PRESET_HOURS[1]:
		var t01 := (hours - PRESET_HOURS[0]) / (PRESET_HOURS[1] - PRESET_HOURS[0])
		return _lerp_preset(_presets[0], _presets[1], smoothstep(0.0, 1.0, t01))
	var t12 := (hours - PRESET_HOURS[1]) / (PRESET_HOURS[2] - PRESET_HOURS[1])
	return _lerp_preset(_presets[1], _presets[2], smoothstep(0.0, 1.0, t12))


func _lerp_preset(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"sun_dir_sky": (a["sun_dir_sky"] as Vector3).lerp(b["sun_dir_sky"] as Vector3, t).normalized(),
		"sun_color": (a["sun_color"] as Color).lerp(b["sun_color"] as Color, t),
		"sun_energy": lerpf(float(a["sun_energy"]), float(b["sun_energy"]), t),
		"shadow_opacity": lerpf(float(a["shadow_opacity"]), float(b["shadow_opacity"]), t),
		"sky_top": (a["sky_top"] as Color).lerp(b["sky_top"] as Color, t),
		"sky_horizon": (a["sky_horizon"] as Color).lerp(b["sky_horizon"] as Color, t),
		"sky_curve": lerpf(float(a["sky_curve"]), float(b["sky_curve"]), t),
		"ground_bottom": (a["ground_bottom"] as Color).lerp(b["ground_bottom"] as Color, t),
		"ground_horizon": (a["ground_horizon"] as Color).lerp(b["ground_horizon"] as Color, t),
		"sky_energy": lerpf(float(a["sky_energy"]), float(b["sky_energy"]), t),
		"hdri_energy": lerpf(float(a["hdri_energy"]), float(b["hdri_energy"]), t),
		"sun_angle_max": lerpf(float(a["sun_angle_max"]), float(b["sun_angle_max"]), t),
		"ambient_color": (a["ambient_color"] as Color).lerp(b["ambient_color"] as Color, t),
		"ambient_energy": lerpf(float(a["ambient_energy"]), float(b["ambient_energy"]), t),
		"ambient_sky_contrib": lerpf(float(a["ambient_sky_contrib"]), float(b["ambient_sky_contrib"]), t),
		"fog_color": (a["fog_color"] as Color).lerp(b["fog_color"] as Color, t),
		"fog_density": lerpf(float(a["fog_density"]), float(b["fog_density"]), t),
		"fog_aerial": lerpf(float(a["fog_aerial"]), float(b["fog_aerial"]), t),
		"fog_sun_scatter": lerpf(float(a["fog_sun_scatter"]), float(b["fog_sun_scatter"]), t),
		"vfog_density": lerpf(float(a["vfog_density"]), float(b["vfog_density"]), t),
		"vfog_albedo": (a["vfog_albedo"] as Color).lerp(b["vfog_albedo"] as Color, t),
		"vfog_anisotropy": lerpf(float(a["vfog_anisotropy"]), float(b["vfog_anisotropy"]), t),
		"vfog_length": lerpf(float(a["vfog_length"]), float(b["vfog_length"]), t),
		"vfog_sky_affect": lerpf(float(a["vfog_sky_affect"]), float(b["vfog_sky_affect"]), t),
		"glow_intensity": lerpf(float(a["glow_intensity"]), float(b["glow_intensity"]), t),
		"glow_strength": lerpf(float(a["glow_strength"]), float(b["glow_strength"]), t),
		"glow_bloom": lerpf(float(a["glow_bloom"]), float(b["glow_bloom"]), t),
		"glow_threshold": lerpf(float(a["glow_threshold"]), float(b["glow_threshold"]), t),
		"exposure": lerpf(float(a["exposure"]), float(b["exposure"]), t),
		"snow_intensity": lerpf(float(a["snow_intensity"]), float(b["snow_intensity"]), t),
		"flake_tint": (a["flake_tint"] as Color).lerp(b["flake_tint"] as Color, t),
		"wind_vec": (a["wind_vec"] as Vector3).lerp(b["wind_vec"] as Vector3, t),
		"lantern_intensity": lerpf(float(a["lantern_intensity"]), float(b["lantern_intensity"]), t),
		"night_lighting": lerpf(float(a["night_lighting"]), float(b["night_lighting"]), t),
		"lake_sun_tint": (a["lake_sun_tint"] as Color).lerp(b["lake_sun_tint"] as Color, t),
		"lake_night_factor": lerpf(float(a["lake_night_factor"]), float(b["lake_night_factor"]), t),
	}


func _apply_time_state(hours: float, force_emit: bool) -> void:
	var st := _sample_state_at_hours(hours)

	# 1. Sun / Moon DirectionalLight3D (+Z points toward sun in ProceduralSkyMaterial)
	var sky_dir := (st["sun_dir_sky"] as Vector3).normalized()
	var sun_col: Color = st["sun_color"]
	_base_shadow_opacity = float(st["shadow_opacity"])
	if _sun_light != null:
		var z_axis := sky_dir
		var x_axis := Vector3.UP.cross(z_axis)
		if x_axis.length_squared() < 0.0001:
			x_axis = Vector3.RIGHT
		x_axis = x_axis.normalized()
		var y_axis := z_axis.cross(x_axis).normalized()
		_sun_light.global_basis = Basis(x_axis, y_axis, z_axis)
		_sun_light.light_color = sun_col
		_sun_light.light_energy = float(st["sun_energy"])
		_sun_light.shadow_opacity = lerpf(_base_shadow_opacity, _base_shadow_opacity * 0.36, _local_lamp_shadow_relief)

	# Sync M4 global shader parameters for view-dependent diamond/lantern snow glitter
	var lantern_lvl_gl := float(st["lantern_intensity"])
	var night_lvl_gl := float(st["night_lighting"])
	_dbg_sun_dir_world = sky_dir
	_dbg_lantern_glint_intensity = lerpf(0.06, 1.35, clampf(lantern_lvl_gl * (0.25 + 0.75 * night_lvl_gl), 0.0, 1.0))
	RenderingServer.global_shader_parameter_set("sun_dir_world", sky_dir)
	RenderingServer.global_shader_parameter_set("sun_color_world", Vector3(sun_col.r, sun_col.g, sun_col.b))
	RenderingServer.global_shader_parameter_set("lantern_glint_tint", Vector3(1.0, 0.78, 0.40))
	RenderingServer.global_shader_parameter_set("lantern_glint_intensity", _dbg_lantern_glint_intensity)

	# 2. Sky Material (optional winter HDRI PanoramaSkyMaterial with seamless ProceduralSkyMaterial fallback)
	if _sky_mat != null:
		_sky_mat.sky_top_color = st["sky_top"]
		_sky_mat.sky_horizon_color = st["sky_horizon"]
		_sky_mat.sky_curve = float(st["sky_curve"])
		_sky_mat.ground_bottom_color = st["ground_bottom"]
		_sky_mat.ground_horizon_color = st["ground_horizon"]
		_sky_mat.sky_energy_multiplier = float(st["sky_energy"])
		_sky_mat.sun_angle_max = float(st["sun_angle_max"])

	var sky_slot := 0 if hours < 17.15 else (1 if hours < 18.65 else 2)
	var using_pano := false
	if _env != null and _env.sky != null:
		if use_hdri_sky and _pano_sky_mat != null and _hdri_slots[sky_slot] != null:
			if _pano_sky_mat.panorama != _hdri_slots[sky_slot]:
				_pano_sky_mat.panorama = _hdri_slots[sky_slot]
			_pano_sky_mat.energy_multiplier = float(st["hdri_energy"])
			if _env.sky.sky_material != _pano_sky_mat:
				_env.sky.sky_material = _pano_sky_mat
			_active_sky_mode = "panorama:%s" % _hdri_names[sky_slot]
			using_pano = true
		else:
			if _env.sky.sky_material != _sky_mat:
				_env.sky.sky_material = _sky_mat
			_active_sky_mode = "procedural"

	# 3. Environment (Ambient, Fog, Volumetric Fog, Glow, Exposure)
	if _env != null:
		_env.ambient_light_color = st["ambient_color"]
		_env.ambient_light_energy = float(st["ambient_energy"])
		var sky_contrib := float(st["ambient_sky_contrib"])
		_env.ambient_light_sky_contribution = sky_contrib * (0.58 if using_pano else 1.0)

		_env.fog_light_color = st["fog_color"]
		_env.fog_density = float(st["fog_density"])
		_env.fog_aerial_perspective = float(st["fog_aerial"])
		_env.fog_sun_scatter = float(st["fog_sun_scatter"])

		_env.volumetric_fog_density = float(st["vfog_density"])
		_env.volumetric_fog_albedo = st["vfog_albedo"]
		_env.volumetric_fog_anisotropy = float(st["vfog_anisotropy"])
		_env.volumetric_fog_length = float(st["vfog_length"])
		_env.volumetric_fog_sky_affect = float(st["vfog_sky_affect"])

		_env.glow_intensity = float(st["glow_intensity"])
		_env.glow_strength = float(st["glow_strength"])
		_env.glow_bloom = float(st["glow_bloom"])
		_env.glow_hdr_threshold = float(st["glow_threshold"])
		_env.tonemap_exposure = float(st["exposure"])

	# 4. Dual-layer Snow Weather
	var snow_lvl := float(st["snow_intensity"])
	if absf(snow_lvl - current_snow_intensity) > 0.01 or force_emit:
		current_snow_intensity = snow_lvl
		snow_intensity_changed.emit(current_snow_intensity)
	if _snow_weather != null:
		_prevailing = st["wind_vec"]
		_snow_weather.set_snow_state(snow_lvl, st["flake_tint"], lake_wind)

	# 5. Optional wired world scene targets
	var lantern_lvl := float(st["lantern_intensity"])
	var night_lvl := float(st["night_lighting"])
	if _long_corridor != null and _long_corridor.has_method("set_lantern_intensity"):
		_long_corridor.call("set_lantern_intensity", lantern_lvl)
	if _longevity_hill != null and _longevity_hill.has_method("set_night_lighting"):
		_longevity_hill.call("set_night_lighting", night_lvl)
	if _marble_boat_pier != null and _marble_boat_pier.has_method("set_night_lighting"):
		_marble_boat_pier.call("set_night_lighting", night_lvl)
	if _kunming_lake != null and _kunming_lake.has_method("set_atmosphere_tint"):
		_kunming_lake.call("set_atmosphere_tint", st["lake_sun_tint"], float(st["lake_night_factor"]))

	# Trigger warm lantern ignition chime when crossing into night lighting
	if not force_emit and _last_lantern_level < 0.88 and lantern_lvl >= 0.88:
		lamps_ignited.emit()
	_last_lantern_level = lantern_lvl

	# 6. Clock & Weather label update
	if _using_preset_label:
		var preset_dict := _presets[current_preset_index]
		current_time_label = String(preset_dict["time_label"])
		current_weather_label = String(preset_dict["weather_label"])
	else:
		var nearest_idx := _nearest_preset_index(hours)
		current_preset_index = nearest_idx
		current_time_label = _format_clock(hours)
		if hours < 17.15:
			current_weather_label = "暮雪"
		elif hours < 18.65:
			current_weather_label = "蓝调飘雪"
		else:
			current_weather_label = "雪夜亮灯"

	var sig_key := "%s|%s|%d" % [current_time_label, current_weather_label, current_preset_index]
	if force_emit or sig_key != _last_emitted_label:
		_last_emitted_label = sig_key
		preset_changed.emit(current_time_label, current_weather_label, current_preset_index)


func _nearest_preset_index(hours: float) -> int:
	var best_idx := 0
	var best_dist := 999.0
	for i in range(PRESET_HOURS.size()):
		var d := absf(hours - PRESET_HOURS[i])
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _format_clock(hours: float) -> String:
	var total_mins := int(round(hours * 60.0))
	@warning_ignore("integer_division")
	var hh := (total_mins / 60) % 24
	var mm := total_mins % 60
	return "%02d:%02d" % [hh, mm]
