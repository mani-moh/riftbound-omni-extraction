shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 ground_color : source_color = vec4(0.24, 0.28, 0.34, 1.0);
uniform vec4 rock_color : source_color = vec4(0.16, 0.18, 0.22, 1.0);
uniform vec4 accent_color : source_color = vec4(0.22, 0.74, 0.97, 1.0);
uniform sampler2D detail_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 0.08;
uniform float slope_start = 0.72;
uniform float slope_end = 0.92;
uniform float height_accent_start = 7.0;
uniform float height_accent_end = 22.0;
uniform float grid_strength = 0.06;
uniform float roughness_base = 0.86;
uniform float metallic_base = 0.08;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 world_uv = v_world_pos.xz * uv_scale;
	vec3 tex_detail = texture(detail_albedo, world_uv).rgb;
	vec3 tex_macro = texture(detail_albedo, world_uv * 0.22).rgb;
	float grain = mix(0.82, 1.18, dot(tex_detail, vec3(0.333)) * 0.65 + dot(tex_macro, vec3(0.333)) * 0.35);

	float flatness = clamp(v_world_normal.y, 0.0, 1.0);
	float rock_blend = 1.0 - smoothstep(slope_start, slope_end, flatness);
	vec3 col = mix(ground_color.rgb, rock_color.rgb, rock_blend);

	float ridge_t = smoothstep(height_accent_start, height_accent_end, v_world_pos.y);
	col = mix(col, mix(rock_color.rgb, accent_color.rgb, 0.28), ridge_t * 0.55);

	// Subtle tactical contour & micro grid for sci-fi readability
	vec2 g = abs(fract(v_world_pos.xz * 0.25 - 0.5) - 0.5) / max(fwidth(v_world_pos.xz * 0.25), vec2(0.0001));
	float grid_line = 1.0 - min(min(g.x, g.y), 1.0);
	float contour = 1.0 - smoothstep(0.0, 0.08, abs(fract(v_world_pos.y * 0.25) - 0.5));
	float tech_mask = clamp(grid_line * 0.5 + contour * 0.35, 0.0, 1.0) * grid_strength;

	ALBEDO = col * grain + accent_color.rgb * tech_mask * 0.45;
	ROUGHNESS = clamp(mix(roughness_base, 0.94, rock_blend) - (grain - 1.0) * 0.18, 0.35, 0.98);
	METALLIC = mix(metallic_base, 0.16, rock_blend);
	NORMAL_MAP = texture(detail_normal, world_uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.65, 1.15, rock_blend);
	EMISSION = accent_color.rgb * tech_mask * 0.55;
}
