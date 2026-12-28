shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 tint_color : source_color = vec4(0.95, 0.98, 1.0, 0.92);
uniform float softness = 0.36;
uniform float use_additive_glow = 0.0;

void vertex() {
	vec3 scale_vec = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * scale_vec.x, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * scale_vec.y, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * scale_vec.z, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float d = length(p);
	if (d >= 1.0) {
		discard;
	}
	// Soft stylized anime powder puff + subtle 4-point star sparkle when glowing
	float falloff = smoothstep(1.0, 1.0 - softness, d);
	float star = clamp(1.0 - (abs(p.x) * 3.2 + abs(p.y) * 0.9), 0.0, 1.0) + clamp(1.0 - (abs(p.y) * 3.2 + abs(p.x) * 0.9), 0.0, 1.0);
	float core = max(exp(-d * d * 4.5), star * 0.65);
	float a = mix(falloff, clamp(core, 0.0, 1.0), use_additive_glow);
	vec3 col = tint_color.rgb * COLOR.rgb;
	ALBEDO = col * (1.0 + use_additive_glow * core * 1.45);
	ALPHA = a * tint_color.a * COLOR.a;
}
