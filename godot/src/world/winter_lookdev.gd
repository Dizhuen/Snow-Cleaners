class_name WinterLookdev
extends Node
## Mobile-calibrated Day / Dusk Lookdev & Depth Fog controller for Snow Cleaners (Godot 4.8 GL Compatibility).
## Matches Phase 4 Blender EEVEE Lookdev presets with zero dynamic OmniLight3D overhead.

enum LightingPreset {
	DAY,
	DUSK,
}

@export var initial_preset: LightingPreset = LightingPreset.DAY
@export var world_environment_path: NodePath = ^"../WorldEnvironment"
@export var sun_light_path: NodePath = ^"../SunKey"

var current_preset: LightingPreset = LightingPreset.DAY
var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null


func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun = get_node_or_null(sun_light_path) as DirectionalLight3D
	apply_preset(initial_preset)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F5:
			toggle_day_dusk()


func toggle_day_dusk() -> void:
	var next_preset := LightingPreset.DUSK if current_preset == LightingPreset.DAY else LightingPreset.DAY
	apply_preset(next_preset)


func apply_preset(preset: LightingPreset) -> void:
	current_preset = preset
	if _world_env == null or _world_env.environment == null:
		return
	var env: Environment = _world_env.environment
	var sky_mat: ProceduralSkyMaterial = null
	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.35

	if preset == LightingPreset.DAY:
		# Crisp Winter Day: warm sun + cool sky-blue shadows (#8EAEE0), light aerial haze
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#90BAF0")
		env.ambient_light_energy = 0.62
		env.fog_light_color = Color("#C4DCF5")
		env.fog_density = 0.55
		env.fog_depth_begin = 26.0
		env.fog_depth_end = 165.0
		env.tonemap_exposure = 1.0

		if sky_mat:
			sky_mat.sky_top_color = Color("#7AAAE8")
			sky_mat.sky_horizon_color = Color("#C4DCF5")
			sky_mat.ground_bottom_color = Color("#8EAEE0")
			sky_mat.ground_horizon_color = Color("#C4DCF5")

		if _sun:
			_sun.light_color = Color("#FFF4E0")
			_sun.light_energy = 1.35
			_sun.rotation_degrees = Vector3(-44.0, -40.0, 0.0)
	else:
		# Cozy Blue-Hour Dusk: deep indigo shadows + warm emissive windows/hearth/lamps pop
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#2B4170")
		env.ambient_light_energy = 0.50
		env.fog_light_color = Color("#314773")
		env.fog_density = 0.72
		env.fog_depth_begin = 22.0
		env.fog_depth_end = 145.0
		env.tonemap_exposure = 1.12

		if sky_mat:
			sky_mat.sky_top_color = Color("#1B2A4D")
			sky_mat.sky_horizon_color = Color("#314773")
			sky_mat.ground_bottom_color = Color("#233359")
			sky_mat.ground_horizon_color = Color("#314773")

		if _sun:
			_sun.light_color = Color("#7DA4E6")
			_sun.light_energy = 0.55
			_sun.rotation_degrees = Vector3(-56.0, -52.0, 0.0)
