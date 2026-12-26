shader_type spatial;
render_mode unshaded, fog_disabled;

global uniform float tod_night_factor;
uniform vec3 base_off_color : source_color = vec3(0.20, 0.24, 0.32);
uniform vec3 glow_color : source_color = vec3(1.0, 0.66, 0.24);
uniform float day_emission : hint_range(0.0, 2.0) = 0.14;
uniform float night_emission : hint_range(0.0, 6.0) = 2.65;
uniform float pulse_speed : hint_range(0.0, 12.0) = 0.0;

void fragment() {
	float night = smoothstep(0.12, 0.85, tod_night_factor);
	float pulse = (pulse_speed > 0.01) ? (0.68 + 0.32 * sin(TIME * pulse_speed)) : 1.0;
	float power = mix(day_emission, night_emission, night) * pulse;
	ALBEDO = mix(base_off_color, glow_color * power, max(night, day_emission * 0.6));
}
