shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Translucent crystal-pane hexagonal palace lantern shader for PentatonicLantern.glb.
// Uses per-instance uniforms so all 20 track lanterns share 1 cached ShaderMaterial.
// Masks frosted cloud-etched ice panes by low saturation + bright luminance + mid-body Y,
// keeping dark rosewood frame, brass filigree/bells, and red silk tassel crisp PBR.
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_pbr_tex = false;
uniform float normal_scale : hint_range(0.0, 1.5) = 0.85;
uniform float body_y_min = -0.17;
uniform float body_y_max = 0.16;

uniform vec3 base_tint : source_color = vec3(0.95, 0.34, 0.28);
uniform vec3 ice_rim_tint : source_color = vec3(0.74, 0.91, 1.0);
uniform vec3 warm_core_tint : source_color = vec3(1.0, 0.82, 0.50);
uniform vec3 flash_tint : source_color = vec3(0.86, 0.96, 1.0);
uniform float emission_energy : hint_range(0.0, 6.0) = 1.45;

instance uniform float phase_offset = 0.0;
instance uniform float trigger_flash = 0.0;

varying float v_local_y;

void vertex() {
	v_local_y = VERTEX.y;
}

void fragment() {
	float breathe = 0.78 + 0.22 * sin(TIME * 2.2 + phase_offset);
	float flash = clamp(trigger_flash, 0.0, 1.0);
	float ndotv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.2);

	if (!has_pbr_tex) {
		vec3 col = mix(base_tint, ice_rim_tint, fresnel * 0.55);
		col = mix(col, flash_tint, flash * 0.75);
		ALBEDO = col;
		ROUGHNESS = 0.22;
		SPECULAR = 0.65;
		EMISSION = col * (emission_energy * breathe * 0.68 + flash * 2.85);
	} else {
		vec3 tex = texture(albedo_texture, UV).rgb;
		vec3 orm = texture(orm_texture, UV).rgb;
		float mx = max(tex.r, max(tex.g, tex.b));
		float mn = min(tex.r, min(tex.g, tex.b));
		float sat = (mx > 0.001) ? (mx - mn) / mx : 0.0;
		float luma = dot(tex, vec3(0.299, 0.587, 0.114));

		// Identify frosted white/ice-blue carved glass panels inside the wooden hexagonal chamber
		float in_body_y = smoothstep(body_y_min - 0.03, body_y_min + 0.02, v_local_y)
			* smoothstep(body_y_max + 0.03, body_y_max - 0.02, v_local_y);
		float pane_mask = smoothstep(0.38, 0.62, luma) * smoothstep(0.38, 0.14, sat) * in_body_y;

		vec3 pane_col = mix(tex * ice_rim_tint * 1.12, warm_core_tint, 0.28 + 0.20 * breathe);
		pane_col = mix(pane_col, flash_tint * 1.25, flash * 0.72);
		vec3 final_albedo = mix(tex, pane_col, pane_mask * (0.65 + 0.35 * flash));

		ALBEDO = final_albedo;
		NORMAL_MAP = texture(normal_texture, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
		AO = mix(1.0, orm.r, 0.80);
		ROUGHNESS = mix(clamp(orm.g, 0.12, 1.0), 0.18, pane_mask);
		METALLIC = mix(clamp(orm.b, 0.0, 1.0), 0.0, pane_mask);
		SPECULAR = mix(0.50, 0.72, pane_mask);

		// Daily gentle ice-crystal breath; instant luminous chime burst on skate pass-through
		float idle_em = emission_energy * breathe * (0.62 + 0.38 * fresnel);
		float burst_em = flash * 3.85;
		EMISSION = mix(pane_col, flash_tint, flash * 0.55) * pane_mask * (idle_em + burst_em)
			+ ice_rim_tint * fresnel * flash * 0.55;
	}
}
