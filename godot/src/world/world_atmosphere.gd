class_name WorldAtmosphere
extends RefCounted
## Open-World 14-minute Weather Cycle & 12-minute Day-Night Cycle (4 Filmic presets) (M4).
## Drives DirectionalLight3D, WorldEnvironment, AmbientSnowfall, and lazy blizzard regrowth.

const WEATHER_CYCLE_SEC: float = 840.0  # 14 minutes
const DAY_NIGHT_CYCLE_SEC: float = 720.0 # 12 minutes

const WEATHER_CALM: StringName = &"calm"
const WEATHER_FLURRY: StringName = &"flurry"
const WEATHER_BLIZZARD: StringName = &"blizzard"
const WEATHER_SUNNY_THAW: StringName = &"sunny_thaw"

const TOD_MORNING_FROST: StringName = &"morning_frost"
const TOD_NOON_CRISP: StringName = &"noon_crisp"
const TOD_GOLDEN_DUSK: StringName = &"golden_dusk"
const TOD_STARRY_NIGHT: StringName = &"starry_night"

var weather_time_sec: float = 0.0
var day_time_sec: float = 60.0 # Start in crisp morning frost
var current_weather_id: StringName = WEATHER_CALM
var current_tod_id: StringName = TOD_MORNING_FROST


static func get_weather_phases() -> Array[Dictionary]:
	return [
		{
			"id": WEATHER_CALM,
			"name": "Штиль",
			"start_sec": 0.0,
			"end_sec": 240.0,
			"intensity": 0.0,
			"snow_regrowth_rate": 0.0,
			"melt_bonus": 0.0,
			"particle_scale": 0.35,
			"fog_mult": 1.0,
		},
		{
			"id": WEATHER_FLURRY,
			"name": "Позёмка",
			"start_sec": 240.0,
			"end_sec": 480.0,
			"intensity": 0.40,
			"snow_regrowth_rate": 0.008,
			"melt_bonus": 0.0,
			"particle_scale": 0.85,
			"fog_mult": 0.85,
		},
		{
			"id": WEATHER_BLIZZARD,
			"name": "Метель",
			"start_sec": 480.0,
			"end_sec": 660.0,
			"intensity": 1.0,
			"snow_regrowth_rate": 0.025,
			"melt_bonus": 0.0,
			"particle_scale": 1.85,
			"fog_mult": 0.58,
		},
		{
			"id": WEATHER_SUNNY_THAW,
			"name": "Солнечная оттепель",
			"start_sec": 660.0,
			"end_sec": 840.0,
			"intensity": 0.10,
			"snow_regrowth_rate": 0.0,
			"melt_bonus": 0.25,
			"particle_scale": 0.15,
			"fog_mult": 1.15,
		},
	]


static func get_day_night_presets() -> Array[Dictionary]:
	return [
		{
			"id": TOD_MORNING_FROST,
			"name": "Морозное утро",
			"sun_color": Color(0.95, 0.96, 1.0),
			"sun_energy": 1.08,
			"ambient_color": Color(0.56, 0.70, 0.90),
			"ambient_energy": 0.36,
			"sky_color": Color(0.54, 0.66, 0.82),
			"fog_color": Color(0.68, 0.75, 0.86),
			"exposure": 0.78,
			"sun_pitch_deg": -48.0,
		},
		{
			"id": TOD_NOON_CRISP,
			"name": "Ясный полдень",
			"sun_color": Color(1.0, 0.99, 0.95),
			"sun_energy": 1.25,
			"ambient_color": Color(0.66, 0.78, 0.94),
			"ambient_energy": 0.42,
			"sky_color": Color(0.60, 0.75, 0.92),
			"fog_color": Color(0.75, 0.83, 0.93),
			"exposure": 0.84,
			"sun_pitch_deg": -62.0,
		},
		{
			"id": TOD_GOLDEN_DUSK,
			"name": "Золотой закат",
			"sun_color": Color(1.0, 0.68, 0.40),
			"sun_energy": 0.92,
			"ambient_color": Color(0.54, 0.46, 0.64),
			"ambient_energy": 0.32,
			"sky_color": Color(0.46, 0.38, 0.56),
			"fog_color": Color(0.66, 0.52, 0.58),
			"exposure": 0.76,
			"sun_pitch_deg": -28.0,
		},
		{
			"id": TOD_STARRY_NIGHT,
			"name": "Звёздная ночь",
			"sun_color": Color(0.52, 0.68, 0.96),
			"sun_energy": 0.46,
			"ambient_color": Color(0.24, 0.34, 0.54),
			"ambient_energy": 0.28,
			"sky_color": Color(0.11, 0.16, 0.28),
			"fog_color": Color(0.18, 0.24, 0.38),
			"exposure": 0.72,
			"sun_pitch_deg": -42.0,
		},
	]


