shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 albedo_color : source_color = vec4(0.85, 0.85, 0.85, 1.0);
uniform float roughness_val = 0.78;
uniform float metallic_val = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

// Updated once per frame from main.gd on shared occluder materials
uniform vec3 player_world_pos = vec3(0.0, 0.0, 0.0);
uniform vec3 camera_world_pos = vec3(0.0, 15.5, 11.25);
uniform float cutout_radius = 5.6;
uniform float cutout_feather = 1.6;
uniform float cutout_enabled = 1.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float bayer4x4(vec2 frag_xy) {
	ivec2 p = ivec2(mod(frag_xy, 4.0));
	int idx = p.y * 4 + p.x;
	const float m[16] = float[16](
		 0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0,  4.0/16.0, 14.0/16.0,  6.0/16.0,
		 3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0,  7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx];
}

void fragment() {
	if (cutout_enabled > 0.5) {
		// Check whether this wall/roof/tree fragment sits between the camera and the player+snow zone
		vec3 target = player_world_pos + vec3(0.0, 0.55, 0.0);
		vec3 cam_to_target = target - camera_world_pos;
		float cam_target_len = max(length(cam_to_target), 0.001);
		vec3 ray_dir = cam_to_target / cam_target_len;

		vec3 cam_to_frag = v_world_pos - camera_world_pos;
		float proj = dot(cam_to_frag, ray_dir);

		// Only cut out geometry strictly in front of the player (closer to camera) and above ground snow
		if (proj > 1.2 && proj < cam_target_len + 1.4 && v_world_pos.y > player_world_pos.y + 0.12) {
			vec3 closest_pt = camera_world_pos + ray_dir * proj;
			float perp_dist = length(v_world_pos - closest_pt);
			// Also measure horizontal proximity to player so snow directly behind walls stays visible
			float player_xz_dist = length(v_world_pos.xz - player_world_pos.xz);
			float eff_dist = min(perp_dist, player_xz_dist * 0.92);

			float fade = smoothstep(cutout_radius - cutout_feather, cutout_radius, eff_dist);
			// Keep a subtle 12% ghost outline on the inner core so walls remain spatially readable
			float keep_prob = mix(0.10, 1.0, fade);
			if (keep_prob < bayer4x4(FRAGCOORD.xy)) {
				discard;
			}
		}
	}

	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	EMISSION = emission_color.rgb * emission_energy;
}
