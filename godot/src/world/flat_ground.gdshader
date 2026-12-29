shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform float dusk_factor = 0.0;

void fragment() {
	// Ultra-cheap opaque fallback plane (culled by Hardware Early-Z under ActiveSnowSheet & DistantSnowHorizon)
	vec3 col = mix(vec3(0.22, 0.27, 0.36), vec3(0.12, 0.16, 0.25), dusk_factor);
	ALBEDO = col;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	SPECULAR = 0.15;
	EMISSION = col * mix(vec3(0.06, 0.08, 0.12), vec3(0.10, 0.13, 0.20), dusk_factor);
}
