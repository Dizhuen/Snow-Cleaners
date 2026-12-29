shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_tex = false;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.35;

uniform vec3 emission_color : source_color = vec3(0.0);
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_emission_tex = false;
uniform float emission_energy = 0.0;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.72;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;

// Legacy uniforms preserved for API/inspector compatibility
uniform float psx_texel_res = 64.0;
uniform float psx_close_boost = 1.45;
uniform vec2 psx_vertex_snap = vec2(0.0, 0.0);
uniform float psx_affine_blend : hint_range(0.0, 1.0) = 0.0;
uniform float psx_color_levels = 0.0;
uniform float psx_dither_strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Sample UV-atlas textures at exact UV with linear mipmapping (no coarse UV snapping that bleeds outside UV islands)
	vec4 tex = use_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (use_alpha_scissor && tex.a < alpha_scissor_threshold) {
		discard;
	}

	vec3 base_col = tex.rgb * albedo_color.rgb;
	ALBEDO = base_col;
	ROUGHNESS = clamp(roughness_val, 0.12, 0.98);
	METALLIC = clamp(metallic_val, 0.0, 0.65);
	SPECULAR = mix(0.28, 0.62, metallic_val);

	// Soft cool-ambient floor so dark nights never crush props/tools into solid black
	vec3 em = base_col * vec3(0.14, 0.16, 0.21);
	if (emission_energy > 0.001) {
		vec3 em_sample = use_emission_tex ? texture(emission_tex, UV).rgb : vec3(1.0);
		em += em_sample * emission_color * emission_energy;
	}
	EMISSION = em;
}

void light() {
	// Clean smooth lighting: zero banding rings or black circles on mobile GLES3
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.35) / 1.35, 0.0, 1.0);
	float att = mix(0.30, 1.0, ATTENUATION);
	vec3 shadow_col = vec3(0.55, 0.64, 0.84);
	vec3 light_tint = mix(shadow_col * 0.45, LIGHT_COLOR, wrap * att);
	DIFFUSE_LIGHT += ALBEDO * light_tint * (0.76 / PI);

	vec3 half_vec = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_vec), 0.0);
	float spec_pow = mix(18.0, 64.0, 1.0 - ROUGHNESS);
	float spec = pow(ndh, spec_pow) * (0.22 + 0.50 * METALLIC) * ATTENUATION * max(ndl, 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * spec;
}
