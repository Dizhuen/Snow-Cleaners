class_name HelperActor3D
extends Node3D
## Physical 3D helper robot patrolling the seamless 192x192 m winter city.
## Differentiates all 5 archetypes visually & behaviorally, navigates via WorldNavigation,
## physically clears real snow tiles right in front of the player, neutralizes black ice,
## deposits snow at nearby furnaces, and emits earned coins.

signal coins_earned(amount: int, world_pos: Vector3)

const HEADLIGHT_SHADER_PATH: String = "res://src/environment/headlight_cone.gdshader"
const EMISSIVE_SHADER_PATH: String = "res://src/environment/emissive_glow.gdshader"

const ARCHETYPE_COLORS: Dictionary = {
	&"vacuum_bot": Color(0.18, 0.72, 0.78),
	&"auger_bot": Color(0.92, 0.68, 0.16),
	&"thermal_salt_bot": Color(0.86, 0.32, 0.22),
	&"cargo_drone": Color(0.56, 0.42, 0.88),
	&"plow_bot": Color(0.24, 0.48, 0.76),
}

var uid: int = -1
var type_id: StringName = &"vacuum_bot"
var district_id: StringName = &"D0"
var level: int = 1
var carried_snow: float = 0.0
var state: StringName = &"patrol"

var _spec: Dictionary = {}
var _grid: SnowGridData = null
var _sparse_snow: SparseSnowWorld = null
var _nav: WorldNavigation = null
var _hazards: DistrictHazards = null
var _furnace_ft: FurnaceFastTravel = null
var _progression: DistrictProgression = null

var _visual_root: Node3D = null
var _spin_part: Node3D = null
var _spray_particles: GPUParticles3D = null
var _headlight_mesh: MeshInstance3D = null
var _path: PackedVector3Array = PackedVector3Array()
var _path_idx: int = 0
var _repath_timer: float = 0.0
var _work_timer: float = 0.0
var _anim_t: float = 0.0
var _patrol_target: Vector3 = Vector3.ZERO


func setup(
	entry: Dictionary,
	grid: SnowGridData,
	sparse_snow: SparseSnowWorld,
	nav: WorldNavigation,
	hazards: DistrictHazards,
	furnace_ft: FurnaceFastTravel,
	progression: DistrictProgression
) -> void:
	uid = int(entry.get("uid", -1))
	type_id = entry.get("type_id", &"vacuum_bot") as StringName
	district_id = entry.get("district_id", &"D0") as StringName
	level = int(entry.get("level", 1))
	carried_snow = float(entry.get("carried_snow", 0.0))
	state = entry.get("state", &"patrol") as StringName
	_spec = HelperFleetManager.get_archetype(type_id)

	_grid = grid
	_sparse_snow = sparse_snow
	_nav = nav
	_hazards = hazards
	_furnace_ft = furnace_ft
	_progression = progression

	var start_pos: Vector3 = entry.get("world_pos", HelperFleetManager._default_spawn_for_district(district_id)) as Vector3
	global_position = Vector3(start_pos.x, 0.0, start_pos.z)
	rotation.y = float(entry.get("heading_rad", 0.0))
	_build_archetype_visuals()
	_pick_new_patrol_target()


func set_high_detail(enabled: bool) -> void:
	if _spray_particles != null and not enabled:
		_spray_particles.emitting = false


func step_actor(delta: float, melt_mult: float = 1.0) -> void:
	_anim_t += delta
	_repath_timer -= delta
	_work_timer += delta

	var speed: float = float(_spec.get("move_speed", 3.6)) * (1.0 + 0.08 * float(level - 1))
	var cap: float = float(_spec.get("backpack_cap", 24.0)) * (1.0 + 0.25 * float(level - 1))
	var is_drone: bool = (type_id == &"cargo_drone")

	# Decide state: deposit at nearest furnace when >= 90% full
	if carried_snow >= cap * 0.90:
		state = &"deposit"
		var fpos: Vector3 = _get_nearest_furnace_pos()
		_move_toward_target(delta, fpos, speed, is_drone)
		if Vector2(global_position.x - fpos.x, global_position.z - fpos.z).length() <= 2.4:
			var coins: int = maxi(1, int(round(carried_snow * 2.0 * (1.25 if is_drone else 1.0))))
			carried_snow = 0.0
			state = &"patrol"
			coins_earned.emit(coins, global_position + Vector3(0.0, 1.4, 0.0))
			_pick_new_patrol_target()
	else:
		state = &"clear"
		_move_toward_target(delta, _patrol_target, speed, is_drone)
		if Vector2(global_position.x - _patrol_target.x, global_position.z - _patrol_target.z).length() <= 1.6:
			_pick_new_patrol_target()

	# Physical snow clearing at 5 Hz (clears real snow right in front of the player!)
	var actively_clearing: bool = false
	if _work_timer >= 0.20 and state == &"clear":
		_work_timer = 0.0
		actively_clearing = _perform_physical_snow_work(0.20, melt_mult)

	if _spray_particles != null:
		_spray_particles.emitting = actively_clearing

	# Articulated animations (spinning auger/brushes/rotors + drone hover bob)
	if _spin_part != null:
		if is_drone:
			_spin_part.rotation.y += delta * 18.0
		elif type_id == &"auger_bot":
			_spin_part.rotation.x += delta * 11.0
		else:
			_spin_part.rotation.y += delta * 6.5
	if _visual_root != null and is_drone:
		_visual_root.position.y = 1.55 + sin(_anim_t * 3.8) * 0.14


