shader_type canvas_item;
render_mode blend_disabled, unshaded;

// Texel-snapped ping-pong snow groove & berm stamp shader.
// Uses exact integer texelFetch shifting so old snow grooves remain anchored to world
// coordinates with zero resampling blur.
// Output channels: R = recessed groove depth, G = pushed snow berm ridge height.

uniform sampler2D prev_tex : filter_nearest, repeat_disable;
uniform ivec2 shift_px = ivec2(0, 0);
uniform float has_stamp = 0.0;
uniform vec2 stamp_p0 = vec2(0.5, 0.5);
uniform vec2 stamp_p1 = vec2(0.5, 0.5);
uniform float board_half_w_uv = 0.0038889;
uniform float berm_w_uv = 0.0044444;
uniform float groove_depth = 0.85;
uniform float berm_gain_l = 0.65;
uniform float berm_gain_r = 0.65;

void fragment() {
	ivec2 tex_sz = textureSize(prev_tex, 0);
	ivec2 cur_px = ivec2(floor(UV * vec2(tex_sz)));
	ivec2 src_px = cur_px + shift_px;

	vec2 prev_rg = vec2(0.0);
	if (src_px.x >= 0 && src_px.y >= 0 && src_px.x < tex_sz.x && src_px.y < tex_sz.y) {
		prev_rg = texelFetch(prev_tex, src_px, 0).rg;
	}

	float r_out = prev_rg.r;
	float g_out = prev_rg.g;

	if (has_stamp > 0.5) {
		vec2 seg = stamp_p1 - stamp_p0;
		float seg_len_sq = dot(seg, seg);
		float t = 0.0;
		vec2 dir = vec2(0.0, -1.0);
		if (seg_len_sq > 1e-10) {
			t = clamp(dot(UV - stamp_p0, seg) / seg_len_sq, 0.0, 1.0);
			dir = seg / sqrt(seg_len_sq);
		}
		vec2 closest = stamp_p0 + seg * t;
		vec2 dvec = UV - closest;
		vec2 right_n = vec2(-dir.y, dir.x);
		float lat_signed = dot(dvec, right_n);
		float lat = abs(lat_signed);
		float along_end = length(dvec - right_n * lat_signed);
		float end_mask = 1.0 - smoothstep(board_half_w_uv * 0.45, board_half_w_uv * 1.15, along_end);

		// Twin-rail recessed snowskate groove (slightly deeper along outer board edges)
		float body_g = 1.0 - smoothstep(board_half_w_uv * 0.62, board_half_w_uv * 1.06, lat);
		float rail_l = exp(-pow((lat_signed + board_half_w_uv * 0.66) / max(board_half_w_uv * 0.30, 1e-5), 2.0));
		float rail_r = exp(-pow((lat_signed - board_half_w_uv * 0.66) / max(board_half_w_uv * 0.30, 1e-5), 2.0));
		float groove = clamp((body_g * 0.68 + max(rail_l, rail_r) * 0.46) * groove_depth * end_mask, 0.0, 1.0);

		// Displaced snow berm ridge pushed immediately outside each edge
		float berm_outer = board_half_w_uv + berm_w_uv;
		float berm_mid = board_half_w_uv + berm_w_uv * 0.36;
		float berm_shape = smoothstep(board_half_w_uv * 0.85, berm_mid, lat)
			* (1.0 - smoothstep(berm_mid, berm_outer, lat));
		float side_gain = lat_signed < 0.0 ? berm_gain_l : berm_gain_r;
		float berm = clamp(berm_shape * side_gain * end_mask, 0.0, 1.0);

		r_out = max(r_out, groove);
		g_out = max(g_out, berm) * (1.0 - groove * 0.85);
	}

	COLOR = vec4(clamp(r_out, 0.0, 1.0), clamp(g_out, 0.0, 1.0), 0.0, 1.0);
}
