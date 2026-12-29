shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D macro_snow_map : filter_linear, repeat_disable;
uniform vec2 world_origin = vec2(-112.0, -126.0);
uniform vec2 world_size = vec2(224.0, 224.0);
uniform vec2 window_center_xz = vec2(0.0, 0.0);
uniform float window_fade_inner = 24.0;
uniform float max_snow_height = 0.50;
uniform float dusk_factor = 0.0;

uniform vec4 loose_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv_macro = (wp.xz - world_origin) / max(world_size, vec2(1.0));
	float inside = step(0.0, uv_macro.x) * step(uv_macro.x, 1.0) * step(0.0, uv_macro.y) * step(uv_macro.y, 1.0);
	vec4 m = texture(macro_snow_map, clamp(uv_macro, vec2(0.002), vec2(0.998)));
	float cov = mix(0.85, clamp(m.r * 1.45 + m.g * 1.12, 0.0, 1.2), inside);
	float drift_wave = (sin(wp.x * 0.38 + wp.z * 0.24) * 0.55 + cos(wp.x * 0.18 - wp.z * 0.46) * 0.45) * 0.036;
	// Sit 2cm below the active rolling window in the overlap ring so active snow cleanly overrides it
	float disp_y = max((max_snow_height * 0.92) * min(cov, 1.0) + drift_wave * min(cov, 1.0) - 0.02, 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	// Zero overdraw under the opaque interior of the active rolling snow window
	float dist_win = length(v_world_pos.xz - window_center_xz);
	float inner_cut = max(window_fade_inner - 3.5, 4.0);
	if (dist_win < inner_cut) {
		discard;
	}

	vec2 uv_macro = (v_world_pos.xz - world_origin) / max(world_size, vec2(1.0));
	float inside = step(0.0, uv_macro.x) * step(uv_macro.x, 1.0) * step(0.0, uv_macro.y) * step(uv_macro.y, 1.0);
	vec4 m = texture(macro_snow_map, clamp(uv_macro, vec2(0.002), vec2(0.998)));
	float loose_cov = mix(0.85, m.r * 1.45, inside);
	float crust_cov = mix(0.0, m.g, inside);
	float total_cov = clamp(loose_cov + crust_cov, 0.0, 1.0);

	float alpha_cov = smoothstep(0.06, 0.30, total_cov);
	float rim_blend = smoothstep(inner_cut, window_fade_inner + 1.0, dist_win);
	float final_alpha = alpha_cov * rim_blend;
	if (final_alpha < 0.02) {
		discard;
	}

	vec2 wp = v_world_pos.xz;
	float eps = 0.24;
	float drift_c = snow_drift_height(wp);
	float drift_x = snow_drift_height(wp + vec2(eps, 0.0));
	float drift_z = snow_drift_height(wp + vec2(0.0, eps));
	vec2 drift_grad = vec2(drift_c - drift_x, drift_c - drift_z) / eps;

	vec3 world_n = normalize(vec3(drift_grad.x * 0.24, 1.0, drift_grad.y * 0.24));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Exact palette parity with snow_blanket.gdshader for a completely invisible transition
	vec3 trough_col = mix(vec3(0.62, 0.75, 0.91), vec3(0.28, 0.40, 0.62), dusk_factor);
	vec3 ridge_col = mix(loose_color.rgb * 0.94, vec3(0.60, 0.72, 0.88), dusk_factor);
	vec3 base_snow = mix(trough_col, ridge_col, smoothstep(0.18, 0.84, drift_c));

	vec3 crust_deep = mix(vec3(0.36, 0.62, 0.84), vec3(0.18, 0.38, 0.60), dusk_factor);
	vec3 crust_bright = mix(vec3(0.74, 0.90, 0.98), vec3(0.46, 0.70, 0.88), dusk_factor);
	vec3 icy_col = mix(crust_deep, crust_bright, 0.45 + drift_c * 0.35);

	float crust_mask = smoothstep(0.18, 0.60, crust_cov);
	vec3 col = mix(base_snow, icy_col, crust_mask);

	ALBEDO = col;
	ALPHA = final_alpha;
	ROUGHNESS = mix(0.74, 0.22, crust_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.32, 0.80, crust_mask);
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
