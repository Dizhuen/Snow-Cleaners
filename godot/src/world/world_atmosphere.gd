class_name WorldAtmosphere
extends RefCounted
## Dynamic Weather (14-minute cycle) and Day-Night Filmic Lighting (12-minute cycle)
## for the seamless 192x192 m winter city.
## Drives DirectionalLight3D, ProceduralSkyMaterial + exponential fog, global shader
## uniform `tod_night_factor` (for warm glowing windows/streetlamps/headlights),
## wind gust vectors, blizzard snow regrowth, and sunny thaw melt bonuses.

const WEATHER_CALM: StringName = &"calm"
const WEATHER_FLURRY: StringName = &"flurry"
const WEATHER_BLIZZARD: StringName = &"blizzard"
const WEATHER_SUNNY_THAW: StringName = &"sunny_thaw"

const WEATHER_CYCLE_DURATION_SEC: float = 840.0 # 14 minutes
const DAY_NIGHT_CYCLE_DURATION_SEC: float = 720.0 # 12 minutes

const TOD_MORNING_FROST: StringName = &"morning_frost"
const TOD_NOON_CRISP: StringName = &"noon_crisp"
const TOD_GOLDEN_DUSK: StringName = &"golden_dusk"
const TOD_STARRY_NIGHT: StringName = &"starry_night"

const WEATHER_PHASES: Array[Dictionary] = [
	{
		"id": WEATHER_CALM,
		"name": "Штиль",
		"duration_sec": 240.0,
		"intensity": 0.15,
		"snow_particle_scale": 0.45,
		"fog_distance_mult": 1.15,
		"fog_density": 0.0065,
		"wind_strength": 0.0,
		"snow_regrowth_rate": 0.0,
		"melt_bonus": 0.0,
	},
	{
		"id": WEATHER_FLURRY,
		"name": "Снегопад",
		"duration_sec": 240.0,
		"intensity": 0.55,
		"snow_particle_scale": 1.0,
		"fog_distance_mult": 0.90,
		"fog_density": 0.0125,
		"wind_strength": 0.38,
		"snow_regrowth_rate": 0.015,
		"melt_bonus": 0.0,
	},
	{
		"id": WEATHER_BLIZZARD,
		"name": "Метель",
		"duration_sec": 180.0,
		"intensity": 1.0,
		"snow_particle_scale": 1.95,
		"fog_distance_mult": 0.56,
		"fog_density": 0.026,
		"wind_strength": 1.0,
		"snow_regrowth_rate": 0.06,
		"melt_bonus": 0.0,
	},
	{
		"id": WEATHER_SUNNY_THAW,
		"name": "Солнечная оттепель",
		"duration_sec": 180.0,
		"intensity": 0.10,
		"snow_particle_scale": 0.15,
		"fog_distance_mult": 1.35,
		"fog_density": 0.0042,
		"wind_strength": 0.08,
		"snow_regrowth_rate": 0.0,
		"melt_bonus": 0.25,
	},
]

const TOD_PRESETS: Array[Dictionary] = [
	{
		"id": TOD_MORNING_FROST,
		"name": "Морозное утро",
		"sun_color": Color(1.0, 0.93, 0.84, 1.0),
		"sun_energy": 1.32,
		"sun_pitch_deg": -38.0,
		"sun_yaw_deg": -48.0,
		"ambient_color": Color(0.58, 0.72, 0.92, 1.0),
		"ambient_energy": 0.62,
		"fog_color": Color(0.76, 0.85, 0.96, 1.0),
		"sky_top": Color(0.36, 0.56, 0.84, 1.0),
		"sky_horizon": Color(0.84, 0.89, 0.96, 1.0),
		"night_factor": 0.12,
	},
	{
		"id": TOD_NOON_CRISP,
		"name": "Ясный полдень",
		"sun_color": Color(1.0, 0.98, 0.94, 1.0),
		"sun_energy": 1.50,
		"sun_pitch_deg": -56.0,
		"sun_yaw_deg": -12.0,
		"ambient_color": Color(0.66, 0.78, 0.95, 1.0),
		"ambient_energy": 0.72,
		"fog_color": Color(0.82, 0.89, 0.98, 1.0),
		"sky_top": Color(0.28, 0.54, 0.88, 1.0),
		"sky_horizon": Color(0.82, 0.91, 0.99, 1.0),
		"night_factor": 0.0,
	},
	{
		"id": TOD_GOLDEN_DUSK,
		"name": "Золотой закат",
		"sun_color": Color(1.0, 0.70, 0.42, 1.0),
		"sun_energy": 1.08,
		"sun_pitch_deg": -22.0,
		"sun_yaw_deg": 52.0,
		"ambient_color": Color(0.42, 0.40, 0.60, 1.0),
		"ambient_energy": 0.48,
		"fog_color": Color(0.62, 0.54, 0.66, 1.0),
		"sky_top": Color(0.24, 0.28, 0.54, 1.0),
		"sky_horizon": Color(0.95, 0.64, 0.44, 1.0),
		"night_factor": 0.58,
	},
	{
		"id": TOD_STARRY_NIGHT,
		"name": "Звёздная ночь",
		"sun_color": Color(0.58, 0.74, 1.0, 1.0),
		"sun_energy": 0.36,
		"sun_pitch_deg": -44.0,
		"sun_yaw_deg": 130.0,
		"ambient_color": Color(0.20, 0.28, 0.46, 1.0),
		"ambient_energy": 0.38,
		"fog_color": Color(0.11, 0.16, 0.28, 1.0),
		"sky_top": Color(0.05, 0.08, 0.18, 1.0),
		"sky_horizon": Color(0.14, 0.21, 0.36, 1.0),
		"night_factor": 1.0,
	},
]

