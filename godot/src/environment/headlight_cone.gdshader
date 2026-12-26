shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

global uniform float tod_night_factor;
uniform vec3 cone_color : source_color = vec3(1.0, 0.94, 0.78);
uniform float intensity : hint_range(0.0, 2.0) = 0.42;

void fragment() {
	float night = smoothstep(0.10, 0.75, tod_night_factor);
	float fade = clamp(1.0 - UV.y, 0.0, 1.0);
	float edge = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x);
	float alpha = fade * fade * edge * intensity * night;
	ALBEDO = cone_color * alpha;
	ALPHA = alpha;
}
