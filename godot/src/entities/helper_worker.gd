class_name HelperWorker
extends CharacterBody3D
## Autonomous winter snow robot-vacuum: clears LOOSE snow in motion (never dense crust) with zero-lag procedural visuals.

signal snow_delivered(amount: float, station: UnloadStation)

const ROBOT_MODEL_SCENE: PackedScene = preload("res://assets/models/helper_worker/helper_worker.glb")

const STATE_SEEK: StringName = &"SeekSnow"
const STATE_CLEAR: StringName = &"ClearSnow"
const STATE_RETURN: StringName = &"ReturnToStation"
const STATE_IDLE: StringName = &"Idle"

const VACUUM_RADIUS: float = 0.50
const SEEK_RETRY_INTERVAL: float = 0.35
const VACUUM_TICK_INTERVAL: float = 0.08

var grid: SnowGridData = null
var stations: Array[UnloadStation] = []
var config: UpgradeConfig = null
var particle_pool: SnowParticlePool = null
var clump_pool: SnowClumpPool = null

var helper_level: int = 1
var speed_multiplier: float = 1.0
var carried_snow: float = 0.0
var target_cell: Vector2i = Vector2i(-1, -1)
var target_station: UnloadStation = null

var _fsm: StateMachine = null
var _arena_half_extents: Vector2 = Vector2(9.4, 7.4)
var _world_min_xz: Vector2 = Vector2(-9.4, -7.4)
var _world_max_xz: Vector2 = Vector2(9.4, 7.4)
var follow_world_terrain: bool = false
var _particle_cooldown: float = 0.0
var _clump_cooldown: float = 0.0
var _seek_cooldown: float = 0.0
var _vacuum_accum: float = 0.0

# Procedural animation rigid nodes (zero Skeleton3D skinning overhead)
var _robot_body: Node3D = null
var _brush_l: Node3D = null
var _brush_r: Node3D = null
var _wheel_l: Node3D = null
var _wheel_r: Node3D = null
var _status_beacon: MeshInstance3D = null
var _anim_time: float = 0.0
var _last_step_dist: float = 0.0
var _bump_timer: float = 0.0
var _is_vacuuming: bool = false


class SeekSnowState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null or h.grid == null:
			return
		if h.carried_snow >= h.get_backpack_capacity() - 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
			return

		# Continuously vacuum loose snow under our circular intake while driving!
		h.vacuum_underfoot_loose(delta)
		if h.carried_snow >= h.get_backpack_capacity() - 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
			return

		if not h.is_target_loose_valid():
			if not h.try_acquire_loose_target(delta):
				if h.carried_snow > 0.05:
					transition_requested.emit(HelperWorker.STATE_RETURN, {})
				else:
					transition_requested.emit(HelperWorker.STATE_IDLE, {})
				return

		var target_pos: Vector3 = h.grid.cell_to_world(h.target_cell.x, h.target_cell.y)
		if h.move_toward_xz(target_pos, delta) <= 0.42:
			transition_requested.emit(HelperWorker.STATE_CLEAR, {})


class ClearSnowState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null or h.grid == null:
			return
		if h.carried_snow >= h.get_backpack_capacity() - 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
			return

		if not h.is_target_loose_valid():
			if h.carried_snow >= h.get_backpack_capacity() - 0.05:
				transition_requested.emit(HelperWorker.STATE_RETURN, {})
			else:
				transition_requested.emit(HelperWorker.STATE_SEEK, {})
			return

		var target_pos: Vector3 = h.grid.cell_to_world(h.target_cell.x, h.target_cell.y)
		h.move_toward_xz(target_pos, delta)
		h.vacuum_underfoot_loose(delta)

		if h.carried_snow >= h.get_backpack_capacity() - 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
		elif not h.is_target_loose_valid():
			transition_requested.emit(HelperWorker.STATE_SEEK, {})