var weather_time_sec: float = 0.0
var day_time_sec: float = 0.0
var _current_weather_id: StringName = WEATHER_CALM
var _current_tod_id: StringName = TOD_MORNING_FROST
var _wind_clock_sec: float = 0.0


static func get_weather_phases() -> Array[Dictionary]:
	return WEATHER_PHASES


static func get_tod_presets() -> Array[Dictionary]:
	return TOD_PRESETS


static func get_day_night_presets() -> Array[Dictionary]:
	return TOD_PRESETS


func reset() -> void:
	weather_time_sec = 0.0
	day_time_sec = 0.0
	_wind_clock_sec = 0.0
	_current_weather_id = WEATHER_CALM
	_current_tod_id = TOD_MORNING_FROST


func tick(delta: float) -> Dictionary:
	if delta > 0.0:
		weather_time_sec = fposmod(weather_time_sec + delta, WEATHER_CYCLE_DURATION_SEC)
		day_time_sec = fposmod(day_time_sec + delta, DAY_NIGHT_CYCLE_DURATION_SEC)
		_wind_clock_sec += delta

	var w_info: Dictionary = get_current_weather()
	var w_id: StringName = w_info["id"] as StringName
	var weather_changed: bool = (w_id != _current_weather_id)
	if weather_changed:
		_current_weather_id = w_id
		EventBus.weather_changed.emit(w_id)

	var tod_info: Dictionary = get_current_tod_blended()
	_current_tod_id = tod_info["id"] as StringName

	return {
		"weather": w_info,
		"tod": tod_info,
		"weather_changed": weather_changed,
		"wind_vector": get_wind_vector(),
		"night_factor": float(tod_info.get("night_factor", 0.0)),
		"melt_multiplier": get_melt_multiplier(),
	}


func get_current_weather() -> Dictionary:
	var acc: float = 0.0
	for phase in WEATHER_PHASES:
		var dur: float = float(phase["duration_sec"])
		if weather_time_sec < acc + dur:
			return phase
		acc += dur
	return WEATHER_PHASES[0]


func get_current_weather_id() -> StringName:
	return get_current_weather()["id"] as StringName


func get_current_tod_id() -> StringName:
	return get_current_tod_blended()["id"] as StringName


func get_night_factor() -> float:
	return float(get_current_tod_blended().get("night_factor", 0.0))


func get_melt_multiplier() -> float:
	var w: Dictionary = get_current_weather()
	return 1.0 + float(w.get("melt_bonus", 0.0))


func get_wind_vector() -> Vector3:
	var w: Dictionary = get_current_weather()
	var strength: float = float(w.get("wind_strength", 0.0))
	if strength <= 0.001:
		return Vector3.ZERO
	var ang: float = 0.45 + 0.25 * sin(_wind_clock_sec * 0.12)
	var gust: float = 0.78 + 0.22 * sin(_wind_clock_sec * 0.65)
	var mag: float = strength * gust
	return Vector3(cos(ang) * mag, 0.0, sin(ang) * mag)


func set_weather_phase(weather_id: StringName) -> bool:
	var acc: float = 0.0
	for phase in WEATHER_PHASES:
		if phase["id"] == weather_id:
			weather_time_sec = acc + 1.0
			_current_weather_id = weather_id
			EventBus.weather_changed.emit(weather_id)
			return true
		acc += float(phase["duration_sec"])
	return false


func cycle_weather_next() -> Dictionary:
	var cur: StringName = get_current_weather_id()
	for i in range(WEATHER_PHASES.size()):
		if WEATHER_PHASES[i]["id"] == cur:
			var next_id: StringName = WEATHER_PHASES[(i + 1) % WEATHER_PHASES.size()]["id"] as StringName
			set_weather_phase(next_id)
			return get_current_weather()
	return get_current_weather()


func set_tod_preset(tod_id: StringName) -> bool:
	var seg_len: float = DAY_NIGHT_CYCLE_DURATION_SEC / float(TOD_PRESETS.size())
	for i in range(TOD_PRESETS.size()):
		if TOD_PRESETS[i]["id"] == tod_id:
			day_time_sec = float(i) * seg_len + 1.0
			_current_tod_id = tod_id
			return true
	return false


