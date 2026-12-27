class_name WinterLookdev
extends Node
## Mobile-calibrated Day / Dusk Lookdev & Depth Fog controller for Snow Cleaners (Godot 4.8 GL Compatibility).
## Smoothly interpolates between calibrated Day (zero snow whiteout) and cozy Blue-Hour Dusk.

enum LightingPreset {
	DAY,
	DUSK,
}

const TRANSITION_DURATION_SEC: float = 1.4

@export var initial_preset: LightingPreset = LightingPreset.DAY
@export var world_environment_path: NodePath = ^"../WorldEnvironment"
@export var sun_light_path: NodePath = ^"../SunKey"

var current_preset: LightingPreset = LightingPreset.DAY
var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _blend_t: float = 0.0 # 0.0 = DAY, 1.0 = DUSK
var _target_blend: float = 0.0


func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun = get_node_or_null(sun_light_path) as DirectionalLight3D
	apply_preset(initial_preset, true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F5:
			toggle_day_dusk()


func _process(delta: float) -> void:
	if absf(_blend_t - _target_blend) <= 0.0005:
		return
	var step: float = delta / maxf(TRANSITION_DURATION_SEC, 0.05)
	_blend_t = move_toward(_blend_t, _target_blend, step)
	_apply_blended_state(_blend_t)


func toggle_day_dusk() -> void:
	var next_preset := LightingPreset.DUSK if current_preset == LightingPreset.DAY else LightingPreset.DAY
	apply_preset(next_preset, false)


func get_blend_factor() -> float:
	return _blend_t


func apply_preset(preset: LightingPreset, instant: bool = false) -> void:
	current_preset = preset
	_target_blend = 1.0 if preset == LightingPreset.DUSK else 0.0
	if instant or not is_inside_tree():
		_blend_t = _target_blend
		_apply_blended_state(_blend_t)


func _apply_blended_state(t: float) -> void:
	if _world_env == null or _world_env.environment == null:
		return
	var env: Environment = _world_env.environment
	var sky_mat: ProceduralSkyMaterial = null
	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial

	var s: float = smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.35
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR

	# Calibrated Winter Day (t=0, crisp daylight without snow whiteout) -> Cozy Blue-Hour Dusk (t=1)
	# Delicate HDR-peak glow so lantern halos, stove embers, diamond snow glints & aurora shimmer cleanly
	env.glow_enabled = true
	env.glow_hdr_threshold = lerpf(1.06, 0.88, s)
	env.glow_intensity = lerpf(0.38, 0.62, s)
	env.glow_bloom = lerpf(0.12, 0.24, s)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Golden Alpine Morning (warm honey sun + crisp azure shadows) -> Aurora Borealis Night (deep indigo + emerald bounce)
	env.ambient_light_color = Color("#78A4E2").lerp(Color("#1E3E66"), s)
	env.ambient_light_energy = lerpf(0.44, 0.38, s)
	env.fog_light_color = Color("#C2DAF5").lerp(Color("#1C345E"), s)
	env.fog_density = lerpf(0.42, 0.62, s)
	env.fog_depth_begin = lerpf(30.0, 22.0, s)
	env.fog_depth_end = lerpf(170.0, 140.0, s)
	env.tonemap_exposure = lerpf(0.84, 0.96, s)

	if sky_mat != null:
		sky_mat.sky_top_color = Color("#568EDB").lerp(Color("#0E1A38"), s)
		sky_mat.sky_horizon_color = Color("#C8DEF6").lerp(Color("#1E3963"), s)
		sky_mat.ground_bottom_color = Color("#7A9FD4").lerp(Color("#16284A"), s)
		sky_mat.ground_horizon_color = Color("#C8DEF6").lerp(Color("#1E3963"), s)

	if _sun != null:
		_sun.light_color = Color("#FFE8C6").lerp(Color("#6AE0CE"), s)
		_sun.light_energy = lerpf(0.86, 0.46, s)
		_sun.rotation_degrees = Vector3(-42.0, -38.0, 0.0).lerp(Vector3(-54.0, -48.0, 0.0), s)
