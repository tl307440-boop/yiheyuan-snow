shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Realistic weathered Beijing white marble (汉白玉) / carved stone PBR shader
// - World-space triplanar granite micro-grain + normal + roughness (no UV seams, no tangents needed)
// - Multi-octave weathering grime, vertical rain streaks, underside dirt darkening
// - Upward-normal snow accumulation with PBR snow normal/albedo/roughness + micro sparkle
// - Per-instance weathering variation via MultiMesh INSTANCE_CUSTOM (x=tint, y=snow, z=rough, w=cool)

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(0.82, 0.80, 0.77, 1.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.68;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.85;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness_tex_strength : hint_range(0.0, 1.0) = 0.55;
uniform float triplanar_scale = 1.15;
uniform float micro_normal_strength : hint_range(0.0, 1.0) = 0.55;

// Weathering / grime
uniform float grime_strength : hint_range(0.0, 1.0) = 0.55;
uniform vec3 grime_color : source_color = vec3(0.30, 0.31, 0.29);
uniform float grime_scale = 0.85;
uniform float drip_strength : hint_range(0.0, 1.0) = 0.38;
uniform float dirt_floor_y = 0.0;
uniform float dirt_span = 2.6;
uniform float polish : hint_range(0.0, 1.0) = 0.0;
uniform float grind_wear : hint_range(0.0, 1.0) = 0.0;
uniform float grind_top_y = -0.616;

// Snow overlay
uniform float snow_amount : hint_range(0.0, 1.0) = 0.78;
uniform float snow_threshold : hint_range(-1.0, 1.0) = 0.56;
uniform float snow_softness : hint_range(0.01, 1.0) = 0.20;
uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 0.99);
uniform vec3 snow_shadow_tint : source_color = vec3(0.76, 0.84, 0.94);
uniform float snow_roughness : hint_range(0.0, 1.0) = 0.86;
uniform float snow_uv_scale = 0.30;
uniform float snow_normal_scale : hint_range(0.0, 2.0) = 0.85;
uniform sampler2D snow_normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float glint_strength : hint_range(0.0, 1.0) = 0.16;
uniform float micro_bump_strength : hint_range(0.0, 0.6) = 0.12;
uniform float noise_scale = 0.55;

// Per-instance weathering variation
uniform float instance_tint_strength : hint_range(0.0, 1.0) = 0.18;
uniform float instance_snow_strength : hint_range(0.0, 0.5) = 0.10;
uniform float instance_rough_strength : hint_range(0.0, 0.5) = 0.10;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_inst;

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
	float n000 = hash31(i);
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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec4 ic = INSTANCE_CUSTOM;
	if (ic.x + ic.y + ic.z + ic.w < 0.0001) {
		ic = vec4(0.5, 0.5, 0.5, 0.5);
	}
	v_inst = ic;
}

