class_name SnowWeather
extends Node3D
## Dual-layer camera-following falling snow weather system for Yiheyuan Snow (V1).
## Foreground layer: fine crisp flakes drifting through near space with camera-near fade.
## Background layer: wider serene curtain of slower drifting mid-distance snow.

const SNOWFLAKE_TEX_PATH := "res://assets/textures/environment/snowflake_soft.png"

@export var follow_target_path: NodePath
@export_range(0.0, 1.0, 0.01) var snow_intensity: float = 0.52

var _fg_particles: GPUParticles3D
var _bg_particles: GPUParticles3D
var _fg_proc: ParticleProcessMaterial
var _bg_proc: ParticleProcessMaterial
var _fg_mat: StandardMaterial3D
var _bg_mat: StandardMaterial3D
var _flake_tex: Texture2D
var _last_anchor: Vector3 = Vector3.INF


func _ready() -> void:
	_flake_tex = _load_or_build_snowflake_texture()
	_build_snow_layers()
	set_snow_state(snow_intensity, Color(1.0, 0.96, 0.92, 0.86), Vector3(0.32, 0.0, 0.14))


func _process(_delta: float) -> void:
	var anchor := _resolve_follow_position()
	var forward := _resolve_follow_forward()
	var jumped := _last_anchor != Vector3.INF and anchor.distance_to(_last_anchor) > 14.0
	_last_anchor = anchor

	if _fg_particles != null:
		_fg_particles.global_position = anchor + forward * 4.2 + Vector3(0.0, 4.2, 0.0)
	if _bg_particles != null:
		_bg_particles.global_position = anchor + forward * 9.0 + Vector3(0.0, 7.6, 0.0)

	if jumped:
		if _fg_particles != null and _fg_particles.emitting:
			_fg_particles.restart()
		if _bg_particles != null and _bg_particles.emitting:
			_bg_particles.restart()


func set_snow_state(intensity: float, flake_tint: Color, wind_vec: Vector3 = Vector3(0.35, 0.0, 0.15)) -> void:
	snow_intensity = clampf(intensity, 0.0, 1.0)
	var fg_ratio := lerpf(0.28, 1.0, snow_intensity)
	var bg_ratio := lerpf(0.32, 1.0, snow_intensity)

	if _fg_particles != null:
		_fg_particles.amount_ratio = fg_ratio
		_fg_particles.emitting = snow_intensity > 0.02
	if _bg_particles != null:
		_bg_particles.amount_ratio = bg_ratio
		_bg_particles.emitting = snow_intensity > 0.02

	if _fg_mat != null:
		_fg_mat.albedo_color = flake_tint
	if _bg_mat != null:
		# Keep mid/far layer softer and translucent so distant flakes never read as pinpoint stars
		_bg_mat.albedo_color = Color(flake_tint.r, flake_tint.g, flake_tint.b, flake_tint.a * 0.44)

	set_wind(wind_vec)


func set_wind(wind_vec: Vector3) -> void:
	if _fg_proc != null:
		_fg_proc.direction = Vector3(wind_vec.x, -1, wind_vec.z)
		_fg_proc.gravity = Vector3(wind_vec.x * 1.05, -1.52 - snow_intensity * 0.35, wind_vec.z * 1.05)
	if _bg_proc != null:
		_bg_proc.direction = Vector3(wind_vec.x, -1, wind_vec.z)
		_bg_proc.gravity = Vector3(wind_vec.x * 1.35, -1.22 - snow_intensity * 0.28, wind_vec.z * 1.35)


func _resolve_follow_position() -> Vector3:
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null:
			return cam.global_position
	if not follow_target_path.is_empty():
		var target := get_node_or_null(follow_target_path) as Node3D
		if target != null:
			return target.global_position
	return global_position


func _resolve_follow_forward() -> Vector3:
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null:
			var f := -cam.global_basis.z
			f.y = 0.0
			if f.length_squared() > 0.001:
				return f.normalized()
	return Vector3(0.0, 0.0, -1.0)


