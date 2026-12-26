shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform vec4 asphalt_base : source_color = vec4(0.145, 0.170, 0.210, 1.0);
uniform vec4 asphalt_wet : source_color = vec4(0.095, 0.115, 0.150, 1.0);
uniform vec4 paver_a : source_color = vec4(0.35, 0.36, 0.39, 1.0);
uniform vec4 paver_b : source_color = vec4(0.28, 0.30, 0.34, 1.0);
uniform vec4 terrace_a : source_color = vec4(0.42, 0.38, 0.34, 1.0);
uniform vec4 terrace_b : source_color = vec4(0.35, 0.32, 0.29, 1.0);
uniform vec4 mortar_color : source_color = vec4(0.14, 0.16, 0.19, 1.0);
uniform vec4 stripe_color : source_color = vec4(0.78, 0.81, 0.84, 1.0);
uniform vec4 snow_apron_color : source_color = vec4(0.88, 0.92, 0.98, 1.0);
uniform vec4 snow_apron_shade : source_color = vec4(0.70, 0.79, 0.91, 1.0);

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

float rect_mask(vec2 p, vec2 center, vec2 half_ext, float aa) {
	vec2 d = abs(p - center) - half_ext;
	float sdf = max(d.x, d.y);
	return 1.0 - smoothstep(-aa, aa, sdf);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz;

	// 1. Playable courtyard bounds (+-10.15m x +-8.15m) + East Garden Terrace (+10.3..+13.0m)
	float yard_mask = rect_mask(xz, vec2(0.0, 0.0), vec2(10.15, 8.15), 0.12);
	float east_terrace = rect_mask(xz, vec2(11.65, 0.0), vec2(1.35, 7.85), 0.10);

	// 2. Dark wet winter asphalt with micro-grain & damp puddle sheen
	float macro_n = value_noise(xz * 0.42);
	float puddle_mask = smoothstep(0.52, 0.74, macro_n);
	float micro_grain = hash12(floor(xz * 44.0)) - 0.5;
	vec3 col = mix(asphalt_base.rgb, asphalt_wet.rgb, puddle_mask);
	col += micro_grain * 0.024;
	float rough = mix(0.68, 0.26, puddle_mask);
	float spec = mix(0.35, 0.70, puddle_mask);

	// 3. Stylized running-bond cobblestone walkways
	//    WalkwayMainZ: center (-5.5, 0.0), half (1.25, 8.2)
	//    WalkwayCrossX: center (0.0, 0.2), half (9.9, 1.15)
	float w_z = rect_mask(xz, vec2(-5.5, 0.0), vec2(1.25, 8.25), 0.04);
	float w_x = rect_mask(xz, vec2(0.0, 0.2), vec2(9.95, 1.15), 0.04);
	float walkway_mask = max(w_z, w_x);

	if (walkway_mask > 0.001 || east_terrace > 0.001) {
		vec2 tile_uv = xz / vec2(0.55, 0.36);
		float row = floor(tile_uv.y);
		tile_uv.x += mod(row, 2.0) * 0.5;
		vec2 cell_id = floor(tile_uv);
		vec2 f = fract(tile_uv);
		float mortar_x = smoothstep(0.0, 0.06, f.x) * smoothstep(0.0, 0.06, 1.0 - f.x);
		float mortar_y = smoothstep(0.0, 0.08, f.y) * smoothstep(0.0, 0.08, 1.0 - f.y);
		float tile_face = mortar_x * mortar_y;
		float tone = hash12(cell_id + vec2(17.3, 9.1));

		vec3 cool_paver = mix(paver_a.rgb, paver_b.rgb, tone);
		vec3 warm_paver = mix(terrace_a.rgb, terrace_b.rgb, tone);
		vec3 tile_col = mix(cool_paver, warm_paver, east_terrace);

		vec3 paver_col = mix(mortar_color.rgb, tile_col, tile_face);
		float paver_rough = mix(0.92, 0.58 + tone * 0.14, tile_face);
		float pave_blend = max(walkway_mask * yard_mask, east_terrace);
		col = mix(col, paver_col, pave_blend);
		rough = mix(rough, paver_rough, pave_blend);
		spec = mix(spec, mix(0.15, 0.40, tile_face), pave_blend);
	}

	// 4. Weathered parking bay lane markings aligned around ParkedCar at x = -7.0, z = -6.1
	float s1 = rect_mask(xz, vec2(-8.3, -6.1), vec2(0.07, 1.55), 0.015);
	float s2 = rect_mask(xz, vec2(-5.7, -6.1), vec2(0.07, 1.55), 0.015);
	float s3 = rect_mask(xz, vec2(-3.1, -6.1), vec2(0.07, 1.55), 0.015);
	float stripe_mask = max(max(s1, s2), s3) * (1.0 - walkway_mask * 0.85) * yard_mask;
	float wear = smoothstep(0.28, 0.65, value_noise(xz * 3.8 + 4.2));
	stripe_mask *= mix(0.55, 0.95, wear);
	col = mix(col, stripe_color.rgb, stripe_mask);
	rough = mix(rough, 0.84, stripe_mask);

	// 5. Outer snowy apron outside courtyard + terrace (seamless 72m x 64m horizon floor)
	float snow_n = value_noise(xz * 0.18) * 0.7 + value_noise(xz * 0.55 + 3.1) * 0.3;
	vec3 outer_snow = mix(snow_apron_shade.rgb, snow_apron_color.rgb, smoothstep(0.22, 0.78, snow_n));

	// Soft contact AO around curb perimeter
	vec2 d_curb = max(abs(xz) - vec2(10.5, 8.5), vec2(0.0));
	float curb_ao = smoothstep(0.0, 1.15, length(d_curb));
	outer_snow *= mix(0.84, 1.0, curb_ao);

	// Soft interior curb AO inside playable yard
	vec2 inner_d = vec2(10.1, 8.1) - abs(xz);
	float inner_ao = smoothstep(0.0, 0.65, min(inner_d.x, inner_d.y));
	col *= mix(0.80, 1.0, inner_ao * yard_mask + (1.0 - yard_mask));

	float hard_surface = max(yard_mask, east_terrace);
	ALBEDO = mix(outer_snow, col, hard_surface);
	ROUGHNESS = mix(0.88, rough, hard_surface);
	METALLIC = 0.0;
	SPECULAR = mix(0.16, spec, hard_surface);
}
