shader_type spatial;
render_mode cull_back, ambient_light_disabled, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_albedo_tex = false;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.35;

uniform vec3 shadow_tint : source_color = vec3(0.62, 0.66, 0.88);
uniform vec3 terminator_tint : source_color = vec3(1.0, 0.72, 0.56);
uniform float cel_threshold : hint_range(-0.5, 0.5) = 0.12;
uniform float cel_smoothness : hint_range(0.005, 0.25) = 0.022;
uniform float shadow_floor : hint_range(0.0, 1.0) = 0.44;
uniform float light_gain : hint_range(0.0, 1.2) = 0.68;
uniform float shadow_map_soften : hint_range(0.0, 1.0) = 0.55;

uniform vec3 rim_color : source_color = vec3(0.94, 0.98, 1.0);
uniform float rim_power : hint_range(1.0, 8.0) = 2.6;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.68;
uniform float spec_strength : hint_range(0.0, 1.0) = 0.38;
uniform float ink_rim_strength : hint_range(0.0, 0.6) = 0.24;

// Adaptive per-object PS1 pixelation (NO vertex jitter, NO affine warp, NO black UV-gutter bleed)
uniform float psx_texel_res = 128.0;
uniform float psx_close_boost = 1.45;
uniform vec2 psx_vertex_snap = vec2(0.0, 0.0);
uniform float psx_affine_blend : hint_range(0.0, 1.0) = 0.0;
uniform float psx_color_levels = 0.0;
uniform float psx_dither_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float close_factor = mix(psx_close_boost, 0.72, smoothstep(2.4, 16.0, cam_dist));
	float eff_res = clamp(psx_texel_res * close_factor, 112.0, 224.0);
	vec2 snapped_uv = (floor(UV * eff_res) + 0.5) / eff_res;

	vec4 tex = vec4(1.0);
	if (use_albedo_tex) {
		vec4 exact_tex = texture(albedo_tex, UV);
		vec4 snap_tex = texture(albedo_tex, snapped_uv);
		float l_snap = dot(snap_tex.rgb, vec3(0.299, 0.587, 0.114));
		float l_exact = dot(exact_tex.rgb, vec3(0.299, 0.587, 0.114));
		if (l_snap < 0.04 && l_exact > 0.075) {
			tex = exact_tex;
		} else {
			tex = snap_tex;
		}
		if (use_alpha_scissor && exact_tex.a < alpha_scissor_threshold) {
			discard;
		}
	}

	vec3 base_col = tex.rgb * albedo_color.rgb;
	ALBEDO = base_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	// Bold anime silhouette fresnel: subtle ink edge + luminous cool rim
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = 1.0 - ndv;
	float ink_edge = smoothstep(0.74, 0.90, fresnel) * ink_rim_strength;
	float base_rim = smoothstep(0.50, 0.68, pow(fresnel, rim_power * 0.75)) * rim_strength * 0.42;

	vec3 shaded_base = base_col * shadow_tint * shadow_floor;
	shaded_base *= (1.0 - ink_edge);
	EMISSION = shaded_base + rim_color * base_rim * (0.45 + 0.55 * base_col);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = mix(shadow_map_soften, 1.0, ATTENUATION);
	float nl = ndl * att;

	float cel = smoothstep(cel_threshold - cel_smoothness, cel_threshold + cel_smoothness, nl);
	float term_band = smoothstep(cel_threshold - 0.14, cel_threshold + 0.01, nl) * (1.0 - cel);

	vec3 light_col = clamp(LIGHT_COLOR, vec3(0.32, 0.38, 0.54), vec3(1.18));
	vec3 contrib = ALBEDO * light_col * (cel * light_gain + term_band * 0.28 * terminator_tint);

	vec3 half_vec = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_vec), 0.0);
	float cel_spec = smoothstep(0.89, 0.93, ndh) * cel * spec_strength;
	contrib += light_col * cel_spec * 0.55;

	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float dir_rim = smoothstep(0.46, 0.64, pow(1.0 - ndv, rim_power)) * smoothstep(-0.15, 0.35, ndl) * rim_strength;
	contrib += rim_color * light_col * dir_rim * 0.62;

	DIFFUSE_LIGHT += contrib;
}
