shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 reticle_color : source_color = vec4(0.22, 0.85, 1.0, 1.0);
uniform vec4 glass_tint : source_color = vec4(0.08, 0.28, 0.42, 0.22);
uniform float emission_strength = 2.4;
uniform float ring_radius = 0.24;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float r = length(uv);
	float ang = atan(uv.y, uv.x);

	// Crisp center dot
	float dot_mask = 1.0 - smoothstep(0.018, 0.036, r);

	// Segmented holographic outer ring (4 clean arcs)
	float ring_band = 1.0 - smoothstep(0.008, 0.022, abs(r - ring_radius));
	float seg = step(0.18, abs(sin(ang * 2.0)));
	float ring_mask = ring_band * seg;

	// Subtle cardinal crosshair ticks outside the ring
	float tick_x = (1.0 - smoothstep(0.006, 0.014, abs(uv.y))) * step(ring_radius + 0.04, abs(uv.x)) * (1.0 - step(ring_radius + 0.14, abs(uv.x)));
	float tick_y = (1.0 - smoothstep(0.006, 0.014, abs(uv.x))) * step(ring_radius + 0.04, abs(uv.y)) * (1.0 - step(ring_radius + 0.14, abs(uv.y)));
	float ticks = clamp(tick_x + tick_y, 0.0, 1.0) * 0.85;

	// Subtle edge vignette & scanline shimmer on the glass lens
	float edge = smoothstep(0.32, 0.50, max(abs(uv.x), abs(uv.y)));
	float scan = 0.92 + 0.08 * sin(UV.y * 64.0 - TIME * 4.5);
	float reticle = clamp(dot_mask + ring_mask * 0.9 + ticks, 0.0, 1.0);

	vec3 col = mix(glass_tint.rgb * (1.0 + edge * 0.7), reticle_color.rgb * emission_strength, reticle) * scan;
	float alpha = clamp(glass_tint.a + edge * 0.18 + reticle * 0.92, 0.08, 0.98);
	ALBEDO = col;
	ALPHA = alpha;
}
