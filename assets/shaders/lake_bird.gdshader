shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.70;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float wing_span_threshold : hint_range(0.02, 0.8) = 0.16;
uniform float albedo_boost : hint_range(0.8, 1.4) = 1.04;

varying float v_wing;
varying float v_tint;
varying vec3 v_local;
varying vec2 v_uv;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float flying = INSTANCE_CUSTOM.y;
	v_tint = INSTANCE_CUSTOM.z;
	v_local = VERTEX;
	v_uv = UV;
	float wing = smoothstep(wing_span_threshold, wing_span_threshold + 0.22, abs(VERTEX.x));
	v_wing = wing;
	float flap = sin(TIME * mix(2.2, 14.0, flying) + phase) * wing;
	VERTEX.y += flap * mix(0.008, 0.16, flying);
	VERTEX.z += flap * mix(0.0, 0.035, flying);
	float grounded = 1.0 - flying;
	float peck = max(sin(TIME * 2.15 + phase * 1.7), 0.0);
	peck *= peck;
	float head = smoothstep(0.18, 0.72, VERTEX.z) * smoothstep(-0.35, 0.25, VERTEX.y);
	VERTEX.y -= peck * grounded * head * 0.12;
	VERTEX.z += peck * grounded * head * 0.06;
	NORMAL = normalize(NORMAL + vec3(sign(VERTEX.x) * flap * 0.22, -peck * grounded * head * 0.16, 0.0));
}

float pink_gutter_at(vec3 c) {
	return smoothstep(0.10, 0.24, c.r - c.g) * smoothstep(0.08, 0.22, c.r - c.b) * smoothstep(0.28, 0.52, c.r);
}

vec3 sample_filled_plumage(vec2 uv) {
	vec3 c = texture(albedo_texture, uv).rgb;
	if (pink_gutter_at(c) < 0.35) {
		return c;
	}
	vec2 texel = 1.0 / vec2(textureSize(albedo_texture, 0));
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	for (int i = 1; i <= 6; i++) {
		float r = float(i);
		for (int k = 0; k < 8; k++) {
			float ang = float(k) * 0.785398;
			vec2 ouv = uv + vec2(cos(ang), sin(ang)) * texel * r * 1.6;
			vec3 s = texture(albedo_texture, ouv).rgb;
			float w = 1.0 - pink_gutter_at(s);
			acc += s * w;
			wsum += w;
		}
	}
	if (wsum < 0.001) {
		return vec3(0.38, 0.44, 0.50);
	}
	return acc / wsum;
}

void fragment() {
	vec3 plumage = sample_filled_plumage(v_uv) * albedo_color.rgb;
	float tint = mix(0.96, 1.04, v_tint);
	plumage *= albedo_boost * tint;
	float luma = dot(plumage, vec3(0.299, 0.587, 0.114));
	float neck = smoothstep(0.05, 0.18, plumage.b - plumage.r) * smoothstep(0.08, 0.28, luma) * (1.0 - smoothstep(0.50, 0.74, luma));
	float sat = max(plumage.r, max(plumage.g, plumage.b)) - min(plumage.r, min(plumage.g, plumage.b));
	plumage = mix(vec3(luma), plumage, mix(0.78, 0.56, neck * sat));
	float barb = hash12(v_uv * 280.0) * 0.55 + hash12(v_uv * 640.0 + vec2(2.1, 7.4)) * 0.45;
	float vane_mask = 0.5 + 0.5 * sin(v_uv.x * 118.0 + v_uv.y * 22.0 + barb * 1.6);
	float shaft = abs(sin(v_uv.y * 64.0 + v_uv.x * 9.0));
	vec3 feather = plumage * mix(0.92, 1.07, barb) * mix(0.95, 1.04, vane_mask) * mix(0.97, 1.03, shaft);
	vec3 iridescent = mix(feather, feather * vec3(0.94, 0.98, 0.95), neck * 0.08);
	iridescent += vec3(0.003, 0.008, 0.006) * neck * barb;
	ALBEDO = clamp(iridescent, vec3(0.030), vec3(0.82));

	vec3 authored_n = texture(normal_texture, v_uv).xyz;
	float authored_w = smoothstep(0.008, 0.05, length(authored_n.xy - vec2(0.5)));
	float barb2 = hash12(v_uv * 510.0 + vec2(4.2, 1.8));
	float vane = sin((v_uv.x * 112.0 + v_uv.y * 20.0) + barb * 1.4);
	float h_l = dot(sample_filled_plumage(v_uv - vec2(0.0016, 0.0)), vec3(0.299, 0.587, 0.114));
	float h_r = dot(sample_filled_plumage(v_uv + vec2(0.0016, 0.0)), vec3(0.299, 0.587, 0.114));
	float h_d = dot(sample_filled_plumage(v_uv - vec2(0.0, 0.0016)), vec3(0.299, 0.587, 0.114));
	float h_u = dot(sample_filled_plumage(v_uv + vec2(0.0, 0.0016)), vec3(0.299, 0.587, 0.114));
	vec3 feather_n = vec3(0.5 + (h_l - h_r) * 1.35 + vane * 0.12, 0.5 + (h_d - h_u) * 1.35 + (barb2 - 0.5) * 0.10, 1.0);
	NORMAL_MAP = mix(feather_n, authored_n, 0.42 + authored_w * 0.38);
	NORMAL_MAP_DEPTH = mix(1.72, 1.28, neck);
	float rough_tex = texture(roughness_texture, v_uv).g;
	ROUGHNESS = clamp(mix(roughness_val, rough_tex, 0.48) + v_wing * 0.05 - neck * 0.05 + (barb - 0.5) * 0.12 + shaft * 0.04, 0.66, 0.96);
	METALLIC = 0.0;
	SPECULAR = mix(0.05, 0.10, neck);
	BACKLIGHT = plumage * (0.10 + 0.04 * neck);
	RIM = mix(0.015, 0.04, neck);
}
