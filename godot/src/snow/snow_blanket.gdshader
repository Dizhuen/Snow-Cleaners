shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.0151515, 0.0151515);
uniform vec2 chunk_world_size = vec2(8.0, 8.0);
uniform vec4 uv_remap = vec4(1.0, 1.0, 0.0, 0.0);
uniform float max_snow_height = 0.44;
uniform float berm_height = 0.30;
uniform float highlight_active = 0.0;
uniform float use_terrain_height = 0.0;

uniform vec4 loose_color : source_color = vec4(0.957, 0.973, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.58, 0.72, 0.89, 1.0);
uniform vec4 crust_color : source_color = vec4(0.486, 0.792, 0.878, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_tex_uv;
varying vec3 v_world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float height_fast(vec4 s) {
	return s.r * (1.5 * max_snow_height) + s.g * (max_snow_height * 1.15) + s.b * berm_height;
}

float terrain_height_world(float wx, float wz) {
	float by = -wz;
	float h = 0.0;
	if (by > 54.0 && wx < 24.0) {
		float ty = clamp((by - 54.0) / 52.0, 0.0, 1.0);
		float tx = clamp((24.0 - wx) / 48.0, 0.0, 1.0);
		h += 7.5 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx));
	}
	if (by > 58.0 && wx > 14.0) {
		float ty2 = clamp((by - 58.0) / 54.0, 0.0, 1.0);
		float tx2 = clamp((wx - 14.0) / 40.0, 0.0, 1.0);
		h += 6.0 * (ty2 * ty2 * (3.0 - 2.0 * ty2)) * (tx2 * tx2 * (3.0 - 2.0 * tx2));
	}
	if (wx > 48.0 && by > -58.0 && by < 62.0) {
		float tx3 = clamp((wx - 48.0) / 46.0, 0.0, 1.0);
		h += 3.2 * (tx3 * tx3 * (3.0 - 2.0 * tx3));
	}
	float dpx = (wx + 38.0) / 13.0;
	float dpy = (by - 6.0) / 17.0;
	float dp = sqrt(dpx * dpx + dpy * dpy);
	if (dp < 1.0) {
		h -= 0.35 * (1.0 - dp * dp);
	} else if (wx > -70.0 && wx < -14.0 && by > -42.0 && by < 52.0) {
		h += 0.32 * max(0.0, sin(wx * 0.09) * cos(by * 0.08));
	}
	if (wx < -68.0 && by > -48.0 && by < 58.0) {
		float tx4 = clamp((-68.0 - wx) / 36.0, 0.0, 1.0);
		h += 2.0 * tx4 + 0.55 * sin(wx * 0.07) * cos(by * 0.09) * tx4;
	}
	return h;
}

void vertex() {
	// Remap chunk mesh UV [0..1] into the 1-texel padded interior of the 66x66 chunk texture
	vec2 tex_uv = UV * uv_remap.xy + uv_remap.zw;
	v_tex_uv = tex_uv;

	// 5-tap cross-smoothed bilinear fetch in vertex shader eliminates sawtooth 3D trench walls
	vec2 v_step = texel_size * 0.95;
	vec4 sc = texture(snow_map, tex_uv);
	vec4 sl = texture(snow_map, tex_uv - vec2(v_step.x, 0.0));
	vec4 sr = texture(snow_map, tex_uv + vec2(v_step.x, 0.0));
	vec4 su = texture(snow_map, tex_uv - vec2(0.0, v_step.y));
	vec4 sd = texture(snow_map, tex_uv + vec2(0.0, v_step.y));
	vec4 s_v = (sc * 4.0 + sl + sr + su + sd) * 0.125;
	float base_h = height_fast(s_v);

	// Continuous world-space snowdrift undulation + exact terrain-height conformity
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float terr_y = use_terrain_height > 0.5 ? terrain_height_world(wp.x, wp.z) : 0.0;
	float undulation = sin(wp.x * 1.35 + wp.z * 0.85) * 0.020 + cos(wp.x * 0.75 - wp.z * 1.45) * 0.015;
	float atten = smoothstep(0.02, 0.20, base_h);
	float disp_y = terr_y + max(base_h + undulation * atten, 0.0);
	VERTEX.y += disp_y;
	v_world_pos = vec3(wp.x, wp.y + disp_y, wp.z);
}