func cycle_tod_next() -> Dictionary:
	var cur: StringName = get_current_tod_id()
	for i in range(TOD_PRESETS.size()):
		if TOD_PRESETS[i]["id"] == cur:
			var next_id: StringName = TOD_PRESETS[(i + 1) % TOD_PRESETS.size()]["id"] as StringName
			set_tod_preset(next_id)
			return get_current_tod_blended()
	return get_current_tod_blended()


func get_current_tod_blended() -> Dictionary:
	var count: int = TOD_PRESETS.size()
	var seg_len: float = DAY_NIGHT_CYCLE_DURATION_SEC / float(count)
	var idx: int = int(floor(day_time_sec / seg_len)) % count
	var next_idx: int = (idx + 1) % count
	var blend_t: float = fposmod(day_time_sec, seg_len) / seg_len
	var smooth_t: float = smoothstep(0.65, 1.0, blend_t)

	var p0: Dictionary = TOD_PRESETS[idx]
	var p1: Dictionary = TOD_PRESETS[next_idx]
	return {
		"id": p0["id"],
		"name": p0["name"],
		"sun_color": (p0["sun_color"] as Color).lerp(p1["sun_color"] as Color, smooth_t),
		"sun_energy": lerpf(float(p0["sun_energy"]), float(p1["sun_energy"]), smooth_t),
		"sun_pitch_deg": lerpf(float(p0["sun_pitch_deg"]), float(p1["sun_pitch_deg"]), smooth_t),
		"sun_yaw_deg": lerpf(float(p0["sun_yaw_deg"]), float(p1["sun_yaw_deg"]), smooth_t),
		"ambient_color": (p0["ambient_color"] as Color).lerp(p1["ambient_color"] as Color, smooth_t),
		"ambient_energy": lerpf(float(p0["ambient_energy"]), float(p1["ambient_energy"]), smooth_t),
		"fog_color": (p0["fog_color"] as Color).lerp(p1["fog_color"] as Color, smooth_t),
		"sky_top": (p0["sky_top"] as Color).lerp(p1["sky_top"] as Color, smooth_t),
		"sky_horizon": (p0["sky_horizon"] as Color).lerp(p1["sky_horizon"] as Color, smooth_t),
		"night_factor": lerpf(float(p0["night_factor"]), float(p1["night_factor"]), smooth_t),
	}


## Applies current atmosphere state directly to live scene nodes (DirectionalLight3D,
## WorldEnvironment, global night-glow shader uniform, and optional legacy CPUParticles3D).
func apply_to_scene(
	sun_light: DirectionalLight3D,
	world_env: WorldEnvironment,
	snowfall: CPUParticles3D = null
) -> void:
	var tod: Dictionary = get_current_tod_blended()
	var weather: Dictionary = get_current_weather()
	var night_factor: float = float(tod["night_factor"])

	# Push global shader uniform so all city windows, streetlamps, and headlights glow at dusk/night
	if RenderingServer != null:
		RenderingServer.global_shader_parameter_set(&"tod_night_factor", night_factor)

	if sun_light != null:
		sun_light.light_color = tod["sun_color"] as Color
		var w_energy_mult: float = 0.72 if weather["id"] == WEATHER_BLIZZARD else (1.10 if weather["id"] == WEATHER_SUNNY_THAW else 1.0)
		sun_light.light_energy = float(tod["sun_energy"]) * w_energy_mult
		sun_light.rotation_degrees = Vector3(float(tod["sun_pitch_deg"]), float(tod["sun_yaw_deg"]), 0.0)

	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.ambient_light_color = tod["ambient_color"] as Color
		env.ambient_light_energy = float(tod["ambient_energy"])
		var fog_col: Color = tod["fog_color"] as Color
		if weather["id"] == WEATHER_BLIZZARD:
			fog_col = fog_col.lerp(Color(0.84, 0.90, 0.98, 1.0), 0.35 * (1.0 - night_factor * 0.6))
		env.fog_light_color = fog_col
		env.background_color = fog_col
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = float(weather.get("fog_density", 0.008)) * lerpf(1.0, 1.25, night_factor)

		# Update ProceduralSkyMaterial if attached
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
			sky_mat.sky_top_color = tod["sky_top"] as Color
			sky_mat.sky_horizon_color = tod["sky_horizon"] as Color
			sky_mat.ground_horizon_color = fog_col
			sky_mat.ground_bottom_color = fog_col.darkened(0.28)

	if snowfall != null:
		var scale_f: float = float(weather["snow_particle_scale"])
		snowfall.emitting = scale_f > 0.05
		snowfall.speed_scale = clampf(0.55 + scale_f * 0.65, 0.4, 2.2)


func serialize() -> Dictionary:
	return {
		"weather_time_sec": weather_time_sec,
		"day_time_sec": day_time_sec,
	}


func deserialize(data: Dictionary) -> void:
	if data.is_empty():
		return
	weather_time_sec = fposmod(float(data.get("weather_time_sec", 0.0)), WEATHER_CYCLE_DURATION_SEC)
	day_time_sec = fposmod(float(data.get("day_time_sec", 0.0)), DAY_NIGHT_CYCLE_DURATION_SEC)
	_current_weather_id = get_current_weather_id()
	_current_tod_id = get_current_tod_id()