func tick(delta: float) -> Dictionary:
	weather_time_sec = fposmod(weather_time_sec + maxf(delta, 0.0), WEATHER_CYCLE_SEC)
	day_time_sec = fposmod(day_time_sec + maxf(delta, 0.0), DAY_NIGHT_CYCLE_SEC)

	var w_info: Dictionary = get_current_weather()
	var new_wid: StringName = w_info["id"] as StringName
	if new_wid != current_weather_id:
		current_weather_id = new_wid
		if EventBus != null:
			EventBus.weather_changed.emit(new_wid, float(w_info["intensity"]))

	var tod_info: Dictionary = get_current_tod_blended()
	current_tod_id = tod_info["id"] as StringName
	return {
		"weather": w_info,
		"tod": tod_info,
	}


func get_current_weather() -> Dictionary:
	for phase in get_weather_phases():
		if weather_time_sec >= float(phase["start_sec"]) and weather_time_sec < float(phase["end_sec"]):
			return phase
	return get_weather_phases()[0]


func get_current_tod_blended() -> Dictionary:
	var presets: Array[Dictionary] = get_day_night_presets()
	var seg_len: float = DAY_NIGHT_CYCLE_SEC / float(presets.size())
	var raw_idx: float = day_time_sec / seg_len
	var idx0: int = int(floor(raw_idx)) % presets.size()
	var idx1: int = (idx0 + 1) % presets.size()
	var blend_t: float = clampf(raw_idx - floor(raw_idx), 0.0, 1.0)
	# Smoothstep over the last 30% of each phase for calm transitions
	var s_t: float = smoothstep(0.70, 1.0, blend_t)

	var p0: Dictionary = presets[idx0]
	var p1: Dictionary = presets[idx1]
	return {
		"id": p0["id"],
		"name": p0["name"],
		"sun_color": (p0["sun_color"] as Color).lerp(p1["sun_color"] as Color, s_t),
		"sun_energy": lerpf(float(p0["sun_energy"]), float(p1["sun_energy"]), s_t),
		"ambient_color": (p0["ambient_color"] as Color).lerp(p1["ambient_color"] as Color, s_t),
		"ambient_energy": lerpf(float(p0["ambient_energy"]), float(p1["ambient_energy"]), s_t),
		"sky_color": (p0["sky_color"] as Color).lerp(p1["sky_color"] as Color, s_t),
		"fog_color": (p0["fog_color"] as Color).lerp(p1["fog_color"] as Color, s_t),
		"exposure": lerpf(float(p0["exposure"]), float(p1["exposure"]), s_t),
		"sun_pitch_deg": lerpf(float(p0["sun_pitch_deg"]), float(p1["sun_pitch_deg"]), s_t),
	}


func cycle_weather_next() -> Dictionary:
	var phases: Array[Dictionary] = get_weather_phases()
	for i in range(phases.size()):
		if phases[i]["id"] == current_weather_id:
			var nxt: Dictionary = phases[(i + 1) % phases.size()]
			weather_time_sec = float(nxt["start_sec"]) + 1.0
			return tick(0.0)["weather"] as Dictionary
	weather_time_sec = 0.0
	return tick(0.0)["weather"] as Dictionary


func cycle_tod_next() -> Dictionary:
	var presets: Array[Dictionary] = get_day_night_presets()
	var seg_len: float = DAY_NIGHT_CYCLE_SEC / float(presets.size())
	var cur_idx: int = int(floor(day_time_sec / seg_len)) % presets.size()
	var next_idx: int = (cur_idx + 1) % presets.size()
	day_time_sec = float(next_idx) * seg_len + 10.0
	return tick(0.0)["tod"] as Dictionary


func apply_to_scene(
	sun_light: DirectionalLight3D,
	world_env: WorldEnvironment,
	snowfall: CPUParticles3D
) -> void:
	var tod: Dictionary = get_current_tod_blended()
	var w: Dictionary = get_current_weather()
	var w_intensity: float = float(w["intensity"])
	var fog_mult: float = float(w["fog_mult"])

	if sun_light != null:
		sun_light.light_color = tod["sun_color"] as Color
		sun_light.light_energy = float(tod["sun_energy"]) * lerpf(1.0, 0.72, w_intensity)
		var rot: Vector3 = sun_light.rotation_degrees
		rot.x = float(tod["sun_pitch_deg"])
		sun_light.rotation_degrees = rot

	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.background_color = tod["sky_color"] as Color
		env.ambient_light_color = tod["ambient_color"] as Color
		env.ambient_light_energy = float(tod["ambient_energy"])
		env.fog_light_color = tod["fog_color"] as Color
		env.tonemap_exposure = float(tod["exposure"])
		env.fog_depth_begin = 34.0 * fog_mult
		env.fog_depth_end = 74.0 * fog_mult

	if snowfall != null:
		var p_scale: float = float(w["particle_scale"])
		snowfall.emitting = p_scale > 0.05
		snowfall.speed_scale = clampf(0.75 + p_scale * 0.65, 0.5, 2.2)
