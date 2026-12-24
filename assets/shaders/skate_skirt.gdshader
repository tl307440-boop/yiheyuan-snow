shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Closed skate hem: silk PBR, spatially continuous, opens around the deck.

uniform sampler2D silk_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silk_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silk_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float skate_clear : hint_range(0.0, 1.0) = 0.0;
uniform vec3 skate_origin = vec3(0.0, 0.09, 0.0);
uniform vec3 skate_axis = vec3(0.0, 0.0, 1.0);
uniform vec3 skate_back = vec3(0.0, 0.0, 1.0);
uniform vec3 robe_tint : source_color = vec3(0.46, 0.34, 0.66);
uniform float silk_scale = 5.4;

varying vec3 v_model_pos;
varying vec3 v_model_n;
varying float v_rest_y;
varying vec2 v_uv;

vec3 triplanar_rgb(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= max(bw.x + bw.y + bw.z, 0.0001);
	vec3 x = texture(tex, p.zy * scale).rgb;
	vec3 y = texture(tex, p.xz * scale).rgb;
	vec3 z = texture(tex, p.xy * scale).rgb;
	return x * bw.x + y * bw.y + z * bw.z;
}

void vertex() {
	v_uv = UV;
	v_rest_y = VERTEX.y;
	v_model_n = NORMAL;
	if (skate_clear > 0.001) {
		vec3 back = skate_back;
		back.y = 0.0;
		if (dot(back, back) > 0.0001) {
			back = normalize(back);
		} else {
			back = vec3(0.0, 0.0, 1.0);
		}
		vec3 axis = skate_axis;
		axis.y = 0.0;
		if (dot(axis, axis) > 0.0001) {
			axis = normalize(axis);
		} else {
			axis = vec3(0.0, 0.0, 1.0);
		}
		vec3 side = vec3(-axis.z, 0.0, axis.x);
		float hem = 1.0 - smoothstep(0.28, 0.78, VERTEX.y);
		VERTEX.y += skate_clear * hem * 0.086;
		VERTEX += back * skate_clear * hem * 0.042;
		vec2 rest_rel = VERTEX.xz - skate_origin.xz;
		float along = rest_rel.x * axis.x + rest_rel.y * axis.z;
		float across = rest_rel.x * side.x + rest_rel.y * side.z;
		float over_deck = skate_clear * hem * (1.0 - smoothstep(0.05, 0.24, abs(across))) * (1.0 - smoothstep(0.22, 0.50, abs(along)));
		float side_sign = across >= 0.0 ? 1.0 : -1.0;
		VERTEX += side * side_sign * over_deck * 0.118;
		VERTEX.y += over_deck * 0.028;
	}
	v_model_pos = VERTEX;
}

void fragment() {
	vec3 n = normalize(v_model_n);
	vec3 weave = triplanar_rgb(silk_albedo, v_model_pos, n, silk_scale);
	float weave_luma = dot(weave, vec3(0.299, 0.587, 0.114));
	float fold = 0.90 + 0.10 * sin(v_uv.x * 18.0 + v_uv.y * 5.0);
	vec3 albedo = robe_tint * mix(0.86, 1.10, weave_luma) * fold;
	ALBEDO = albedo;
	vec3 n_x = texture(silk_normal, v_model_pos.zy * silk_scale).xyz;
	vec3 n_y = texture(silk_normal, v_model_pos.xz * silk_scale).xyz;
	vec3 n_z = texture(silk_normal, v_model_pos.xy * silk_scale).xyz;
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= max(bw.x + bw.y + bw.z, 0.0001);
	NORMAL_MAP = normalize(n_x * bw.x + n_y * bw.y + n_z * bw.z);
	NORMAL_MAP_DEPTH = 0.62;
	float r_x = texture(silk_rough, v_model_pos.zy * silk_scale).r;
	float r_y = texture(silk_rough, v_model_pos.xz * silk_scale).r;
	float r_z = texture(silk_rough, v_model_pos.xy * silk_scale).r;
	float rough = r_x * bw.x + r_y * bw.y + r_z * bw.z;
	ROUGHNESS = clamp(mix(0.46, 0.68, rough), 0.40, 0.72);
	METALLIC = 0.0;
	SPECULAR = 0.34;
	BACKLIGHT = albedo * 0.14;
	ALPHA = 1.0;
}
