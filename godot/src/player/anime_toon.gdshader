shader_type spatial;
render_mode cull_back, ambient_light_disabled, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_albedo_tex = false;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.35;

uniform vec3 shadow_tint : source_color = vec3(0.84, 0.70, 0.82);
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float cel_smoothness : hint_range(0.005, 0.25) = 0.015;
uniform float shadow_floor : hint_range(0.0, 1.0) = 0.62;
uniform float light_gain : hint_range(0.0, 0.6) = 0.36;
uniform float shadow_map_soften : hint_range(0.0, 1.0) = 0.65;

uniform vec3 rim_color : source_color = vec3(1.0, 0.97, 0.92);
uniform float rim_power : hint_range(1.0, 8.0) = 3.6;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.26;

void fragment() {
	vec4 tex = use_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (use_alpha_scissor && tex.a < alpha_scissor_threshold) {
		discard;
	}
	vec3 base_col = tex.rgb * albedo_color.rgb;
	ALBEDO = base_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	// Luminous Genshin-style shadow base (high-chroma, zero muddy dark brown!) + crisp rim light
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = smoothstep(0.45, 0.88, pow(1.0 - ndv, rim_power)) * rim_strength;
	EMISSION = base_col * shadow_tint * shadow_floor + rim_color * rim * (0.35 + 0.65 * base_col);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Soften harsh shadow-map self-shadowing (e.g. beanie/chin) so cel terminator stays clean & crisp
	float att = mix(shadow_map_soften, 1.0, ATTENUATION);
	float cel = smoothstep(cel_threshold - cel_smoothness, cel_threshold + cel_smoothness, ndl * att);
	vec3 light_col = min(LIGHT_COLOR, vec3(1.05));
	DIFFUSE_LIGHT += ALBEDO * light_col * cel * light_gain;
}
