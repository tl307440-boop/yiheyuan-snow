shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Gentle winter wind vertex sway shader for weeping willow branches & hanging frosted strands
// Supports both opaque meshes (default white texture) and alpha-scissored foliage cards.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(0.36, 0.34, 0.30, 1.0);
uniform vec3 frost_color : source_color = vec3(0.89, 0.93, 0.98);
uniform float frost_amount : hint_range(0.0, 1.0) = 0.56;
uniform float tip_frost_boost : hint_range(0.0, 1.0) = 0.32;

uniform float wind_strength : hint_range(0.0, 1.0) = 0.14;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.15;
global uniform vec2 lake_breeze;
uniform vec2 wind_direction = vec2(0.84, 0.54);
uniform float sway_uv_power : hint_range(0.2, 3.0) = 1.35;
uniform bool use_vertex_color_mask = false;

uniform float roughness_val : hint_range(0.0, 1.0) = 0.78;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.35;
uniform float backlight_strength : hint_range(0.0, 0.6) = 0.20;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_tip_factor;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y),
		u.z
	);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Hanging willow strands attach at UV.y == 0 (top) and sway freely toward UV.y == 1 (bottom tip)
	float sway_mask = use_vertex_color_mask ? COLOR.r : pow(clamp(UV.y, 0.0, 1.0), sway_uv_power);
	v_tip_factor = sway_mask;

	vec2 wdir = normalize(lake_breeze + wind_direction * 0.001);
	vec2 wperp = vec2(-wdir.y, wdir.x);

	// Multi-frequency organic winter breeze + slow lakeside gusts
	float phase = dot(world_pos.xz, wdir * 0.45) + world_pos.y * 0.35;
	float gust = clamp(length(lake_breeze) * 1.45, 0.0, 1.6);
	float primary_sway = sin(TIME * wind_speed + phase);
	float flutter = sin(TIME * (wind_speed * 2.35) + phase * 2.7 + world_pos.x * 1.9) * 0.28;

	float disp_main = (primary_sway * 0.43 + 0.58 + flutter) * wind_strength * gust * sway_mask;
	float disp_cross = cos(TIME * (wind_speed * 0.82) + phase * 1.35) * wind_strength * 0.30 * gust * sway_mask;

	// Apply sway in world space converted back cleanly into local space so rotated boughs sway coherently
	vec3 world_offset = vec3(
		wdir.x * disp_main + wperp.x * disp_cross,
		abs(disp_main) * 0.14,
		wdir.y * disp_main + wperp.y * disp_cross
	);
	vec3 local_offset = (inverse(MODEL_MATRIX) * vec4(world_offset, 0.0)).xyz;
	VERTEX += local_offset;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	float alpha = tex.a * albedo_color.a;
	if (alpha_scissor_threshold > 0.001) {
		ALPHA = alpha;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
	}

	vec3 wn = normalize(v_world_normal);
	// Handle backfacing double-sided cards gracefully
	if (!FRONT_FACING) {
		wn = -wn;
	}

	float rime_noise = noise3(v_world_pos * 1.85);
	float upward_rime = smoothstep(-0.15, 0.68, wn.y + (rime_noise - 0.5) * 0.55);
	float frost_mask = clamp(
		(upward_rime * 0.72 + v_tip_factor * tip_frost_boost + rime_noise * 0.25) * frost_amount,
		0.0,
		1.0
	);

	vec3 twig_col = tex.rgb * albedo_color.rgb;
	vec3 final_col = mix(twig_col, frost_color, frost_mask);

	ALBEDO = final_col;
	ROUGHNESS = mix(roughness_val, 0.86, frost_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.32, 0.52, frost_mask);
	BACKLIGHT = final_col * backlight_strength;
}
