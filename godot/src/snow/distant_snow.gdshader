shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D macro_snow_map : filter_linear, repeat_disable;
uniform vec2 world_origin = vec2(-112.0, -112.0);
uniform vec2 world_size = vec2(224.0, 224.0);
uniform vec3 focus_world_pos = vec3(0.0, 0.0, 0.0);
uniform float active_radius = 48.0;
uniform float max_snow_height = 0.44;
uniform float dusk_factor = 0.0;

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
	vec2 w1 = vec2(wp.x * 0.26 + wp.y * 0.14, -wp.x * 0.09 + wp.y * 0.42);
	float d1 = vnoise(w1) * 0.65;
	vec2 w2 = vec2(wp.x * 0.85 - wp.y * 0.35, wp.x * 0.45 + wp.y * 1.15);
	float d2 = vnoise(w2) * 0.35;
	return d1 + d2;
}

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
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv_macro = (wp.xz - world_origin) / max(world_size, vec2(1.0));
	float inside = step(0.0, uv_macro.x) * step(uv_macro.x, 1.0) * step(0.0, uv_macro.y) * step(uv_macro.y, 1.0);
	vec4 m = texture(macro_snow_map, clamp(uv_macro, vec2(0.002), vec2(0.998)));
	float cov = mix(1.0, clamp(m.r + m.g, 0.0, 1.0), inside);
	float drift_wave = (sin(wp.x * 0.42 + wp.z * 0.27) * 0.55 + cos(wp.x * 0.19 - wp.z * 0.51) * 0.45) * 0.042;
	// Sit ~3cm below active deformable chunks inside blend zone so chunks cleanly override it
	float disp_y = max((max_snow_height * 0.94) * cov + drift_wave * cov, 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	// Discard well inside active deformable chunk radius (zero overdraw under high-res chunks)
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
	vec2 dpxz = (floor(v_world_pos.xz * 2.2) + 0.5) / 2.2;
	float drift_c = snow_drift_height(dpxz);
	float drift_x = snow_drift_height(dpxz + vec2(eps, 0.0));
	float drift_z = snow_drift_height(dpxz + vec2(0.0, eps));
	vec2 drift_grad = vec2(drift_c - drift_x, drift_c - drift_z) / eps;

	vec3 world_n = normalize(vec3(drift_grad.x * 0.26, 1.0, drift_grad.y * 0.26));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Match exact snow_blanket.gdshader palette for an invisible seam
	vec3 trough_col = mix(vec3(0.56, 0.69, 0.86), vec3(0.32, 0.45, 0.66), dusk_factor);
	vec3 ridge_col = mix(vec3(0.84, 0.88, 0.94), vec3(0.64, 0.76, 0.90), dusk_factor);
	vec3 base_snow = mix(trough_col, ridge_col, smoothstep(0.20, 0.82, drift_c));

	vec3 crust_deep = mix(vec3(0.34, 0.58, 0.78), vec3(0.18, 0.36, 0.56), dusk_factor);
	vec3 crust_bright = mix(vec3(0.68, 0.86, 0.96), vec3(0.45, 0.68, 0.84), dusk_factor);
	vec3 icy_col = mix(crust_deep, crust_bright, 0.45 + drift_c * 0.35);

	float crust_mask = smoothstep(0.20, 0.65, crust_cov);
	vec3 col = mix(base_snow, icy_col, crust_mask);

	ALBEDO = psx_quantize_dither(col, FRAGCOORD.xy);
	ALPHA = final_alpha;
	ROUGHNESS = mix(0.78, 0.24, crust_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.30, 0.80, crust_mask);
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 lit = ALBEDO * LIGHT_COLOR * (ndl * ATTENUATION / PI);
	DIFFUSE_LIGHT += psx_quantize_dither(lit * 1.85, FRAGCOORD.xy) / 1.85;
}