void fragment() {
	vec3 wn = normalize(v_world_normal);

	// Triplanar weights (sharpened)
	vec3 bw = pow(abs(wn), vec3(4.0));
	bw /= max(bw.x + bw.y + bw.z, 0.0001);

	vec3 tp = v_world_pos * triplanar_scale;
	vec2 uvx = tp.zy;
	vec2 uvy = tp.xz;
	vec2 uvz = tp.xy;

	// --- Stone albedo: granite veining modulates white marble base ---
	vec3 tex_x = texture(albedo_texture, uvx).rgb;
	vec3 tex_y = texture(albedo_texture, uvy).rgb;
	vec3 tex_z = texture(albedo_texture, uvz).rgb;
	vec3 tex_rgb = tex_x * bw.x + tex_y * bw.y + tex_z * bw.z;
	float tex_luma = dot(tex_rgb, vec3(0.299, 0.587, 0.114));
	// Keep 汉白玉 white: mix the authored marble map with the stone tint instead of granite tiles.
	vec3 stone = mix(albedo_color.rgb * (0.68 + tex_luma * 0.38), tex_rgb * albedo_color.rgb * 1.20, 0.90);
	float vein = smoothstep(0.28, 0.62, 1.0 - tex_luma);
	stone = mix(stone, stone * vec3(0.72, 0.76, 0.82), vein * 0.46);

	// --- Per-instance weathering colour variation ---
	float var_t = (v_inst.x - 0.5) * 2.0 * instance_tint_strength;
	float var_cool = (v_inst.w - 0.5) * 2.0;
	vec3 inst_tint = vec3(1.0 + var_t * 0.75, 1.0 + var_t * 0.66, 1.0 + var_t * 0.50);
	inst_tint += vec3(-0.030, -0.012, 0.045) * var_cool;
	stone *= inst_tint;

	// --- World-space weathering: broad stains + fine speckle + rain drips + underside dirt ---
	float n_big = fbm3(v_world_pos * (grime_scale * 0.55) + vec3(3.7, 1.3, 8.1));
	float n_fine = fbm3(v_world_pos * (grime_scale * 2.4) + vec3(11.2, 5.9, 2.4));
	float grime_patch = smoothstep(0.34, 0.76, n_big * 0.68 + n_fine * 0.32);

	// Vertical rain-drip streaks (stronger on vertical faces)
	float side_mask = 1.0 - abs(wn.y);
	vec3 drip_p = vec3(v_world_pos.x * 2.3, v_world_pos.y * 0.32, v_world_pos.z * 2.3);
	float drip_n = fbm3(drip_p + vec3(0.0, 7.7, 0.0));
	float drip = smoothstep(0.46, 0.80, drip_n) * side_mask * drip_strength;

	// Undersides & recessed downward faces collect more grime
	float under = smoothstep(0.20, -0.65, wn.y) * 0.45;
	// Ground-contact splash / damp dirt on the lower courses of the balustrade & plinths
	float low_dirt = smoothstep(max(dirt_span, 0.08), 0.04, v_world_pos.y - dirt_floor_y) * (0.22 + 0.30 * n_fine) * (0.35 + 0.65 * side_mask);
	float grime = clamp(grime_patch * 0.86 + drip + under + low_dirt, 0.0, 1.0) * grime_strength;

	vec3 grime_col = grime_color * (0.78 + tex_luma * 0.45);
	stone = mix(stone, grime_col, grime * 0.90);
	// Slight cool-grey lichen bloom in damp patches
	stone = mix(stone, stone * vec3(0.90, 0.95, 0.92), grime_patch * grime_strength * 0.35);

	// --- Snow accumulation mask ---
	float inst_snow_off = (v_inst.y - 0.5) * 2.0 * instance_snow_strength;
	float macro_noise = fbm3(vec3(v_world_pos.x * 0.75, v_world_pos.y * 0.35, v_world_pos.z * 0.75) * noise_scale + vec3(2.1, 6.3, 1.7));
	float detail_noise = value_noise3(v_world_pos * (noise_scale * 4.7) + vec3(3.1, 8.7, 1.9));
	float drift_noise = macro_noise * 0.72 + detail_noise * 0.28;

	float effective_threshold = mix(1.16, snow_threshold - 0.12, snow_amount) + inst_snow_off;
	float half_soft = max(snow_softness * 0.5, 0.005);
	float snow_mask = smoothstep(
		effective_threshold - half_soft,
		effective_threshold + half_soft,
		wn.y + (drift_noise - 0.5) * 0.95
	);
	snow_mask *= smoothstep(0.0, 0.12, snow_amount);

	// --- World-space micro normal: triplanar granite normal + snow normal + snow drift bump ---
	vec3 world_bump = vec3(0.0);
	if (normal_scale > 0.001) {
		vec2 nx = texture(normal_texture, uvx).xy * 2.0 - 1.0;
		vec2 ny = texture(normal_texture, uvy).xy * 2.0 - 1.0;
		vec2 nz = texture(normal_texture, uvz).xy * 2.0 - 1.0;
		vec3 tn = vec3(0.0, nx.y, nx.x) * bw.x + vec3(ny.x, 0.0, ny.y) * bw.y + vec3(nz.x, nz.y, 0.0) * bw.z;
		world_bump += tn * normal_scale * micro_normal_strength * (1.0 - snow_mask * 0.86);
	}

	vec2 snow_uv_a = v_world_pos.xz * snow_uv_scale;
	vec2 snow_uv_b = rot2d(0.89) * (v_world_pos.xz * (snow_uv_scale * 0.53)) + vec2(0.37, 0.61);

	vec3 snow_tex_rgb = mix(
		texture(snow_albedo_texture, snow_uv_a).rgb,
		texture(snow_albedo_texture, snow_uv_b).rgb,
		0.40
	);
	float snow_rough_tex = mix(
		texture(snow_roughness_texture, snow_uv_a).r,
		texture(snow_roughness_texture, snow_uv_b).r,
		0.40
	);

	if (snow_mask > 0.01) {
		if (snow_normal_scale > 0.001) {
			vec2 sn_a = texture(snow_normal_texture, snow_uv_a).xy * 2.0 - 1.0;
			vec2 sn_b = rot2d(-0.89) * (texture(snow_normal_texture, snow_uv_b).xy * 2.0 - 1.0);
			vec2 sn_xy = (sn_a * 0.65 + sn_b * 0.35) * (snow_normal_scale * snow_mask * 0.85);
			world_bump += vec3(sn_xy.x, 0.0, -sn_xy.y);
		}
		if (micro_bump_strength > 0.001) {
			float eps = 0.18;
			vec3 bp = v_world_pos * (noise_scale * 2.4);
			float h0 = value_noise3(bp);
			float hx = value_noise3(bp + vec3(eps, 0.0, 0.0));
			float hz = value_noise3(bp + vec3(0.0, 0.0, eps));
			world_bump += vec3(h0 - hx, 0.0, h0 - hz) * (micro_bump_strength * snow_mask * 1.25);
		}
	}

	if (dot(world_bump, world_bump) > 1e-8) {
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(world_bump, 0.0)).xyz);
	}

	// --- Snow albedo / sparkle ---
	vec3 snow_tinted = snow_color * mix(vec3(1.0), snow_tex_rgb, 0.45);
	vec3 shaded_snow = mix(snow_shadow_tint, snow_tinted, clamp(0.45 + drift_noise * 0.65, 0.0, 1.0));
	float eff_snow_rough = clamp(snow_roughness * mix(0.86, 1.05, snow_rough_tex), 0.50, 1.0);

	vec3 to_cam = CAMERA_POSITION_WORLD - v_world_pos;
	float cam_dist = length(to_cam);
	vec3 view_dir_w = to_cam / max(cam_dist, 0.001);
	float dist_fade = 1.0 - smoothstep(12.0, 46.0, cam_dist);
	vec3 crystal_cell = floor(v_world_pos * 22.0);
	vec3 rand_vec = hash33(crystal_cell) * 2.0 - 1.0;
	vec3 facet_dir = normalize(wn + rand_vec * 0.85);
	float sparkle_hit = pow(max(dot(facet_dir, normalize(view_dir_w + vec3(0.25, 0.72, 0.35))), 0.0), 42.0);
	float crystal_gate = step(0.86, hash31(crystal_cell + vec3(17.3, 4.1, 9.7)));
	float glint = sparkle_hit * crystal_gate * glint_strength * snow_mask * dist_fade;

	vec3 final_albedo = mix(stone, shaded_snow, snow_mask);
	final_albedo += vec3(0.95, 0.98, 1.0) * glint * 0.55;
	float top_band = smoothstep(grind_top_y - 0.14, grind_top_y - 0.008, v_world_pos.y)
		* (1.0 - smoothstep(grind_top_y + 0.05, grind_top_y + 0.18, v_world_pos.y));
	float crest = grind_wear * top_band * smoothstep(0.28, 0.82, wn.y);
	float along = v_world_pos.z;
	float across = v_world_pos.x;
	bool on_ice_rail = false;
	if (abs(v_world_pos.z + 68.78) < 1.6) {
		along = v_world_pos.x;
		across = v_world_pos.z + 68.78;
		on_ice_rail = true;
	} else if (v_world_pos.z < 0.0 && abs(v_world_pos.x - 13.02) < 0.85) {
		across = v_world_pos.x - 13.02;
		on_ice_rail = true;
	} else if (v_world_pos.z < 0.0 && abs(v_world_pos.x - 9.52) < 0.85) {
		across = v_world_pos.x - 9.52;
		on_ice_rail = true;
	}
	if (!on_ice_rail) {
		crest = 0.0;
	}
	float scrape = fbm3(vec3(along * 7.4, v_world_pos.y * 2.2, across * 3.6));
	float track_l = abs(across + 0.024);
	float track_r = abs(across - 0.024);
	float groove_pair = (1.0 - smoothstep(0.005, 0.028, track_l)) + (1.0 - smoothstep(0.005, 0.028, track_r));
	float hairline = 1.0 - smoothstep(0.004, 0.016, abs(fract(along * 18.0 + scrape * 0.35) - 0.5));
	float rail = crest * mix(0.70, 1.0, scrape);
	float wear = clamp(rail * 0.92 + crest * groove_pair * 3.45, 0.0, 1.0);
	final_albedo = mix(final_albedo, vec3(0.97, 0.95, 0.91), crest * (1.0 - snow_mask) * 0.38);
	final_albedo = mix(final_albedo, final_albedo * vec3(0.74, 0.71, 0.66), wear * 0.34);
	final_albedo = mix(final_albedo, vec3(0.22, 0.19, 0.16), crest * groove_pair * 1.15 * (1.0 - snow_mask));
	final_albedo = mix(final_albedo, final_albedo * vec3(0.80, 0.77, 0.72), crest * hairline * 0.34);
	if (wear > 0.02) {
		world_bump += vec3(groove_pair * 3.15, -groove_pair * 0.42, scrape * 0.32) * wear;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(world_bump, 0.0)).xyz);
	}

	// --- Roughness: stone micro variation + grime + per-instance variation, snow matte ---
	float r_x = texture(roughness_texture, uvx).r;
	float r_y = texture(roughness_texture, uvy).r;
	float r_z = texture(roughness_texture, uvz).r;
	float r_tex = r_x * bw.x + r_y * bw.y + r_z * bw.z;
	float var_rough = (v_inst.z - 0.5) * 2.0 * instance_rough_strength;
	float base_rough = roughness_val * mix(1.0, 0.68 + r_tex * 0.72, roughness_tex_strength);
	base_rough = clamp(base_rough + var_rough + grime * 0.14 + (1.0 - tex_luma) * 0.08, 0.16, 0.98);

	ALBEDO = final_albedo;
	float polished_rough = mix(base_rough, min(base_rough, 0.52), polish * (1.0 - snow_mask));
	polished_rough = mix(polished_rough, min(polished_rough, 0.34), crest * (1.0 - snow_mask) * 0.62);
	polished_rough = mix(polished_rough, min(polished_rough, 0.26), crest * groove_pair * grind_wear * (1.0 - snow_mask));
	polished_rough = mix(polished_rough, min(polished_rough + 0.10, 0.78), wear * 0.35);
	float min_rough = mix(0.42, 0.22, grind_wear * crest * (1.0 - snow_mask));
	ROUGHNESS = clamp(mix(polished_rough, eff_snow_rough, snow_mask) - glint * 0.18, min_rough, 1.0);
	METALLIC = 0.0;
	SPECULAR = mix(mix(0.16, 0.22, polish), 0.24, snow_mask) + glint * 0.08;
	CLEARCOAT = 0.0;
	CLEARCOAT_ROUGHNESS = 0.72;
	BACKLIGHT = shaded_snow * (0.07 * snow_mask);
}