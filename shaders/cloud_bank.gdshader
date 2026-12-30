shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 top_color : source_color = vec4(0.98, 0.96, 1.0, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.54, 0.70, 0.90, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.88, 0.68, 1.0);
uniform float cloud_alpha = 0.88;
uniform float rim_strength = 0.55;

varying vec3 v_local_pos;
varying vec3 v_world_normal;

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float up_factor = smoothstep(-0.35, 0.65, v_world_normal.y);
	float billow = 0.5 + 0.5 * sin(v_local_pos.x * 0.55 + v_local_pos.z * 0.42 + TIME * 0.12) * cos(v_local_pos.y * 0.72 - v_local_pos.x * 0.31);
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 2.0);
	float soft_edge = smoothstep(0.06, 0.52, ndotv);

	vec3 col = mix(bottom_color.rgb, top_color.rgb, clamp(up_factor * 0.85 + billow * 0.2, 0.0, 1.0));
	col += rim_color.rgb * rim * rim_strength * (0.4 + 0.6 * up_factor);

	ALBEDO = col;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	EMISSION = rim_color.rgb * rim * 0.28 * up_factor + bottom_color.rgb * 0.10;
	ALPHA = clamp(cloud_alpha * soft_edge, 0.0, 0.95);
}
