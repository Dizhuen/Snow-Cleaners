shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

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
	float n1 = vnoise(v_world_pos.xz * 0.9);
	float n2 = vnoise(v_world_pos.xz * 3.8);
	float n3 = vnoise(v_world_pos.xz * 12.0);
	float frost = smoothstep(0.58, 0.86, n1 * 0.6 + n2 * 0.4);

	vec3 stone_dark = mix(vec3(0.20, 0.24, 0.30), vec3(0.11, 0.15, 0.21), dusk_factor);
	vec3 stone_light = mix(vec3(0.31, 0.36, 0.44), vec3(0.18, 0.23, 0.31), dusk_factor);
	vec3 frost_col = mix(vec3(0.62, 0.72, 0.84), vec3(0.38, 0.50, 0.66), dusk_factor);

	vec3 col = mix(stone_dark, stone_light, n2 * 0.65 + n3 * 0.35);
	col = mix(col, frost_col, frost * 0.42);

	ALBEDO = col;
	ROUGHNESS = mix(0.88, 0.52, frost);
	METALLIC = 0.0;
	SPECULAR = mix(0.18, 0.45, frost);
}
