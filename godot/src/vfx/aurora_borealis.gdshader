shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform float aurora_strength = 0.0;
uniform float speed = 0.22;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	float wave = sin(UV.x * 12.566 + TIME * 0.55) * 2.8 + cos(UV.x * 25.132 - TIME * 0.38) * 1.4;
	VERTEX.z += wave * (0.35 + UV.y * 0.65);
}

void fragment() {
	if (aurora_strength <= 0.005) {
		discard;
	}
	float t = TIME * speed;
	// Vertical curtains of northern lights
	float n1 = noise(vec2(UV.x * 14.0 + t * 0.8, UV.y * 2.4 - t * 0.25));
	float n2 = noise(vec2(UV.x * 28.0 - t * 1.15, UV.y * 4.0 + t * 0.15));
	float ribbon = 0.55 + 0.45 * sin(UV.x * 18.0 + t * 1.4 + n1 * 4.0);
	float rays = pow(clamp(n1 * 0.55 + n2 * 0.65, 0.0, 1.0), 1.45) * ribbon;

	float v_fade = smoothstep(0.0, 0.26, UV.y) * smoothstep(1.0, 0.18, UV.y);
	float h_fade = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);
	float mask = rays * v_fade * h_fade;

	vec3 emerald = vec3(0.14, 1.0, 0.64);
	vec3 cyan = vec3(0.18, 0.82, 1.0);
	vec3 violet = vec3(0.62, 0.28, 1.0);
	vec3 col = mix(emerald, cyan, smoothstep(0.15, 0.60, UV.y));
	col = mix(col, violet, smoothstep(0.55, 0.95, UV.y));

	ALBEDO = col * (3.1 * aurora_strength);
	ALPHA = clamp(mask * aurora_strength * 0.92, 0.0, 0.92);
}
