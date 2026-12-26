shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D snow_map : filter_linear, repeat_disable;
uniform vec2 texel_size = vec2(0.00625, 0.0078125);
uniform vec2 world_size = vec2(20.0, 16.0);
uniform float max_snow_height = 0.44;
uniform float berm_height = 0.30;
uniform float highlight_active = 0.0;
uniform float time_sec = 0.0;

uniform vec4 loose_color : source_color = vec4(0.87, 0.91, 0.96, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.60, 0.73, 0.88, 1.0);
uniform vec4 crust_color : source_color = vec4(0.48, 0.73, 0.92, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.84, 0.28, 1.0);

varying vec2 v_uv;
varying vec3 v_world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 9-tap Gaussian filter eliminates grid-aligned stair-stepping on carved snow edges
vec4 sample_smooth_snow(vec2 uv) {
	vec2 t = texel_size * 1.2;
	vec4 c = texture(snow_map, uv) * 4.0;
	c += texture(snow_map, uv + vec2(t.x, 0.0)) * 2.0;
	c += texture(snow_map, uv + vec2(-t.x, 0.0)) * 2.0;
	c += texture(snow_map, uv + vec2(0.0, t.y)) * 2.0;
	c += texture(snow_map, uv + vec2(0.0, -t.y)) * 2.0;
	c += texture(snow_map, uv + vec2(t.x, t.y));
	c += texture(snow_map, uv + vec2(-t.x, t.y));
	c += texture(snow_map, uv + vec2(t.x, -t.y));
	c += texture(snow_map, uv + vec2(-t.x, -t.y));
	return c * 0.0625;
}

float height_from_sample(vec4 s, vec2 uv) {
	float loose_h = s.r * 1.5 * max_snow_height;
	float crust_h = s.g * (max_snow_height * 1.15);
	float berm_h = s.b * berm_height;
	float base_h = loose_h + crust_h + berm_h;
	// Subtle organic snowdrift undulation that smoothly flattens to 0 at cleared edges
	vec2 wp = (uv - vec2(0.5)) * world_size;
	float undulation = (sin(wp.x * 1.35 + wp.y * 0.85) * 0.020 + cos(wp.x * 0.75 - wp.y * 1.45) * 0.016);
	float atten = smoothstep(0.02, 0.22, base_h);
	return max(base_h + undulation * atten, 0.0);
}

float sample_raw_height(vec2 uv) {
	return height_from_sample(texture(snow_map, uv), uv);
}

void vertex() {
	v_uv = UV;
	vec4 s = sample_smooth_snow(UV);
	float h = height_from_sample(s, UV);
	VERTEX.y += h;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 s = sample_smooth_snow(v_uv);
	float h_c = height_from_sample(s, v_uv);

	// Soft organic powdery edge perturbation to dissolve any remaining texel alignment
	float edge_noise = (value_noise(v_world_pos.xz * 4.2) - 0.5) * 0.030;
	float edge_alpha = smoothstep(0.024, 0.112, h_c + edge_noise);
	if (edge_alpha <= 0.01) {
		discard;
	}

	// Smooth wide-kernel finite-difference normal for plush rounded trench walls and snow berms
	vec2 n_step = texel_size * 1.75;
	float h_l = sample_raw_height(v_uv - vec2(n_step.x, 0.0));
	float h_r = sample_raw_height(v_uv + vec2(n_step.x, 0.0));
	float h_u = sample_raw_height(v_uv - vec2(0.0, n_step.y));
	float h_d = sample_raw_height(v_uv + vec2(0.0, n_step.y));

	vec2 step_world = world_size * n_step * 2.0;
	vec3 world_n = normalize(vec3(
		(h_l - h_r) / max(step_world.x, 0.01),
		1.0,
		(h_u - h_d) / max(step_world.y, 0.01)
	));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Fine snow grain and volumetric shading so drifts & carved trenches read clearly without overexposure
	float crust_mask = smoothstep(0.14, 0.62, s.g);
	float slope_shade = clamp(1.0 - world_n.y, 0.0, 1.0);
	float depth_ao = smoothstep(0.04, 0.36, h_c);
	float grain = (value_noise(v_world_pos.xz * 17.0) - 0.5) * 0.042;

	float light_mix = clamp(depth_ao * 0.72 + 0.24 - slope_shade * 0.58 + grain, 0.0, 1.0);
	vec3 base_snow = mix(shadow_color.rgb, loose_color.rgb, light_mix);
	// Pushed snow berms catch a subtle crisp top highlight
	base_snow = mix(base_snow, vec3(0.94, 0.96, 0.99), clamp(s.b * 0.32, 0.0, 0.32));
	vec3 col = mix(base_snow, crust_color.rgb + vec3(grain * 0.5), crust_mask);

	// Subtle procedural snow crystal sparkle on sunlit surfaces
	vec2 glint_cell = floor(v_world_pos.xz * 15.0);
	float rnd = hash12(glint_cell);
	float sparkle_phase = sin(time_sec * 2.6 + rnd * 24.0 + dot(v_world_pos.xz, vec2(1.7, 2.3)));
	float sparkle = step(0.968, rnd) * smoothstep(0.55, 0.98, sparkle_phase) * smoothstep(0.08, 0.25, h_c);

	vec3 emission_col = vec3(sparkle * 0.38);

	// Last-5% golden shimmer highlight
	if (highlight_active > 0.5) {
		float pulse = 0.45 + 0.35 * sin(time_sec * 5.0);
		col = mix(col, highlight_color.rgb, 0.42 * pulse);
		emission_col += highlight_color.rgb * (0.28 * pulse);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.88, 0.36, crust_mask) - sparkle * 0.22 + grain * 0.5, 0.15, 0.98);
	METALLIC = 0.0;
	SPECULAR = mix(0.24, 0.58, crust_mask);
	EMISSION = emission_col;
	ALPHA = edge_alpha;
}
