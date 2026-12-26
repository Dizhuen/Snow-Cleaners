shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Open-World Single-Pass Biome & Road Ground Shader (GL Compatibility / Mali-G68 safe).
// Uses <= 3 texture samplers, world-space UVs, zero runtime sin()/cos(), and 1-tap SDF curbs/AO.

uniform sampler2D biome_splat_tex : filter_linear, repeat_disable;
uniform sampler2D road_curb_sdf_tex : filter_linear, repeat_disable;
uniform sampler2D surface_detail_atlas : filter_linear, repeat_enable;

uniform vec2 world_min_xz = vec2(-96.0, -112.0);
uniform vec2 world_size_xz = vec2(192.0, 192.0);

uniform vec3 asphalt_color : source_color = vec3(0.20, 0.22, 0.26);
uniform vec3 cobble_color : source_color = vec3(0.46, 0.43, 0.40);
uniform vec3 ice_color : source_color = vec3(0.56, 0.78, 0.92);
uniform vec3 apron_color : source_color = vec3(0.84, 0.90, 0.96);
uniform vec3 curb_color : source_color = vec3(0.68, 0.65, 0.60);
uniform float detail_tile_scale = 0.22;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 world_uv = clamp((v_world_pos.xz - world_min_xz) / world_size_xz, vec2(0.0), vec2(1.0));
	vec4 splat = texture(biome_splat_tex, world_uv);
	vec2 sdf = texture(road_curb_sdf_tex, world_uv).rg;
	vec4 detail = texture(surface_detail_atlas, v_world_pos.xz * detail_tile_scale);

	// Normalize biome weights branchlessly
	float w_sum = max(splat.r + splat.g + splat.b + splat.a, 0.001);
	vec4 w = splat / w_sum;

	// Surface variations from single detail atlas fetch:
	// detail.r = asphalt grain, detail.g = cobble mortar, detail.b = ice cracks, detail.a = snow sparkle
	vec3 col_asphalt = asphalt_color * mix(0.88, 1.10, detail.r);
	vec3 col_cobble = cobble_color * mix(0.78, 1.08, detail.g);
	vec3 col_ice = mix(ice_color * 0.88, vec3(0.82, 0.94, 1.0), detail.b * 0.55);
	vec3 col_apron = apron_color * mix(0.95, 1.03, detail.a);

	vec3 base_col = col_asphalt * w.r + col_cobble * w.g + col_ice * w.b + col_apron * w.a;
	float base_rough = 0.46 * w.r + 0.78 * w.g + 0.14 * w.b + 0.88 * w.a;

	// 1-tap crisp anti-aliased curb band + contact AO from road_curb_sdf_tex.r (0.5 = curb edge)
	float curb_dist = abs(sdf.r - 0.5);
	float curb_band = 1.0 - smoothstep(0.015, 0.045, curb_dist);
	float curb_ao = mix(0.76, 1.0, smoothstep(0.0, 0.09, curb_dist));

	// Subtle shoreline frost rim from road_curb_sdf_tex.g (0.5 = pond bank)
	float shore_band = 1.0 - smoothstep(0.02, 0.07, abs(sdf.g - 0.5));

	vec3 final_col = mix(base_col * curb_ao, curb_color, curb_band * 0.65);
	final_col = mix(final_col, apron_color, shore_band * 0.35);

	ALBEDO = final_col;
	ROUGHNESS = clamp(mix(base_rough, 0.82, curb_band * 0.6), 0.10, 0.95);
	METALLIC = 0.0;
	SPECULAR = mix(0.45, 0.85, w.b);
}
