shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Translucent rice-paper sky lantern shader (宣纸云纹孔明灯).
// Shares 1 ShaderMaterial across all 20 pooled lanterns via instance uniforms.
// Darker warm rim at crown, brighter glowing warm-amber paper near the bottom flame core.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(0.0, 1.5) = 0.55;
uniform float lantern_height : hint_range(0.1, 2.0) = 0.48;
uniform float emission_base : hint_range(0.0, 8.0) = 2.6;
uniform vec3 warm_core_color : source_color = vec3(1.0, 0.62, 0.20);
uniform vec3 crown_tint_color : source_color = vec3(0.86, 0.56, 0.30);

instance uniform float fade_alpha = 1.0;
instance uniform float flicker_phase = 0.0;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	vec3 tex_rgb = texture(albedo_texture, UV).rgb;
	// Height gradient: 0.0 at bottom mouth (near burner), 1.0 at darker top crown
	float h = clamp(v_local_y / max(lantern_height, 0.05), 0.0, 1.0);
	float core_glow = pow(1.0 - smoothstep(0.02, 0.88, h), 1.35);
	float flicker = 0.93 + 0.07 * sin(TIME * 6.8 + flicker_phase) + 0.03 * cos(TIME * 11.4 + flicker_phase * 1.7);

	// Soft backlit cloud-pattern contrast (keeps ink cloud motifs visible without muddy grey)
	vec3 paper_col = mix(tex_rgb * vec3(1.08, 0.86, 0.58), tex_rgb * crown_tint_color, h * 0.52);
	float bottom_mouth_dark = smoothstep(0.0, 0.07, h);
	vec3 emit_col = mix(crown_tint_color * 0.55, warm_core_color * 1.38, core_glow);
	float emit_str = emission_base * (0.48 + 0.95 * core_glow) * (0.82 + 0.18 * bottom_mouth_dark) * flicker * fade_alpha;

	// Dark bamboo ribs show subtly lower translucency than cream rice paper
	float luma = dot(tex_rgb, vec3(0.299, 0.587, 0.114));
	float paper_trans = smoothstep(0.22, 0.62, luma);
	emit_str *= mix(0.28, 1.0, paper_trans);

	ALBEDO = paper_col;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = 0.90;
	METALLIC = 0.0;
	SPECULAR = 0.12;
	EMISSION = emit_col * tex_rgb * emit_str;
	ALPHA = clamp(0.96 * fade_alpha, 0.0, 1.0);
}