func _perform_physical_snow_work(dt: float, melt_mult: float) -> bool:
	var rate: float = float(_spec.get("clear_rate", 6.5)) * (1.0 + 0.18 * float(level - 1)) * melt_mult
	var work_r: float = 0.95 if type_id == &"plow_bot" else (0.75 if type_id == &"auger_bot" else 0.60)
	var breaks_crust: bool = bool(_spec.get("can_break_crust", false))
	var cleared_vol: float = 0.0

	# 1. Clear real D0 SnowGridData if inside courtyard bounds
	if _grid != null and absf(global_position.x) <= 10.2 and absf(global_position.z) <= 8.2:
		var res: Dictionary = _grid.work_radius_budgeted(global_position, work_r, dt * rate * 0.25, breaks_crust, 28)
		cleared_vol += float(res.get("cleared_volume", 0.0))

	# 2. Clear real SparseSnowWorld across D0b..D8!
	if _sparse_snow != null:
		var sres: Dictionary = _sparse_snow.work_radius(global_position, work_r, dt * rate * 0.30, breaks_crust)
		cleared_vol += float(sres.get("cleared_volume", 0.0))

	# 3. Thermal Salt Bot neutralizes black ice on streets
	if _hazards != null and bool(_spec.get("can_salt_black_ice", false)):
		_hazards.neutralize_black_ice(global_position, 2.2)

	if cleared_vol > 0.001:
		carried_snow += cleared_vol * 2.2
		if _progression != null:
			var cur_r: float = _progression.get_district_clear_ratio(district_id)
			_progression.set_district_clear_ratio(district_id, clampf(cur_r + cleared_vol * 0.002, 0.0, 1.0))
		return true
	return false


func _move_toward_target(delta: float, target: Vector3, speed: float, direct_flight: bool) -> void:
	var waypoint: Vector3 = target
	if not direct_flight and _nav != null:
		if _repath_timer <= 0.0 or _path.is_empty():
			_repath_timer = 0.85
			_path = _nav.find_path_smoothed(global_position, target)
			_path_idx = 0
		while _path_idx < _path.size():
			var wp: Vector3 = _path[_path_idx]
			if Vector2(wp.x - global_position.x, wp.z - global_position.z).length() < 0.85:
				_path_idx += 1
			else:
				waypoint = wp
				break

	var to_wp := Vector3(waypoint.x - global_position.x, 0.0, waypoint.z - global_position.z)
	var dist: float = to_wp.length()
	if dist > 0.05:
		var dir: Vector3 = to_wp / dist
		var step: float = minf(speed * delta, dist)
		global_position += dir * step
		var target_yaw: float = atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(9.0 * delta, 1.0))


func _pick_new_patrol_target() -> void:
	var d_info: Dictionary = WorldDistricts.get_district_by_id(district_id)
	var b: Rect2 = d_info.get("bounds", Rect2(-8, -6, 16, 12)) as Rect2
	var margin: float = 2.0
	var rx: float = randf_range(b.position.x + margin, b.end.x - margin)
	var rz: float = randf_range(b.position.y + margin, b.end.y - margin)
	_patrol_target = Vector3(rx, 0.0, rz)
	_repath_timer = 0.0


func _get_nearest_furnace_pos() -> Vector3:
	if _furnace_ft != null:
		var best_pos: Vector3 = Vector3(-2.6, 0.0, -5.2)
		var best_d: float = 1e12
		for f in _furnace_ft.get_unlocked_furnaces():
			var fp: Vector3 = f["world_pos"] as Vector3
			var d: float = fp.distance_squared_to(global_position)
			if d < best_d:
				best_d = d
				best_pos = fp
		return best_pos
	return Vector3(-2.6, 0.0, -5.2)


