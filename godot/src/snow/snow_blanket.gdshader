shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_enable;
uniform highp vec2 texel_size = vec2(0.00390625, 0.00390625);
uniform highp vec2 grid_world_origin = vec2(-112.0, -126.0);
uniform highp vec2 window_world_size = vec2(64.0, 64.0);
uniform highp vec2 window_center_xz = vec2(0.0, 0.0);
uniform float window_fade_inner = 24.0;
uniform float window_fade_outer = 30.5;
uniform float use_radial_fade = 1.0;
uniform float use_toroidal_wrap = 1.0;

uniform float max_snow_height = 0.50;
uniform float berm_height = 0.32;
uniform float highlight_active = 0.0;
uniform float dusk_factor = 0.0;

uniform vec4 loose_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.56, 0.70, 0.89, 1.0);
uniform vec4 crust_color : source_color = vec4(0.46, 0.78, 0.92, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying highp vec3 v_world_pos;

highp vec2 world_to_snow_uv(highp vec2 wp_xz) {
	highp vec2 raw = (wp_xz - grid_world_origin) / max(window_world_size, vec2(0.001));
	return (use_toroidal_wrap > 0.5) ? raw : clamp(raw, vec2(0.001), vec2(0.999));
}

float compute_snow_height(vec4 s) {
	float loose_h = s.r * (1.45 * max_snow_height);
	float crust_h = s.g * (1.12 * max_snow_height);
	float berm_h = s.b * berm_height;
	float raw_h = loose_h + crust_h + berm_h;
	return max(raw_h * (1.0 - s.a * 0.28), 0.0);
}

// High-precision mobile-safe hashes (never overflow mediump on Android GLES3)
float hash21(highp vec2 p) {
	highp vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(highp vec2 p) {
	highp vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// C-infinity seamless analytic wind-sculpted snow drifts: returns vec3(height_01, dH/dx, dH/dz).
// Zero grid cells -> mathematically impossible to ever form straight grid/tile seams on any GPU.
vec3 snow_drift_analytic(highp vec2 wp) {
	highp float p1 = mod(wp.x * 0.31 + wp.y * 0.19, TAU);
	highp float p2 = mod(-wp.x * 0.23 + wp.y * 0.37 + 1.3, TAU);
	highp float p3 = mod(wp.x * 0.67 - wp.y * 0.43 + 2.7, TAU);
	highp float p4 = mod(wp.x * 0.52 + wp.y * 0.81 + 0.9, TAU);

	float s1 = sin(p1); float c1 = cos(p1);
	float s2 = sin(p2); float c2 = cos(p2);
	float s3 = sin(p3); float c3 = cos(p3);
	float s4 = sin(p4); float c4 = cos(p4);

	float h = 0.5 + 0.22 * s1 + 0.16 * s2 + 0.08 * s3 + 0.05 * s4;
	float gx = 0.22 * c1 * 0.31 + 0.16 * c2 * (-0.23) + 0.08 * c3 * 0.67 + 0.05 * c4 * 0.52;
	float gz = 0.22 * c1 * 0.19 + 0.16 * c2 * 0.37 + 0.08 * c3 * (-0.43) + 0.05 * c4 * 0.81;
	return vec3(clamp(h, 0.0, 1.0), gx, gz);
}

vec2 crust_voronoi(highp vec2 p) {
	highp vec2 n = floor(p);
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
	highp vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	highp vec2 suv = world_to_snow_uv(wp.xz);

	vec4 s_c = texture(snow_map, suv);
	float base_h = compute_snow_height(s_c);
	float drift_wave = (sin(wp.x * 0.31 + wp.z * 0.19) * 0.55 + cos(-wp.x * 0.23 + wp.z * 0.37) * 0.45) * 0.036;
	float disp_y = max(base_h + drift_wave * smoothstep(0.04, 0.26, base_h), 0.0);

	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	float edge_fade = 1.0;
	if (use_radial_fade > 0.5) {
		float dist_win = length(v_world_pos.xz - window_center_xz);
		edge_fade = 1.0 - smoothstep(window_fade_inner, window_fade_outer, dist_win);
		if (edge_fade < 0.02) {
			discard;
		}
	}

	highp vec2 suv = world_to_snow_uv(v_world_pos.xz);
	highp vec2 n_step = texel_size * 1.25;

	vec4 s_c = texture(snow_map, suv);
	vec4 s_l = texture(snow_map, suv - vec2(n_step.x, 0.0));
	vec4 s_r = texture(snow_map, suv + vec2(n_step.x, 0.0));
	vec4 s_u = texture(snow_map, suv - vec2(0.0, n_step.y));
	vec4 s_d = texture(snow_map, suv + vec2(0.0, n_step.y));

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
	float detail_fade = 1.0 - smoothstep(14.0, 42.0, cam_dist);
	highp vec2 wp = v_world_pos.xz;

	// Seamless C-infinity analytic wind-sculpted snow ripples (zero grid lines, 1 pass)
	vec3 drift = snow_drift_analytic(wp);
	float drift_c = drift.x;
	vec2 drift_grad = -drift.yz;

	// Soft analytic micro-grain in close range only
	float grain_c = 0.5;
	vec2 grain_grad = vec2(0.0);
	if (detail_fade > 0.05) {
			highp float g1 = mod(wp.x * 3.7 + wp.y * 2.9, TAU);
		highp float g2 = mod(-wp.x * 4.3 + wp.y * 5.1, TAU);
		grain_c = 0.5 + 0.25 * sin(g1) + 0.25 * cos(g2);
		grain_grad = vec2(cos(g1) * 0.9 - sin(g2) * 1.0, cos(g1) * 0.7 - sin(g2) * 1.2) * 0.08;
	}

	float crust_mask = smoothstep(0.16, 0.56, s_smooth.g);
	float mod_mask = clamp(s_smooth.a, 0.0, 1.0);

	// Only evaluate 9-tap Voronoi on actual crust pixels (huge mobile GPU fragment ALU savings)
	float crack_line = 0.0;
	float facet_shade = 0.5;
	vec2 vor = vec2(0.5, 0.5);
	if (crust_mask > 0.01) {
		vor = crust_voronoi(wp * 1.35);
		crack_line = 1.0 - smoothstep(0.02, 0.09, vor.y);
		facet_shade = clamp(vor.x * 1.15, 0.0, 1.0);
	}

	vec3 micro_n = vec3(
		drift_grad.x * (0.48 + 0.16 * detail_fade) + grain_grad.x * detail_fade,
		0.0,
		drift_grad.y * (0.48 + 0.16 * detail_fade) + grain_grad.y * detail_fade
	);
	if (crust_mask > 0.01) {
		micro_n += vec3((grain_c - 0.5) * 0.18, 0.0, (vor.x - 0.5) * 0.18) * crust_mask * detail_fade;
	}

	vec3 world_n = normalize(macro_n + micro_n * smoothstep(0.04, 0.15, h_c));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float slope_shade = clamp(1.0 - macro_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.02, 0.32, h_c);

	vec3 trough_col = mix(vec3(0.64, 0.77, 0.92), vec3(0.28, 0.40, 0.62), dusk_factor);
	vec3 ridge_col = mix(loose_color.rgb * 0.95, vec3(0.60, 0.72, 0.88), dusk_factor);
	float drift_tone = clamp(drift_c * 0.84 + grain_c * 0.16, 0.0, 1.0);
	vec3 base_snow = mix(trough_col, ridge_col, smoothstep(0.18, 0.84, drift_tone));

	vec3 sss_blue = mix(vec3(0.42, 0.68, 0.94), vec3(0.20, 0.44, 0.70), dusk_factor);
	base_snow = mix(shadow_color.rgb * mix(0.88, 0.56, dusk_factor), base_snow, clamp(depth_ao * 0.75 + 0.25, 0.0, 1.0));
	base_snow = mix(base_snow, sss_blue, clamp(slope_shade * 0.72, 0.0, 0.52));
	base_snow = mix(base_snow, mix(vec3(0.95, 0.97, 1.0), vec3(0.68, 0.79, 0.94), dusk_factor), clamp(s_smooth.b * 0.55, 0.0, 0.48));
	base_snow *= mix(0.78, 1.0, smoothstep(0.0, 0.72, snow_alpha));

	vec3 wet_col = mix(vec3(0.56, 0.68, 0.82), vec3(0.26, 0.38, 0.54), dusk_factor);
	base_snow = mix(base_snow, wet_col, mod_mask * 0.45);

	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(world_n, view_dir_w), 0.0, 1.0), 3.0);
	base_snow += vec3(0.08, 0.10, 0.14) * fresnel * (1.0 - dusk_factor * 0.35);

	vec3 col = base_snow;
	if (crust_mask > 0.01) {
		vec3 crust_deep = mix(vec3(0.36, 0.62, 0.84), vec3(0.18, 0.38, 0.60), dusk_factor);
		vec3 crust_bright = mix(vec3(0.74, 0.90, 0.98), vec3(0.46, 0.70, 0.88), dusk_factor);
		vec3 icy_col = mix(crust_deep, crust_bright, facet_shade * 0.70 + slope_shade * 0.50);
		icy_col = mix(icy_col, vec3(0.90, 0.96, 1.0), crack_line * (0.62 * detail_fade + 0.18));
		col = mix(base_snow, icy_col, crust_mask);
	}

	vec3 emission_col = col * mix(vec3(0.08, 0.10, 0.14), vec3(0.14, 0.18, 0.28), dusk_factor);

	float sparkle_fade = (1.0 - smoothstep(6.0, 22.0, cam_dist)) * (1.0 - dusk_factor * 0.45);
	if (sparkle_fade > 0.01) {
		highp vec2 sp_grid = wp * 10.5;
		highp vec2 sp_cell = floor(sp_grid);
		vec2 sp_rnd = hash22(sp_cell);
		vec2 sp_local = fract(sp_grid) - (0.25 + sp_rnd * 0.5);
		float sp_dot = smoothstep(0.15, 0.01, length(sp_local));
		vec3 sp_n = normalize(vec3((sp_rnd.x - 0.5) * 1.4, 1.0, (sp_rnd.y - 0.5) * 1.4));
		float glint = pow(max(dot(sp_n, normalize(view_dir_w + vec3(0.35, 0.82, 0.45))), 0.0), 42.0);
		float sp_mask = step(0.78, hash21(sp_cell + 17.3));
		float sparkle = glint * sp_mask * sp_dot * sparkle_fade;
		emission_col += vec3(0.96, 0.98, 1.0) * (sparkle * mix(0.85, 1.45, crust_mask));
	}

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
