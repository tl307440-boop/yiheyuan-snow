shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Frozen Kunming Lake PBR shader (V2.1):
// Seamless 3-scale rotated domain-warped mirror sampling + real PBR normal/roughness/snow-normal maps,
// deep translucent cracked ice, wind-blown snowdrifts, strong glossy/matte contrast, and atmosphere tint.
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

uniform sampler2D ice_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.90;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float snow_normal_scale : hint_range(0.0, 2.0) = 0.85;
uniform float snow_detail_scale = 0.20;
uniform sampler2D snow_roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 sun_tint : source_color = vec3(1.0, 0.86, 0.70);
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;

uniform float ice_scale = 0.118;
uniform float macro_ice_scale = 0.034;
uniform float drift_scale = 0.026;
uniform float snow_coverage : hint_range(0.0, 1.0) = 0.28;
uniform float ice_roughness : hint_range(0.02, 0.45) = 0.034;
uniform float snow_roughness : hint_range(0.55, 1.0) = 0.97;
uniform float ice_contrast : hint_range(0.5, 1.9) = 1.28;
uniform float crack_visibility : hint_range(0.0, 1.5) = 0.92;
uniform float snow_softness : hint_range(0.02, 0.4) = 0.048;
uniform float parallax_depth : hint_range(0.0, 0.5) = 0.18;
uniform float shore_snow_strength : hint_range(0.0, 1.0) = 1.0;
uniform float shore_snow_width = 4.6;
uniform float snow_glint_strength : hint_range(0.0, 1.0) = 0.55;
uniform float play_hole : hint_range(0.0, 1.0) = 0.0;
uniform vec2 play_hole_center = vec2(2.0, -48.0);
uniform vec2 play_hole_half = vec2(42.0, 54.0);

uniform vec3 deep_ice_color : source_color = vec3(0.006, 0.024, 0.058);
uniform vec3 shallow_ice_color : source_color = vec3(0.028, 0.078, 0.148);
uniform vec3 crack_color : source_color = vec3(0.84, 0.91, 0.97);
uniform vec3 snow_color : source_color = vec3(0.95, 0.97, 1.0);
uniform vec3 night_ice_tint : source_color = vec3(0.06, 0.13, 0.25);
uniform vec3 night_snow_tint : source_color = vec3(0.60, 0.70, 0.86);

// Refined golden-champagne reflection shimmer across glossy exposed ice below Longevity Hill & 17-Arch Bridge
uniform vec3 waterfront_glow_origin = vec3(156.0, 3.0, -266.0);
uniform vec3 bridge_glow_origin = vec3(140.0, 2.0, -195.0);
uniform vec3 waterfront_glow_color : source_color = vec3(1.0, 0.78, 0.44);
uniform float night_reflection_strength : hint_range(0.0, 2.0) = 0.74;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += amp * noise2(p);
		p = rot * p * 2.06 + vec2(11.3, 7.7);
		amp *= 0.5;
	}
	return v / 0.975;
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
	return length(pa - ba * h);
}