func _build_snow_layers() -> void:
	var alpha_ramp := _make_lifetime_alpha_ramp()

	# Layer 1: Soft bokeh foreground flakes with gentle wind-drift slant
	_fg_particles = get_node_or_null("ForegroundSnow") as GPUParticles3D
	if _fg_particles == null:
		_fg_particles = GPUParticles3D.new()
		_fg_particles.name = "ForegroundSnow"
		add_child(_fg_particles)
	_fg_particles.top_level = true
	_fg_particles.amount = 1050
	_fg_particles.lifetime = 4.6
	_fg_particles.preprocess = 2.6
	_fg_particles.fixed_fps = 30
	_fg_particles.local_coords = false
	_fg_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fg_particles.visibility_aabb = AABB(Vector3(-24.0, -16.0, -24.0), Vector3(48.0, 32.0, 48.0))

	_fg_proc = ParticleProcessMaterial.new()
	_fg_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_fg_proc.emission_box_extents = Vector3(11.5, 4.6, 11.5)
	_fg_proc.direction = Vector3(0.28, -1.0, 0.12)
	_fg_proc.spread = 20.0
	_fg_proc.initial_velocity_min = 0.35
	_fg_proc.initial_velocity_max = 0.85
	_fg_proc.gravity = Vector3(0.45, -1.55, 0.18)
	_fg_proc.damping_min = 0.32
	_fg_proc.damping_max = 0.65
	_fg_proc.angle_min = -24.0
	_fg_proc.angle_max = -8.0
	_fg_proc.turbulence_enabled = true
	_fg_proc.turbulence_noise_strength = 1.05
	_fg_proc.turbulence_noise_scale = 2.2
	_fg_proc.turbulence_noise_speed_random = 0.45
	_fg_proc.turbulence_influence_min = 0.14
	_fg_proc.turbulence_influence_max = 0.30
	_fg_proc.scale_min = 0.036
	_fg_proc.scale_max = 0.095
	_fg_proc.color_ramp = alpha_ramp
	_fg_particles.process_material = _fg_proc

	_fg_mat = _make_flake_material(0.85, 2.0)
	var fg_quad := QuadMesh.new()
	# Slight vertical wind-blur aspect so flakes read unmistakably as drifting snow, never stars
	fg_quad.size = Vector2(0.86, 1.42)
	fg_quad.material = _fg_mat
	_fg_particles.draw_pass_1 = fg_quad

	# Layer 2: Soft atmospheric mid-distance drifting snow curtain
	_bg_particles = get_node_or_null("BackgroundSnow") as GPUParticles3D
	if _bg_particles == null:
		_bg_particles = GPUParticles3D.new()
		_bg_particles.name = "BackgroundSnow"
		add_child(_bg_particles)
	_bg_particles.top_level = true
	_bg_particles.amount = 1350
	_bg_particles.lifetime = 6.8
	_bg_particles.preprocess = 3.2
	_bg_particles.fixed_fps = 24
	_bg_particles.local_coords = false
	_bg_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bg_particles.visibility_aabb = AABB(Vector3(-48.0, -28.0, -48.0), Vector3(96.0, 56.0, 96.0))

	_bg_proc = ParticleProcessMaterial.new()
	_bg_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_bg_proc.emission_box_extents = Vector3(25.0, 8.2, 25.0)
	_bg_proc.direction = Vector3(0.32, -1.0, 0.14)
	_bg_proc.spread = 24.0
	_bg_proc.initial_velocity_min = 0.40
	_bg_proc.initial_velocity_max = 0.95
	_bg_proc.gravity = Vector3(0.58, -1.28, 0.22)
	_bg_proc.damping_min = 0.28
	_bg_proc.damping_max = 0.60
	_bg_proc.angle_min = -26.0
	_bg_proc.angle_max = -10.0
	_bg_proc.turbulence_enabled = true
	_bg_proc.turbulence_noise_strength = 1.40
	_bg_proc.turbulence_noise_scale = 1.6
	_bg_proc.turbulence_noise_speed_random = 0.35
	_bg_proc.turbulence_influence_min = 0.12
	_bg_proc.turbulence_influence_max = 0.26
	_bg_proc.scale_min = 0.068
	_bg_proc.scale_max = 0.145
	_bg_proc.color_ramp = alpha_ramp
	_bg_particles.process_material = _bg_proc

	_bg_mat = _make_flake_material(3.8, 8.5)
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(0.84, 1.48)
	bg_quad.material = _bg_mat
	_bg_particles.draw_pass_1 = bg_quad


func _make_flake_material(fade_min: float, fade_max: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.no_depth_test = false
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _flake_tex
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = fade_min
	mat.distance_fade_max_distance = fade_max
	return mat


func _make_lifetime_alpha_ramp() -> GradientTexture1D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.14, 0.80, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.92),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	return tex


func _load_or_build_snowflake_texture() -> Texture2D:
	if ResourceLoader.exists(SNOWFLAKE_TEX_PATH):
		var res := ResourceLoader.load(SNOWFLAKE_TEX_PATH)
		if res is Texture2D:
			return res
	var abs_p := ProjectSettings.globalize_path(SNOWFLAKE_TEX_PATH)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null:
			return ImageTexture.create_from_image(img)

	# Crisp procedural fallback
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var r := sqrt(nx * nx + ny * ny)
			var a := clampf(exp(-(r * r) / 0.18) * (1.0 - smoothstep(0.65, 0.98, r)), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)
