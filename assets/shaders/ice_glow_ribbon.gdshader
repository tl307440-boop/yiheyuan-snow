shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Luminous ribbon shader for Kunming Lake ice drawing (M3).
// UV.y stores world-meter arc length so frozen chunk vertices never need UV updates
// when the active stroke grows.

uniform float hdr_boost : hint_range(0.5, 4.0) = 1.72;
uniform float shimmer_speed : hint_range(0.0, 4.0) = 0.85;

void fragment() {
	float cross_d = abs(UV.x * 2.0 - 1.0);
	float edge = smoothstep(0.0, 0.28, UV.x) * smoothstep(1.0, 0.72, UV.x);
	float core = pow(clamp(1.0 - cross_d, 0.0, 1.0), 2.4);
	float shimmer = 0.92 + 0.08 * sin(UV.y * 2.4 - TIME * shimmer_speed);

	ALBEDO = COLOR.rgb * (0.85 + 1.35 * core) * hdr_boost * shimmer;
	ALPHA = clamp(edge * (0.72 + 0.28 * core) * COLOR.a, 0.0, 1.0);
}
