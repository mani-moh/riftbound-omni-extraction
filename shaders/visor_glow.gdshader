shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 visor_color : source_color = vec4(0.22, 0.78, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.04, 0.12, 0.22, 1.0);
uniform float emission_energy = 1.65;
uniform float fresnel_power = 2.4;

void fragment() {
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, fresnel_power);
	float scan = 0.88 + 0.12 * sin(UV.y * 42.0 - TIME * 3.2);
	float pulse = 0.92 + 0.08 * sin(TIME * 2.4);

	vec3 base = mix(core_color.rgb, visor_color.rgb, clamp(0.35 + fresnel * 0.75, 0.0, 1.0));
	ALBEDO = base;
	METALLIC = 0.82;
	ROUGHNESS = 0.11;
	EMISSION = visor_color.rgb * (0.48 + fresnel * 1.15) * scan * pulse * emission_energy;
}