func _build_archetype_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var body_col: Color = ARCHETYPE_COLORS.get(type_id, Color(0.25, 0.7, 0.8)) as Color
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = body_col
	body_mat.roughness = 0.55

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.18, 0.20, 0.24)
	dark_mat.roughness = 0.72

	var beacon_mat := ShaderMaterial.new()
	var em_sh: Shader = load(EMISSIVE_SHADER_PATH) as Shader
	if em_sh != null:
		beacon_mat.shader = em_sh
		beacon_mat.set_shader_parameter("glow_color", Color(1.0, 0.65, 0.14))
		beacon_mat.set_shader_parameter("day_emission", 0.55)
		beacon_mat.set_shader_parameter("night_emission", 3.2)
		beacon_mat.set_shader_parameter("pulse_speed", 5.5)

	# Chassis sized & shaped per archetype
	var chassis := MeshInstance3D.new()
	var box := BoxMesh.new()
	match type_id:
		&"plow_bot":
			box.size = Vector3(0.95, 0.52, 1.25)
		&"auger_bot":
			box.size = Vector3(0.80, 0.44, 0.96)
		&"thermal_salt_bot":
			box.size = Vector3(0.76, 0.44, 0.92)
		&"cargo_drone":
			box.size = Vector3(0.62, 0.22, 0.62)
		_:
			box.size = Vector3(0.68, 0.34, 0.76)
	chassis.mesh = box
	chassis.material_override = body_mat
	chassis.position = Vector3(0.0, box.size.y * 0.5 + 0.10, 0.0)
	_visual_root.add_child(chassis)

	# Top amber pulsing beacon
	var beacon := MeshInstance3D.new()
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.10
	b_cyl.bottom_radius = 0.12
	b_cyl.height = 0.16
	beacon.mesh = b_cyl
	beacon.material_override = beacon_mat
	beacon.position = Vector3(0.0, box.size.y + 0.18, 0.0)
	_visual_root.add_child(beacon)

	# Articulated front tool / rotor assembly
	_spin_part = Node3D.new()
	_spin_part.name = "ArticulatedTool"
	_visual_root.add_child(_spin_part)
	if type_id == &"auger_bot":
		_spin_part.position = Vector3(0.0, 0.24, 0.60)
		var drum := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.18
		cm.height = 0.96
		drum.mesh = cm
		drum.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		drum.material_override = dark_mat
		_spin_part.add_child(drum)
	elif type_id == &"plow_bot":
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.38, 0.36, 0.14)
		blade.mesh = bm
		blade.material_override = dark_mat
		blade.position = Vector3(0.0, 0.24, 0.74)
		blade.rotation_degrees = Vector3(0.0, 14.0, 0.0)
		_visual_root.add_child(blade)
	elif type_id == &"cargo_drone":
		_spin_part.position = Vector3(0.0, 0.36, 0.0)
		for rx in [-0.36, 0.36]:
			for rz in [-0.36, 0.36]:
				var rotor := MeshInstance3D.new()
				var rm := CylinderMesh.new()
				rm.top_radius = 0.20
				rm.bottom_radius = 0.20
				rm.height = 0.03
				rotor.mesh = rm
				rotor.material_override = dark_mat
				rotor.position = Vector3(rx, 0.0, rz)
				_spin_part.add_child(rotor)
	else:
		_spin_part.position = Vector3(0.0, 0.14, 0.44)
		var brush := MeshInstance3D.new()
		var br := CylinderMesh.new()
		br.top_radius = 0.24
		br.bottom_radius = 0.24
		br.height = 0.10
		brush.mesh = br
		brush.material_override = dark_mat
		_spin_part.add_child(brush)

	# Additive night headlight cone (costs 0 dynamic lights!)
	var hl_sh: Shader = load(HEADLIGHT_SHADER_PATH) as Shader
	if hl_sh != null:
		var hl_mat := ShaderMaterial.new()
		hl_mat.shader = hl_sh
		hl_mat.set_shader_parameter("cone_color", Color(1.0, 0.94, 0.76))
		hl_mat.set_shader_parameter("intensity", 0.45)
		var qm := QuadMesh.new()
		qm.size = Vector2(1.4, 3.2)
		_headlight_mesh = MeshInstance3D.new()
		_headlight_mesh.mesh = qm
		_headlight_mesh.material_override = hl_mat
		_headlight_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_headlight_mesh.position = Vector3(0.0, 0.08, 1.95)
		_headlight_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(_headlight_mesh)

	# Lightweight snow-spray GPUParticles3D while clearing
	var spray_mat := ParticleProcessMaterial.new()
	spray_mat.direction = Vector3(0.2, 0.7, 0.4)
	spray_mat.spread = 35.0
	spray_mat.initial_velocity_min = 1.6
	spray_mat.initial_velocity_max = 3.2
	spray_mat.gravity = Vector3(0.0, -7.0, 0.0)
	var sp_vis := StandardMaterial3D.new()
	sp_vis.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_vis.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sp_vis.albedo_color = Color(0.95, 0.98, 1.0, 0.9)
	var sp_q := QuadMesh.new()
	sp_q.size = Vector2(0.11, 0.11)
	sp_q.material = sp_vis

	_spray_particles = GPUParticles3D.new()
	_spray_particles.amount = 20
	_spray_particles.lifetime = 0.55
	_spray_particles.emitting = false
	_spray_particles.position = Vector3(0.0, 0.35, 0.55)
	_spray_particles.process_material = spray_mat
	_spray_particles.draw_pass_1 = sp_q
	_spray_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_spray_particles)