void fragment() {
	// 9-tap isotropic Gaussian kernel + 3x3 Sobel normals: eliminates both axis & 45-deg stair-stepping!
	vec2 n_step = texel_size * 1.10;
	vec4 s_c  = texture(snow_map, v_tex_uv);
	vec4 s_l  = texture(snow_map, v_tex_uv + vec2(-n_step.x,  0.0));
	vec4 s_r  = texture(snow_map, v_tex_uv + vec2( n_step.x,  0.0));
	vec4 s_u  = texture(snow_map, v_tex_uv + vec2( 0.0,      -n_step.y));
	vec4 s_d  = texture(snow_map, v_tex_uv + vec2( 0.0,       n_step.y));
	vec4 s_ul = texture(snow_map, v_tex_uv + vec2(-n_step.x, -n_step.y));
	vec4 s_ur = texture(snow_map, v_tex_uv + vec2( n_step.x, -n_step.y));
	vec4 s_dl = texture(snow_map, v_tex_uv + vec2(-n_step.x,  n_step.y));
	vec4 s_dr = texture(snow_map, v_tex_uv + vec2( n_step.x,  n_step.y));

	vec4 s_smooth = (s_c * 4.0 + (s_l + s_r + s_u + s_d) * 2.0 + (s_ul + s_ur + s_dl + s_dr)) * (1.0 / 16.0);
	float h_c = height_fast(s_smooth);

	// Sub-pixel derivative anti-aliased edge feathering (eliminates jagged pixel stairs at msaa_3d=0!)
	float fw = max(fwidth(h_c) * 1.45, 0.012);
	float edge_alpha = smoothstep(0.018 - fw, 0.078 + fw, h_c);
	if (edge_alpha < 0.01) {
		discard;
	}

	float h_l  = height_fast(s_l);
	float h_r  = height_fast(s_r);
	float h_u  = height_fast(s_u);
	float h_d  = height_fast(s_d);
	float h_ul = height_fast(s_ul);
	float h_ur = height_fast(s_ur);
	float h_dl = height_fast(s_dl);
	float h_dr = height_fast(s_dr);

	// 3x3 Sobel gradient for silky-smooth rounded snowbank bevels in all 360 degrees
	float grad_x = ((h_ul + 2.0 * h_l + h_dl) - (h_ur + 2.0 * h_r + h_dr)) * 0.25;
	float grad_z = ((h_ul + 2.0 * h_u + h_ur) - (h_dl + 2.0 * h_d + h_dr)) * 0.25;
	vec2 step_world = (chunk_world_size / max(uv_remap.xy, vec2(0.01))) * n_step * 2.0;
	vec3 world_n = normalize(vec3(
		grad_x / max(step_world.x, 0.01),
		1.0,
		grad_z / max(step_world.y, 0.01)
	));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	float crust_mask = smoothstep(0.14, 0.60, s_smooth.g);
	float slope_shade = clamp(1.0 - world_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.03, 0.34, h_c);
	float rim_contact = smoothstep(0.0, 0.65, edge_alpha);

	// Subtle cool subsurface scattering (SSS) glow on sunlit snowbanks & trench edges
	float sss_rim = clamp((h_c - 0.04) * 4.5, 0.0, 1.0) * clamp((0.48 - h_c) * 4.0, 0.0, 1.0) * slope_shade;
	vec3 sss_tint = vec3(0.66, 0.84, 0.99) * (sss_rim * 0.24);

	float light_mix = clamp(depth_ao * 0.70 + 0.26 - slope_shade * 0.56, 0.0, 1.0);
	vec3 base_snow = mix(shadow_color.rgb, loose_color.rgb, light_mix);
	// Plush powdery ridge highlight on displaced snow berms
	base_snow = mix(base_snow, vec3(0.96, 0.98, 1.0), clamp(s_smooth.b * 0.40, 0.0, 0.40));
	base_snow = base_snow * mix(0.86, 1.0, rim_contact) + sss_tint;

	// Crisp icy crust differentiation: rich cyan ice with frosted-white bevel ring & Fresnel sheen
	float ice_slope = clamp(1.0 - world_n.y, 0.0, 1.0);
	float crust_bevel = smoothstep(0.06, 0.20, s_smooth.g) * (1.0 - crust_mask);
	float ice_fresnel = pow(clamp(1.0 - dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 icy_col = mix(crust_color.rgb, vec3(0.76, 0.93, 1.0), clamp(ice_slope * 1.65 + ice_fresnel * 0.55, 0.0, 0.82));
	vec3 col = mix(base_snow, vec3(0.98, 0.99, 1.0), crust_bevel * 0.72);
	col = mix(col, icy_col, crust_mask);

	// World-locked sunlit snow-crystal sparkle (branchless triangle wave, zero per-pixel sin())
	vec2 glint_cell = floor(v_world_pos.xz * 15.0);
	float rnd = hash12(glint_cell);
	float tri = abs(fract(TIME * 0.42 + rnd * 7.0) * 2.0 - 1.0);
	float sparkle = step(0.965, rnd) * clamp((tri - 0.65) * 2.85, 0.0, 1.0) * clamp((h_c - 0.06) * 5.0, 0.0, 1.0);

	vec3 emission_col = vec3(sparkle * 0.40);

	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(TIME * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ALPHA = edge_alpha;
	ROUGHNESS = clamp(mix(0.89, 0.16, crust_mask) - sparkle * 0.18, 0.12, 0.96);
	METALLIC = 0.0;
	SPECULAR = mix(0.20, 0.78, crust_mask);
	EMISSION = emission_col;
}
