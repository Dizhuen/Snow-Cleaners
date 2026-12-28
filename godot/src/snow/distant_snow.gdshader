shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, ambient_light_disabled;

uniform sampler2D macro_snow_map : filter_linear, repeat_disable;
uniform vec2 world_origin = vec2(-112.0, -112.0);
uniform vec2 world_size = vec2(224.0, 224.0);
uniform vec3 focus_world_pos = vec3(0.0, 0.0, 0.0);
uniform float active_radius = 48.0;
uniform float max_snow_height = 0.44;
uniform float dusk_factor = 0.0;

varying vec3 v_world_pos;
varying float v_crust_mask;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

float painterly_drift(vec2 wp) {
	vec2 w1 = vec2(wp.x * 0.20 + wp.y * 0.11, -wp.x * 0.08 + wp.y * 0.34);
	float d1 = vnoise(w1) * 0.72;
	vec2 w2 = vec2(wp.x * 0.58 - wp.y * 0.24, wp.x * 0.32 + wp.y * 0.78);
	float d2 = vnoise(w2) * 0.28;
	return d1 + d2;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv_macro = (wp.xz - world_origin) / max(world_size, vec2(1.0));
	float inside = step(0.0, uv_macro.x) * step(uv_macro.x, 1.0) * step(0.0, uv_macro.y) * step(uv_macro.y, 1.0);
	vec4 m = texture(macro_snow_map, clamp(uv_macro, vec2(0.002), vec2(0.998)));
	float cov = mix(1.0, clamp(m.r + m.g, 0.0, 1.0), inside);
	float wave = (sin(wp.x * 0.36 + wp.z * 0.22) * 0.6 + cos(wp.x * 0.17 - wp.z * 0.44) * 0.4) * 0.045;
	float disp_y = max((max_snow_height * 0.94) * cov + wave * cov, 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	float dist_to_focus = length(v_world_pos.xz - focus_world_pos.xz);
	float inner_cut = max(active_radius - 11.0, 4.0);
	if (dist_to_focus < inner_cut) {
		discard;
	}

	vec2 uv_macro = (v_world_pos.xz - world_origin) / max(world_size, vec2(1.0));
	float inside = step(0.0, uv_macro.x) * step(uv_macro.x, 1.0) * step(0.0, uv_macro.y) * step(uv_macro.y, 1.0);
	vec4 m = texture(macro_snow_map, clamp(uv_macro, vec2(0.002), vec2(0.998)));
	float loose_cov = mix(1.0, m.r, inside);
	float crust_cov = mix(0.0, m.g, inside);
	float total_cov = clamp(loose_cov + crust_cov, 0.0, 1.0);

	float alpha_cov = smoothstep(0.08, 0.35, total_cov);
	float rim_blend = smoothstep(inner_cut, max(active_radius - 5.0, inner_cut + 1.0), dist_to_focus);
	float final_alpha = alpha_cov * rim_blend;
	if (final_alpha < 0.02) {
		discard;
	}

	float eps = 0.28;
	float drift_c = painterly_drift(v_world_pos.xz);
	float drift_x = painterly_drift(v_world_pos.xz + vec2(eps, 0.0));
	float drift_z = painterly_drift(v_world_pos.xz + vec2(0.0, eps));
	vec2 drift_grad = vec2(drift_c - drift_x, drift_c - drift_z) / eps;

	vec3 world_n = normalize(vec3(drift_grad.x * 0.30, 1.0, drift_grad.y * 0.30));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float crust_mask = smoothstep(0.20, 0.65, crust_cov);
	v_crust_mask = crust_mask;

	vec3 snow_lit_base = mix(vec3(0.92, 0.95, 1.0), vec3(0.76, 0.85, 0.98), dusk_factor);
	vec3 snow_wave_tint = mix(vec3(0.78, 0.87, 0.98), vec3(0.56, 0.69, 0.88), dusk_factor);
	vec3 base_snow = mix(snow_wave_tint, snow_lit_base, smoothstep(0.24, 0.78, drift_c));

	vec3 cryo_deep = mix(vec3(0.36, 0.72, 0.94), vec3(0.20, 0.46, 0.72), dusk_factor);
	vec3 cryo_mid = mix(vec3(0.62, 0.88, 1.0), vec3(0.40, 0.68, 0.88), dusk_factor);
	vec3 icy_col = mix(cryo_deep, cryo_mid, 0.45 + drift_c * 0.35);

	vec3 col = mix(base_snow, icy_col, crust_mask);
	vec3 genshin_shadow_tint = mix(vec3(0.54, 0.68, 0.92), vec3(0.22, 0.34, 0.58), dusk_factor);

	ALBEDO = col;
	ALPHA = final_alpha;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = col * genshin_shadow_tint * 0.64;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float cel_soft = smoothstep(-0.10, 0.28, ndl);
	float cel_crisp = smoothstep(0.18, 0.34, ndl);
	float lit_band = mix(cel_soft, cel_crisp, 0.38);
	vec3 lcol = min(LIGHT_COLOR, vec3(1.12));
	DIFFUSE_LIGHT += ALBEDO * lcol * lit_band * 0.46;
}
