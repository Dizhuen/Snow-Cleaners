shader_type spatial;
render_mode cull_back, ambient_light_disabled, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest;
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

// Adaptive PS1 character parameters (bold retro pixels while preserving readable detail up close)
uniform float psx_texel_res = 64.0;
uniform float psx_close_boost = 1.45;
uniform vec2 psx_vertex_snap = vec2(240.0, 135.0);
uniform float psx_affine_blend : hint_range(0.0, 1.0) = 0.32;
uniform float psx_color_levels = 12.0;
uniform float psx_dither_strength : hint_range(0.0, 1.0) = 1.0;

varying vec2 v_affine_uv;
varying float v_clip_w;
varying vec3 v_world_pos;

float bayer4x4(vec2 frag_xy) {
	vec2 p = floor(frag_xy * 0.5);
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = y * 4 + x;
	const float m[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx] - 0.5;
}

vec3 psx_quantize_dither(vec3 col, vec2 frag_xy) {
	float b = bayer4x4(frag_xy) * (psx_dither_strength / max(psx_color_levels, 4.0));
	return clamp(floor((col + b) * psx_color_levels + 0.5) / psx_color_levels, 0.0, 1.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 clip_pos = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v_clip_w = max(clip_pos.w, 0.001);
	v_affine_uv = UV * v_clip_w;

	vec2 ndc = clip_pos.xy / v_clip_w;
	vec2 snapped = floor(ndc * psx_vertex_snap + 0.5) / psx_vertex_snap;
	clip_pos.xy = snapped * v_clip_w;
	POSITION = clip_pos;
}

void fragment() {
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float close_factor = mix(psx_close_boost, 0.62, smoothstep(2.4, 16.0, cam_dist));
	float eff_res = max(psx_texel_res * close_factor, 28.0);

	vec2 affine_uv = v_affine_uv / max(v_clip_w, 0.001);
	vec2 blended_uv = mix(UV, affine_uv, psx_affine_blend);
	vec2 snapped_uv = (floor(blended_uv * eff_res) + 0.5) / eff_res;

	vec4 tex = use_albedo_tex ? texture(albedo_tex, snapped_uv) : vec4(1.0);
	if (use_alpha_scissor && tex.a < alpha_scissor_threshold) {
		discard;
	}
	vec3 base_col = psx_quantize_dither(tex.rgb * albedo_color.rgb, FRAGCOORD.xy);
	ALBEDO = base_col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;

	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = smoothstep(0.42, 0.85, pow(1.0 - ndv, rim_power)) * rim_strength * 0.45;
	vec3 em = base_col * shadow_tint * shadow_floor + rim_color * rim * (0.40 + 0.60 * base_col);
	EMISSION = psx_quantize_dither(em, FRAGCOORD.xy);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = mix(shadow_map_soften, 1.0, ATTENUATION);
	float nl = ndl * att;
	float cel = smoothstep(cel_threshold - cel_smoothness, cel_threshold + cel_smoothness, nl);
	float term_band = smoothstep(cel_threshold - 0.10, cel_threshold, nl) * (1.0 - cel);
	vec3 light_col = min(LIGHT_COLOR, vec3(1.08));
	vec3 contrib = ALBEDO * light_col * (cel * light_gain + term_band * 0.14 * terminator_tint);

	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float dir_rim = smoothstep(0.48, 0.86, pow(1.0 - ndv, rim_power)) * smoothstep(-0.1, 0.4, ndl) * rim_strength;
	contrib += rim_color * light_col * dir_rim * 0.45;
	DIFFUSE_LIGHT += psx_quantize_dither(contrib * 2.0, FRAGCOORD.xy) / 2.0;
}
