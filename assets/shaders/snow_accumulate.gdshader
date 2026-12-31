shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// World-space upward-normal snow accumulation PBR shader for Summer Palace Snow (Godot 4.7.2 Forward+)
// V2.1: Full PBR support (normal_texture, normal_scale, roughness_texture, snow_normal_texture,
// optional snow_albedo_texture / snow_roughness_texture) with 100% backward-compatible safe fallbacks.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.72;
uniform vec2 uv_scale = vec2(1.0, 1.0);

// V2.1 PBR texture maps (safe hint_normal / hint_default_white fallbacks)
global uniform sampler2D snow_trail_tex : filter_linear, repeat_disable;
global uniform vec2 snow_trail_origin;
global uniform float snow_trail_size;
global uniform float snow_trail_active;
global uniform vec3 sun_dir_world;
global uniform vec3 sun_color_world;
global uniform vec3 lantern_glint_tint;
global uniform float lantern_glint_intensity;
global uniform vec3 local_lamp_pos;
global uniform float local_lamp_energy;

uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float snow_normal_scale : hint_range(0.0, 2.0) = 0.85;
uniform float snow_uv_scale = 0.28;
uniform sampler2D snow_albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float snow_amount : hint_range(0.0, 1.0) = 0.78;
uniform float snow_threshold : hint_range(-1.0, 1.0) = 0.45;
uniform float snow_softness : hint_range(0.01, 1.0) = 0.25;
uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 0.99);
uniform float glint_strength : hint_range(0.0, 1.0) = 0.18;

// Optional refinement uniforms (safe defaults)
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float snow_roughness : hint_range(0.0, 1.0) = 0.84;
uniform float noise_scale = 0.32;
uniform float noise_strength : hint_range(0.0, 0.6) = 0.22;
uniform float micro_bump_strength : hint_range(0.0, 0.6) = 0.16;
uniform vec3 snow_shadow_tint : source_color = vec3(0.77, 0.85, 0.94);
uniform float emission_strength : hint_range(0.0, 8.0) = 0.0;
uniform vec3 emission_color : source_color = vec3(1.0, 0.76, 0.38);

// Optional distant-terrain rock/cliff overlay on steep slopes (defaults are a no-op)
uniform sampler2D cliff_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cliff_blend_strength : hint_range(0.0, 1.0) = 0.0;
uniform float cliff_slope_start = 0.32;
uniform float cliff_slope_end = 0.74;
uniform float cliff_world_scale = 0.045;

// Optional per-instance variation via MultiMesh INSTANCE_CUSTOM (x=tint, y=snow offset, z=hue shift)
uniform float instance_tint_strength : hint_range(0.0, 1.0) = 0.0;
uniform float instance_snow_strength : hint_range(0.0, 0.4) = 0.0;
// Optional backward-compatible extensions for glTF ORM, semi-snow roofs, & vertex-colored MultiMesh flora
uniform bool orm_packed = false;
uniform float snow_max_opacity : hint_range(0.0, 1.0) = 1.0;
uniform float vertex_color_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_inst;
varying vec3 v_vcol;

// Precision-safe hash (avoids sin() banding at large world coordinates)
float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float value_noise3(vec3 p) {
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

	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);

	float nxy0 = mix(nx00, nx10, u.y);
	float nxy1 = mix(nx01, nx11, u.y);

	return mix(nxy0, nxy1, u.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float amp = 0.55;
	v += amp * value_noise3(p);
	p = p * 2.07 + vec3(13.7, 7.1, 19.3);
	amp *= 0.5;
	v += amp * value_noise3(p);
	p = p * 2.11 + vec3(5.3, 17.9, 11.1);
	amp *= 0.5;
	v += amp * value_noise3(p);
	return v / 0.9625;
}

