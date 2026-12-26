shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.00625, 0.0078125);
uniform vec2 world_size = vec2(20.0, 16.0);
uniform float max_snow_height = 0.44;
uniform float berm_height = 0.30;
uniform float highlight_active = 0.0;

uniform vec4 loose_color : source_color = vec4(0.87, 0.91, 0.96, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.60, 0.73, 0.88, 1.0);
uniform vec4 crust_color : source_color = vec4(0.48, 0.73, 0.92, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_uv;
varying vec3 v_world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float height_fast(vec4 s) {
	return s.r * (1.5 * max_snow_height) + s.g * (max_snow_height * 1.15) + s.b * berm_height;
}

void vertex() {
	v_uv = UV;
	// Single bilinear fetch in vertex shader (9x fewer vertex texture reads on mobile GPUs)
	vec4 s = texture(snow_map, UV);
	float base_h = height_fast(s);
	vec2 wp = (UV - vec2(0.5)) * world_size;
	float undulation = sin(wp.x * 1.35 + wp.y * 0.85) * 0.018 + cos(wp.x * 0.75 - wp.y * 1.45) * 0.014;
	float atten = smoothstep(0.02, 0.22, base_h);
	VERTEX.y += max(base_h + undulation * atten, 0.0);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 5-tap cross filter reused for BOTH edge smoothing and finite-difference normals (5 fetches vs 13)
	vec2 n_step = texel_size * 1.5;
	vec4 sc = texture(snow_map, v_uv);
	vec4 sl = texture(snow_map, v_uv - vec2(n_step.x, 0.0));
	vec4 sr = texture(snow_map, v_uv + vec2(n_step.x, 0.0));
	vec4 su = texture(snow_map, v_uv - vec2(0.0, n_step.y));
	vec4 sd = texture(snow_map, v_uv + vec2(0.0, n_step.y));

	vec4 s_smooth = (sc * 2.0 + sl + sr + su + sd) * (1.0 / 6.0);
	float h_c = height_fast(s_smooth);

	// Opaque alpha-scissor keeps the snow blanket in the opaque TBDR pass (no blend_mix overdraw)
	float edge_alpha = smoothstep(0.022, 0.095, h_c);
	if (edge_alpha < 0.25) {
		discard;
	}

	float h_l = height_fast(sl);
	float h_r = height_fast(sr);
	float h_u = height_fast(su);
	float h_d = height_fast(sd);

	vec2 step_world = world_size * n_step * 2.0;
	vec3 world_n = normalize(vec3(
		(h_l - h_r) / max(step_world.x, 0.01),
		1.0,
		(h_u - h_d) / max(step_world.y, 0.01)
	));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float crust_mask = smoothstep(0.14, 0.62, s_smooth.g);
	float slope_shade = clamp(1.0 - world_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.04, 0.36, h_c);

	float light_mix = clamp(depth_ao * 0.72 + 0.24 - slope_shade * 0.56, 0.0, 1.0);
	vec3 base_snow = mix(shadow_color.rgb, loose_color.rgb, light_mix);
	base_snow = mix(base_snow, vec3(0.94, 0.96, 0.99), clamp(s_smooth.b * 0.32, 0.0, 0.32));
	vec3 col = mix(base_snow, crust_color.rgb, crust_mask);

	// Single cheap procedural sparkle using built-in TIME (zero CPU uniform updates)
	vec2 glint_cell = floor(v_world_pos.xz * 14.0);
	float rnd = hash12(glint_cell);
	float sparkle_phase = sin(TIME * 2.6 + rnd * 24.0);
	float sparkle = step(0.968, rnd) * smoothstep(0.55, 0.98, sparkle_phase) * smoothstep(0.08, 0.25, h_c);

	vec3 emission_col = vec3(sparkle * 0.36);

	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.88, 0.36, crust_mask) - sparkle * 0.20, 0.18, 0.98);
	METALLIC = 0.0;
	SPECULAR = mix(0.24, 0.56, crust_mask);
	EMISSION = emission_col;
}
