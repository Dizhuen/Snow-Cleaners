shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back;

uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.34, 1.0);
uniform float intensity = 0.24;

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	float falloff = clamp(1.0 - r2, 0.0, 1.0);
	falloff = falloff * falloff;
	ALBEDO = glow_color.rgb * (falloff * intensity);
	ALPHA = falloff;
}
