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

uniform float psx_color_levels = 10.0;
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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float gdens = mix(8.0, 3.2, smoothstep(4.5, 22.0, cam_dist));
	vec2 pxz = (floor(v_world_pos.xz * gdens) + 0.5) / gdens;
	float n1 = vnoise(pxz * 0.9);
	float n2 = vnoise(pxz * 3.8);
	float n3 = vnoise(pxz * 12.0);
	float frost = smoothstep(0.58, 0.86, n1 * 0.6 + n2 * 0.4);

	vec3 stone_dark = mix(vec3(0.20, 0.24, 0.30), vec3(0.11, 0.15, 0.21), dusk_factor);
	vec3 stone_light = mix(vec3(0.31, 0.36, 0.44), vec3(0.18, 0.23, 0.31), dusk_factor);
	vec3 frost_col = mix(vec3(0.62, 0.72, 0.84), vec3(0.38, 0.50, 0.66), dusk_factor);

	vec3 col = mix(stone_dark, stone_light, n2 * 0.65 + n3 * 0.35);
	col = mix(col, frost_col, frost * 0.42);

	ALBEDO = psx_quantize_dither(col, FRAGCOORD.xy);
	ROUGHNESS = mix(0.88, 0.52, frost);
	METALLIC = 0.0;
	SPECULAR = mix(0.18, 0.45, frost);
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 lit = ALBEDO * LIGHT_COLOR * (ndl * ATTENUATION / PI);
	DIFFUSE_LIGHT += psx_quantize_dither(lit * 1.9, FRAGCOORD.xy) / 1.9;
}
