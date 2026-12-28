shader_type spatial;
render_mode cull_back, ambient_light_disabled, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_albedo_tex = false;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.35;

uniform vec3 shadow_tint : source_color = vec3(0.76, 0.78, 0.94);
uniform vec3 terminator_tint : source_color = vec3(1.0, 0.78, 0.70);
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.08;
uniform float cel_smoothness : hint_range(0.005, 0.25) = 0.018;
uniform float shadow_floor : hint_range(0.0, 1.0) = 0.64;
uniform float light_gain : hint_range(0.0, 0.6) = 0.38;
uniform float shadow_map_soften : hint_range(0.0, 1.0) = 0.68;

uniform vec3 rim_color : source_color = vec3(0.95, 0.98, 1.0);
uniform float rim_power : hint_range(1.0, 8.0) = 3.2;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.32;

void fragment() {
	vec4 tex = use_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (use_alpha_scissor && tex.a < alpha_scissor_threshold) {
		discard;
	}
	vec3 base_col = tex.rgb * albedo_color.rgb;
	ALBEDO = base_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	// Luminous Genshin winter shadow base (clean lavender-blue, never muddy)
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = smoothstep(0.42, 0.85, pow(1.0 - ndv, rim_power)) * rim_strength * 0.45;
	EMISSION = base_col * shadow_tint * shadow_floor + rim_color * rim * (0.40 + 0.60 * base_col);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = mix(shadow_map_soften, 1.0, ATTENUATION);
	float nl = ndl * att;
	float cel = smoothstep(cel_threshold - cel_smoothness, cel_threshold + cel_smoothness, nl);
	// Genshin signature subtle warm subsurface band right along the cel shadow terminator
	float term_band = smoothstep(cel_threshold - 0.10, cel_threshold, nl) * (1.0 - cel);
	vec3 light_col = min(LIGHT_COLOR, vec3(1.08));
	DIFFUSE_LIGHT += ALBEDO * light_col * (cel * light_gain + term_band * 0.14 * terminator_tint);

	// Crisp directional rim light on the sunlit silhouette edge
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float dir_rim = smoothstep(0.48, 0.86, pow(1.0 - ndv, rim_power)) * smoothstep(-0.1, 0.4, ndl) * rim_strength;
	DIFFUSE_LIGHT += rim_color * light_col * dir_rim * 0.45;
}
