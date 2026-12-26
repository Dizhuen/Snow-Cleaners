class_name AtmosphereRig3D
extends Node3D
## Camera-anchored multi-layer atmospheric weather rig + capped dynamic night-light pool.
## Keeps smooth per-frame camera tracking across the entire 192x192 m city (zero 5 Hz snapping),
## drives Near/Mid snowfall + Blizzard horizontal wind-gust streaks + Sunny Thaw sparkles,
## and activates up to MAX_ACTIVE_LIGHTS (6) warm OmniLight3D nodes nearest the camera at dusk/night.

const MAX_ACTIVE_LIGHTS: int = 6

var _near_snow: GPUParticles3D = null
var _mid_snow: GPUParticles3D = null
var _wind_streaks: GPUParticles3D = null
var _thaw_sparkles: GPUParticles3D = null

var _near_mat: ParticleProcessMaterial = null
var _mid_mat: ParticleProcessMaterial = null
var _wind_mat: ParticleProcessMaterial = null

var _light_pool: Array[OmniLight3D] = []
var _light_anchors: Array[Dictionary] = [] # {"sector": Vector2i, "pos": Vector3, "kind": StringName}
var _light_sort_timer: float = 0.0
var _last_night_factor: float = 0.0


func _ready() -> void:
	_build_weather_layers()
	_build_light_pool()


func register_light_anchor(sector: Vector2i, pos: Vector3, kind: StringName = &"lamp") -> void:
	for a in _light_anchors:
		if (a["pos"] as Vector3).distance_squared_to(pos) < 1.0:
			return
	_light_anchors.append({
		"sector": sector,
		"pos": pos,
		"kind": kind,
	})


func unregister_sector_anchors(sector: Vector2i) -> void:
	var kept: Array[Dictionary] = []
	for a in _light_anchors:
		if a["sector"] != sector:
			kept.append(a)
	_light_anchors = kept


func get_active_light_count() -> int:
	var cnt: int = 0
	for l in _light_pool:
		if l.visible and l.light_energy > 0.01:
			cnt += 1
	return cnt


func update_rig(delta: float, focus_pos: Vector3, atmo_state: Dictionary) -> void:
	# Smooth camera/player XZ anchor every frame so weather fills the whole 192x192m city
	global_position = Vector3(focus_pos.x, 0.0, focus_pos.z)

	var weather: Dictionary = atmo_state.get("weather", {}) as Dictionary
	var w_id: StringName = weather.get("id", WorldAtmosphere.WEATHER_CALM) as StringName
	var wind: Vector3 = atmo_state.get("wind_vector", Vector3.ZERO) as Vector3
	var night_factor: float = float(atmo_state.get("night_factor", 0.0))
	_last_night_factor = night_factor

	var snow_scale: float = float(weather.get("snow_particle_scale", 0.5))
	if _near_snow != null and _near_mat != null:
		_near_snow.emitting = snow_scale > 0.10
		_near_snow.amount_ratio = clampf(snow_scale * 0.65, 0.15, 1.0)
		_near_mat.gravity = Vector3(wind.x * 5.5, -2.4 - wind.length() * 1.1, wind.z * 5.5)

	if _mid_snow != null and _mid_mat != null:
		_mid_snow.emitting = snow_scale > 0.25
		_mid_snow.amount_ratio = clampf(snow_scale * 0.55, 0.15, 1.0)
		_mid_mat.gravity = Vector3(wind.x * 7.0, -2.8 - wind.length() * 1.4, wind.z * 7.0)

	if _wind_streaks != null and _wind_mat != null:
		var is_windy: bool = (w_id == WorldAtmosphere.WEATHER_BLIZZARD or wind.length() > 0.35)
		_wind_streaks.emitting = is_windy
		_wind_streaks.amount_ratio = 1.0 if w_id == WorldAtmosphere.WEATHER_BLIZZARD else 0.45
		_wind_mat.gravity = Vector3(wind.x * 16.0, -1.6, wind.z * 16.0)

	if _thaw_sparkles != null:
		_thaw_sparkles.emitting = (w_id == WorldAtmosphere.WEATHER_SUNNY_THAW)

	# Re-sort capped OmniLight3D pool at 4 Hz
	_light_sort_timer += delta
	if _light_sort_timer >= 0.25:
		_light_sort_timer = 0.0
		_update_light_pool(focus_pos, night_factor)


func _update_light_pool(focus_pos: Vector3, night_factor: float) -> void:
	if _light_pool.is_empty():
		return
	var night_intensity: float = smoothstep(0.15, 0.85, night_factor)
	if night_intensity <= 0.01 or _light_anchors.is_empty():
		for l in _light_pool:
			l.visible = false
			l.light_energy = 0.0
		return

	# Find up to MAX_ACTIVE_LIGHTS nearest anchors without allocating large arrays
	var scored: Array[Dictionary] = []
	for a in _light_anchors:
		var p: Vector3 = a["pos"] as Vector3
		var dx: float = p.x - focus_pos.x
		var dz: float = p.z - focus_pos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq <= 48.0 * 48.0:
			scored.append({"d_sq": d_sq, "pos": p, "kind": a["kind"]})
	scored.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["d_sq"]) < float(y["d_sq"]))

	var active_n: int = mini(MAX_ACTIVE_LIGHTS, scored.size())
	for i in range(_light_pool.size()):
		var light: OmniLight3D = _light_pool[i]
		if i < active_n:
			var rec: Dictionary = scored[i]
			var is_furnace: bool = (rec["kind"] == &"furnace")
			light.global_position = rec["pos"] as Vector3
			light.light_color = Color(1.0, 0.68, 0.34) if is_furnace else Color(1.0, 0.84, 0.56)
			light.light_energy = (1.9 if is_furnace else 1.45) * night_intensity
			light.omni_range = 10.5 if is_furnace else 11.5
			light.visible = true
		else:
			light.visible = false
			light.light_energy = 0.0


