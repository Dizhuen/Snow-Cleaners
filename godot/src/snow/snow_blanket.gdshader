shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.00390625, 0.00390625);
uniform vec2 window_world_origin = vec2(-32.0, -32.0);
uniform vec2 window_world_size = vec2(64.0, 64.0);
uniform vec2 window_center_xz = vec2(0.0, 0.0);
uniform float window_fade_inner = 24.0;
uniform float window_fade_outer = 30.5;
uniform float use_radial_fade = 1.0;

uniform float max_snow_height = 0.50;
uniform float berm_height = 0.32;
uniform float highlight_active = 0.0;
uniform float dusk_factor = 0.0;

uniform vec4 loose_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.56, 0.70, 0.89, 1.0);
uniform vec4 crust_color : source_color = vec4(0.46, 0.78, 0.92, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_snow_uv;
varying vec3 v_world_pos;

float compute_snow_height(vec4 s) {
	// Soft pillow profile so snowbanks curve naturally instead of forming harsh stepped blocks
	float loose_h = s.r * (1.45 * max_snow_height);
	float crust_h = s.g * (1.12 * max_snow_height);
	float berm_h = s.b * berm_height;
	float raw_h = loose_h + crust_h + berm_h;
	// Modifiers (channel A: compacted/melted/salted) gently depress height
	return max(raw_h * (1.0 - s.a * 0.28), 0.0);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float snow_drift_height(vec2 wp) {
	vec2 w1 = vec2(wp.x * 0.24 + wp.y * 0.13, -wp.x * 0.08 + wp.y * 0.38);
	float d1 = vnoise(w1) * 0.65;
	vec2 w2 = vec2(wp.x * 0.78 - wp.y * 0.32, wp.x * 0.42 + wp.y * 1.05);
	float d2 = vnoise(w2) * 0.35;
	return d1 + d2;
}

vec2 crust_voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	return vec2(sqrt(md1), sqrt(md2) - sqrt(md1));
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 suv = clamp((wp.xz - window_world_origin) / max(window_world_size, vec2(0.001)), vec2(0.001), vec2(0.999));
	v_snow_uv = suv;

	vec4 s_c = texture(snow_map, suv);
	float base_h = compute_snow_height(s_c);
	float drift_wave = (sin(wp.x * 0.38 + wp.z * 0.24) * 0.55 + cos(wp.x * 0.18 - wp.z * 0.46) * 0.45) * 0.036;
	float disp_y = max(base_h + drift_wave * smoothstep(0.04, 0.26, base_h), 0.0);

	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	// Radial smooth fade at outer edge of the active rolling window so transition to DistantSnowHorizon is 100% invisible
	float edge_fade = 1.0;
	if (use_radial_fade > 0.5) {
		float dist_win = length(v_world_pos.xz - window_center_xz);
		edge_fade = 1.0 - smoothstep(window_fade_inner, window_fade_outer, dist_win);
		if (edge_fade < 0.02) {
			discard;
		}
	}

	vec2 suv = clamp((v_world_pos.xz - window_world_origin) / max(window_world_size, vec2(0.001)), vec2(0.001), vec2(0.999));
	vec2 n_step = texel_size * 1.25;

	vec4 s_c = texture(snow_map, suv);
	vec4 s_l = texture(snow_map, clamp(suv - vec2(n_step.x, 0.0), vec2(0.001), vec2(0.999)));
	vec4 s_r = texture(snow_map, clamp(suv + vec2(n_step.x, 0.0), vec2(0.001), vec2(0.999)));
	vec4 s_u = texture(snow_map, clamp(suv - vec2(0.0, n_step.y), vec2(0.001), vec2(0.999)));
	vec4 s_d = texture(snow_map, clamp(suv + vec2(0.0, n_step.y), vec2(0.001), vec2(0.999)));

	vec4 s_smooth = (s_c * 4.0 + s_l + s_r + s_u + s_d) * 0.125;
	float h_c = compute_snow_height(s_smooth);

	float fw = max(fwidth(h_c) * 1.35, 0.012);
	float snow_alpha = smoothstep(0.016 - fw, 0.070 + fw, h_c);
	float final_alpha = snow_alpha * edge_fade;
	if (final_alpha < 0.02) {
		discard;
	}

	float h_l = compute_snow_height(s_l);
	float h_r = compute_snow_height(s_r);
	float h_u = compute_snow_height(s_u);
	float h_d = compute_snow_height(s_d);

	vec2 step_world = window_world_size * n_step * 2.0;
	vec3 macro_n = normalize(vec3(
		(h_l - h_r) / max(step_world.x, 0.01),
		1.0,
		(h_u - h_d) / max(step_world.y, 0.01)
	));

	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float detail_fade = 1.0 - smoothstep(14.0, 44.0, cam_dist);
	// Clean adaptive world-space pixelation (zero vertex jitter, zero light banding)
	float texel_density = mix(14.0, 5.0, smoothstep(4.5, 24.0, cam_dist));
	vec2 wp = (floor(v_world_pos.xz * texel_density) + 0.5) / texel_density;

	// Smooth wind-sculpted sastrugi ripples & soft powder micro-grain (no harsh grid steps)
	float eps = 0.14;
	float drift_c = snow_drift_height(wp);
	float drift_x = snow_drift_height(wp + vec2(eps, 0.0));
	float drift_z = snow_drift_height(wp + vec2(0.0, eps));
	vec2 drift_grad = vec2(drift_c - drift_x, drift_c - drift_z) / eps;

	float grain_c = vnoise(wp * 5.5);
	float grain_x = vnoise((wp + vec2(0.05, 0.0)) * 5.5);
	float grain_z = vnoise((wp + vec2(0.0, 0.05)) * 5.5);
	vec2 grain_grad = vec2(grain_c - grain_x, grain_c - grain_z) * 1.3;

	float crust_mask = smoothstep(0.16, 0.56, s_smooth.g);
	float mod_mask = clamp(s_smooth.a, 0.0, 1.0);

	// Crystalline Voronoi facets for icy crust
	vec2 vor = crust_voronoi(wp * 1.35);
	float crack_line = 1.0 - smoothstep(0.02, 0.09, vor.y);
	float facet_shade = clamp(vor.x * 1.15, 0.0, 1.0);

	vec3 micro_n = vec3(
		drift_grad.x * (0.24 + 0.10 * detail_fade) + grain_grad.x * (0.09 * detail_fade),
		0.0,
		drift_grad.y * (0.24 + 0.10 * detail_fade) + grain_grad.y * (0.09 * detail_fade)
	);
	micro_n += vec3((grain_c - 0.5) * 0.20, 0.0, (vor.x - 0.5) * 0.20) * crust_mask * detail_fade;

	vec3 world_n = normalize(macro_n + micro_n * smoothstep(0.04, 0.15, h_c));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float slope_shade = clamp(1.0 - macro_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.02, 0.32, h_c);

	// Clean, inviting snow palette: sunlit creamy crests + cool glacial troughs
	vec3 trough_col = mix(vec3(0.62, 0.75, 0.91), vec3(0.28, 0.40, 0.62), dusk_factor);
	vec3 ridge_col = mix(loose_color.rgb * 0.94, vec3(0.60, 0.72, 0.88), dusk_factor);
	float drift_tone = clamp(drift_c * 0.80 + grain_c * 0.20, 0.0, 1.0);
	vec3 base_snow = mix(trough_col, ridge_col, smoothstep(0.18, 0.84, drift_tone));

	// Glacial blue subsurface scattering on carved banks + soft berm highlights
	vec3 sss_blue = mix(vec3(0.42, 0.68, 0.94), vec3(0.20, 0.44, 0.70), dusk_factor);
	base_snow = mix(shadow_color.rgb * mix(0.88, 0.56, dusk_factor), base_snow, clamp(depth_ao * 0.75 + 0.25, 0.0, 1.0));
	base_snow = mix(base_snow, sss_blue, clamp(slope_shade * 0.72, 0.0, 0.52));
	base_snow = mix(base_snow, mix(vec3(0.95, 0.97, 1.0), vec3(0.68, 0.79, 0.94), dusk_factor), clamp(s_smooth.b * 0.55, 0.0, 0.48));
	// Contact shadow at cleared pavement edge
	base_snow *= mix(0.78, 1.0, smoothstep(0.0, 0.72, snow_alpha));

	// Future-mechanics surface modifier tint (salted / melted / compacted wet snow)
	vec3 wet_col = mix(vec3(0.56, 0.68, 0.82), vec3(0.26, 0.38, 0.54), dusk_factor);
	base_snow = mix(base_snow, wet_col, mod_mask * 0.45);

	// Soft powdery Fresnel rim sheen
	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(world_n, view_dir_w), 0.0, 1.0), 3.0);
	base_snow += vec3(0.08, 0.10, 0.14) * fresnel * (1.0 - dusk_factor * 0.35);

	// Crystalline icy crust shading
	vec3 crust_deep = mix(vec3(0.36, 0.62, 0.84), vec3(0.18, 0.38, 0.60), dusk_factor);
	vec3 crust_bright = mix(vec3(0.74, 0.90, 0.98), vec3(0.46, 0.70, 0.88), dusk_factor);
	vec3 icy_col = mix(crust_deep, crust_bright, facet_shade * 0.70 + slope_shade * 0.50);
	icy_col = mix(icy_col, vec3(0.90, 0.96, 1.0), crack_line * (0.62 * detail_fade + 0.18));

	vec3 col = mix(base_snow, icy_col, crust_mask);
	vec3 emission_col = col * mix(vec3(0.08, 0.10, 0.14), vec3(0.14, 0.18, 0.28), dusk_factor);

	// Subtle snow-crystal micro-sparkle
	float sparkle_fade = (1.0 - smoothstep(6.0, 24.0, cam_dist)) * (1.0 - dusk_factor * 0.45);
	if (sparkle_fade > 0.01) {
		vec2 sp_grid = wp * 10.5;
		vec2 sp_cell = floor(sp_grid);
		vec2 sp_rnd = hash22(sp_cell);
		vec2 sp_local = fract(sp_grid) - (0.25 + sp_rnd * 0.5);
		float sp_dot = smoothstep(0.15, 0.01, length(sp_local));
		vec3 sp_n = normalize(vec3((sp_rnd.x - 0.5) * 1.4, 1.0, (sp_rnd.y - 0.5) * 1.4));
		float glint = pow(max(dot(sp_n, normalize(view_dir_w + vec3(0.35, 0.82, 0.45))), 0.0), 42.0);
		float sp_mask = step(0.78, hash21(sp_cell + 17.3));
		float sparkle = glint * sp_mask * sp_dot * sparkle_fade;
		emission_col += vec3(0.96, 0.98, 1.0) * (sparkle * mix(0.85, 1.45, crust_mask));
	}

	// Subtle glacial glow on freshly carved vertical snow walls
	float fresh_wall = smoothstep(0.18, 0.52, slope_shade) * smoothstep(0.04, 0.22, h_c);
	emission_col += sss_blue * (fresh_wall * (0.05 + dusk_factor * 0.09));

	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ALPHA = final_alpha;
	ROUGHNESS = mix(0.74 - mod_mask * 0.30, 0.18 + crack_line * 0.22, crust_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.34 + mod_mask * 0.25, 0.88, crust_mask);
	EMISSION = emission_col;
}

void light() {
	// Smooth wrap-diffuse with zero quantization rings or night artifacts
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.28) / 1.28, 0.0, 1.0);
	float att = mix(0.35, 1.0, ATTENUATION);
	vec3 shadow_col = mix(vec3(0.62, 0.74, 0.92), vec3(0.34, 0.46, 0.68), dusk_factor);
	vec3 light_tint = mix(shadow_col * 0.36, LIGHT_COLOR, wrap * att);
	DIFFUSE_LIGHT += ALBEDO * light_tint * (0.86 / PI);

	vec3 half_vec = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_vec), 0.0);
	float spec_pow = mix(20.0, 72.0, 1.0 - ROUGHNESS);
	float spec = pow(ndh, spec_pow) * SPECULAR_AMOUNT * 0.28 * ATTENUATION * max(ndl, 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * spec;
}
