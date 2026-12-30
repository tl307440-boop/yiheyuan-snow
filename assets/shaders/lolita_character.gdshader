shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_texture : filter_linear_mipmap_anisotropic;
uniform sampler2D metallic_texture : filter_linear_mipmap_anisotropic;

uniform bool has_albedo_tex = true;
uniform bool has_normal_tex = true;
uniform bool has_roughness_tex = true;
uniform bool has_metallic_tex = true;
uniform int roughness_channel = 1; // glTF metallicRoughness G = 1
uniform int metallic_channel = 2;  // glTF metallicRoughness B = 2

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 1.0;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.85;

uniform float wrap_amount : hint_range(0.0, 0.8) = 0.24;
uniform float shadow_softness : hint_range(0.0, 1.0) = 0.56;
uniform vec3 shadow_tint : source_color = vec3(0.78, 0.84, 0.96);

uniform float rim_strength : hint_range(0.0, 3.0) = 0.54;
uniform float rim_power : hint_range(1.0, 8.0) = 3.2;
uniform vec3 rim_tint : source_color = vec3(1.0, 0.95, 0.88);
uniform float sss_strength : hint_range(0.0, 1.5) = 0.22;
uniform vec3 sss_tint : source_color = vec3(1.0, 0.86, 0.82);

uniform float sit_plane_weight : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sit_seat_origin = vec3(0.0);
uniform vec3 sit_seat_fwd = vec3(0.0, 0.0, -1.0);
uniform float sit_plank_front = 0.16;


float _pick_channel(vec4 s, int ch) {
	if (ch == 0) {
		return s.r;
	} else if (ch == 1) {
		return s.g;
	} else if (ch == 2) {
		return s.b;
	}
	return s.a;
}


void vertex() {
	if (sit_plane_weight > 0.001) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float floor_y = sit_seat_origin.y + 0.014;
		if (wp.y < floor_y) {
			vec2 fwd2 = normalize(sit_seat_fwd.xz + vec2(0.0, 1e-5));
			float fwd = dot(wp.xz - sit_seat_origin.xz, fwd2);
			float plank_zone = 1.0 - smoothstep(sit_plank_front - 0.02, sit_plank_front + 0.065, fwd);
			float height_band = smoothstep(sit_seat_origin.y - 0.36, sit_seat_origin.y - 0.24, wp.y);
			float mask = plank_zone * height_band * sit_plane_weight;
			if (mask > 0.001) {
				float pen = floor_y - wp.y;
				wp.y += pen * mask;
				float inner_tuck = smoothstep(0.02, 0.14, pen) * (1.0 - smoothstep(0.0, sit_plank_front + 0.04, fwd));
				wp.xz -= fwd2 * (inner_tuck * 0.015 * mask);
				VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
			}
		}
	}
}


void fragment() {
	vec4 tex_col = has_albedo_tex ? texture(albedo_texture, UV) : vec4(1.0);
	ALBEDO = tex_col.rgb * albedo_color.rgb;

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_texture, UV).xyz;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	float r_tex = has_roughness_tex ? _pick_channel(texture(roughness_texture, UV), roughness_channel) : 0.82;
	float m_tex = has_metallic_tex ? _pick_channel(texture(metallic_texture, UV), metallic_channel) : 0.0;
	ROUGHNESS = clamp(r_tex * roughness_val, 0.56, 0.96);
	METALLIC = clamp(m_tex * metallic_val, 0.0, 0.35);
	SPECULAR = 0.26;
}


void light() {
	// Soft wrap diffuse prevents bangs & bonnet lace from casting harsh black cuts across the face
	float ndotl_raw = dot(NORMAL, LIGHT);
	float ndotl_wrap = clamp((ndotl_raw + wrap_amount) / (1.0 + wrap_amount), 0.0, 1.0);
	float soft_att = mix(ATTENUATION, pow(max(ATTENUATION, 0.0), 0.62), shadow_softness);
	vec3 lit_tone = mix(shadow_tint, vec3(1.0), smoothstep(0.06, 0.68, ndotl_wrap * soft_att));

	// Note: Godot 4 multiplies DIFFUSE_LIGHT by ALBEDO*(1-METALLIC) automatically after light()
	DIFFUSE_LIGHT += (ndotl_wrap * soft_att) * lit_tone * LIGHT_COLOR / PI;

	// Gate rim & SSS by real light strength so subtle sky/snow bounce fill never fakes backlight
	float light_luma = max(LIGHT_COLOR.r, max(LIGHT_COLOR.g, LIGHT_COLOR.b));
	float real_light_gate = smoothstep(0.14, 0.38, light_luma * max(ATTENUATION, 0.0));

	// Subtle translucent winter SSS for plush cape, fabric & face warmth when backlit/grazed
	float sss_term = pow(clamp(dot(VIEW, -LIGHT + NORMAL * 0.35), 0.0, 1.0), 3.0) * (0.28 + 0.72 * soft_att) * real_light_gate;
	DIFFUSE_LIGHT += sss_tint * sss_term * sss_strength * LIGHT_COLOR / PI;

	// True directional backlight / rim contour gated strictly by view-vs-light opposition
	float back_align = smoothstep(-0.12, 0.76, dot(-VIEW, LIGHT));
	float fresnel = pow(clamp(1.0 - max(dot(NORMAL, VIEW), 0.0), 0.0, 1.0), rim_power);
	float up_bias = smoothstep(-0.25, 0.58, NORMAL.y * 0.5 + 0.5);
	vec3 rim_contrib = mix(vec3(1.0), ALBEDO, 0.32) * rim_tint * fresnel * back_align * up_bias * rim_strength * (0.25 + 0.75 * soft_att) * real_light_gate;

	// Soft matte cloth specular lobe + directional backlight rim into SPECULAR_LIGHT
	vec3 half_vec = normalize(LIGHT + VIEW);
	float ndoth = max(dot(NORMAL, half_vec), 0.0);
	float shininess = mix(10.0, 48.0, clamp(1.0 - ROUGHNESS, 0.0, 1.0));
	float spec_term = pow(ndoth, shininess) * max(ndotl_raw, 0.0) * 0.08 * SPECULAR_AMOUNT;
	SPECULAR_LIGHT += (rim_contrib * 0.65 + vec3(spec_term)) * LIGHT_COLOR / PI;
}