mat2 rot2d(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

// Continuous mirrored UV inside [0.03, 0.97] with continuous pre-fold mip gradients
vec2 mirror_safe_uv(vec2 u) {
	vec2 m = abs(fract(u * 0.5) * 2.0 - 1.0);
	return m * 0.94 + 0.03;
}

vec3 sample_mirrored_rgb(sampler2D tex, vec2 u) {
	return textureGrad(tex, mirror_safe_uv(u), dFdx(u), dFdy(u)).rgb;
}

// Seam-free mirrored normal-map XY slope extraction:
// Smoothly matches the mirror derivative sign (-sin(u*PI)) and vanishes at fold lines -> ZERO specular seams!
vec2 sample_mirrored_normal_xy(sampler2D ntex, vec2 u, float rot_angle) {
	vec2 raw = textureGrad(ntex, mirror_safe_uv(u), dFdx(u), dFdy(u)).xy * 2.0 - 1.0;
	vec2 fold_sign = clamp(-sin(u * 3.14159265) * 1.35, vec2(-1.0), vec2(1.0));
	vec2 oriented = raw * fold_sign;
	return rot2d(-rot_angle) * oriented;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 wp = world.xz;
	vec2 wind_dir = normalize(vec2(0.84, 0.54));
	vec2 wind_perp = vec2(-wind_dir.y, wind_dir.x);
	vec2 wind_uv = vec2(dot(wp, wind_dir) * 0.52, dot(wp, wind_perp) * 1.45) * drift_scale;
	// Match fragment / IceSurfaceQuery so packed snow mounds sit on the same zones.
	vec2 drift_warp = vec2(
		fbm2(wind_uv * 1.35 + vec2(2.3, 6.1)),
		fbm2(wind_uv * 1.35 + vec2(14.7, 3.8))
	) - 0.5;
	float drift_macro = fbm2(wind_uv + drift_warp * 0.72);
	float drift_fine = fbm2(wind_uv * 3.6 + drift_warp * 0.42);
	float drift_field = drift_macro * 0.74 + drift_fine * 0.26;
	float open_channel = fbm2(wp * 0.012 + vec2(7.1, 2.9));
	float wind_streak = fbm2(vec2(dot(wp, wind_dir) * 0.38, dot(wp, wind_perp) * 0.82) * 0.7 + vec2(3.1, 8.4));
	float drift_signal = drift_field * 0.84 + wind_streak * 0.16 - (open_channel - 0.46) * 0.36;
	float snow_thresh = mix(0.84, 0.24, snow_coverage);
	float snow_mask = smoothstep(snow_thresh - snow_softness, snow_thresh + snow_softness, drift_signal);
	snow_mask = smoothstep(0.10, 0.78, snow_mask);
	snow_mask *= mix(0.86, 1.0, fbm2(wp * 0.62 + vec2(1.3, 4.8)));
	float shore_dist = seg_dist(wp, vec2(10.5, -52.0), vec2(10.5, 4.0));
	shore_dist = min(shore_dist, seg_dist(wp, vec2(14.0, -58.0), vec2(14.0, -52.0)));
	shore_dist = min(shore_dist, seg_dist(wp, vec2(-4.0, -68.0), vec2(14.0, -68.0)));
	float shore_noise = fbm2(wp * 0.24 + vec2(4.7, 1.9));
	float shore_band = (1.0 - smoothstep(0.35, shore_snow_width, shore_dist)) * (0.86 + 0.14 * shore_noise);
	shore_band = smoothstep(0.04, 0.48, shore_band) * shore_snow_strength;
	snow_mask = clamp(max(snow_mask, shore_band), 0.0, 1.0);
	float mound = fbm2(wp * 0.38 + vec2(2.4, 7.1));
	float ridge = fbm2(wp * 1.12 + vec2(8.6, 3.3));
	float disp_fade = 1.0 - smoothstep(48.0, 88.0, length(wp - play_hole_center));
	float snow_h = snow_mask * (0.092 + mound * 0.178 + ridge * 0.062) * disp_fade;
	if (snow_trail_active > 0.5 && snow_mask > 0.15) {
		vec2 tr_uv = (wp - snow_trail_origin) / max(snow_trail_size, 1.0) + vec2(0.5);
		float edge_x = smoothstep(0.02, 0.06, tr_uv.x) * smoothstep(0.98, 0.94, tr_uv.x);
		float edge_y = smoothstep(0.02, 0.06, tr_uv.y) * smoothstep(0.98, 0.94, tr_uv.y);
		float tr_mask = edge_x * edge_y * smoothstep(0.15, 0.50, snow_mask);
		if (tr_mask > 0.001) {
			vec2 tr = textureLod(snow_trail_tex, tr_uv, 0.0).rg;
			snow_h += (-tr.r * 0.055 + tr.g * 0.028) * tr_mask;
		}
	}
	VERTEX.y += snow_h;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	if (play_hole > 0.5 && abs(wp.x - play_hole_center.x) < play_hole_half.x && abs(wp.y - play_hole_center.y) < play_hole_half.y) {
		discard;
	}
	vec3 to_cam = CAMERA_POSITION_WORLD - v_world_pos;
	float cam_dist = length(to_cam);
	vec3 view_dir_w = to_cam / max(cam_dist, 0.001);

	// Smooth organic domain warp breaks any periodic repetition across the 800x750m lake
	vec2 warp_a = vec2(fbm2(wp * 0.013 + vec2(1.7, 4.3)), fbm2(wp * 0.013 + vec2(19.4, 31.7))) - 0.5;
	vec2 warp_b = vec2(fbm2(wp * 0.0085 + vec2(9.2, 13.5)), fbm2(wp * 0.0085 + vec2(27.1, 6.8))) - 0.5;

	// Triple-scale rotated continuous ice sampling -> ZERO seams and ZERO tiling repetition
	vec2 uv_fine_a = wp * ice_scale + warp_a * 0.42;
	vec2 uv_fine_b = rot2d(0.942) * (wp * (ice_scale * 0.67) + warp_b * 0.48) + vec2(0.37, 0.61);
	vec2 uv_macro = rot2d(1.785) * (wp * macro_ice_scale + warp_b * 0.55) + vec2(0.73, 0.29);

	float blend_ab = smoothstep(0.25, 0.75, fbm2(wp * 0.024 + warp_a * 0.6));
	vec3 ice_detail = mix(sample_mirrored_rgb(ice_texture, uv_fine_a), sample_mirrored_rgb(ice_texture, uv_fine_b), blend_ab);
	vec3 ice_macro = sample_mirrored_rgb(ice_texture, uv_macro);

	// Matching PBR roughness map on the exact same seamless multi-scale UVs (hint_default_white safe)
	float rough_map_a = sample_mirrored_rgb(roughness_texture, uv_fine_a).r;
	float rough_map_b = sample_mirrored_rgb(roughness_texture, uv_fine_b).r;
	float ice_rough_map = mix(rough_map_a, rough_map_b, blend_ab);

	// Subtle internal parallax crack layer beneath the glossy top crust
	vec2 parallax_shift = (-view_dir_w.xz / max(view_dir_w.y + 0.32, 0.32)) * parallax_depth;
	vec2 uv_deep = rot2d(2.31) * ((wp + parallax_shift * 2.4) * (ice_scale * 0.54)) + vec2(0.51, 0.83);
	vec3 ice_deep = sample_mirrored_rgb(ice_texture, uv_deep);

	// Extract crisp white fracture lines & deep glacier-blue variations
	float detail_luma = dot(ice_detail, vec3(0.299, 0.587, 0.114));
	float macro_luma = dot(ice_macro, vec3(0.299, 0.587, 0.114));
	float deep_luma = dot(ice_deep, vec3(0.299, 0.587, 0.114));

	float crack_line = smoothstep(0.58, 0.86, detail_luma) * (1.0 - smoothstep(0.78, 0.96, detail_luma));
	float crack_mask = max(crack_line, smoothstep(0.62, 0.88, macro_luma) * 0.42);
	float fine_crack = crack_line;
	float deep_crack = smoothstep(0.60, 0.88, deep_luma) * 0.28;
	float thickness_var = fbm2(wp * 0.028 + vec2(4.2, 9.8));

	float open_channel = fbm2(wp * 0.012 + vec2(7.1, 2.9));

	// Compose rich translucent blue-gray cracked frozen lake ice
	vec3 ice_body = mix(deep_ice_color, shallow_ice_color, clamp(thickness_var * 0.55 + detail_luma * 0.18, 0.0, 1.0));
	ice_body = mix(ice_body, ice_detail * vec3(0.28, 0.46, 0.68), 0.08);
	// Internal fracture glow & parallax-shifted deep cracks give readable ice depth
	ice_body += vec3(0.04, 0.11, 0.20) * deep_crack * crack_visibility;
	ice_body = mix(ice_body, crack_color, clamp(crack_mask * 0.22 + fine_crack * 0.14, 0.0, 0.42) * crack_visibility);
	// Extra contrast: darker clear-ice windows vs frosted ice
	ice_body *= mix(0.55, 0.92, open_channel);

	// Wind-blown powdery snowdrifts stretched along prevailing winter breeze
	vec2 wind_dir = normalize(vec2(0.84, 0.54));
	vec2 wind_perp = vec2(-wind_dir.y, wind_dir.x);
	vec2 wind_uv = vec2(dot(wp, wind_dir) * 0.52, dot(wp, wind_perp) * 1.45) * drift_scale;

	vec2 drift_warp = vec2(
		fbm2(wind_uv * 1.35 + vec2(2.3, 6.1)),
		fbm2(wind_uv * 1.35 + vec2(14.7, 3.8))
	) - 0.5;

	float drift_macro = fbm2(wind_uv + drift_warp * 0.72);
	float drift_fine = fbm2(wind_uv * 3.6 + drift_warp * 0.42);
	float drift_field = drift_macro * 0.74 + drift_fine * 0.26;

	// Natural open glossy ice windows alternating with windswept snowdrifts
	// Long wind-swept snow streaks stretched along the prevailing breeze
	float wind_streak = fbm2(vec2(dot(wp, wind_dir) * 0.38, dot(wp, wind_perp) * 0.82) * 0.7 + vec2(3.1, 8.4));
	float drift_signal = drift_field * 0.84 + wind_streak * 0.16 - (open_channel - 0.46) * 0.36;

	float snow_thresh = mix(0.84, 0.24, snow_coverage);
	float snow_mask = smoothstep(snow_thresh - snow_softness, snow_thresh + snow_softness, drift_signal);
	snow_mask = smoothstep(0.10, 0.78, snow_mask);
	snow_mask *= mix(0.86, 1.0, fbm2(wp * 0.62 + vec2(1.3, 4.8)));
	float frost_halo = smoothstep(snow_thresh - snow_softness * 2.4, snow_thresh, drift_signal) * (1.0 - snow_mask);

	// Shoreline snow stacking transition along the promenade / embankment edge
	float shore_dist = seg_dist(wp, vec2(10.5, -52.0), vec2(10.5, 4.0));
	shore_dist = min(shore_dist, seg_dist(wp, vec2(14.0, -58.0), vec2(14.0, -52.0)));
	shore_dist = min(shore_dist, seg_dist(wp, vec2(-4.0, -68.0), vec2(14.0, -68.0)));
	float shore_noise = fbm2(wp * 0.24 + vec2(4.7, 1.9));
	float shore_band = (1.0 - smoothstep(0.35, shore_snow_width, shore_dist)) * (0.86 + 0.14 * shore_noise);
	shore_band = smoothstep(0.04, 0.48, shore_band) * shore_snow_strength;
	snow_mask = clamp(max(snow_mask, shore_band), 0.0, 1.0);
	frost_halo *= (1.0 - shore_band * 0.85);

	// Atmospheric day / golden dusk / snowy night color adaptation
	vec3 day_sun_wash = mix(vec3(1.0), sun_tint, 0.22);
	vec3 day_ice = ice_body * mix(vec3(0.06, 0.14, 0.32), day_sun_wash, 0.02);
	day_ice *= 0.11;
	day_ice = mix(day_ice, ice_detail * vec3(0.10, 0.22, 0.40), 0.28);
	day_ice = mix(day_ice, crack_color * vec3(0.72, 0.82, 0.92), clamp(crack_mask * 0.70 + fine_crack * 0.36, 0.0, 0.82) * crack_visibility);
	vec3 night_ice = ice_body * vec3(0.42, 0.56, 0.76) + night_ice_tint * 0.35;
	vec3 final_ice = mix(day_ice, night_ice, night_factor);

	vec2 snow_warp = vec2(fbm2(wp * 0.041 + vec2(2.2, 5.1)), fbm2(wp * 0.037 + vec2(9.8, 1.4))) - 0.5;
	vec2 snow_uv = wp * 0.186 + snow_warp * 0.62;
	vec3 snow_tex = sample_mirrored_rgb(snow_albedo_texture, snow_uv);
	vec3 snow_tex_b = sample_mirrored_rgb(snow_albedo_texture, rot2d(0.73) * snow_uv * 0.61 + vec2(0.19, 0.41));
	vec3 snow_grain = mix(snow_tex, snow_tex_b, 0.42);
	float snow_luma = dot(snow_grain, vec3(0.299, 0.587, 0.114));
	vec3 day_snow = mix(snow_color, snow_grain, 0.96) * mix(vec3(0.86, 0.90, 0.96), sun_tint, 0.018) * mix(0.78, 1.06, snow_luma);
	day_snow *= mix(0.82, 1.08, fbm2(wp * 0.31 + vec2(3.4, 8.1)));
	day_snow *= mix(0.78, 1.04, fbm2(wp * 1.15 + vec2(8.2, 1.6)));
	day_snow *= mix(0.86, 1.04, fbm2(wp * 3.4 + vec2(1.7, 5.9)));
	vec3 night_snow = snow_color * night_snow_tint;
	vec3 final_snow = mix(day_snow, night_snow, night_factor);

	vec3 surface_albedo = mix(final_ice, final_snow * 0.96, frost_halo * 0.06);
	surface_albedo = mix(surface_albedo, final_ice, (1.0 - snow_mask) * 0.998);
	surface_albedo = mix(surface_albedo, final_snow, snow_mask);
	// Packed snow stays brighter and matte; bare ice stays cooler and darker.
	float ice_luma = dot(surface_albedo, vec3(0.299, 0.587, 0.114));
	surface_albedo = mix(vec3(ice_luma), surface_albedo, clamp(ice_contrast, 0.5, 2.05));
	surface_albedo = mix(surface_albedo, mix(surface_albedo, vec3(0.0003, 0.0016, 0.008), 0.97), (1.0 - snow_mask) * 0.998);
	surface_albedo = mix(surface_albedo, mix(surface_albedo, vec3(0.96, 0.975, 1.0), 0.78), snow_mask * 0.92);
	surface_albedo *= mix(1.0, mix(0.86, 1.02, fbm2(wp * 1.85 + vec2(4.4, 2.1))), snow_mask);
	// Hide fracture lines once powder snow covers the crust.
	surface_albedo = mix(surface_albedo, final_snow, smoothstep(0.36, 0.70, snow_mask) * 0.62);

	// Combined PBR normal relief: cracked ice normal_texture + snow_normal_texture + macro drift curvature
	float eps = 0.55;
	float h0 = drift_macro * snow_mask * 0.46;
	float hx = fbm2((wind_uv + vec2(eps * drift_scale, 0.0)) + drift_warp * 0.72) * snow_mask * 0.46;
	float hz = fbm2((wind_uv + vec2(0.0, eps * drift_scale)) + drift_warp * 0.72) * snow_mask * 0.46;
	vec3 world_bump = vec3(
		(h0 - hx) * 1.55 + (detail_luma - macro_luma) * (1.0 - snow_mask) * 0.055,
		0.0,
		(h0 - hz) * 1.55 + (macro_luma - deep_luma) * (1.0 - snow_mask) * 0.055
	);

	// Distance-attenuated high-frequency PBR normal detail (prevents far-lake horizon aliasing)
	float pbr_detail_fade = (1.0 - smoothstep(45.0, 210.0, cam_dist)) * mix(0.68, 1.0, smoothstep(0.7, 4.2, cam_dist));

	if (normal_scale > 0.001 && snow_mask < 0.98) {
		vec2 ice_n_a = sample_mirrored_normal_xy(normal_texture, uv_fine_a, 0.0);
		vec2 ice_n_b = sample_mirrored_normal_xy(normal_texture, uv_fine_b, 0.942);
		vec2 ice_n = mix(ice_n_a, ice_n_b, blend_ab) * (normal_scale * (1.0 - snow_mask) * 0.48 * pbr_detail_fade);
		// OpenGL nor_gl: +X -> +world X, +Y -> -world Z
		world_bump += vec3(ice_n.x, 0.0, -ice_n.y);
	}

	vec2 sn_warp = vec2(fbm2(wp * 0.033 + vec2(4.4, 1.7)), fbm2(wp * 0.029 + vec2(12.1, 6.2))) - 0.5;
	vec2 sn_uv_a = wp * snow_detail_scale + sn_warp * 0.48;
	vec2 sn_uv_b = rot2d(0.84) * (wp * (snow_detail_scale * 0.57) + sn_warp * 0.36) + vec2(0.41, 0.27);
	if (snow_normal_scale > 0.001 && snow_mask > 0.02) {
		vec2 sn_a = sample_mirrored_normal_xy(snow_normal_texture, sn_uv_a, 0.0);
		vec2 sn_b = sample_mirrored_normal_xy(snow_normal_texture, sn_uv_b, 0.84);
		vec2 sn_xy = (sn_a * 0.62 + sn_b * 0.38) * (snow_normal_scale * snow_mask * 1.28 * pbr_detail_fade);
		world_bump += vec3(sn_xy.x, 0.0, -sn_xy.y);
	}

	// M3: Dynamic snowskate groove relief on lake snowdrifts
	float tr_groove = 0.0;
	float tr_berm = 0.0;
	if (snow_trail_active > 0.5 && snow_mask > 0.15) {
		vec2 tr_uv = (wp - snow_trail_origin) / max(snow_trail_size, 1.0) + vec2(0.5);
		float edge_x = smoothstep(0.02, 0.06, tr_uv.x) * smoothstep(0.98, 0.94, tr_uv.x);
		float edge_y = smoothstep(0.02, 0.06, tr_uv.y) * smoothstep(0.98, 0.94, tr_uv.y);
		float tr_m = edge_x * edge_y * smoothstep(0.15, 0.50, snow_mask);
		if (tr_m > 0.001) {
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
				world_bump += vec3(hc_l - hc_r, 0.0, hc_d - hc_u) * (14.5 * tr_m);
				tr_groove = tc.r * tr_m;
				tr_berm = tc.g * tr_m;
			}
		}
	}

	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(world_bump, 0.0)).xyz);

	// Strong PBR roughness contrast: glossy reflective ice (~0.10..0.18) vs frosted cracks vs matte snow (~0.85)
	float base_ice_rough = mix(ice_roughness, min(ice_roughness + 0.24, 0.44), crack_mask * 0.78);
	float map_mod = mix(0.55, 1.0, ice_rough_map);
	float crack_extra = (1.0 - smoothstep(0.92, 0.999, ice_rough_map)) * max(ice_rough_map - 0.28, 0.0) * 0.46;
	float cracked_ice_rough = clamp(base_ice_rough * map_mod + crack_extra, 0.05, 0.78);

	float snow_r_tex = mix(
		texture(snow_roughness_texture, sn_uv_a).r,
		texture(snow_roughness_texture, sn_uv_b).r,
		0.40
	);
	float eff_snow_rough = clamp(snow_roughness * mix(0.86, 1.04, snow_r_tex), 0.60, 1.0);
	eff_snow_rough = mix(eff_snow_rough, 0.58, tr_groove * 0.62);
	surface_albedo *= mix(vec3(1.0), vec3(0.72, 0.79, 0.90), tr_groove * 0.72);
	surface_albedo += vec3(0.045, 0.05, 0.055) * tr_berm;

	float frost_rough = mix(cracked_ice_rough, eff_snow_rough * 0.78, frost_halo * 0.58);
	float final_roughness = mix(frost_rough, eff_snow_rough, snow_mask);

	float ndotv = clamp(view_dir_w.y, 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 4.0);
	float exposed_ice = (1.0 - snow_mask) * (1.0 - frost_halo * 0.55);
	// Strictly glossy bare-ice mask so powdery snowdrifts stay crisp silvery-blue at night
	float glossy_ice = pow(clamp(1.0 - snow_mask, 0.0, 1.0), 2.5) * (1.0 - frost_halo * 0.88);

	// M4: View-dependent anti-aliased 2-octave circular pinpoint micro-facet snow glitter
	float dist_fade = 1.0 - smoothstep(10.0, 34.0, cam_dist);
	float px_w = max(length(dFdx(v_world_pos)), length(dFdy(v_world_pos)));
	vec3 h_sun = normalize(view_dir_w + normalize(sun_dir_world));
	vec3 to_lamp = local_lamp_pos - v_world_pos;
	float lamp_dist = length(to_lamp);
	vec3 to_lamp_dir = to_lamp / max(lamp_dist, 0.001);
	float lamp_w = clamp(local_lamp_energy / (1.0 + lamp_dist * lamp_dist * 0.018), 0.0, 1.0);
	float lamp_near = smoothstep(0.08, 0.42, lamp_w) * smoothstep(0.05, 0.35, to_lamp_dir.y);
	float lamp_range_att = 1.0 / (1.0 + lamp_dist * lamp_dist * 0.055);
	vec3 h_lamp = normalize(view_dir_w + to_lamp_dir);

	float sun_sp = 0.0;
	float lamp_sp = 0.0;
	for (int oct = 0; oct < 2; oct++) {
		float cs = (oct == 0) ? 20.0 : 13.0;
		float nyq = smoothstep(0.72, 0.16, px_w * cs);
		if (nyq > 0.005 && dist_fade > 0.005) {
			vec2 cell_uv = wp * cs + vec2(float(oct) * 29.7, float(oct) * 11.3);
			vec2 cid = floor(cell_uv);
			vec2 f_uv = fract(cell_uv);
			float g = step((oct == 0) ? 0.62 : 0.70, hash21(cid + vec2(7.3, 19.1)));
			if (g > 0.5) {
				vec2 dot_pos = vec2(0.22) + 0.56 * vec2(hash21(cid + vec2(2.7, 9.1)), hash21(cid + vec2(11.3, 6.4)));
				float d_dot = length(f_uv - dot_pos);
				float radius = (oct == 0) ? 0.15 : 0.12;
				float pinpoint = pow(clamp(1.0 - d_dot / radius, 0.0, 1.0), 2.4);
				if (pinpoint > 0.005) {
					float a = hash21(cid + vec2(3.7, 5.1)) * 6.283185;
					float tilt = 0.25 + 0.65 * hash21(cid + vec2(13.9, 2.3));
					vec3 facet = normalize(vec3(cos(a) * tilt, 1.0, sin(a) * tilt));
					float ow = ((oct == 0) ? 1.0 : 0.78) * nyq * pinpoint;
					sun_sp += pow(max(dot(facet, h_sun), 0.0), 22.0) * ow;
					if (lamp_near > 0.005) {
						lamp_sp += pow(max(dot(facet, h_lamp), 0.0), 18.0) * ow;
					}
				}
			}
		}
	}
	float glint_mask = (snow_mask * 0.92 + frost_halo * 0.35) * dist_fade * snow_glint_strength * 1.4;
	float day_glint = sun_sp * glint_mask * (1.0 - night_factor * 0.80);
	float warm_glint = lamp_sp * glint_mask * lantern_glint_intensity * lamp_near * lamp_range_att * 1.15;
	surface_albedo += mix(vec3(0.95, 0.98, 1.0), sun_color_world, 0.25) * day_glint * 0.85;
	surface_albedo += lantern_glint_tint * warm_glint * 0.90;
	vec3 warm_glint_em = lantern_glint_tint * warm_glint * 0.55;

	// Painterly warm golden-champagne night reflections concentrated strictly on glossy exposed ice
	// below the illuminated Longevity Hill waterfront, Foxiangge, and 17-Arch Bridge (ref 07_night_foxiangge.jpeg)
	float night_smooth = smoothstep(0.0, 0.10, night_factor);
	vec3 night_shimmer = vec3(0.0);
	if (night_smooth > 0.001 && glossy_ice > 0.005) {
		vec2 cam_fwd_xz = normalize(-view_dir_w.xz + vec2(0.0001));
		vec2 cam_right_xz = vec2(-cam_fwd_xz.y, cam_fwd_xz.x);
		vec2 shore_right = vec2(0.847, 0.531);
		vec2 shore_front = vec2(-0.531, 0.847);

		// Primary reflection column below illuminated Longevity Hill waterfront & Foxiangge
		vec2 to_shore = waterfront_glow_origin.xz - wp;
		float shore_dist = length(to_shore);
		vec2 shore_dir = to_shore / max(shore_dist, 0.001);
		float align_shore = pow(max(dot(cam_fwd_xz, shore_dir), 0.0), 7.0);

		float lateral = abs(dot(wp - waterfront_glow_origin.xz, shore_right));
		float in_front_of_shore = smoothstep(-6.0, 22.0, dot(wp - waterfront_glow_origin.xz, shore_front));
		float corridor_band = exp(-(lateral * lateral) / (76.0 * 76.0));
		float range_falloff = smoothstep(275.0, 46.0, shore_dist) * smoothstep(4.0, 26.0, shore_dist);

		// Soft secondary warm glint right in front of the 17-Arch Bridge vaults
		vec2 to_bridge = bridge_glow_origin.xz - wp;
		float bridge_dist = length(to_bridge);
		vec2 bridge_dir = to_bridge / max(bridge_dist, 0.001);
		float align_bridge = pow(max(dot(cam_fwd_xz, bridge_dir), 0.0), 8.0);
		float bridge_band = exp(-(bridge_dist * bridge_dist) / (70.0 * 70.0)) * smoothstep(4.0, 18.0, bridge_dist);

		// View-aligned vertical shimmer columns broken organically by ice roughness & fractures
		float u_across = dot(wp, cam_right_xz);
		float u_along = dot(wp, cam_fwd_xz);
		float col_breakup = fbm2(vec2(u_across * 0.18, u_along * 0.032) + warp_a * 0.55);
		float fine_shimmer = fbm2(vec2(u_across * 0.52, u_along * 0.11) + warp_b * 0.35);
		float ripple_streaks = smoothstep(0.22, 0.78, col_breakup * 0.65 + fine_shimmer * 0.35);
		float primary_lobe = (0.08 + 0.92 * align_shore) * corridor_band * range_falloff * in_front_of_shore;
		float secondary_lobe = align_bridge * bridge_band * 0.52;
		float shimmer_mask = glossy_ice * (0.24 + 0.76 * fresnel) * clamp(primary_lobe + secondary_lobe, 0.0, 1.0) * ripple_streaks;
		shimmer_mask *= mix(0.65, 1.15, ice_rough_map) * (1.0 - crack_mask * 0.55);

		// Subtle golden-white core highlight inside brightest reflection streaks
		vec3 refl_hue = mix(waterfront_glow_color, vec3(1.0, 0.88, 0.64), clamp(shimmer_mask * 1.4, 0.0, 0.65));
		night_shimmer = refl_hue * shimmer_mask * night_smooth * night_reflection_strength;
	}

	ALBEDO = surface_albedo;
	ROUGHNESS = clamp(final_roughness, 0.05, 1.0);
	METALLIC = 0.0;
	SPECULAR = mix(0.46, 0.006, snow_mask);
	CLEARCOAT = exposed_ice * (0.42 + 0.22 * fresnel);
	CLEARCOAT_ROUGHNESS = mix(0.04, 0.18, crack_mask);
	EMISSION = night_shimmer + warm_glint_em;
}
