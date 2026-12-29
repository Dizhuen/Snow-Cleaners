shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_enable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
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
	return max((loose_h + crust_h + berm_h) * (1.0 - s.a * 0.28), 0.0);
}

void vertex() {
	highp vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	highp vec2 suv = world_to_snow_uv(wp.xz);

	vec4 s_c = texture(snow_map, suv);
	float base_h = compute_snow_height(s_c);
	// Subtle organic surface undulation from baked periodic FBM (zero sine-stripe artifacts)
	float drift_h = textureLod(detail_tex, wp.xz * 0.045, 0.0).r;
	float disp_y = max(base_h + (drift_h - 0.5) * 0.075 * smoothstep(0.04, 0.25, base_h), 0.0);

	// Smoothly tuck outer rim down by 1.5cm to meet DistantSnowHorizon with zero seam
	if (use_radial_fade > 0.5) {
		float dist_win = length(wp.xz - window_center_xz);
		float rim_t = smoothstep(window_fade_inner, window_fade_outer, dist_win);
		disp_y = max(disp_y - rim_t * 0.015, 0.0);
	}

	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	// Fast 3-tap heightmap read (forward difference — saves 2 texture fetches per pixel vs 5-tap)
	highp vec2 suv = world_to_snow_uv(v_world_pos.xz);
	highp vec2 n_step = texel_size * 1.25;

	vec4 s_c = texture(snow_map, suv);
	vec4 s_r = texture(snow_map, suv + vec2(n_step.x, 0.0));
	vec4 s_d = texture(snow_map, suv + vec2(0.0, n_step.y));

	vec4 s_smooth = s_c * 0.5 + (s_r + s_d) * 0.25;
	float h_c = compute_snow_height(s_smooth);
	float h_r = compute_snow_height(s_r);
	float h_d = compute_snow_height(s_d);

	// 2-tap rotated periodic FBM detail lookup: organic wind-blown drifts + grain + baked Voronoi crust
	// Zero procedural noise loops, zero hash21 mediump overflow, 100% seamless on all mobile GPUs
	highp vec2 wp = v_world_pos.xz;
	vec4 det1 = texture(detail_tex, wp * 0.058);
	highp vec2 rot_wp = vec2(wp.x * 0.80 - wp.y * 0.60, wp.x * 0.60 + wp.y * 0.80);
	vec4 det2 = texture(detail_tex, rot_wp * 0.125 + vec2(0.37, 0.61));

	float drift_tone = det1.r * 0.68 + det2.r * 0.32;
	float grain = det2.g;

	// Cleared winter slate ground blended smoothly in the SAME opaque pass (enables full Hardware Early-Z!)
	float snow_alpha = smoothstep(0.015, 0.085, h_c);
	vec3 stone_dark = mix(vec3(0.18, 0.23, 0.31), vec3(0.10, 0.14, 0.22), dusk_factor);
	vec3 stone_light = mix(vec3(0.28, 0.35, 0.45), vec3(0.17, 0.22, 0.33), dusk_factor);
	vec3 ground_col = mix(stone_dark, stone_light, clamp(det2.r * 0.65 + grain * 0.35, 0.0, 1.0));
	float frost_vein = smoothstep(0.62, 0.86, drift_tone);
	ground_col = mix(ground_col, mix(vec3(0.56, 0.68, 0.82), vec3(0.32, 0.44, 0.62), dusk_factor), frost_vein * 0.30);

	// Macro slope normal from carved snow edges + subtle organic drift normal from texture contrast
	vec2 step_world = window_world_size * n_step;
	vec3 macro_n = normalize(vec3(
		(h_c - h_r) / max(step_world.x, 0.01),
		1.0,
		(h_c - h_d) / max(step_world.y, 0.01)
	));
	vec3 drift_n = vec3((det1.r - det2.r) * 0.28, 0.0, (det2.g - det1.r) * 0.24);
	vec3 world_n = normalize(mix(vec3(0.0, 1.0, 0.0), macro_n + drift_n * smoothstep(0.04, 0.16, h_c), snow_alpha));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Rich organic snow palette (compromise: natural soft blue troughs + crisp white ridges from old shader, zero seams)
	float slope_shade = clamp(1.0 - macro_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.02, 0.30, h_c);
	vec3 trough_col = mix(vec3(0.60, 0.74, 0.90), vec3(0.26, 0.38, 0.60), dusk_factor);
	vec3 ridge_col = mix(loose_color.rgb * 0.95, vec3(0.58, 0.71, 0.88), dusk_factor);
	vec3 base_snow = mix(trough_col, ridge_col, smoothstep(0.22, 0.80, drift_tone * 0.82 + grain * 0.18));

	vec3 sss_blue = mix(vec3(0.42, 0.68, 0.94), vec3(0.20, 0.44, 0.70), dusk_factor);
	base_snow = mix(shadow_color.rgb * mix(0.88, 0.56, dusk_factor), base_snow, depth_ao * 0.72 + 0.28);
	base_snow = mix(base_snow, sss_blue, min(slope_shade * 0.70, 0.50));
	base_snow = mix(base_snow, mix(vec3(0.96, 0.98, 1.0), vec3(0.68, 0.79, 0.94), dusk_factor), min(s_smooth.b * 0.55, 0.48));

	// Channel-A surface modifier (melted / salted / wet snow)
	float mod_mask = clamp(s_smooth.a, 0.0, 1.0);
	vec3 wet_col = mix(vec3(0.54, 0.66, 0.80), vec3(0.26, 0.38, 0.54), dusk_factor);
	base_snow = mix(base_snow, wet_col, mod_mask * 0.45);

	// Baked Voronoi ice crust (B=facet shade, A=cracks — zero 9-tap Voronoi loop!)
	float crust_mask = smoothstep(0.16, 0.56, s_smooth.g);
	vec3 snow_col = base_snow;
	if (crust_mask > 0.01) {
		vec4 ice_det = texture(detail_tex, wp * 0.22);
		float facet_shade = ice_det.b;
		float crack_line = ice_det.a;
		vec3 crust_deep = mix(vec3(0.35, 0.62, 0.85), vec3(0.18, 0.38, 0.60), dusk_factor);
		vec3 crust_bright = mix(vec3(0.75, 0.91, 0.99), vec3(0.46, 0.70, 0.88), dusk_factor);
		vec3 icy_col = mix(crust_deep, crust_bright, clamp(facet_shade * 0.75 + slope_shade * 0.45, 0.0, 1.0));
		icy_col = mix(icy_col, vec3(0.92, 0.97, 1.0), crack_line * 0.68);
		snow_col = mix(base_snow, icy_col, crust_mask);
	}

	vec3 col = mix(ground_col, snow_col, snow_alpha);
	vec3 emission_col = col * mix(vec3(0.08, 0.10, 0.14), vec3(0.14, 0.18, 0.28), dusk_factor);

	// Cheap crisp glint from already-sampled grain (zero extra hash/pow)
	float glint_mask = smoothstep(0.84, 0.96, grain) * snow_alpha * (1.0 - dusk_factor * 0.45);
	emission_col += vec3(0.95, 0.98, 1.0) * (glint_mask * mix(0.12, 0.26, crust_mask));

	if (highlight_active > 0.5 && snow_alpha > 0.1) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse * snow_alpha);
		emission_col += highlight_color.rgb * (0.28 * pulse * snow_alpha);
	}

	ALBEDO = col;
	ROUGHNESS = mix(0.84, mix(0.74 - mod_mask * 0.28, 0.22, crust_mask), snow_alpha);
	METALLIC = 0.0;
	SPECULAR = mix(0.18, mix(0.32, 0.82, crust_mask), snow_alpha);
	EMISSION = emission_col;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.28) / 1.28, 0.0, 1.0);
	float att = mix(0.35, 1.0, ATTENUATION);
	vec3 shadow_col = mix(vec3(0.62, 0.74, 0.92), vec3(0.34, 0.46, 0.68), dusk_factor);
	vec3 light_tint = mix(shadow_col * 0.36, LIGHT_COLOR, wrap * att);
	DIFFUSE_LIGHT += ALBEDO * light_tint * (0.86 / PI);

	// Fast mobile specular (no expensive high-power pow)
	vec3 half_vec = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_vec), 0.0);
	float ndh2 = ndh * ndh;
	float ndh8 = ndh2 * ndh2 * ndh2 * ndh2;
	float spec = ndh8 * ndh8 * SPECULAR_AMOUNT * 0.14 * ATTENUATION * max(ndl, 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * spec;
}