class ReturnToStationState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null:
			return
		h._is_vacuuming = false
		var station: UnloadStation = h.find_nearest_unlocked_station()
		if station == null:
			transition_requested.emit(HelperWorker.STATE_IDLE, {})
			return
		h.target_station = station
		var dist: float = h.move_toward_xz(station.global_position, delta)
		if dist <= station.get_unload_radius():
			var unload_rate: float = h.config.station_unload_rate if h.config != null else 28.0
			var chunk: float = minf(h.carried_snow, unload_rate * delta)
			if chunk > 0.001:
				h.carried_snow = maxf(h.carried_snow - chunk, 0.0)
				h.try_spawn_unload_clump(station, delta)
				h.snow_delivered.emit(chunk, station)
			if h.carried_snow <= 0.02:
				h.carried_snow = 0.0
				transition_requested.emit(HelperWorker.STATE_SEEK, {})


class IdleState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null or h.grid == null:
			return
		h.velocity = Vector3.ZERO
		h._last_step_dist = 0.0
		h._is_vacuuming = false
		if h.find_nearest_unlocked_station() == null:
			return
		if h.carried_snow > 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
		elif h.try_acquire_loose_target(delta):
			transition_requested.emit(HelperWorker.STATE_SEEK, {})


func _ready() -> void:
	_build_visuals()
	_build_fsm()


func _physics_process(delta: float) -> void:
	_update_procedural_animation(delta)


func get_robot_part_names() -> PackedStringArray:
	var out := PackedStringArray()
	if _robot_body != null:
		out.append(_robot_body.name)
	if _brush_l != null:
		out.append(_brush_l.name)
	if _brush_r != null:
		out.append(_brush_r.name)
	if _wheel_l != null:
		out.append(_wheel_l.name)
	if _wheel_r != null:
		out.append(_wheel_r.name)
	if _status_beacon != null:
		out.append(_status_beacon.name)
	return out


func setup(
	p_grid: SnowGridData,
	p_stations: Array[UnloadStation],
	p_config: UpgradeConfig,
	p_particle_pool: SnowParticlePool,
	p_level: int = 1,
	p_clump_pool: SnowClumpPool = null
) -> void:
	grid = p_grid
	stations = p_stations
	config = p_config if p_config != null else UpgradeConfig.new()
	particle_pool = p_particle_pool
	clump_pool = p_clump_pool
	helper_level = maxi(p_level, 1)
	carried_snow = 0.0
	target_cell = Vector2i(-1, -1)
	target_station = null
	_seek_cooldown = 0.0
	_vacuum_accum = float(get_instance_id() % 5) * 0.015
	if grid != null:
		var ext: Vector2 = grid.get_world_half_extents()
		_arena_half_extents = Vector2(maxf(ext.x - 0.55, 1.0), maxf(ext.y - 0.55, 1.0))
	if _fsm != null:
		_fsm.transition_to(STATE_SEEK)


func set_helper_level(new_level: int) -> void:
	helper_level = maxi(new_level, 1)


func get_state_name() -> StringName:
	if _fsm == null or _fsm.current_state == null:
		return &""
	return StringName(_fsm.current_state.name)


func get_collect_rate() -> float:
	if config == null:
		return 7.5
	return maxf(config.get_helper_loose_rate(helper_level), 6.5) * maxf(speed_multiplier, 0.1)


func get_backpack_capacity() -> float:
	if config == null:
		return 20.0
	return config.get_helper_backpack_capacity(helper_level)


func find_nearest_unlocked_station() -> UnloadStation:
	var best: UnloadStation = null
	var best_dist: float = INF
	for st in stations:
		if not is_instance_valid(st) or not st.is_unlocked:
			continue
		var d: float = st.get_distance_xz(global_position)
		if d < best_dist:
			best_dist = d
			best = st
	return best


func is_target_loose_valid() -> bool:
	if grid == null or target_cell.x < 0 or target_cell.y < 0:
		return false
	var idx: int = grid.get_cell_index(target_cell.x, target_cell.y)
	if idx == -1:
		return false
	return grid.types[idx] == SnowGridData.CELL_LOOSE and grid.heights[idx] > 0.001


