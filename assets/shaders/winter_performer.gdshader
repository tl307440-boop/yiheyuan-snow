shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Winter performer: authored UV atlas + silk micro-detail.
// Skating lifts the hanging hem with a spatially continuous field. Texture
// masks in vertex() used to disagree across UV seams and shred the robe.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D silk_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silk_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silk_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float skate_clear : hint_range(0.0, 1.0) = 0.0;
uniform float skate_rest_ready : hint_range(0.0, 1.0) = 0.0;
uniform float skate_hide_cards : hint_range(0.0, 1.0) = 0.0;
uniform vec3 skate_origin = vec3(0.0, 0.09, 0.0);
uniform vec3 skate_axis = vec3(0.0, 0.0, 1.0);
uniform vec3 skate_back = vec3(0.0, 0.0, 1.0);
uniform vec3 skate_body = vec3(0.0, 0.86, 0.0);
uniform vec3 skate_hip_rest = vec3(0.0, 0.90, 0.0);
uniform vec3 skate_foot_l = vec3(0.0);
uniform vec3 skate_foot_r = vec3(0.0);
uniform vec3 skate_hand_l = vec3(0.0);
uniform vec3 skate_hand_r = vec3(0.0);
uniform vec3 skate_head = vec3(0.0, 1.52, 0.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.52;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float silk_scale = 3.6;
uniform vec3 silk_tint : source_color = vec3(0.50, 0.36, 0.70);
uniform vec3 hair_tint : source_color = vec3(0.07, 0.06, 0.08);
uniform vec3 skin_tint : source_color = vec3(0.72, 0.58, 0.52);
uniform vec3 boot_tint : source_color = vec3(0.16, 0.13, 0.12);

varying vec2 v_uv;
varying vec3 v_model_pos;
varying vec3 v_model_n;
varying float v_rest_y;
varying float v_hide_card;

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
	vec3 rest = VERTEX;
	if (skate_rest_ready > 0.5) {
		rest = CUSTOM0.xyz;
	}
	v_rest_y = rest.y;
	v_hide_card = CUSTOM1.x;
	v_model_n = NORMAL;
	// Godot 4 skins VERTEX before vertex(). Keep body, boots, sleeves and hair
	// intact. The hanging robe is a field of thin silk cards, so any skate
	// gather must stay spatially continuous: no centreline split, no snap.
	if (skate_clear > 0.001) {
		// Godot skins VERTEX before vertex(). Rest-space inward gathers used to
		// disagree with the live silk cards and shred the robe into paper.
		// Keep one live-space hem lift so neighbouring cards stay welded.
		float live_boot = min(length(VERTEX - skate_foot_l), length(VERTEX - skate_foot_r));
		float boots_live = 1.0 - smoothstep(0.042, 0.132, live_boot);
		float hair = smoothstep(1.18, 1.38, rest.y);
		float torso = (1.0 - smoothstep(0.08, 0.18, length(VERTEX.xz))) * smoothstep(0.62, 0.90, rest.y);
		float protect = clamp(max(boots_live, max(hair, torso)), 0.0, 1.0);
		float hem_w = 1.0 - smoothstep(0.08, 0.86, rest.y);
		float cloth = hem_w * (1.0 - protect) * skate_clear;
		// Live-space hem lift keeps neighbouring silk cards welded while the
		// deck, trucks and boots stay readable under the long robe.
		VERTEX.y += cloth * 0.214;
		vec2 radial = VERTEX.xz;
		float rad = length(radial);
		if (rad > 0.045) {
			VERTEX.xz += (radial / rad) * cloth * 0.042;
		}
		vec3 back = skate_back;
		back.y = 0.0;
		if (dot(back, back) > 0.0001) {
			back = normalize(back);
		} else {
			back = vec3(0.0, 0.0, 1.0);
		}
		VERTEX += back * cloth * 0.036;
	}
	v_model_pos = VERTEX;
}

void fragment() {
	if (skate_hide_cards > 0.5 && v_hide_card > 0.5) {
		discard;
	}
	vec3 n = normalize(v_model_n);
	vec3 tex = texture(albedo_texture, v_uv).rgb;
	float luma = dot(tex, vec3(0.299, 0.587, 0.114));
	float skin = smoothstep(0.04, 0.16, tex.r - tex.b) * smoothstep(0.16, 0.34, luma) * (1.0 - smoothstep(0.78, 0.92, luma));
	float hair = (1.0 - smoothstep(0.07, 0.18, luma)) * (1.0 - skin);
	float cloth = clamp(1.0 - max(skin, hair), 0.0, 1.0);

	vec3 weave = triplanar_rgb(silk_albedo, v_model_pos, n, silk_scale);
	float weave_luma = dot(weave, vec3(0.299, 0.587, 0.114));
	vec3 cloth_col = tex * mix(0.92, 1.08, weave_luma);
	vec3 albedo = mix(tex, cloth_col, cloth * 0.28);
	albedo = mix(albedo, albedo * mix(vec3(1.0), silk_tint * 1.12, 0.04), cloth);

	ALBEDO = albedo;
	vec3 n_x = texture(silk_normal, v_model_pos.zy * silk_scale).xyz;
	vec3 n_y = texture(silk_normal, v_model_pos.xz * silk_scale).xyz;
	vec3 n_z = texture(silk_normal, v_model_pos.xy * silk_scale).xyz;
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= max(bw.x + bw.y + bw.z, 0.0001);
	vec3 silk_n = normalize(n_x * bw.x + n_y * bw.y + n_z * bw.z);
	vec3 authored_n = texture(normal_texture, v_uv).xyz;
	NORMAL_MAP = mix(authored_n, silk_n, cloth * 0.28);
	NORMAL_MAP_DEPTH = mix(0.92, 0.48, cloth);

	float r_x = texture(silk_rough, v_model_pos.zy * silk_scale).r;
	float r_y = texture(silk_rough, v_model_pos.xz * silk_scale).r;
	float r_z = texture(silk_rough, v_model_pos.xy * silk_scale).r;
	float r_tex = r_x * bw.x + r_y * bw.y + r_z * bw.z;
	float orm = texture(orm_texture, v_uv).g;
	ROUGHNESS = clamp(mix(roughness_val, mix(orm, r_tex, 0.35), 0.55), 0.28, 0.78);
	ROUGHNESS = mix(ROUGHNESS, 0.74, hair);
	ROUGHNESS = mix(ROUGHNESS, 0.46, skin);
	ROUGHNESS = mix(ROUGHNESS, 0.56, cloth);
	METALLIC = 0.0;
	SPECULAR = mix(0.28, 0.40, cloth);
	BACKLIGHT = albedo * mix(0.05, 0.16, cloth);
	ALPHA = 1.0;
}
