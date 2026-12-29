shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform sampler2D macro_snow_map : filter_linear, repeat_disable;
uniform sampler2D detail_tex : filter_nearest, repeat_enable;
uniform highp vec2 world_origin = vec2(-112.0, -126.0);
uniform highp vec2 world_size = vec2(224.0, 224.0);
uniform highp vec2 window_center_xz = vec2(0.0, 0.0);
uniform float window_fade_inner = 24.0;
uniform float max_snow_height = 0.50;
uniform float dusk_factor = 0.0;

uniform vec4 loose_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);

varying highp vec3 v_world_pos;

void vertex() {
	highp vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	highp vec2 uv_macro = (wp.xz - world_origin) / max(world_size, vec2(1.0));
	float inside = step(0.0, uv_macro.x) * step(uv_macro.x, 1.0) * step(0.0, uv_macro.y) * step(uv_macro.y, 1.0);
	vec4 m = texture(macro_snow_map, clamp(uv_macro, vec2(0.002), vec2(0.998)));
	float cov = mix(0.85, clamp(m.r * 1.45 + m.g * 1.12, 0.0, 1.2), inside);
	float drift_h = textureLod(detail_tex, wp.xz * 0.045, 0.0).r;
	float disp_y = max((max_snow_height * 0.92) * min(cov, 1.0) + (drift_h - 0.5) * 0.075 * min(cov, 1.0) - 0.015, 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	highp vec2 uv_macro = (v_world_pos.xz - world_origin) / max(world_size, vec2(1.0));
	float inside = step(0.0, uv_macro.x) * step(uv_macro.x, 1.0) * step(0.0, uv_macro.y) * step(uv_macro.y, 1.0);
	vec4 m = texture(macro_snow_map, clamp(uv_macro, vec2(0.002), vec2(0.998)));
	float loose_cov = mix(0.85, m.r * 1.45, inside);
	float crust_cov = mix(0.0, m.g, inside);
	float snow_alpha = smoothstep(0.06, 0.30, clamp(loose_cov + crust_cov, 0.0, 1.0));

	// Exact parity with snow_blanket.gdshader adaptive PS1 world-space pixelation
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float texel_density = mix(8.5, 3.2, smoothstep(4.5, 26.0, cam_dist));
	highp vec2 wp = (floor(v_world_pos.xz * texel_density) + 0.5) / texel_density;

	vec4 det1 = texture(detail_tex, wp * 0.058);
	highp vec2 rot_wp = vec2(wp.x * 0.80 - wp.y * 0.60, wp.x * 0.60 + wp.y * 0.80);
	vec4 det2 = texture(detail_tex, rot_wp * 0.125 + vec2(0.37, 0.61));
	float drift_tone = det1.r * 0.68 + det2.r * 0.32;

	vec3 stone_dark = mix(vec3(0.18, 0.23, 0.31), vec3(0.10, 0.14, 0.22), dusk_factor);
	vec3 stone_light = mix(vec3(0.28, 0.35, 0.45), vec3(0.17, 0.22, 0.33), dusk_factor);
	vec3 ground_col = mix(stone_dark, stone_light, det2.r);

	vec3 trough_col = mix(vec3(0.60, 0.74, 0.90), vec3(0.26, 0.38, 0.60), dusk_factor);
	vec3 ridge_col = mix(loose_color.rgb * 0.95, vec3(0.58, 0.71, 0.88), dusk_factor);
	vec3 base_snow = mix(trough_col, ridge_col, smoothstep(0.22, 0.80, drift_tone));

	vec3 crust_deep = mix(vec3(0.35, 0.62, 0.85), vec3(0.18, 0.38, 0.60), dusk_factor);
	vec3 crust_bright = mix(vec3(0.75, 0.91, 0.99), vec3(0.46, 0.70, 0.88), dusk_factor);
	vec3 icy_col = mix(crust_deep, crust_bright, 0.45 + drift_tone * 0.35);

	float crust_mask = smoothstep(0.18, 0.60, crust_cov);
	vec3 snow_col = mix(base_snow, icy_col, crust_mask);
	vec3 col = mix(ground_col, snow_col, snow_alpha);

	vec3 world_n = normalize(vec3((det1.r - det2.r) * 0.28 * snow_alpha, 1.0, (det2.g - det1.r) * 0.22 * snow_alpha));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	ALBEDO = col;
	ROUGHNESS = mix(0.84, mix(0.74, 0.24, crust_mask), snow_alpha);
	METALLIC = 0.0;
	SPECULAR = mix(0.18, mix(0.30, 0.78, crust_mask), snow_alpha);
	EMISSION = col * mix(vec3(0.08, 0.10, 0.14), vec3(0.14, 0.18, 0.28), dusk_factor);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.28) / 1.28, 0.0, 1.0);
	float att = mix(0.35, 1.0, ATTENUATION);
	vec3 shadow_col = mix(vec3(0.62, 0.74, 0.92), vec3(0.34, 0.46, 0.68), dusk_factor);
	vec3 light_tint = mix(shadow_col * 0.36, LIGHT_COLOR, wrap * att);
	DIFFUSE_LIGHT += ALBEDO * light_tint * (0.86 / PI);
}
