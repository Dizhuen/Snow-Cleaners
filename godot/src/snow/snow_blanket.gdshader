shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.0151515, 0.0151515);
uniform vec2 chunk_world_size = vec2(8.0, 8.0);
uniform vec4 uv_remap = vec4(1.0, 1.0, 0.0, 0.0);
uniform float max_snow_height = 0.44;
uniform float berm_height = 0.30;
uniform float highlight_active = 0.0;
uniform float use_terrain_height = 0.0;
uniform float dusk_factor = 0.0;

uniform vec4 loose_color : source_color = vec4(0.86, 0.90, 0.96, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.46, 0.61, 0.82, 1.0);
uniform vec4 crust_color : source_color = vec4(0.40, 0.68, 0.86, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_tex_uv;
varying vec3 v_world_pos;

float height_fast(vec4 s) {
	return s.r * (1.5 * max_snow_height) + s.g * (max_snow_height * 1.15) + s.b * berm_height;
}

// Fast mobile-friendly 2D hash & value noise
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

// Wind-sculpted sastrugi snow ripples + fine powder grain
float snow_drift_height(vec2 wp) {
	// Anisotropic wind direction
	vec2 w1 = vec2(wp.x * 0.26 + wp.y * 0.14, -wp.x * 0.09 + wp.y * 0.42);
	float d1 = vnoise(w1) * 0.65;
	vec2 w2 = vec2(wp.x * 0.85 - wp.y * 0.35, wp.x * 0.45 + wp.y * 1.15);
	float d2 = vnoise(w2) * 0.35;
	return d1 + d2;
}

// Lightweight Voronoi distance for crystalline icy crust facets & fracture seams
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

uniform vec2 psx_vertex_snap = vec2(220.0, 124.0);
uniform float psx_color_levels = 11.0;
uniform float psx_dither_strength : hint_range(0.0, 1.0) = 1.0;

float bayer4x4(vec2 frag_xy) {
	vec2 bp = floor(frag_xy * 0.5);
	int x = int(mod(bp.x, 4.0));
	int y = int(mod(bp.y, 4.0));
	int idx = y * 4 + x;
	const float m[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx] - 0.5;
}

vec3 psx_quantize_dither(vec3 col, vec2 frag_xy) {
	float b = bayer4x4(frag_xy) * (psx_dither_strength / max(psx_color_levels, 4.0));
	return clamp(floor((col + b) * psx_color_levels + 0.5) / psx_color_levels, 0.0, 1.0);
}

void vertex() {
	vec2 tex_uv = UV * uv_remap.xy + uv_remap.zw;
	v_tex_uv = tex_uv;

	float base_h = height_fast(texture(snow_map, tex_uv));

	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float drift_wave = (sin(wp.x * 0.42 + wp.z * 0.27) * 0.55 + cos(wp.x * 0.19 - wp.z * 0.51) * 0.45) * 0.042;
	float disp_y = max(base_h + drift_wave * smoothstep(0.04, 0.28, base_h), 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
	vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float cw = max(clip_pos.w, 0.001);
	vec2 ndc = clip_pos.xy / cw;
	clip_pos.xy = (floor(ndc * psx_vertex_snap + 0.5) / psx_vertex_snap) * cw;
	POSITION = clip_pos;
}

void fragment() {
	vec2 n_step = texel_size * 1.12;
	vec4 s_c = texture(snow_map, v_tex_uv);
	vec4 s_l = texture(snow_map, v_tex_uv - vec2(n_step.x, 0.0));
	vec4 s_r = texture(snow_map, v_tex_uv + vec2(n_step.x, 0.0));
	vec4 s_u = texture(snow_map, v_tex_uv - vec2(0.0, n_step.y));
	vec4 s_d = texture(snow_map, v_tex_uv + vec2(0.0, n_step.y));

	vec4 s_smooth = (s_c * 4.0 + s_l + s_r + s_u + s_d) * 0.125;
	float h_c = height_fast(s_smooth);

	float fw = max(fwidth(h_c) * 1.3, 0.012);
	float edge_alpha = smoothstep(0.018 - fw, 0.072 + fw, h_c);
	if (edge_alpha < 0.02) {
		discard;
	}

	float h_l = height_fast(s_l);
	float h_r = height_fast(s_r);
	float h_u = height_fast(s_u);
	float h_d = height_fast(s_d);

	vec2 step_world = (chunk_world_size / max(uv_remap.xy, vec2(0.01))) * n_step * 2.0;
	vec3 macro_n = normalize(vec3(
		(h_l - h_r) / max(step_world.x, 0.01),
		1.0,
		(h_u - h_d) / max(step_world.y, 0.01)
	));

	// Adaptive PS1 world-space texel density: crisp 16 texels/m up close, stepping to 7 texels/m at mid-range
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float detail_fade = 1.0 - smoothstep(14.0, 52.0, cam_dist);
	float texel_density = mix(8.5, 3.6, smoothstep(4.5, 22.0, cam_dist));
	vec2 psx_xz = (floor(v_world_pos.xz * texel_density) + 0.5) / texel_density;

	// Procedural wind-sculpted sastrugi ripples & fine snow grain normals on adaptive PS1 texel grid
	float eps = 0.14;
	float drift_c = snow_drift_height(psx_xz);
	float drift_x = snow_drift_height(psx_xz + vec2(eps, 0.0));
	float drift_z = snow_drift_height(psx_xz + vec2(0.0, eps));
	vec2 drift_grad = vec2(drift_c - drift_x, drift_c - drift_z) / eps;

	float grain_c = vnoise(psx_xz * 6.5);
	float grain_x = vnoise((psx_xz + vec2(0.05, 0.0)) * 6.5);
	float grain_z = vnoise((psx_xz + vec2(0.0, 0.05)) * 6.5);
	vec2 grain_grad = vec2(grain_c - grain_x, grain_c - grain_z) * 1.6;

	float crust_mask = smoothstep(0.16, 0.58, s_smooth.g);

	// Crystalline Voronoi facets & fracture seams snapped to adaptive PS1 texel grid
	vec2 vor = crust_voronoi(psx_xz * 1.45);
	float crack_line = 1.0 - smoothstep(0.02, 0.10, vor.y);
	float facet_shade = clamp(vor.x * 1.15, 0.0, 1.0);

	vec3 micro_n = vec3(
		drift_grad.x * (0.28 + 0.14 * detail_fade) + grain_grad.x * (0.11 * detail_fade),
		0.0,
		drift_grad.y * (0.28 + 0.14 * detail_fade) + grain_grad.y * (0.11 * detail_fade)
	);
	// Sharper crystalline perturbation on crust
	micro_n += vec3((grain_c - 0.5) * 0.22, 0.0, (vor.x - 0.5) * 0.22) * crust_mask * detail_fade;

	vec3 world_n = normalize(macro_n + micro_n * smoothstep(0.04, 0.16, h_c));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float slope_shade = clamp(1.0 - macro_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.02, 0.34, h_c);

	// Balanced non-clipping snow albedo: visible wind waves, cool glacial troughs, creamy sunlit crests
	vec3 trough_col = mix(vec3(0.56, 0.69, 0.86), vec3(0.32, 0.45, 0.66), dusk_factor);
	vec3 ridge_col = mix(vec3(0.84, 0.88, 0.94), vec3(0.64, 0.76, 0.90), dusk_factor);
	float drift_tone = clamp(drift_c * 0.82 + grain_c * 0.18, 0.0, 1.0);
	vec3 base_snow = mix(trough_col, ridge_col, smoothstep(0.20, 0.82, drift_tone));

	// Depth AO & carved-wall blue subsurface scattering
	vec3 sss_blue = mix(vec3(0.38, 0.64, 0.90), vec3(0.18, 0.44, 0.68), dusk_factor);
	base_snow = mix(shadow_color.rgb * 0.88, base_snow, clamp(depth_ao * 0.78 + 0.22, 0.0, 1.0));
	base_snow = mix(base_snow, sss_blue, clamp(slope_shade * 0.78, 0.0, 0.58));
	// Soft powdery berm highlights along pushed snow edges
	base_snow = mix(base_snow, vec3(0.90, 0.93, 0.98), clamp(s_smooth.b * 0.55, 0.0, 0.50));
	// Crisp contact darkening right at the cleared ground boundary
	base_snow *= mix(0.76, 1.0, smoothstep(0.0, 0.75, edge_alpha));

	// Soft powdery Fresnel rim sheen at grazing angles
	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(world_n, view_dir_w), 0.0, 1.0), 3.0);
	base_snow += vec3(0.07, 0.09, 0.12) * fresnel * (1.0 - dusk_factor * 0.5);

	// Crystalline icy crust shading: glacial blue interior + bright frost fracture seams
	vec3 crust_deep = mix(vec3(0.34, 0.58, 0.78), vec3(0.18, 0.36, 0.56), dusk_factor);
	vec3 crust_bright = mix(vec3(0.68, 0.86, 0.96), vec3(0.45, 0.68, 0.84), dusk_factor);
	vec3 icy_col = mix(crust_deep, crust_bright, facet_shade * 0.72 + slope_shade * 0.55);
	icy_col = mix(icy_col, vec3(0.86, 0.94, 1.0), crack_line * (0.65 * detail_fade + 0.20));

	vec3 col = mix(base_snow, icy_col, crust_mask);
	vec3 emission_col = vec3(0.0);

	// Ice-crystal micro-sparkle (glints softly as camera moves, Genshin Dragonspine feel)
	float sparkle_fade = (1.0 - smoothstep(6.0, 26.0, cam_dist)) * (1.0 - dusk_factor * 0.65);
	if (sparkle_fade > 0.01) {
		vec2 sp_grid = v_world_pos.xz * 11.0;
		vec2 sp_cell = floor(sp_grid);
		vec2 sp_rnd = hash22(sp_cell);
		vec2 sp_local = fract(sp_grid) - (0.25 + sp_rnd * 0.5);
		float sp_dot = smoothstep(0.16, 0.01, length(sp_local));
		vec3 sp_n = normalize(vec3((sp_rnd.x - 0.5) * 1.4, 1.0, (sp_rnd.y - 0.5) * 1.4));
		float glint = pow(max(dot(sp_n, normalize(view_dir_w + vec3(0.35, 0.82, 0.45))), 0.0), 48.0);
		float sp_mask = step(0.80, hash21(sp_cell + 17.3));
		float sparkle = glint * sp_mask * sp_dot * sparkle_fade;
		emission_col += vec3(0.95, 0.98, 1.0) * (sparkle * mix(0.85, 1.35, crust_mask));
	}

	// Subtle icy subsurface glow on freshly carved vertical snow walls
	float fresh_wall = smoothstep(0.18, 0.55, slope_shade) * smoothstep(0.04, 0.22, h_c);
	emission_col += sss_blue * (fresh_wall * (0.04 + dusk_factor * 0.08));

	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = psx_quantize_dither(col, FRAGCOORD.xy);
	ALPHA = edge_alpha;
	ROUGHNESS = mix(0.78 - drift_tone * 0.08, 0.18 + crack_line * 0.25, crust_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.32, 0.88, crust_mask);
	EMISSION = psx_quantize_dither(emission_col, FRAGCOORD.xy);
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 lit = ALBEDO * LIGHT_COLOR * (ndl * ATTENUATION / PI);
	DIFFUSE_LIGHT += psx_quantize_dither(lit * 1.85, FRAGCOORD.xy) / 1.85;
}
