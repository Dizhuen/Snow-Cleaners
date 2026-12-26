shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.0125, 0.015625);
uniform vec2 world_size = vec2(20.0, 16.0);
uniform float max_snow_height = 0.44;
uniform float berm_height = 0.30;
uniform float highlight_active = 0.0;
uniform float time_sec = 0.0;

uniform vec4 loose_color : source_color = vec4(0.96, 0.98, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.73, 0.84, 0.96, 1.0);
uniform vec4 crust_color : source_color = vec4(0.56, 0.79, 0.96, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_uv;
varying vec3 v_world_pos;

float sample_total_height(vec2 uv) {
	vec4 s = texture(snow_map, uv);
	float loose_h = s.r * 1.5 * max_snow_height;
	float crust_h = s.g * (max_snow_height * 1.15);
	float berm_h = s.b * berm_height;
	float base_h = loose_h + crust_h + berm_h;
	// Subtle organic snowdrift undulation that smoothly flattens to 0 at cleared edges
	vec2 wp = (uv - vec2(0.5)) * world_size;
	float undulation = (sin(wp.x * 1.35 + wp.y * 0.85) * 0.018 + cos(wp.x * 0.75 - wp.y * 1.45) * 0.014);
	float atten = smoothstep(0.02, 0.20, base_h);
	return max(base_h + undulation * atten, 0.0);
}

void vertex() {
	v_uv = UV;
	float h = sample_total_height(UV);
	VERTEX.y += h;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec4 s = texture(snow_map, v_uv);
	float h_c = sample_total_height(v_uv);

	// Smooth feathered alpha edge so cleared trenches reveal asphalt cleanly without jagged pixels
	float edge_alpha = smoothstep(0.010, 0.068, h_c);
	if (edge_alpha <= 0.005) {
		discard;
	}

	// Finite-difference normal from heightmap for soft rounded trench walls and snow berms
	float h_l = sample_total_height(v_uv - vec2(texel_size.x, 0.0));
	float h_r = sample_total_height(v_uv + vec2(texel_size.x, 0.0));
	float h_u = sample_total_height(v_uv - vec2(0.0, texel_size.y));
	float h_d = sample_total_height(v_uv + vec2(0.0, texel_size.y));

	vec2 step_world = world_size * texel_size * 2.0;
	vec3 world_n = normalize(vec3(
		(h_l - h_r) / max(step_world.x, 0.01),
		1.0,
		(h_u - h_d) / max(step_world.y, 0.01)
	));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Blend loose snow and icy crust
	float crust_mask = smoothstep(0.15, 0.65, s.g);
	float slope_shade = clamp(1.0 - world_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.04, 0.34, h_c);

	vec3 base_snow = mix(shadow_color.rgb, loose_color.rgb, clamp(depth_ao * 0.78 + 0.22 - slope_shade * 0.45, 0.0, 1.0));
	// Berms catch slightly warmer crisp highlights on top
	base_snow = mix(base_snow, vec3(1.0, 0.99, 0.98), clamp(s.b * 0.35, 0.0, 0.35));
	vec3 col = mix(base_snow, crust_color.rgb, crust_mask);

	// Subtle procedural snow crystal sparkle on sunlit surfaces
	vec2 glint_cell = floor(v_world_pos.xz * 14.0);
	float rnd = hash12(glint_cell);
	float sparkle_phase = sin(time_sec * 2.6 + rnd * 24.0 + dot(v_world_pos.xz, vec2(1.7, 2.3)));
	float sparkle = step(0.965, rnd) * smoothstep(0.55, 0.98, sparkle_phase) * smoothstep(0.08, 0.25, h_c);

	vec3 emission_col = vec3(sparkle * 0.48);

	// Last-5% golden shimmer highlight
	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(time_sec * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.38, crust_mask) - sparkle * 0.25;
	METALLIC = 0.0;
	SPECULAR = mix(0.28, 0.62, crust_mask);
	EMISSION = emission_col;
	ALPHA = edge_alpha;
}
