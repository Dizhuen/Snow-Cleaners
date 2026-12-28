shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_albedo_tex = false;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.35;

uniform vec3 emission_color : source_color = vec3(0.0);
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_emission_tex = false;
uniform float emission_energy = 0.0;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.82;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;

// Adaptive PS1 hardware parameters (tuned per object)
uniform float psx_texel_res = 64.0;
uniform float psx_close_boost = 1.45;
uniform vec2 psx_vertex_snap = vec2(220.0, 124.0);
uniform float psx_affine_blend : hint_range(0.0, 1.0) = 0.42;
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
	float close_factor = mix(psx_close_boost, 0.58, smoothstep(2.6, 22.0, cam_dist));
	float eff_res = max(psx_texel_res * close_factor, 24.0);

	vec2 affine_uv = v_affine_uv / max(v_clip_w, 0.001);
	vec2 blended_uv = mix(UV, affine_uv, psx_affine_blend);
	vec2 snapped_uv = (floor(blended_uv * eff_res) + 0.5) / eff_res;

	vec4 tex = use_albedo_tex ? texture(albedo_tex, snapped_uv) : vec4(1.0);
	if (use_alpha_scissor && tex.a < alpha_scissor_threshold) {
		discard;
	}

	vec3 base_col = tex.rgb * albedo_color.rgb;
	ALBEDO = psx_quantize_dither(base_col, FRAGCOORD.xy);
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	SPECULAR = 0.20;
	if (emission_energy > 0.001) {
		vec3 em_sample = use_emission_tex ? texture(emission_tex, snapped_uv).rgb : vec3(1.0);
		vec3 em_final = em_sample * emission_color * emission_energy;
		if (dot(em_final, em_final) > 0.0004) {
			EMISSION = psx_quantize_dither(em_final, FRAGCOORD.xy);
		}
	}
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 d = ALBEDO * LIGHT_COLOR * (ndl * ATTENUATION / PI);
	DIFFUSE_LIGHT += psx_quantize_dither(d * 2.2, FRAGCOORD.xy) / 2.2;
}