mat2 rot2d(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

vec2 mirror_safe_uv(vec2 u) {
	vec2 m = abs(fract(u * 0.5) * 2.0 - 1.0);
	return m * 0.94 + 0.03;
}

vec3 sample_mirrored_rgb(sampler2D tex, vec2 u) {
	return textureGrad(tex, mirror_safe_uv(u), dFdx(u), dFdy(u)).rgb;
}

vec2 sample_mirrored_normal_xy(sampler2D ntex, vec2 u, float rot_angle) {
	vec2 raw = textureGrad(ntex, mirror_safe_uv(u), dFdx(u), dFdy(u)).xy * 2.0 - 1.0;
	vec2 fold_sign = clamp(-sin(u * 3.14159265) * 1.35, vec2(-1.0), vec2(1.0));
	vec2 oriented = raw * fold_sign;
	return rot2d(-rot_angle) * oriented;
}

// Triplanar procedural drift pattern for seamless breakup on slopes, roofs, and masonry
float triplanar_snow_noise(vec3 world_pos, vec3 world_n) {
	vec3 w = abs(world_n);
	w = pow(max(w, vec3(0.0001)), vec3(4.0));
	w /= (w.x + w.y + w.z);

	float n_y = fbm3(vec3(world_pos.x * 0.85, world_pos.y * 0.4, world_pos.z * 0.85) * noise_scale);
	float n_x = fbm3(vec3(world_pos.z, world_pos.y * 1.4, world_pos.x * 0.5) * noise_scale);
	float n_z = fbm3(vec3(world_pos.x, world_pos.y * 1.4, world_pos.z * 0.5) * noise_scale);
	return n_x * w.x + n_y * w.y + n_z * w.z;
}

// Backend-independent screen-space cotangent normal mapping (works cleanly even on procedural
// meshes that have no vertex TANGENT attribute, and is an exact identity for hint_normal default).
vec3 apply_tangent_normal_safe(vec3 n_view, vec3 view_pos, vec2 uv, vec3 map_rgb, float strength) {
	vec2 xy = (map_rgb.xy * 2.0 - 1.0) * strength;
	if (dot(xy, xy) < 1e-6) {
		return n_view;
	}
	vec3 dp1 = dFdx(view_pos);
	vec3 dp2 = dFdy(view_pos);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);

	float handed = dot(cross(dp1, dp2), n_view) >= 0.0 ? 1.0 : -1.0;
	vec3 dp2perp = cross(dp2, n_view) * handed;
	vec3 dp1perp = cross(n_view, dp1) * handed;

	vec3 t_vec = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 b_vec = dp2perp * duv1.y + dp1perp * duv2.y;
	float max_tb = max(dot(t_vec, t_vec), dot(b_vec, b_vec));
	if (max_tb < 1e-8) {
		return n_view;
	}
	float inv_max = inversesqrt(max_tb);
	mat3 tbn = mat3(t_vec * inv_max, b_vec * inv_max, n_view);
	// OpenGL nor_gl convention: +G points toward -V (up in image space)
	float nz = sqrt(max(1.0 - clamp(dot(xy, xy), 0.0, 0.99), 0.01));
	return normalize(tbn * normalize(vec3(xy.x, -xy.y, nz)));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (snow_trail_active > 0.5 && v_world_normal.y > 0.72 && snow_amount > 0.05 && v_world_pos.y > -1.4 && v_world_pos.y < 1.05) {
		vec2 tr_uv = (v_world_pos.xz - snow_trail_origin) / max(snow_trail_size, 1.0) + vec2(0.5);
		float edge_x = smoothstep(0.02, 0.06, tr_uv.x) * smoothstep(0.98, 0.94, tr_uv.x);
		float edge_y = smoothstep(0.02, 0.06, tr_uv.y) * smoothstep(0.98, 0.94, tr_uv.y);
		float tr_mask = edge_x * edge_y;
		if (tr_mask > 0.001) {
			vec2 tr = textureLod(snow_trail_tex, tr_uv, 0.0).rg;
			float disp = (-tr.r * 0.055 + tr.g * 0.028) * tr_mask * snow_amount;
			VERTEX.y += disp;
			v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		}
	}
	vec4 ic = INSTANCE_CUSTOM;
	if (ic.x + ic.y + ic.z + ic.w < 0.0001) {
		ic = vec4(0.5, 0.5, 0.5, 0.5);
	}
	v_inst = ic;
	v_vcol = COLOR.rgb;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 tex_sample = texture(albedo_texture, uv);
	vec3 base_albedo = tex_sample.rgb * albedo_color.rgb;
	if (vertex_color_strength > 0.001) {
		base_albedo *= mix(vec3(1.0), v_vcol, vertex_color_strength);
	}
	vec3 rm_sample = texture(roughness_texture, uv).rgb;
	float base_rough_tex = orm_packed ? rm_sample.g : rm_sample.r;
	float base_metal_eff = orm_packed ? clamp(metallic_val * rm_sample.b, 0.0, 1.0) : metallic_val;
	float base_ao = orm_packed ? mix(1.0, rm_sample.r, 0.85) : 1.0;
	float base_roughness = clamp(roughness_val * base_rough_tex, 0.05, 1.0);

	vec3 wn = normalize(v_world_normal);

	// Optional rock/cliff texture blended onto steep slopes (world-space triplanar, no UV seams)
	float cliff_mask = 0.0;
	if (cliff_blend_strength > 0.001) {
		vec3 cw = pow(max(abs(wn), vec3(0.0001)), vec3(4.0));
		cw /= (cw.x + cw.y + cw.z);
		vec3 cliff_rgb = (
			texture(cliff_texture, v_world_pos.zy * cliff_world_scale).rgb * cw.x +
			texture(cliff_texture, v_world_pos.xz * cliff_world_scale).rgb * cw.y +
			texture(cliff_texture, v_world_pos.xy * cliff_world_scale).rgb * cw.z
		);
		float cliff_slope = 1.0 - smoothstep(cliff_slope_start, cliff_slope_end, wn.y);
		float cliff_noise = fbm3(v_world_pos * 0.14 + vec3(2.3, 5.1, 7.7));
		cliff_mask = clamp(cliff_slope * (0.65 + 0.5 * cliff_noise), 0.0, 1.0) * cliff_blend_strength;
		base_albedo = mix(base_albedo, base_albedo * 0.30 + cliff_rgb * 0.78, cliff_mask);
		base_roughness = mix(base_roughness, 0.92, cliff_mask * 0.6);
	}

	// Optional per-instance colour variation (value + cool pine / deep ink / winter brown hue shift)
	if (instance_tint_strength > 0.001) {
		float inst_var = (v_inst.x - 0.5) * 2.0 * instance_tint_strength;
		float hue_s = (v_inst.z - 0.5) * 2.0 * instance_tint_strength;
		base_albedo *= vec3(1.0 + inst_var * 0.55 + hue_s * 0.24, 1.0 + inst_var * 0.65 - abs(hue_s) * 0.14, 1.0 + inst_var * 0.50 - hue_s * 0.18);
	}
	float macro_noise = triplanar_snow_noise(v_world_pos, wn);
	float detail_noise = value_noise3(v_world_pos * (noise_scale * 4.7) + vec3(3.1, 8.7, 1.9));
	float drift_noise = macro_noise * 0.72 + detail_noise * 0.28;

	// Upward-normal accumulation mask with procedural breakup
	float noise_offset = (drift_noise - 0.5) * 2.0 * noise_strength;
	float effective_threshold = mix(1.18, snow_threshold - 0.14, snow_amount)
		+ (v_inst.y - 0.5) * 2.0 * instance_snow_strength;
	float half_soft = max(snow_softness * 0.5, 0.005);
	float snow_mask = smoothstep(
		effective_threshold - half_soft,
		effective_threshold + half_soft,
		wn.y + noise_offset
	);
	snow_mask *= smoothstep(0.0, 0.12, snow_amount);
	// Snow does not cling to steep exposed rock faces
	snow_mask *= 1.0 - clamp(cliff_mask * 0.92, 0.0, 0.92);
	snow_mask *= snow_max_opacity;

	// 1. Base material tangent-space PBR normal map (softened underneath snow blanket)
	vec3 view_normal = normalize(NORMAL);
	if (normal_scale > 0.001) {
		vec3 base_nor_rgb = texture(normal_texture, uv).rgb;
		float base_nor_eff = normal_scale * (1.0 - snow_mask * 0.85);
		view_normal = apply_tangent_normal_safe(view_normal, VERTEX, uv, base_nor_rgb, base_nor_eff);
	}

	// 2. World-space dual-scale snow PBR normal + albedo + roughness detail (zero tiling, works without tangents)
	vec2 snow_uv_a = v_world_pos.xz * snow_uv_scale;
	vec2 snow_uv_b = rot2d(0.89) * (v_world_pos.xz * (snow_uv_scale * 0.53)) + vec2(0.37, 0.61);

	vec3 snow_tex_rgb = mix(
		sample_mirrored_rgb(snow_albedo_texture, snow_uv_a),
		sample_mirrored_rgb(snow_albedo_texture, snow_uv_b),
		0.40
	);
	float snow_rough_tex = mix(
		sample_mirrored_rgb(snow_roughness_texture, snow_uv_a).r,
		sample_mirrored_rgb(snow_roughness_texture, snow_uv_b).r,
		0.40
	);

	if (snow_mask > 0.01) {
		vec3 world_snow_pert = vec3(0.0);

		// Real PBR snow normal map mapped cleanly into world XZ tangent slopes
		if (snow_normal_scale > 0.001) {
			vec2 sn_a = sample_mirrored_normal_xy(snow_normal_texture, snow_uv_a, 0.0);
			vec2 sn_b = sample_mirrored_normal_xy(snow_normal_texture, snow_uv_b, 0.89);
			vec2 sn_xy = (sn_a * 0.65 + sn_b * 0.35) * (snow_normal_scale * snow_mask * 0.85);
			// OpenGL nor_gl: +X = +world X, +Y = -world Z
			world_snow_pert += vec3(sn_xy.x, 0.0, -sn_xy.y);
		}

		// Procedural pillowy macro drift normal relief
		if (micro_bump_strength > 0.001) {
			float eps = 0.18;
			vec3 bp = v_world_pos * (noise_scale * 2.4);
			float h0 = value_noise3(bp);
			float hx = value_noise3(bp + vec3(eps, 0.0, 0.0));
			float hz = value_noise3(bp + vec3(0.0, 0.0, eps));
			world_snow_pert += vec3(h0 - hx, 0.0, h0 - hz) * (micro_bump_strength * snow_mask * 1.35);
			// Near-field granular snow relief: adds readable wind-packed texture without far shimmer.
			float near_fade = 1.0 - smoothstep(14.0, 38.0, length(CAMERA_POSITION_WORLD - v_world_pos));
			vec3 fp = v_world_pos * (noise_scale * 10.5) + vec3(11.3, 4.7, 7.9);
			float f0 = value_noise3(fp);
			float fx = value_noise3(fp + vec3(eps, 0.0, 0.0));
			float fz = value_noise3(fp + vec3(0.0, 0.0, eps));
			world_snow_pert += vec3(f0 - fx, 0.0, f0 - fz) * (micro_bump_strength * snow_mask * near_fade * 0.62);
		}

		if (dot(world_snow_pert, world_snow_pert) > 1e-7) {
			vec3 view_grad = (VIEW_MATRIX * vec4(world_snow_pert, 0.0)).xyz;
			view_normal = normalize(view_normal + view_grad);
		}
	}

	// M3: Dynamic snowskate groove depth & pushed berm relief (ground snow surfaces only)
	float tr_groove = 0.0;
	float tr_berm = 0.0;
	float tr_active_mask = 0.0;
	if (snow_trail_active > 0.5 && wn.y > 0.72 && snow_mask > 0.15 && v_world_pos.y > -1.4 && v_world_pos.y < 1.05) {
		vec2 tr_uv = (v_world_pos.xz - snow_trail_origin) / max(snow_trail_size, 1.0) + vec2(0.5);
		float edge_x = smoothstep(0.02, 0.06, tr_uv.x) * smoothstep(0.98, 0.94, tr_uv.x);
		float edge_y = smoothstep(0.02, 0.06, tr_uv.y) * smoothstep(0.98, 0.94, tr_uv.y);
		tr_active_mask = edge_x * edge_y * smoothstep(0.15, 0.45, snow_mask);
		if (tr_active_mask > 0.001) {
			vec2 tc = texture(snow_trail_tex, tr_uv).rg;
			if (tc.r + tc.g > 0.002) {
				float tx = 1.0 / 1024.0;
				vec2 tl = texture(snow_trail_tex, tr_uv + vec2(-tx, 0.0)).rg;
				vec2 trr = texture(snow_trail_tex, tr_uv + vec2(tx, 0.0)).rg;
				vec2 td = texture(snow_trail_tex, tr_uv + vec2(0.0, -tx)).rg;
				vec2 tu = texture(snow_trail_tex, tr_uv + vec2(0.0, tx)).rg;
				float hc_l = -tl.r * 0.055 + tl.g * 0.028;
				float hc_r = -trr.r * 0.055 + trr.g * 0.028;
				float hc_d = -td.r * 0.055 + td.g * 0.028;
				float hc_u = -tu.r * 0.055 + tu.g * 0.028;
				vec3 groove_grad = vec3(hc_l - hc_r, 0.0, hc_d - hc_u) * (14.5 * tr_active_mask);
				view_normal = normalize(view_normal + (VIEW_MATRIX * vec4(groove_grad, 0.0)).xyz);
				tr_groove = tc.r * tr_active_mask;
				tr_berm = tc.g * tr_active_mask;
			}
		}
	}

	NORMAL = view_normal;

	// Snow color with PBR snow albedo detail + cool crevice variation + recessed skate grooves
	vec3 snow_tinted = snow_color * mix(vec3(1.0), snow_tex_rgb, 0.45);
	vec3 shaded_snow = mix(snow_shadow_tint, snow_tinted, clamp(0.45 + drift_noise * 0.65, 0.0, 1.0));
	shaded_snow *= mix(vec3(1.0), vec3(0.70, 0.77, 0.88), tr_groove * 0.78);
	shaded_snow += vec3(0.05, 0.055, 0.06) * tr_berm;
	float eff_snow_rough = clamp(snow_roughness * mix(0.85, 1.05, snow_rough_tex), 0.50, 1.0);
	eff_snow_rough = mix(eff_snow_rough, 0.56, tr_groove * 0.65);

	// M4: View-dependent anti-aliased 2-octave circular pinpoint micro-facet snow glitter
	vec3 to_cam = CAMERA_POSITION_WORLD - v_world_pos;
	float cam_dist = length(to_cam);
	vec3 view_dir_w = to_cam / max(cam_dist, 0.001);
	float dist_fade = 1.0 - smoothstep(10.0, 34.0, cam_dist);
	float px_w = max(length(dFdx(v_world_pos)), length(dFdy(v_world_pos)));
	vec2 wp_g = (abs(wn.y) > 0.6) ? v_world_pos.xz : ((abs(wn.x) > 0.6) ? v_world_pos.zy : v_world_pos.xy);

	vec3 sun_d = normalize(sun_dir_world);
	vec3 h_sun = normalize(view_dir_w + sun_d);
	float night_ramp = smoothstep(0.08, 0.72, lantern_glint_intensity);
	vec3 to_lamp = local_lamp_pos - v_world_pos;
	float lamp_dist = length(to_lamp);
	vec3 to_lamp_dir = to_lamp / max(lamp_dist, 0.001);
	float lamp_w = clamp(local_lamp_energy / (1.0 + lamp_dist * lamp_dist * 0.018), 0.0, 1.0);
	float lamp_near = smoothstep(0.08, 0.42, lamp_w) * smoothstep(0.05, 0.35, dot(wn, to_lamp_dir));
	float lamp_range_att = 1.0 / (1.0 + lamp_dist * lamp_dist * 0.055);
	vec3 h_lamp = normalize(view_dir_w + to_lamp_dir);

	float sun_sparkle = 0.0;
	float lamp_sparkle = 0.0;
	for (int oct = 0; oct < 2; oct++) {
		float cell_s = (oct == 0) ? 20.0 : 13.0;
		float nyquist = smoothstep(0.72, 0.16, px_w * cell_s);
		if (nyquist > 0.005 && dist_fade > 0.005) {
			vec2 cell_uv = wp_g * cell_s + vec2(float(oct) * 19.7, float(oct) * 7.3);
			vec2 cid2 = floor(cell_uv);
			vec2 f_uv = fract(cell_uv);
			vec3 c_id = vec3(cid2.x, floor(v_world_pos.y * 4.0) + float(oct) * 37.3, cid2.y);
			float gate = step((oct == 0) ? 0.62 : 0.70, hash31(c_id + vec3(17.3, 4.1, 9.7)));
			if (gate > 0.5) {
				vec3 rnd = hash33(c_id);
				vec2 dot_pos = vec2(0.22) + 0.56 * rnd.xy;
				float d_dot = length(f_uv - dot_pos);
				float radius = (oct == 0) ? 0.15 : 0.12;
				float pinpoint = pow(clamp(1.0 - d_dot / radius, 0.0, 1.0), 2.4);
				if (pinpoint > 0.005) {
					vec3 facet = normalize(wn + (hash33(c_id + vec3(3.1, 8.2, 5.7)) * 2.0 - 1.0) * 0.90);
					float oct_w = ((oct == 0) ? 1.0 : 0.78) * nyquist * pinpoint;
					sun_sparkle += pow(max(dot(facet, h_sun), 0.0), 22.0) * oct_w;
					if (lamp_near > 0.005) {
						lamp_sparkle += pow(max(dot(facet, h_lamp), 0.0), 18.0) * oct_w;
					}
				}
			}
		}
	}

	float glint_base = glint_strength * snow_mask * dist_fade * 2.2;
	float day_glint = sun_sparkle * glint_base * (1.0 - night_ramp * 0.80);
	float warm_glint = lamp_sparkle * glint_base * lantern_glint_intensity * lamp_near * lamp_range_att * 1.15;
	float glint_sum = clamp(day_glint + warm_glint, 0.0, 2.0);

	vec3 final_albedo = mix(base_albedo, shaded_snow, snow_mask);
	// Day/moon snow glint stays in ALBEDO/ROUGHNESS/SPECULAR so Godot shadow maps properly occlude it.
	final_albedo += mix(vec3(0.95, 0.98, 1.0), sun_color_world, 0.25) * day_glint * 0.85;
	final_albedo += lantern_glint_tint * warm_glint * 0.90;

	ALBEDO = final_albedo;
	ROUGHNESS = clamp(mix(base_roughness, eff_snow_rough, snow_mask) - glint_sum * 0.36, 0.05, 1.0);
	METALLIC = mix(base_metal_eff, 0.0, snow_mask);
	AO = mix(base_ao, 1.0, snow_mask);
	SPECULAR = mix(0.44, 0.58, snow_mask) + clamp(glint_sum * 0.30, 0.0, 0.38);
	BACKLIGHT = shaded_snow * (0.07 * snow_mask);

	vec3 base_em = vec3(0.0);
	if (emission_strength > 0.001) {
		base_em = emission_color * emission_strength * (1.0 - snow_mask * 0.65);
	}
	vec3 warm_glint_em = lantern_glint_tint * warm_glint * 0.65;
	if (emission_strength > 0.001 || dot(warm_glint_em, warm_glint_em) > 1e-6) {
		EMISSION = base_em + warm_glint_em;
	}
}