func _build_weather_layers() -> void:
	var flake_mat := StandardMaterial3D.new()
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flake_mat.albedo_color = Color(0.95, 0.98, 1.0, 0.85)
	flake_mat.no_depth_test = false

	var near_quad := QuadMesh.new()
	near_quad.size = Vector2(0.11, 0.11)
	near_quad.material = flake_mat

	_near_mat = ParticleProcessMaterial.new()
	_near_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_near_mat.emission_box_extents = Vector3(14.0, 6.0, 14.0)
	_near_mat.gravity = Vector3(0.0, -2.4, 0.0)
	_near_mat.initial_velocity_min = 0.2
	_near_mat.initial_velocity_max = 0.8
	_near_snow = GPUParticles3D.new()
	_near_snow.name = "NearSnowfall"
	_near_snow.position = Vector3(0.0, 7.5, 0.0)
	_near_snow.amount = 140
	_near_snow.lifetime = 3.2
	_near_snow.local_coords = false
	_near_snow.process_material = _near_mat
	_near_snow.draw_pass_1 = near_quad
	_near_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_near_snow)

	var mid_mat_vis := flake_mat.duplicate() as StandardMaterial3D
	mid_mat_vis.albedo_color = Color(0.90, 0.95, 1.0, 0.45)
	var mid_quad := QuadMesh.new()
	mid_quad.size = Vector2(0.16, 0.16)
	mid_quad.material = mid_mat_vis

	_mid_mat = ParticleProcessMaterial.new()
	_mid_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_mid_mat.emission_box_extents = Vector3(28.0, 9.0, 28.0)
	_mid_mat.gravity = Vector3(0.0, -2.8, 0.0)
	_mid_snow = GPUParticles3D.new()
	_mid_snow.name = "MidSnowfall"
	_mid_snow.position = Vector3(0.0, 10.0, 0.0)
	_mid_snow.amount = 160
	_mid_snow.lifetime = 4.6
	_mid_snow.local_coords = false
	_mid_snow.process_material = _mid_mat
	_mid_snow.draw_pass_1 = mid_quad
	_mid_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mid_snow)

	# Horizontal wind-gust snow streaks for Blizzards
	var streak_vis := StandardMaterial3D.new()
	streak_vis.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_vis.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_vis.albedo_color = Color(0.92, 0.96, 1.0, 0.55)
	streak_vis.cull_mode = BaseMaterial3D.CULL_DISABLED
	var streak_quad := QuadMesh.new()
	streak_quad.size = Vector2(0.05, 0.95)
	streak_quad.material = streak_vis

	_wind_mat = ParticleProcessMaterial.new()
	_wind_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_wind_mat.emission_box_extents = Vector3(22.0, 4.5, 22.0)
	_wind_mat.gravity = Vector3(12.0, -1.6, 5.0)
	_wind_mat.particle_flag_align_y = true
	_wind_streaks = GPUParticles3D.new()
	_wind_streaks.name = "BlizzardWindStreaks"
	_wind_streaks.position = Vector3(0.0, 4.0, 0.0)
	_wind_streaks.amount = 96
	_wind_streaks.lifetime = 1.4
	_wind_streaks.local_coords = false
	_wind_streaks.emitting = false
	_wind_streaks.process_material = _wind_mat
	_wind_streaks.draw_pass_1 = streak_quad
	_wind_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wind_streaks)

	# Sunny Thaw ground-hugging sparkling melt glints
	var sparkle_vis := StandardMaterial3D.new()
	sparkle_vis.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sparkle_vis.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sparkle_vis.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sparkle_vis.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sparkle_vis.albedo_color = Color(1.0, 0.96, 0.78, 0.85)
	var sparkle_quad := QuadMesh.new()
	sparkle_quad.size = Vector2(0.08, 0.08)
	sparkle_quad.material = sparkle_vis

	var sp_mat := ParticleProcessMaterial.new()
	sp_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp_mat.emission_box_extents = Vector3(16.0, 0.4, 16.0)
	sp_mat.gravity = Vector3(0.0, 0.25, 0.0)
	_thaw_sparkles = GPUParticles3D.new()
	_thaw_sparkles.name = "ThawSparkles"
	_thaw_sparkles.position = Vector3(0.0, 0.45, 0.0)
	_thaw_sparkles.amount = 56
	_thaw_sparkles.lifetime = 1.6
	_thaw_sparkles.local_coords = false
	_thaw_sparkles.emitting = false
	_thaw_sparkles.process_material = sp_mat
	_thaw_sparkles.draw_pass_1 = sparkle_quad
	_thaw_sparkles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_thaw_sparkles)


func _build_light_pool() -> void:
	for i in range(MAX_ACTIVE_LIGHTS):
		var light := OmniLight3D.new()
		light.name = "CityNightLight_%02d" % i
		light.shadow_enabled = false
		light.omni_attenuation = 1.6
		light.omni_range = 11.0
		light.light_energy = 0.0
		light.visible = false
		add_child(light)
		_light_pool.append(light)
