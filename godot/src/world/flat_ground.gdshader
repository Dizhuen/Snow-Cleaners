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
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float gdens = mix(14.0, 5.0, smoothstep(4.5, 24.0, cam_dist));
	vec2 wp = (floor(v_world_pos.xz * gdens) + 0.5) / gdens;
	float n1 = vnoise(wp * 0.45);
	float n2 = vnoise(wp * 1.9);
	float n3 = vnoise(wp * 6.5);
	float frost = smoothstep(0.56, 0.84, n1 * 0.62 + n2 * 0.38);

	// Subtle stylized cobblestone / winter slate pavement with frost veins
	vec3 stone_dark = mix(vec3(0.22, 0.26, 0.33), vec3(0.12, 0.16, 0.24), dusk_factor);
	vec3 stone_light = mix(vec3(0.32, 0.38, 0.46), vec3(0.19, 0.24, 0.34), dusk_factor);
	vec3 frost_col = mix(vec3(0.64, 0.74, 0.86), vec3(0.38, 0.50, 0.68), dusk_factor);

	vec3 col = mix(stone_dark, stone_light, n2 * 0.65 + n3 * 0.35);
	col = mix(col, frost_col, frost * 0.38);

	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.48, frost);
	METALLIC = 0.0;
	SPECULAR = mix(0.18, 0.42, frost);
	EMISSION = col * mix(vec3(0.06, 0.08, 0.12), vec3(0.10, 0.13, 0.20), dusk_factor);
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float wrap = clamp((ndl + 0.25) / 1.25, 0.0, 1.0);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * (wrap * ATTENUATION / PI);
}
