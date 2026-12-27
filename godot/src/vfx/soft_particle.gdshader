shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 tint_color : source_color = vec4(0.96, 0.98, 1.0, 0.90);
uniform float softness = 0.42;
uniform float use_additive_glow = 0.0;

void vertex() {
	// Camera-facing billboard preserving MultiMesh instance scale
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
	float d = length(UV - vec2(0.5)) * 2.0;
	if (d >= 1.0) {
		discard;
	}
	float falloff = smoothstep(1.0, 1.0 - softness, d);
	float core = exp(-d * d * 4.2);
	float a = mix(falloff, core, use_additive_glow);
	vec3 col = tint_color.rgb * COLOR.rgb;
	ALBEDO = col * (1.0 + use_additive_glow * core * 1.4);
	ALPHA = a * tint_color.a * COLOR.a;
}
