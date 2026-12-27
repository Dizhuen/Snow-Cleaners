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

uniform vec4 loose_color : source_color = vec4(0.965, 0.980, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.54, 0.70, 0.91, 1.0);
uniform vec4 crust_color : source_color = vec4(0.46, 0.80, 0.90, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_tex_uv;
varying vec3 v_world_pos;

float height_fast(vec4 s) {
	return s.r * (1.5 * max_snow_height) + s.g * (max_snow_height * 1.15) + s.b * berm_height;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float terrain_height_world(float wx, float wz) {
	float by = -wz;
	float h = 0.0;
	if (by > 54.0 && wx < 24.0) {
		float ty = clamp((by - 54.0) / 52.0, 0.0, 1.0);
		float tx = clamp((24.0 - wx) / 48.0, 0.0, 1.0);
		h += 7.5 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx));
	}
	if (by > 58.0 && wx > 14.0) {
		float ty2 = clamp((by - 58.0) / 54.0, 0.0, 1.0);
		float tx2 = clamp((wx - 14.0) / 40.0, 0.0, 1.0);
		h += 6.0 * (ty2 * ty2 * (3.0 - 2.0 * ty2)) * (tx2 * tx2 * (3.0 - 2.0 * tx2));
	}
	if (wx > 48.0 && by > -58.0 && by < 62.0) {
		float tx3 = clamp((wx - 48.0) / 46.0, 0.0, 1.0);
		h += 3.2 * (tx3 * tx3 * (3.0 - 2.0 * tx3));
	}
	float dpx = (wx + 38.0) / 13.0;
	float dpy = (by - 6.0) / 17.0;
	float dp = sqrt(dpx * dpx + dpy * dpy);
	if (dp < 1.0) {
		h -= 0.35 * (1.0 - dp * dp);
	} else if (wx > -70.0 && wx < -14.0 && by > -42.0 && by < 52.0) {
		h += 0.32 * max(0.0, sin(wx * 0.09) * cos(by * 0.08));
	}
	if (wx < -68.0 && by > -48.0 && by < 58.0) {
		float tx4 = clamp((-68.0 - wx) / 36.0, 0.0, 1.0);
		h += 2.0 * tx4 + 0.55 * sin(wx * 0.07) * cos(by * 0.09) * tx4;
	}
	return h;
}

void vertex() {
	vec2 tex_uv = UV * uv_remap.xy + uv_remap.zw;
	v_tex_uv = tex_uv;

	// Fast single bilinear fetch in vertex shader (low-bandwidth mobile GPU path)
	float base_h = height_fast(texture(snow_map, tex_uv));

	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float terr_y = use_terrain_height > 0.5 ? terrain_height_world(wp.x, wp.z) : 0.0;
	float undulation = sin(wp.x * 1.35 + wp.z * 0.85) * 0.018;
	float disp_y = terr_y + max(base_h + undulation * smoothstep(0.02, 0.20, base_h), 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	// Lean 5-tap cross kernel: 45% less GPU texture bandwidth than 9-tap while keeping smooth anti-aliased edges
	vec2 n_step = texel_size * 1.15;
	vec4 s_c = texture(snow_map, v_tex_uv);
	vec4 s_l = texture(snow_map, v_tex_uv - vec2(n_step.x, 0.0));
	vec4 s_r = texture(snow_map, v_tex_uv + vec2(n_step.x, 0.0));
	vec4 s_u = texture(snow_map, v_tex_uv - vec2(0.0, n_step.y));
	vec4 s_d = texture(snow_map, v_tex_uv + vec2(0.0, n_step.y));

	vec4 s_smooth = (s_c * 4.0 + s_l + s_r + s_u + s_d) * 0.125;
	float h_c = height_fast(s_smooth);

	float fw = max(fwidth(h_c) * 1.4, 0.014);
	float edge_alpha = smoothstep(0.020 - fw, 0.080 + fw, h_c);
	if (edge_alpha < 0.02) {
		discard;
	}

	float h_l = height_fast(s_l);
	float h_r = height_fast(s_r);
	float h_u = height_fast(s_u);
	float h_d = height_fast(s_d);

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

	// Subsurface scattering tint on carved snow slopes & crisp warm-sun highlights on crests
	float light_mix = clamp(depth_ao * 0.72 + 0.24 - slope_shade * 0.58, 0.0, 1.0);
	vec3 sss_blue = mix(vec3(0.46, 0.74, 0.96), vec3(0.22, 0.58, 0.76), dusk_factor);
	vec3 crest_warm = mix(vec3(1.0, 0.985, 0.955), vec3(0.76, 0.92, 1.0), dusk_factor);
	vec3 base_snow = mix(shadow_color.rgb, loose_color.rgb * crest_warm, light_mix);
	base_snow = mix(base_snow, sss_blue, clamp(slope_shade * 0.62, 0.0, 0.45));
	base_snow = mix(base_snow, vec3(0.97, 0.99, 1.0), clamp(s_smooth.b * 0.44, 0.0, 0.44));
	base_snow *= mix(0.86, 1.0, smoothstep(0.0, 0.65, edge_alpha));

	vec3 icy_col = mix(crust_color.rgb, vec3(0.78, 0.95, 1.0), clamp(slope_shade * 1.65, 0.0, 0.82));
	vec3 col = mix(base_snow, icy_col, crust_mask);
	vec3 emission_col = vec3(0.0);

	// View-dependent Diamond Snow Sparkle (Journey / Genshin Dragonspine micro-glints, zero textures!)
	vec2 sparkle_grid = floor(v_world_pos.xz * 7.5);
	float rnd = hash21(sparkle_grid);
	float rnd2 = hash21(sparkle_grid + vec2(17.3, 31.7));
	vec3 glint_dir = normalize(vec3(rnd - 0.5, 0.65 + rnd2 * 0.5, fract(rnd * 13.7) - 0.5));
	float shimmer = pow(max(dot(VIEW, glint_dir), 0.0), 22.0);
	float twinkle = 0.55 + 0.45 * sin(TIME * (2.6 + rnd * 3.5) + rnd2 * 6.2831);
	float sparkle_mask = step(0.885, rnd) * shimmer * twinkle * smoothstep(0.06, 0.22, h_c);
	vec3 sparkle_col = mix(vec3(1.0, 0.97, 0.88), vec3(0.55, 0.98, 0.92), dusk_factor);
	emission_col += sparkle_col * (sparkle_mask * (1.35 + crust_mask * 0.95));

	// Subtle icy edge subsurface glow where shovel just carved a fresh wall
	float fresh_wall = smoothstep(0.18, 0.55, slope_shade) * smoothstep(0.04, 0.20, h_c);
	emission_col += sss_blue * (fresh_wall * (0.06 + dusk_factor * 0.10));

	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ALPHA = edge_alpha;
	ROUGHNESS = mix(0.86, 0.14, crust_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.24, 0.84, crust_mask);
	EMISSION = emission_col;
}
