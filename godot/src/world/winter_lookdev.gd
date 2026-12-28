class_name WinterLookdev
extends Node
## Continuous 24-hour winter Day/Night cycle (Dawn -> Day -> Golden Hour -> Sunset -> Twilight -> Night).
## Smoothly interpolates sky dome, sun/moon arc rotation, directional light, ambient, depth fog, exposure, and glow.

enum LightingPreset {
	DAWN,
	DAY,
	SUNSET,
	DUSK,
}

const PHASE_HOURS: Array[float] = [6.4, 12.0, 18.8, 23.0]

@export var cycle_enabled: bool = true
@export var cycle_duration_sec: float = 240.0
@export var initial_hour: float = 9.5
@export var world_environment_path: NodePath = ^"../WorldEnvironment"
@export var sun_light_path: NodePath = ^"../SunKey"

var time_of_day: float = 9.5 # 0.0 .. 24.0
var current_preset: LightingPreset = LightingPreset.DAY

var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _night_factor: float = 0.0

# 24-hour keyframes sorted ascending by hour (wraps seamlessly 24 -> 0)
const KEYFRAMES: Array[Dictionary] = [
	{
		"h": 0.0,
		"sky_top": Color("#091226"), "sky_hor": Color("#132342"), "gnd_bot": Color("#0B162C"),
		"amb_col": Color("#1A2F54"), "amb_en": 0.36,
		"fog_col": Color("#12213E"), "fog_den": 0.58, "fog_beg": 24.0, "fog_end": 140.0,
		"sun_col": Color("#7EAEE6"), "sun_en": 0.34,
		"exp": 0.96, "night": 1.0,
	},
	{
		"h": 4.8,
		"sky_top": Color("#142246"), "sky_hor": Color("#383660"), "gnd_bot": Color("#13203E"),
		"amb_col": Color("#2E3A64"), "amb_en": 0.37,
		"fog_col": Color("#2A3054"), "fog_den": 0.54, "fog_beg": 25.0, "fog_end": 146.0,
		"sun_col": Color("#9BB0E0"), "sun_en": 0.32,
		"exp": 0.94, "night": 0.88,
	},
	{
		"h": 6.4, # Dawn
		"sky_top": Color("#3660A4"), "sky_hor": Color("#F3A67C"), "gnd_bot": Color("#46597E"),
		"amb_col": Color("#6F80AA"), "amb_en": 0.42,
		"fog_col": Color("#E2B59E"), "fog_den": 0.46, "fog_beg": 28.0, "fog_end": 160.0,
		"sun_col": Color("#FFB678"), "sun_en": 0.74,
		"exp": 0.88, "night": 0.42,
	},
	{
		"h": 9.0, # Crisp Winter Morning
		"sky_top": Color("#4E88D8"), "sky_hor": Color("#C6DFF7"), "gnd_bot": Color("#789DD2"),
		"amb_col": Color("#78A4E2"), "amb_en": 0.44,
		"fog_col": Color("#C4DCF5"), "fog_den": 0.40, "fog_beg": 30.0, "fog_end": 172.0,
		"sun_col": Color("#FFEBD0"), "sun_en": 0.88,
		"exp": 0.84, "night": 0.05,
	},
	{
		"h": 13.0, # Bright Noon (calibrated, zero snow whiteout)
		"sky_top": Color("#4480D4"), "sky_hor": Color("#CCE2F8"), "gnd_bot": Color("#7DA2D6"),
		"amb_col": Color("#7CA8E4"), "amb_en": 0.46,
		"fog_col": Color("#C8E0F7"), "fog_den": 0.38, "fog_beg": 32.0, "fog_end": 178.0,
		"sun_col": Color("#FFF4E4"), "sun_en": 0.94,
		"exp": 0.83, "night": 0.0,
	},
	{
		"h": 17.2, # Golden Hour
		"sky_top": Color("#3C6AB0"), "sky_hor": Color("#F0A872"), "gnd_bot": Color("#546B92"),
		"amb_col": Color("#7886AE"), "amb_en": 0.43,
		"fog_col": Color("#E0B296"), "fog_den": 0.45, "fog_beg": 28.0, "fog_end": 162.0,
		"sun_col": Color("#FFBA72"), "sun_en": 0.82,
		"exp": 0.87, "night": 0.28,
	},
	{
		"h": 18.8, # Sunset
		"sky_top": Color("#243A72"), "sky_hor": Color("#E67856"), "gnd_bot": Color("#2E3558"),
		"amb_col": Color("#5A5982"), "amb_en": 0.40,
		"fog_col": Color("#9E6674"), "fog_den": 0.52, "fog_beg": 26.0, "fog_end": 150.0,
		"sun_col": Color("#FF8852"), "sun_en": 0.56,
		"exp": 0.91, "night": 0.65,
	},
	{
		"h": 20.5, # Blue-Hour Twilight
		"sky_top": Color("#12224A"), "sky_hor": Color("#284072"), "gnd_bot": Color("#142444"),
		"amb_col": Color("#223B66"), "amb_en": 0.38,
		"fog_col": Color("#1C345E"), "fog_den": 0.58, "fog_beg": 24.0, "fog_end": 142.0,
		"sun_col": Color("#76A2E2"), "sun_en": 0.38,
		"exp": 0.95, "night": 0.92,
	},
	{
		"h": 22.0, # Night
		"sky_top": Color("#0A142A"), "sky_hor": Color("#152646"), "gnd_bot": Color("#0C1830"),
		"amb_col": Color("#1B3156"), "amb_en": 0.36,
		"fog_col": Color("#132342"), "fog_den": 0.58, "fog_beg": 24.0, "fog_end": 140.0,
		"sun_col": Color("#7EAEE6"), "sun_en": 0.34,
		"exp": 0.96, "night": 1.0,
	},
]


