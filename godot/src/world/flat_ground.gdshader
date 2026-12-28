shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, ambient_light_disabled;

uniform float dusk_factor = 0.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.12);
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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Stylized painterly Dragonspine slate-indigo ground with crisp frost patches
	float n1 = vnoise(v_world_pos.xz * 0.55);
	float n2 = vnoise(v_world_pos.xz * 2.2);
	float band = smoothstep(0.32, 0.66, n1 * 0.65 + n2 * 0.35);
	float frost = smoothstep(0.66, 0.78, n1 * 0.55 + n2 * 0.45);

	vec3 slate_dark = mix(vec3(0.34, 0.42, 0.56), vec3(0.12, 0.16, 0.26), dusk_factor);
	vec3 slate_mid = mix(vec3(0.48, 0.56, 0.72), vec3(0.18, 0.24, 0.36), dusk_factor);
	vec3 frost_col = mix(vec3(0.66, 0.78, 0.94), vec3(0.38, 0.52, 0.72), dusk_factor);

	vec3 col = mix(slate_dark, slate_mid, band);
	col = mix(col, frost_col, frost * 0.45);

	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	vec3 sh = mix(vec3(0.56, 0.66, 0.88), vec3(0.26, 0.36, 0.56), dusk_factor);
	EMISSION = col * sh * 0.62;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float cel = smoothstep(-0.05, 0.25, ndl * mix(0.55, 1.0, ATTENUATION));
	DIFFUSE_LIGHT += ALBEDO * min(LIGHT_COLOR, vec3(1.08)) * cel * 0.44;
}
