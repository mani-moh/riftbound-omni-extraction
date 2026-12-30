shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 base_color : source_color = vec4(0.22, 0.74, 0.97, 0.55);
uniform vec4 accent_color : source_color = vec4(0.75, 0.45, 1.0, 0.95);
uniform float hex_scale = 10.0;
uniform float scroll_speed = 0.65;
uniform float pulse_speed = 2.2;
uniform float fresnel_power = 2.2;
uniform float emission_strength = 1.65;
uniform float vortex_strength = 0.0;

float hex_dist(vec2 p) {
	p = abs(p);
	float c = dot(p, normalize(vec2(1.0, 1.73205)));
	return max(c, p.x);
}

float hex_grid(vec2 uv) {
	vec2 r = vec2(1.0, 1.73205);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	float d = hex_dist(gv);
	return smoothstep(0.41, 0.485, d);
}

void fragment() {
	vec2 uv = UV;
	vec2 centered = uv - vec2(0.5);
	float r = length(centered);
	float ang = atan(centered.y, centered.x);

	// Optional swirling rift-portal distortion for centerpieces
	vec2 hex_uv = uv * hex_scale + vec2(TIME * scroll_speed * 0.22, -TIME * scroll_speed * 0.85);
	float vortex_glow = 0.0;
	if (vortex_strength > 0.01) {
		float swirl = ang + (1.0 - clamp(r * 1.8, 0.0, 1.0)) * 3.2 * vortex_strength - TIME * scroll_speed * 1.4;
		vec2 warped = vec2(cos(swirl), sin(swirl)) * r + vec2(0.5);
		hex_uv = warped * hex_scale;
		float spiral_arms = 0.5 + 0.5 * sin(swirl * 5.0 + r * 14.0 - TIME * pulse_speed * 2.2);
		float core_ring = exp(-pow((r - 0.14) * 5.5, 2.0)) * 0.9;
		float outer_ring = smoothstep(0.32, 0.49, r);
		vortex_glow = (spiral_arms * 0.45 + core_ring + outer_ring * 0.55) * vortex_strength;
	}

	float hex_edge = hex_grid(hex_uv);
	float hex_sub = hex_grid(hex_uv * 2.0 + vec2(-TIME * scroll_speed * 0.4, TIME * scroll_speed * 0.3)) * 0.35;
	float scan = 0.5 + 0.5 * sin(uv.y * 34.0 - TIME * pulse_speed * 3.2);
	float wave = 0.82 + 0.18 * sin(TIME * pulse_speed + uv.x * 6.28318);
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, fresnel_power);

	float pattern = clamp(hex_edge * 0.8 + hex_sub + scan * 0.18 + fresnel * 0.72 + vortex_glow * 0.65, 0.0, 1.35);
	vec3 col = mix(base_color.rgb, accent_color.rgb, clamp(hex_edge * 0.55 + fresnel * 0.65 + vortex_glow * 0.45, 0.0, 1.0));
	// Bright white-hot energy highlights on hex intersections and vortex core
	col += vec3(0.45, 0.75, 1.0) * smoothstep(0.85, 1.3, pattern) * 0.55;
	ALBEDO = col * (0.85 + pattern * 0.55) * wave * emission_strength;
	ALPHA = clamp(base_color.a * (0.38 + pattern * 0.82), 0.08, 0.94);
}
