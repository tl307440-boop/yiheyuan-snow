shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D deck_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D deck_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D deck_rough : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 grip_color : source_color = vec3(0.145, 0.138, 0.128);
uniform vec3 wood_tint : source_color = vec3(0.78, 0.54, 0.30);
uniform float uv_scale = 4.6;

varying vec3 v_local_n;
varying vec3 v_local_pos;
varying vec2 v_uv;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_local_n = NORMAL;
	v_local_pos = VERTEX;
	v_uv = UV;
}

void fragment() {
	vec3 n = normalize(v_local_n);
	float top = smoothstep(0.20, 0.55, n.y);
	float bottom = smoothstep(0.20, 0.55, -n.y);
	vec2 ply_uv = vec2(v_local_pos.z * 1.35, v_local_pos.x * 3.4) * uv_scale;
	vec3 atlas = texture(deck_albedo, v_uv).rgb;
	vec3 ply = texture(wood_albedo, ply_uv).rgb * wood_tint;
	float ply_band = abs(fract(v_local_pos.y * 62.0) - 0.5);
	ply *= mix(0.84, 1.08, ply_band);
	float atlas_luma = dot(atlas, vec3(0.299, 0.587, 0.114));
	float grain = texture(wood_rough, ply_uv).r;
	vec3 wood_n = texture(wood_normal, ply_uv).xyz;
	vec3 atlas_n = texture(deck_normal, v_uv).xyz;

	vec2 grit_uv = v_local_pos.xz * 52.0;
	float g1 = value_noise(grit_uv);
	float g2 = value_noise(grit_uv * 2.35 + vec2(5.2, 1.7));
	float g3 = value_noise(grit_uv * 5.1 + vec2(1.4, 8.6));
	float grit = g1 * 0.48 + g2 * 0.32 + g3 * 0.20;
	float spark = step(0.86, g3) * 0.18;
	float grip_mask = 1.0 - smoothstep(0.08, 0.22, atlas_luma);
	vec3 grip = mix(atlas * 1.18, grip_color * mix(0.88, 1.18, grit) + vec3(spark), 0.42);

	vec3 top_col = mix(mix(atlas, ply, 0.18), grip, grip_mask * 0.72);
	vec3 belly = mix(atlas, ply * 1.04, 0.22);
	ALBEDO = mix(mix(ply, belly, bottom), top_col, top);

	vec3 grit_n = vec3(0.5 + (g1 - 0.5) * 0.28, 0.5 + (g2 - 0.5) * 0.28, 1.0);
	NORMAL_MAP = mix(mix(atlas_n, wood_n, 0.22), mix(atlas_n, grit_n, grip_mask * 0.55), top);
	NORMAL_MAP_DEPTH = mix(0.78, 0.96, top * grip_mask);
	float rough_atlas = texture(deck_rough, v_uv).r;
	float ply_rough = clamp(0.30 + grain * 0.18 + rough_atlas * 0.04, 0.22, 0.52);
	float grip_rough = mix(0.78, 0.94, grit);
	ROUGHNESS = mix(ply_rough, mix(ply_rough, grip_rough, grip_mask), top);
	METALLIC = 0.02;
	SPECULAR = mix(0.48, mix(0.36, 0.16, grip_mask), top);
	CLEARCOAT = mix(0.22, mix(0.12, 0.03, grip_mask), top);
	CLEARCOAT_ROUGHNESS = mix(0.26, mix(0.34, 0.72, grip_mask), top);
}