func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun = get_node_or_null(sun_light_path) as DirectionalLight3D
	time_of_day = fposmod(initial_hour, 24.0)
	_apply_time_of_day(time_of_day)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F5:
			toggle_day_dusk()


func _process(delta: float) -> void:
	if not cycle_enabled or cycle_duration_sec <= 1.0:
		return
	time_of_day = fposmod(time_of_day + (delta / cycle_duration_sec) * 24.0, 24.0)
	_apply_time_of_day(time_of_day)


func set_time_of_day(hour: float) -> void:
	time_of_day = fposmod(hour, 24.0)
	_apply_time_of_day(time_of_day)


func set_cycle_enabled(enabled: bool) -> void:
	cycle_enabled = enabled


func get_blend_factor() -> float:
	return _night_factor


func get_phase_name() -> String:
	if time_of_day >= 5.2 and time_of_day < 8.0:
		return "Рассвет"
	elif time_of_day >= 8.0 and time_of_day < 17.0:
		return "День"
	elif time_of_day >= 17.0 and time_of_day < 20.2:
		return "Закат"
	return "Ночь"


func toggle_day_dusk() -> void:
	# Advance to the next major phase: Dawn -> Day -> Sunset -> Night -> Dawn
	if time_of_day >= 5.2 and time_of_day < 8.0:
		set_time_of_day(12.0)
	elif time_of_day >= 8.0 and time_of_day < 17.0:
		set_time_of_day(18.8)
	elif time_of_day >= 17.0 and time_of_day < 20.2:
		set_time_of_day(23.0)
	else:
		set_time_of_day(6.4)


func apply_preset(preset: LightingPreset, _instant: bool = false) -> void:
	current_preset = preset
	match preset:
		LightingPreset.DAWN:
			set_time_of_day(6.4)
		LightingPreset.DAY:
			set_time_of_day(12.0)
		LightingPreset.SUNSET:
			set_time_of_day(18.8)
		LightingPreset.DUSK:
			set_time_of_day(23.0)


func _sync_preset_enum() -> void:
	if time_of_day >= 5.2 and time_of_day < 8.0:
		current_preset = LightingPreset.DAWN
	elif time_of_day >= 8.0 and time_of_day < 17.0:
		current_preset = LightingPreset.DAY
	elif time_of_day >= 17.0 and time_of_day < 20.2:
		current_preset = LightingPreset.SUNSET
	else:
		current_preset = LightingPreset.DUSK