func try_acquire_loose_target(delta: float) -> bool:
	if grid == null:
		return false
	_seek_cooldown -= delta
	if _seek_cooldown > 0.0:
		return false
	var found: Vector2i = grid.find_nearest_cell_of_type(global_position, SnowGridData.CELL_LOOSE)
	if found.x >= 0:
		target_cell = found
		_seek_cooldown = 0.22
		return true
	_seek_cooldown = 1.4
	return false


func vacuum_underfoot_loose(delta: float) -> float:
	if grid == null:
		_is_vacuuming = false
		return 0.0
	var free_space: float = maxf(get_backpack_capacity() - carried_snow, 0.0)
	if free_space <= 0.001:
		_is_vacuuming = false
		return 0.0
	# Throttle grid carving to ~12.5 Hz (preserving exact yield/sec via accumulated dt)
	_vacuum_accum += delta
	if _vacuum_accum < VACUUM_TICK_INTERVAL:
		return 0.0
	var step_dt: float = _vacuum_accum
	_vacuum_accum = 0.0
	var budget: float = minf(get_collect_rate() * step_dt, free_space)
	# Strictly is_shovel = false so robot-vacuum NEVER breaks dense crust!
	var forward_dir := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var intake_pos: Vector3 = global_position + forward_dir * 0.18
	var res: Dictionary = grid.work_radius_budgeted(
		intake_pos,
		VACUUM_RADIUS,
		0.0,
		budget,
		false
	)
	var got: float = float(res.get("collected", 0.0))
	if got > 0.0:
		carried_snow = minf(carried_snow + got, get_backpack_capacity())
		_is_vacuuming = true
		try_spawn_puff(intake_pos, delta)
	else:
		_is_vacuuming = false
	return got


func move_toward_xz(target_pos: Vector3, delta: float) -> float:
	var diff := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	var dist: float = diff.length()
	if dist <= 0.01:
		velocity = Vector3.ZERO
		_last_step_dist = 0.0
		return 0.0
	var spd: float = (config.get_helper_move_speed(helper_level) if config != null else 4.2) * maxf(speed_multiplier, 0.1)
	var step_dist: float = minf(spd * delta, dist)
	var dir: Vector3 = diff / dist
	var raw_x: float = global_position.x + dir.x * step_dist
	var raw_z: float = global_position.z + dir.z * step_dist
	var clamped_x: float = clampf(raw_x, _world_min_xz.x, _world_max_xz.x)
	var clamped_z: float = clampf(raw_z, _world_min_xz.y, _world_max_xz.y)
	if absf(raw_x - clamped_x) > 0.001 or absf(raw_z - clamped_z) > 0.001:
		_bump_timer = 0.22
	var gy: float = WorldTerrain.get_height(clamped_x, clamped_z) if follow_world_terrain else 0.0
	global_position = Vector3(clamped_x, gy, clamped_z)
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(12.0 * delta, 1.0))
	_last_step_dist = step_dist
	return maxf(dist - step_dist, 0.0)


func try_spawn_puff(world_pos: Vector3, delta: float) -> void:
	_particle_cooldown = maxf(_particle_cooldown - delta, 0.0)
	if particle_pool != null and _particle_cooldown <= 0.0:
		particle_pool.spawn_burst(world_pos, false, 2)
		_particle_cooldown = 0.20


func try_spawn_unload_clump(station: UnloadStation, delta: float) -> void:
	_clump_cooldown = maxf(_clump_cooldown - delta, 0.0)
	if clump_pool != null and station != null and _clump_cooldown <= 0.0:
		clump_pool.spawn_unload_clump(global_position + Vector3(0.0, 0.42, 0.0), station.get_intake_world_position())
		_clump_cooldown = 0.12


func step_simulation(delta: float) -> void:
	if _fsm != null and _fsm.current_state != null:
		_fsm.current_state.physics_update(delta)
	_update_procedural_animation(delta)


