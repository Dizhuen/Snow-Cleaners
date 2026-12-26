shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.0151515, 0.0151515);
uniform vec2 chunk_world_size = vec2(8.0, 8.0);
uniform vec4 uv_remap = vec4(1.0, 1.0, 0.0, 0.0);
uniform float max_snow_height = 0.44;
uniform float berm_height = 0.30;
uniform float highlight_active = 0.0;

uniform vec4 loose_color : source_color = vec4(0.957, 0.973, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.58, 0.72, 0.89, 1.0);
uniform vec4 crust_color : source_color = vec4(0.486, 0.792, 0.878, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_tex_uv;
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
	// Remap chunk mesh UV [0..1] into the 1-texel padded interior of the 34x34 chunk texture
	vec2 tex_uv = UV * uv_remap.xy + uv_remap.zw;
	v_tex_uv = tex_uv;

	// Single bilinear fetch in vertex shader (fast on mobile TBDR GPUs)
	vec4 s = texture(snow_map, tex_uv);
	float base_h = height_fast(s);

	// Continuous world-space snowdrift undulation (100% seamless across chunk boundaries)
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float undulation = sin(wp.x * 1.35 + wp.z * 0.85) * 0.020 + cos(wp.x * 0.75 - wp.z * 1.45) * 0.015;
	float atten = smoothstep(0.02, 0.20, base_h);
	float disp_y = max(base_h + undulation * atten, 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	// 5-tap cross filter reused for BOTH smooth height bevels and finite-difference normals
	vec2 n_step = texel_size * 1.15;
	vec4 sc = texture(snow_map, v_tex_uv);
	vec4 sl = texture(snow_map, v_tex_uv - vec2(n_step.x, 0.0));
	vec4 sr = texture(snow_map, v_tex_uv + vec2(n_step.x, 0.0));
	vec4 su = texture(snow_map, v_tex_uv - vec2(0.0, n_step.y));
	vec4 sd = texture(snow_map, v_tex_uv + vec2(0.0, n_step.y));

	vec4 s_smooth = (sc * 2.0 + sl + sr + su + sd) * (1.0 / 6.0);
	float h_c = height_fast(s_smooth);

	// Opaque alpha-scissor keeps snow in the fast opaque TBDR pass (zero blend_mix overdraw)
	float edge_mask = smoothstep(0.020, 0.088, h_c);
	if (edge_mask < 0.24) {
		discard;
	}

	float h_l = height_fast(sl);
	float h_r = height_fast(sr);
	float h_u = height_fast(su);
	float h_d = height_fast(sd);

	// Exact world-space texel step derived from chunk_world_size & uv_remap scale
	vec2 step_world = (chunk_world_size / max(uv_remap.xy, vec2(0.01))) * n_step * 2.0;
	vec3 world_n = normalize(vec3(
		(h_l - h_r) / max(step_world.x, 0.01),
		1.0,
		(h_u - h_d) / max(step_world.y, 0.01)
	));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float crust_mask = smoothstep(0.14, 0.60, s_smooth.g);
	float slope_shade = clamp(1.0 - world_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.03, 0.34, h_c);
	// Soft grounded bevel darkening right at the asphalt contact rim
	float rim_contact = clamp((edge_mask - 0.24) * 1.64, 0.0, 1.0);

	// Subtle cool subsurface scattering (SSS) glow on sunlit snowbanks & trench edges
	float sss_rim = clamp((h_c - 0.04) * 4.5, 0.0, 1.0) * clamp((0.48 - h_c) * 4.0, 0.0, 1.0) * slope_shade;
	vec3 sss_tint = vec3(0.66, 0.84, 0.99) * (sss_rim * 0.22);

	float light_mix = clamp(depth_ao * 0.70 + 0.26 - slope_shade * 0.58, 0.0, 1.0);
	vec3 base_snow = mix(shadow_color.rgb, loose_color.rgb, light_mix);
	// Plush powdery ridge highlight on displaced snow berms
	base_snow = mix(base_snow, vec3(0.96, 0.98, 1.0), clamp(s_smooth.b * 0.38, 0.0, 0.38));
	base_snow = base_snow * mix(0.84, 1.0, rim_contact) + sss_tint;

	// Crisp icy crust differentiation: keep flat ice rich cyan (no flat washout), add frosted-white bevel ring & Fresnel sheen
	float ice_slope = clamp(1.0 - world_n.y, 0.0, 1.0);
	float crust_bevel = smoothstep(0.06, 0.20, s_smooth.g) * (1.0 - crust_mask);
	float ice_fresnel = pow(clamp(1.0 - dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 icy_col = mix(crust_color.rgb, vec3(0.76, 0.93, 1.0), clamp(ice_slope * 1.65 + ice_fresnel * 0.55, 0.0, 0.82));
	vec3 col = mix(base_snow, vec3(0.98, 0.99, 1.0), crust_bevel * 0.72);
	col = mix(col, icy_col, crust_mask);

	// World-locked sunlit snow-crystal sparkle (branchless triangle wave, zero per-pixel sin())
	vec2 glint_cell = floor(v_world_pos.xz * 15.0);
	float rnd = hash12(glint_cell);
	float tri = abs(fract(TIME * 0.42 + rnd * 7.0) * 2.0 - 1.0);
	float sparkle = step(0.965, rnd) * clamp((tri - 0.65) * 2.85, 0.0, 1.0) * clamp((h_c - 0.06) * 5.0, 0.0, 1.0);

	vec3 emission_col = vec3(sparkle * 0.40);

	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.89, 0.16, crust_mask) - sparkle * 0.18, 0.12, 0.96);
	METALLIC = 0.0;
	SPECULAR = mix(0.20, 0.78, crust_mask);
	EMISSION = emission_col;
}