func _apply_time_of_day(h: float) -> void:
	_sync_preset_enum()
	var n: int = KEYFRAMES.size()
	var idx_a: int = n - 1
	var idx_b: int = 0
	for i in range(n):
		if float(KEYFRAMES[i]["h"]) <= h:
			idx_a = i
			idx_b = (i + 1) % n
	var ka: Dictionary = KEYFRAMES[idx_a]
	var kb: Dictionary = KEYFRAMES[idx_b]
	var ha: float = float(ka["h"])
	var hb: float = float(kb["h"])
	var span: float = (hb - ha) if hb > ha else (24.0 - ha + hb)
	var elapsed: float = (h - ha) if h >= ha else (24.0 - ha + h)
	var raw_t: float = clampf(elapsed / maxf(span, 0.001), 0.0, 1.0)
	var s: float = smoothstep(0.0, 1.0, raw_t)

	_night_factor = lerpf(float(ka["night"]), float(kb["night"]), s)

	if _world_env == null or _world_env.environment == null:
		return
	var env: Environment = _world_env.environment
	var sky_mat: ProceduralSkyMaterial = null
	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.35
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR

	env.glow_enabled = true
	env.glow_hdr_threshold = lerpf(1.06, 0.88, _night_factor)
	env.glow_intensity = lerpf(0.36, 0.62, _night_factor)
	env.glow_bloom = lerpf(0.10, 0.24, _night_factor)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.ambient_light_color = (ka["amb_col"] as Color).lerp(kb["amb_col"] as Color, s)
	env.ambient_light_energy = lerpf(float(ka["amb_en"]), float(kb["amb_en"]), s)
	env.fog_light_color = (ka["fog_col"] as Color).lerp(kb["fog_col"] as Color, s)
	env.fog_density = lerpf(float(ka["fog_den"]), float(kb["fog_den"]), s)
	env.fog_depth_begin = lerpf(float(ka["fog_beg"]), float(kb["fog_beg"]), s)
	env.fog_depth_end = lerpf(float(ka["fog_end"]), float(kb["fog_end"]), s)
	env.tonemap_exposure = lerpf(float(ka["exp"]), float(kb["exp"]), s)

	var sky_hor: Color = (ka["sky_hor"] as Color).lerp(kb["sky_hor"] as Color, s)
	if sky_mat != null:
		sky_mat.sky_top_color = (ka["sky_top"] as Color).lerp(kb["sky_top"] as Color, s)
		sky_mat.sky_horizon_color = sky_hor
		sky_mat.ground_bottom_color = (ka["gnd_bot"] as Color).lerp(kb["gnd_bot"] as Color, s)
		sky_mat.ground_horizon_color = sky_hor

	if _sun != null:
		var base_energy: float = lerpf(float(ka["sun_en"]), float(kb["sun_en"]), s)
		_sun.light_color = (ka["sun_col"] as Color).lerp(kb["sun_col"] as Color, s)

		# Sun travels across the sky from 05:30 to 19:30; Moon takes over smoothly from 19:30 to 05:30
		var is_day_arc: bool = (h >= 5.5 and h <= 19.5)
		var arc_u: float = 0.0
		var elev_deg: float = -35.0
		var yaw_deg: float = -38.0
		var horizon_fade: float = 1.0
		if is_day_arc:
			arc_u = clampf((h - 5.5) / 14.0, 0.0, 1.0)
			elev_deg = -lerpf(14.0, 58.0, sin(arc_u * PI))
			yaw_deg = lerpf(-112.0, 112.0, arc_u)
			horizon_fade = clampf(sin(arc_u * PI) * 4.5, 0.18, 1.0)
		else:
			var night_h: float = (h - 19.5) if h > 19.5 else (h + 4.5)
			arc_u = clampf(night_h / 10.0, 0.0, 1.0)
			elev_deg = -lerpf(18.0, 48.0, sin(arc_u * PI))
			yaw_deg = lerpf(-85.0, 85.0, arc_u)
			horizon_fade = clampf(sin(arc_u * PI) * 4.0, 0.25, 1.0)

		_sun.light_energy = base_energy * horizon_fade
		_sun.rotation_degrees = Vector3(elev_deg, yaw_deg, 0.0)