func _update_procedural_animation(delta: float) -> void:
	_anim_time += delta
	if _bump_timer > 0.0:
		_bump_timer = maxf(_bump_timer - delta, 0.0)

	var state_name: StringName = get_state_name()
	var is_moving: bool = _last_step_dist > 0.001
	var is_active: bool = _is_vacuuming or state_name == STATE_CLEAR or state_name == STATE_SEEK or is_moving
	var plow_rock: float = sin(_anim_time * 16.0) * 0.045 if is_active else 0.0
	if _brush_l != null:
		_brush_l.rotation.x = plow_rock
	if _brush_r != null:
		_brush_r.rotation.x = -plow_rock

	var wheel_roll: float = _last_step_dist / 0.105
	if _wheel_l != null:
		_wheel_l.rotation.x += wheel_roll
	if _wheel_r != null:
		_wheel_r.rotation.x += wheel_roll

	if _robot_body != null:
		var pitch_target: float = 0.07 if is_moving else 0.0
		if _bump_timer > 0.0:
			pitch_target = -0.18 * (_bump_timer / 0.22)
		var roll_target: float = sin(_anim_time * 9.5) * (0.045 if _is_vacuuming else (0.022 if is_moving else 0.006))
		_robot_body.rotation.x = lerpf(_robot_body.rotation.x, pitch_target, minf(14.0 * delta, 1.0))
		_robot_body.rotation.z = lerpf(_robot_body.rotation.z, roll_target, minf(12.0 * delta, 1.0))
		var bob_amp: float = 0.014 if _is_vacuuming else (0.008 if is_moving else 0.003)
		_robot_body.position.y = absf(sin(_anim_time * 11.0)) * bob_amp
		var squash: float = 1.0 - (0.08 * (_bump_timer / 0.22)) if _bump_timer > 0.0 else 1.0
		_robot_body.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))

	if _status_beacon != null:
		var pulse_s: float = 1.0 + 0.08 * sin(_anim_time * (10.0 if _is_vacuuming else 4.0))
		_status_beacon.scale = Vector3(pulse_s, pulse_s, pulse_s)


func _build_fsm() -> void:
	if _fsm != null:
		return
	_fsm = StateMachine.new()
	_fsm.name = "StateMachine"

	var s_seek := SeekSnowState.new()
	s_seek.name = String(STATE_SEEK)
	_fsm.add_child(s_seek)

	var s_clear := ClearSnowState.new()
	s_clear.name = String(STATE_CLEAR)
	_fsm.add_child(s_clear)

	var s_return := ReturnToStationState.new()
	s_return.name = String(STATE_RETURN)
	_fsm.add_child(s_return)

	var s_idle := IdleState.new()
	s_idle.name = String(STATE_IDLE)
	_fsm.add_child(s_idle)

	_fsm.initial_state = s_seek
	add_child(_fsm)


func _build_visuals() -> void:
	if get_node_or_null("HelperModel") != null or get_node_or_null("BodyMesh") != null:
		return
	if ROBOT_MODEL_SCENE != null:
		var model: Node3D = ROBOT_MODEL_SCENE.instantiate() as Node3D
		if model != null:
			model.name = "HelperModel"
			add_child(model)
			_robot_body = model.find_child("Robot_Body", true, false) as Node3D
			_brush_l = model.find_child("Brush_L", true, false) as Node3D
			_brush_r = model.find_child("Brush_R", true, false) as Node3D
			_wheel_l = model.find_child("Wheel_L", true, false) as Node3D
			_wheel_r = model.find_child("Wheel_R", true, false) as Node3D
			_status_beacon = model.find_child("Status_Beacon", true, false) as MeshInstance3D
			return
	var body := MeshInstance3D.new()
	body.name = "BodyMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.36
	cyl.bottom_radius = 0.38
	cyl.height = 0.24
	body.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.56, 0.50, 1.0)
	mat.roughness = 0.45
	body.material_override = mat
	body.position = Vector3(0.0, 0.14, 0.0)
	add_child(body)


func set_world_bounds(min_xz: Vector2, max_xz: Vector2, margin: float = 0.65) -> void:
	_world_min_xz = Vector2(min_xz.x + margin, min_xz.y + margin)
	_world_max_xz = Vector2(max_xz.x - margin, max_xz.y - margin)
	_arena_half_extents = (_world_max_xz - _world_min_xz) * 0.5
