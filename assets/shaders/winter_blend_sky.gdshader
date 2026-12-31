shader_type sky;

// Dual-HDRI equirectangular crossfade + ProceduralSkyMaterial fallback
// + ultra-lightweight high-altitude drifting winter cirrus/altostratus clouds.
// Strictly Godot 4.7.2 / 4.8 Forward+ compatible, zero compute LUTs, zero raymarching.

group_uniforms Panorama;
uniform sampler2D panorama_a : filter_linear, source_color, repeat_enable, hint_default_black;
uniform sampler2D panorama_b : filter_linear, source_color, repeat_enable, hint_default_black;
uniform float blend_weight : hint_range(0.0, 1.0) = 0.0;
uniform float energy_a = 0.82;
uniform float energy_b = 0.45;
uniform float pano_yaw_a = 0.0;
uniform float pano_yaw_b = 0.0;
uniform float use_pano_a : hint_range(0.0, 1.0) = 0.0;
uniform float use_pano_b : hint_range(0.0, 1.0) = 0.0;

group_uniforms ProceduralFallback;
uniform vec3 sky_top_color : source_color = vec3(0.38, 0.48, 0.62);
uniform vec3 sky_horizon_color : source_color = vec3(0.84, 0.84, 0.87);
uniform float sky_curve : hint_range(0.01, 1.0) = 0.22;
uniform vec3 ground_bottom_color : source_color = vec3(0.28, 0.33, 0.41);
uniform vec3 ground_horizon_color : source_color = vec3(0.60, 0.65, 0.72);
uniform float ground_curve : hint_range(0.005, 1.0) = 0.02;
uniform float sky_energy = 1.05;

group_uniforms HighClouds;
uniform vec3 sun_dir = vec3(-0.66, 0.34, 0.67);
uniform vec2 cloud_offset = vec2(1.25, 0.65);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.42;
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.26;
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.90, 0.78);
uniform vec3 cloud_shadow_color : source_color = vec3(0.46, 0.54, 0.68);
uniform float cloud_sun_scatter : hint_range(0.0, 1.5) = 0.45;

// C2-continuous 2D gradient noise (Perlin) with quintic fade — zero lattice creases.
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	vec2 h = fract((p3.xx + p3.yz) * p3.zy);
	float ang = h.x * 6.2831853;
	return vec2(cos(ang), sin(ang));
}

float grad_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);

	float a = dot(hash22(i), f);
	float b = dot(hash22(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(hash22(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(hash22(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));

	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.5 + 0.5;
}

// 3-octave warped lightweight FBM for soft wispy winter cirrus/altostratus
float cloud_fbm(vec2 p) {
	const mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float val = 0.0;
	float amp = 0.55;
	vec2 q = p;
	val += amp * grad_noise(q);
	q = rot * q * 2.04 + vec2(17.1, 31.7);
	amp *= 0.48;
	val += amp * grad_noise(q);
	q = rot * q * 2.11 + vec2(9.3, 13.9);
	amp *= 0.45;
	val += amp * grad_noise(q);
	return val / 1.05;
}

vec3 sample_procedural_fallback(vec3 dir) {
	float v_angle = acos(clamp(dir.y, -1.0, 1.0));
	if (dir.y >= 0.0) {
		float c = 1.0 - v_angle / (PI * 0.5);
		float k = clamp(1.0 - pow(1.0 - clamp(c, 0.0, 1.0), 1.0 / max(sky_curve, 0.001)), 0.0, 1.0);
		return mix(sky_horizon_color, sky_top_color, k) * sky_energy;
	} else {
		float c = (v_angle - PI * 0.5) / (PI * 0.5);
		float k = clamp(1.0 - pow(1.0 - clamp(c, 0.0, 1.0), 1.0 / max(ground_curve, 0.001)), 0.0, 1.0);
		return mix(ground_horizon_color, ground_bottom_color, k) * sky_energy;
	}
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 proc_col = sample_procedural_fallback(dir);

	vec3 col_a = proc_col;
	if (use_pano_a > 0.5) {
		vec2 uv_a = vec2(fract(SKY_COORDS.x + pano_yaw_a), SKY_COORDS.y);
		vec3 pano_a = textureLod(panorama_a, uv_a, 0.0).rgb * energy_a;
		col_a = mix(proc_col, pano_a, clamp(use_pano_a, 0.0, 1.0));
	}

	vec3 col_b = proc_col;
	if (use_pano_b > 0.5) {
		vec2 uv_b = vec2(fract(SKY_COORDS.x + pano_yaw_b), SKY_COORDS.y);
		vec3 pano_b = textureLod(panorama_b, uv_b, 0.0).rgb * energy_b;
		col_b = mix(proc_col, pano_b, clamp(use_pano_b, 0.0, 1.0));
	}

	vec3 base_sky = mix(col_a, col_b, clamp(blend_weight, 0.0, 1.0));

	// Skip procedural clouds inside IBL cubemap pass to save GPU cost and prevent ambient flicker.
	if (!AT_CUBEMAP_PASS && dir.y > 0.01 && cloud_opacity > 0.001 && cloud_coverage > 0.01) {
		vec3 sdir = length(sun_dir) > 0.0001 ? normalize(sun_dir) : vec3(0.0, 1.0, 0.0);
		vec2 dome_uv = (dir.xz / (dir.y + 0.19)) * vec2(0.72, 1.18);
		vec2 uv = dome_uv * 1.15 + cloud_offset;

		// Single gentle domain warp breaks any rectilinear alignment into organic cirrus wisps
		vec2 warp = vec2(grad_noise(uv * 0.55 + vec2(3.1, 7.4)), grad_noise(uv * 0.55 + vec2(11.7, 2.3))) - 0.5;
		vec2 wuv = uv + warp * 0.85;

		float n = cloud_fbm(wuv);
		// Soft single directional offset sample for subtle sunlit cloud edge shading
		float n_sun = cloud_fbm(wuv + sdir.xz * 0.14);

		float threshold = mix(0.66, 0.28, clamp(cloud_coverage, 0.0, 1.0));
		float mask = smoothstep(threshold, threshold + 0.28, n);
		// Soft fade cleanly above distant mountain silhouettes
		float horizon_fade = smoothstep(0.03, 0.24, dir.y);
		float alpha = mask * cloud_opacity * horizon_fade;

		if (alpha > 0.001) {
			float sun_slope = clamp((n - n_sun) * 1.25 + 0.52, 0.0, 1.0);
			float thin_edge = 1.0 - smoothstep(threshold + 0.06, threshold + 0.34, n);
			float forward_scatter = pow(max(dot(dir, sdir), 0.0), 5.0) * cloud_sun_scatter;
			float lit = clamp(sun_slope * 0.72 + thin_edge * 0.28, 0.0, 1.0);
			vec3 cloud_col = mix(cloud_shadow_color, cloud_lit_color, lit);
			cloud_col += cloud_lit_color * forward_scatter * (0.30 + 0.70 * thin_edge);
			base_sky = mix(base_sky, cloud_col, clamp(alpha, 0.0, 0.75));
		}
	}

	COLOR = max(base_sky, vec3(0.0));
}
