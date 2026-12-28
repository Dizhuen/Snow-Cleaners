shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, ambient_light_disabled;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.0151515, 0.0151515);
uniform vec2 chunk_world_size = vec2(8.0, 8.0);
uniform vec4 uv_remap = vec4(1.0, 1.0, 0.0, 0.0);
uniform float max_snow_height = 0.44;
uniform float berm_height = 0.30;
uniform float highlight_active = 0.0;
uniform float use_terrain_height = 0.0;
uniform float dusk_factor = 0.0;

uniform vec4 loose_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.56, 0.72, 0.94, 1.0);
uniform vec4 crust_color : source_color = vec4(0.42, 0.80, 0.98, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_tex_uv;
varying vec3 v_world_pos;
varying float v_crust_mask;
varying float v_crack_line;
varying float v_drift_tone;
varying float v_slope_shade;
varying float v_detail_fade;

float height_fast(vec4 s) {
	return s.r * (1.5 * max_snow_height) + s.g * (max_snow_height * 1.15) + s.b * berm_height;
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
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

// Broad painterly wind-swept Dragonspine snow waves
float painterly_drift(vec2 wp) {
	vec2 w1 = vec2(wp.x * 0.20 + wp.y * 0.11, -wp.x * 0.08 + wp.y * 0.34);
	float d1 = vnoise(w1) * 0.72;
	vec2 w2 = vec2(wp.x * 0.58 - wp.y * 0.24, wp.x * 0.32 + wp.y * 0.78);
	float d2 = vnoise(w2) * 0.28;
	return d1 + d2;
}

vec2 cryo_voronoi(vec2 p) {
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
	vec2 tex_uv = UV * uv_remap.xy + uv_remap.zw;
	v_tex_uv = tex_uv;
	float base_h = height_fast(texture(snow_map, tex_uv));
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = (sin(wp.x * 0.36 + wp.z * 0.22) * 0.6 + cos(wp.x * 0.17 - wp.z * 0.44) * 0.4) * 0.045;
	float disp_y = max(base_h + wave * smoothstep(0.04, 0.26, base_h), 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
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

	float fw = max(fwidth(h_c) * 1.25, 0.011);
	float edge_alpha = smoothstep(0.018 - fw, 0.070 + fw, h_c);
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

	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float detail_fade = 1.0 - smoothstep(14.0, 52.0, cam_dist);
	v_detail_fade = detail_fade;

	float eps = 0.16;
	float drift_c = painterly_drift(v_world_pos.xz);
	float drift_x = painterly_drift(v_world_pos.xz + vec2(eps, 0.0));
	float drift_z = painterly_drift(v_world_pos.xz + vec2(0.0, eps));
	vec2 drift_grad = vec2(drift_c - drift_x, drift_c - drift_z) / eps;

	float crust_mask = smoothstep(0.16, 0.56, s_smooth.g);
	v_crust_mask = crust_mask;
	v_drift_tone = drift_c;

	// Genshin Cryo-crystal Voronoi facets & luminous frost veins on crust
	vec2 vor = cryo_voronoi(v_world_pos.xz * 1.35);
	float crack_line = 1.0 - smoothstep(0.02, 0.085, vor.y);
	v_crack_line = crack_line;

	vec3 micro_n = vec3(drift_grad.x * 0.34, 0.0, drift_grad.y * 0.34);
	micro_n += vec3((vor.x - 0.5) * 0.28, 0.0, (vor.y - 0.3) * 0.28) * crust_mask * detail_fade;

	vec3 world_n = normalize(macro_n + micro_n * smoothstep(0.04, 0.16, h_c));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float slope_shade = clamp(1.0 - macro_n.y, 0.0, 1.0);
	v_slope_shade = slope_shade;
	float depth_ao = smoothstep(0.02, 0.32, h_c);

	// Genshin Dragonspine luminous albedo (fed into custom cel light() below)
	vec3 snow_lit_base = mix(vec3(0.92, 0.95, 1.0), vec3(0.76, 0.85, 0.98), dusk_factor);
	vec3 snow_wave_tint = mix(vec3(0.78, 0.87, 0.98), vec3(0.56, 0.69, 0.88), dusk_factor);
	vec3 base_snow = mix(snow_wave_tint, snow_lit_base, smoothstep(0.24, 0.78, drift_c));
	base_snow = mix(base_snow, vec3(0.97, 0.98, 1.0), clamp(s_smooth.b * 0.50, 0.0, 0.45));
	base_snow *= mix(0.84, 1.0, smoothstep(0.0, 0.72, edge_alpha));

	// Stylized Cryo-crystal crust albedo
	vec3 cryo_deep = mix(vec3(0.36, 0.72, 0.94), vec3(0.20, 0.46, 0.72), dusk_factor);
	vec3 cryo_mid = mix(vec3(0.62, 0.88, 1.0), vec3(0.40, 0.68, 0.88), dusk_factor);
	vec3 icy_col = mix(cryo_deep, cryo_mid, clamp(vor.x * 0.85 + slope_shade * 0.5, 0.0, 1.0));
	icy_col = mix(icy_col, vec3(0.92, 0.98, 1.0), crack_line * (0.72 * detail_fade + 0.22));

	vec3 col = mix(base_snow, icy_col, crust_mask);

	// Clean periwinkle/lavender-blue Genshin shadow ambient base (zero muddy gray!)
	vec3 genshin_shadow_tint = mix(vec3(0.54, 0.68, 0.92), vec3(0.22, 0.34, 0.58), dusk_factor);
	vec3 carved_sss = mix(vec3(0.36, 0.74, 0.98), vec3(0.18, 0.48, 0.76), dusk_factor);
	vec3 emission_col = col * genshin_shadow_tint * mix(0.54, 0.66, depth_ao);
	emission_col = mix(emission_col, carved_sss * 0.75, clamp(slope_shade * 0.55, 0.0, 0.42));

	// Anime grazing Fresnel rim sheen
	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(world_n, view_dir_w), 0.0, 1.0), 3.2);
	emission_col += mix(vec3(0.14, 0.22, 0.34), vec3(0.08, 0.16, 0.28), dusk_factor) * fresnel;

	// Delicate Genshin anime snow-crystal glints
	float sparkle_fade = (1.0 - smoothstep(5.0, 24.0, cam_dist)) * (1.0 - dusk_factor * 0.65);
	if (sparkle_fade > 0.01) {
		vec2 sp_grid = v_world_pos.xz * 11.0;
		vec2 sp_cell = floor(sp_grid);
		vec2 sp_rnd = hash22(sp_cell);
		vec2 sp_local = fract(sp_grid) - (0.25 + sp_rnd * 0.5);
		float sp_dot = smoothstep(0.16, 0.01, length(sp_local));
		vec3 sp_n = normalize(vec3((sp_rnd.x - 0.5) * 1.4, 1.0, (sp_rnd.y - 0.5) * 1.4));
		float glint = pow(max(dot(sp_n, normalize(view_dir_w + vec3(0.35, 0.85, 0.40))), 0.0), 42.0);
		float sp_mask = step(0.80, hash21(sp_cell + 19.7));
		emission_col += vec3(1.0, 0.99, 0.96) * (glint * sp_mask * sp_dot * sparkle_fade * mix(0.9, 1.5, crust_mask));
	}

	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.40 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ALPHA = edge_alpha;
	ROUGHNESS = mix(0.82, 0.18, crust_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.20, 0.85, crust_mask);
	EMISSION = emission_col;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = mix(0.18, 1.0, ATTENUATION);
	// Genshin two-step painterly cel ramp: crisp sunlit crests + luminous blue-shaded troughs
	float cel_soft = smoothstep(-0.10, 0.28, ndl * att);
	float cel_crisp = smoothstep(0.18, 0.34, ndl * att);
	float lit_band = mix(cel_soft, cel_crisp, 0.38);
	vec3 lcol = min(LIGHT_COLOR, vec3(1.12));
	DIFFUSE_LIGHT += ALBEDO * lcol * lit_band * 0.46;

	// Crisp anime specular band on icy Cryo crust
	if (v_crust_mask > 0.1) {
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, half_v), 0.0);
		float spec_band = smoothstep(0.91, 0.96, ndh) * (1.0 - v_crack_line * 0.6);
		SPECULAR_LIGHT += lcol * spec_band * v_crust_mask * 0.55 * att;
	}
}
