class_name HelperWorker
extends CharacterBody3D
## Autonomous winter snow robot-vacuum (Roomba-style smooth continuous lane sweeping):
## - Glides along smooth differential-drive arcs (never snaps or hops between single cells)
## - Forward-cone lane steering carves long, clean continuous channels through LOOSE snow (never dense crust)
## - Soft peer separation fans multiple robots out across the yard automatically

signal snow_delivered(amount: float, station: UnloadStation)

const ROBOT_MODEL_SCENE: PackedScene = preload("res://assets/models/helper_worker/helper_worker.glb")

const STATE_SEEK: StringName = &"SeekSnow"
const STATE_CLEAR: StringName = &"ClearSnow"
const STATE_RETURN: StringName = &"ReturnToStation"
const STATE_IDLE: StringName = &"Idle"

const VACUUM_RADIUS: float = 0.58
const SEEK_RETRY_INTERVAL: float = 0.35
const VACUUM_TICK_INTERVAL: float = 0.08
const TURN_RATE_RAD: float = 4.6
const LANE_RESCAN_INTERVAL: float = 0.24
const PEER_SEPARATION_DIST: float = 2.8

var grid: SnowGridData = null
var stations: Array[UnloadStation] = []
var peer_helpers: Array[HelperWorker] = []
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
var _vacuum_visual_timer: float = 0.0
var _lane_rescan_timer: float = 0.0
var _sweep_target: Vector3 = Vector3.ZERO
var _has_sweep_target: bool = false
var _current_speed: float = 0.0
var _preferred_turn_sign: float = 1.0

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
			h._has_sweep_target = false
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
			return

		# Continuously vacuum loose snow under our circular intake while gliding!
		h.vacuum_underfoot_loose(delta)
		if h.carried_snow >= h.get_backpack_capacity() - 0.05:
			h._has_sweep_target = false
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
			return

		# Roomba-style continuous lane planning: smoothly steer along snow lanes instead of hopping cell-to-cell
		h._lane_rescan_timer -= delta
		var dist_to_wp: float = INF
		if h._has_sweep_target:
			var dx: float = h._sweep_target.x - h.global_position.x
			var dz: float = h._sweep_target.z - h.global_position.z
			dist_to_wp = sqrt(dx * dx + dz * dz)

		if not h._has_sweep_target or dist_to_wp <= 0.60 or h._lane_rescan_timer <= 0.0:
			if not h.acquire_smooth_sweep_target(delta):
				if h.carried_snow > 0.05:
					transition_requested.emit(HelperWorker.STATE_RETURN, {})
				else:
					transition_requested.emit(HelperWorker.STATE_IDLE, {})
				return

		h.steer_and_glide_toward(h._sweep_target, delta, true)


class ClearSnowState extends State:
	func physics_update(delta: float) -> void:
		# Unified with SeekSnowState for seamless non-stop Roomba gliding
		transition_requested.emit(HelperWorker.STATE_SEEK, {})


class ReturnToStationState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null:
			return
		h._is_vacuuming = false
		h._has_sweep_target = false
		var station: UnloadStation = h.find_nearest_unlocked_station()
		if station == null:
			transition_requested.emit(HelperWorker.STATE_IDLE, {})
			return
		h.target_station = station
		var dist: float = h.steer_and_glide_toward(station.global_position, delta, false)
		if dist <= station.get_unload_radius():
			h._current_speed = lerpf(h._current_speed, 0.0, minf(10.0 * delta, 1.0))
			var unload_rate: float = h.config.station_unload_rate if h.config != null else 28.0
			var chunk: float = minf(h.carried_snow, unload_rate * delta)
			if chunk > 0.001:
				h.carried_snow = maxf(h.carried_snow - chunk, 0.0)
				h.try_spawn_unload_clump(station, delta)
				h.snow_delivered.emit(chunk, station)
			if h.carried_snow <= 0.02:
				h.carried_snow = 0.0
				h._lane_rescan_timer = 0.0
				transition_requested.emit(HelperWorker.STATE_SEEK, {})


class IdleState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null or h.grid == null:
			return
		h.velocity = Vector3.ZERO
		h._current_speed = lerpf(h._current_speed, 0.0, minf(8.0 * delta, 1.0))
		h._last_step_dist = 0.0
		h._is_vacuuming = false
		if h.find_nearest_unlocked_station() == null:
			return
		if h.carried_snow > 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
		elif h.acquire_smooth_sweep_target(delta):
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
	_lane_rescan_timer = 0.0
	_has_sweep_target = false
	_current_speed = 0.0
	var inst_id: int = abs(get_instance_id())
	_vacuum_accum = float(inst_id % 5) * 0.015
	_preferred_turn_sign = 1.0 if (inst_id % 2 == 0) else -1.0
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
	return acquire_smooth_sweep_target(delta)


func acquire_smooth_sweep_target(delta: float) -> bool:
	## Roomba-style lane planner:
	## 1) First looks ahead in a forward fan (0°, ±22°, ±45°) up to 2.8m to keep carving smooth straight/curved lanes.
	## 2) If forward lane ends, checks gentle turn angles (±75°, ±110°) for an adjacent snow row (Roomba U-turn).
	## 3) Only falls back to global chunk-indexed search when local area is already cleared.
	if grid == null:
		return false

	var base_yaw: float = rotation.y
	var sgn: float = _preferred_turn_sign

	# Phase 1: Forward cone sweep (keep going straight/smoothly through snow!)
	var forward_angles: PackedFloat32Array = PackedFloat32Array([
		0.0, 0.36 * sgn, -0.36 * sgn, 0.74 * sgn, -0.74 * sgn
	])
	var probe_dists: PackedFloat32Array = PackedFloat32Array([2.6, 1.85, 1.15, 0.65])
	var best_pt: Vector3 = Vector3.ZERO
	var best_cell: Vector2i = Vector2i(-1, -1)
	var best_score: float = -INF

	for a_idx in range(forward_angles.size()):
		var ang: float = base_yaw + forward_angles[a_idx]
		var dir_x: float = sin(ang)
		var dir_z: float = cos(ang)
		var angle_penalty: float = absf(forward_angles[a_idx]) * 1.4
		for d in probe_dists:
			var px: float = global_position.x + dir_x * d
			var pz: float = global_position.z + dir_z * d
			if px < _world_min_xz.x or px > _world_max_xz.x or pz < _world_min_xz.y or pz > _world_max_xz.y:
				continue
			var c: Vector2i = grid.world_to_cell(Vector3(px, 0.0, pz))
			var idx: int = grid.get_cell_index(c.x, c.y)
			if idx == -1 or grid.types[idx] != SnowGridData.CELL_LOOSE or grid.heights[idx] <= 0.001:
				continue
			var crowd_pen: float = _peer_crowding_penalty(px, pz)
			# Strongly favor straighter & further snow points for long smooth Roomba lanes
			var score: float = d * 1.15 - angle_penalty - crowd_pen
			if score > best_score:
				best_score = score
				best_pt = Vector3(px, 0.0, pz)
				best_cell = c
			break # Furthest hit along this ray is best for this angle

	if best_cell.x >= 0:
		target_cell = best_cell
		_sweep_target = best_pt
		_has_sweep_target = true
		_lane_rescan_timer = LANE_RESCAN_INTERVAL
		return true

	# Phase 2: Gentle Roomba U-turn into adjacent snow row (±75°, ±115°)
	var turn_angles: PackedFloat32Array = PackedFloat32Array([
		1.30 * sgn, -1.30 * sgn, 2.00 * sgn, -2.00 * sgn
	])
	var turn_dists: PackedFloat32Array = PackedFloat32Array([1.1, 1.8, 2.5])
	for ang_off in turn_angles:
		var ang: float = base_yaw + ang_off
		var dir_x: float = sin(ang)
		var dir_z: float = cos(ang)
		for d in turn_dists:
			var px: float = global_position.x + dir_x * d
			var pz: float = global_position.z + dir_z * d
			if px < _world_min_xz.x or px > _world_max_xz.x or pz < _world_min_xz.y or pz > _world_max_xz.y:
				continue
			var c: Vector2i = grid.world_to_cell(Vector3(px, 0.0, pz))
			var idx: int = grid.get_cell_index(c.x, c.y)
			if idx != -1 and grid.types[idx] == SnowGridData.CELL_LOOSE and grid.heights[idx] > 0.001:
				if _peer_crowding_penalty(px, pz) < 2.2:
					target_cell = c
					_sweep_target = Vector3(px, 0.0, pz)
					_has_sweep_target = true
					_lane_rescan_timer = 0.32
					_preferred_turn_sign = -_preferred_turn_sign # Alternate U-turn direction like a boustrophedon Roomba!
					return true

	# Phase 3: Local area cleared -> smoothly cruise toward nearest snow patch (chunk-indexed O(14x14))
	_seek_cooldown -= delta
	if _seek_cooldown > 0.0 and _has_sweep_target:
		return true
	var query_pos: Vector3 = global_position + _compute_peer_offset_bias()
	var found: Vector2i = grid.find_nearest_cell_of_type(query_pos, SnowGridData.CELL_LOOSE)
	if found.x < 0 and query_pos != global_position:
		found = grid.find_nearest_cell_of_type(global_position, SnowGridData.CELL_LOOSE)
	if found.x >= 0:
		target_cell = found
		_sweep_target = grid.cell_to_world(found.x, found.y)
		_has_sweep_target = true
		_seek_cooldown = 0.35
		_lane_rescan_timer = 0.40
		return true

	_has_sweep_target = false
	_seek_cooldown = 1.4
	return false


func _peer_crowding_penalty(wx: float, wz: float) -> float:
	if peer_helpers.is_empty():
		return 0.0
	var pen: float = 0.0
	for other in peer_helpers:
		if other == self or not is_instance_valid(other):
			continue
		var dx: float = wx - other.global_position.x
		var dz: float = wz - other.global_position.z
		var dsq: float = dx * dx + dz * dz
		if dsq < 4.84: # 2.2m radius
			pen += (2.2 - sqrt(dsq)) * 1.4
	return pen


func _compute_peer_offset_bias() -> Vector3:
	if peer_helpers.is_empty():
		return Vector3.ZERO
	var push := Vector3.ZERO
	for other in peer_helpers:
		if other == self or not is_instance_valid(other):
			continue
		var diff := Vector3(global_position.x - other.global_position.x, 0.0, global_position.z - other.global_position.z)
		var d: float = diff.length()
		if d > 0.01 and d < 3.5:
			push += (diff / d) * (3.5 - d) * 0.7
	return push


func vacuum_underfoot_loose(delta: float) -> float:
	if grid == null:
		_is_vacuuming = false
		return 0.0
	if _vacuum_visual_timer > 0.0:
		_vacuum_visual_timer = maxf(_vacuum_visual_timer - delta, 0.0)
	var free_space: float = maxf(get_backpack_capacity() - carried_snow, 0.0)
	if free_space <= 0.001:
		_is_vacuuming = false
		return 0.0
	# Throttle grid carving to ~12.5 Hz (preserving exact yield/sec via accumulated dt)
	_vacuum_accum += delta
	if _vacuum_accum < VACUUM_TICK_INTERVAL:
		_is_vacuuming = _vacuum_visual_timer > 0.0
		return 0.0
	var step_dt: float = _vacuum_accum
	_vacuum_accum = 0.0
	var yield_scale: float = clampf(config.snow_backpack_yield_scale, 0.05, 1.0) if config != null else 0.45
	var budget: float = minf(get_collect_rate() * step_dt, free_space) / yield_scale
	# Strictly can_break_crust = false so robot-vacuum NEVER breaks dense crust!
	var forward_dir := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var intake_pos: Vector3 = global_position + forward_dir * 0.16
	var res: Dictionary = grid.work_radius_budgeted(
		intake_pos,
		VACUUM_RADIUS,
		0.0,
		budget,
		false
	)
	var got: float = float(res.get("collected", 0.0)) * yield_scale
	if got > 0.0:
		carried_snow = minf(carried_snow + got, get_backpack_capacity())
		_vacuum_visual_timer = 0.20
		_is_vacuuming = true
		try_spawn_puff(intake_pos, step_dt)
	else:
		_is_vacuuming = _vacuum_visual_timer > 0.0
	return got


func steer_and_glide_toward(target_pos: Vector3, delta: float, apply_peer_separation: bool = true) -> float:
	## Smooth differential-drive Roomba steering: turns at bounded angular velocity and glides forward along heading.
	var diff := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	var dist: float = diff.length()
	if dist <= 0.02:
		_current_speed = lerpf(_current_speed, 0.0, minf(8.0 * delta, 1.0))
		velocity = Vector3.ZERO
		_last_step_dist = 0.0
		return 0.0

	var desired_dir: Vector3 = diff / dist
	if apply_peer_separation and not peer_helpers.is_empty():
		var sep := Vector3.ZERO
		for other in peer_helpers:
			if other == self or not is_instance_valid(other):
				continue
			var away := Vector3(global_position.x - other.global_position.x, 0.0, global_position.z - other.global_position.z)
			var od: float = away.length()
			if od > 0.001 and od < PEER_SEPARATION_DIST:
				sep += (away / od) * ((PEER_SEPARATION_DIST - od) / PEER_SEPARATION_DIST) * 0.65
		if sep.length_squared() > 0.0001:
			desired_dir = (desired_dir + sep).normalized()

	var desired_yaw: float = atan2(desired_dir.x, desired_dir.z)
	var yaw_diff: float = wrapf(desired_yaw - rotation.y, -PI, PI)
	var max_turn: float = TURN_RATE_RAD * delta
	if absf(yaw_diff) <= max_turn:
		rotation.y = desired_yaw
	else:
		rotation.y = wrapf(rotation.y + signf(yaw_diff) * max_turn, -PI, PI)

	var max_spd: float = (config.get_helper_move_speed(helper_level) if config != null else 4.2) * maxf(speed_multiplier, 0.1)
	# Naturally slow into smooth rounded arcs on sharp turns, cruise smoothly on straights
	var align: float = clampf(cos(yaw_diff), 0.22, 1.0)
	var target_spd: float = max_spd * (0.35 + 0.65 * align)
	_current_speed = lerpf(_current_speed, target_spd, minf(6.5 * delta, 1.0))

	var step_dist: float = minf(_current_speed * delta, dist)
	var move_dir: Vector3 = Vector3(sin(rotation.y), 0.0, cos(rotation.y)) if dist > 0.42 else desired_dir
	var raw_x: float = global_position.x + move_dir.x * step_dist
	var raw_z: float = global_position.z + move_dir.z * step_dist
	var clamped_x: float = clampf(raw_x, _world_min_xz.x, _world_max_xz.x)
	var clamped_z: float = clampf(raw_z, _world_min_xz.y, _world_max_xz.y)
	if absf(raw_x - clamped_x) > 0.001 or absf(raw_z - clamped_z) > 0.001:
		_bump_timer = 0.22
		_preferred_turn_sign = -_preferred_turn_sign
		_lane_rescan_timer = 0.0
	var gy: float = WorldTerrain.get_height(clamped_x, clamped_z) if follow_world_terrain else 0.0
	var smooth_y: float = lerpf(global_position.y, gy, minf(14.0 * delta, 1.0)) if follow_world_terrain else 0.0
	global_position = Vector3(clamped_x, smooth_y, clamped_z)
	_last_step_dist = step_dist
	var rem_dx: float = target_pos.x - clamped_x
	var rem_dz: float = target_pos.z - clamped_z
	return sqrt(rem_dx * rem_dx + rem_dz * rem_dz)


func move_toward_xz(target_pos: Vector3, delta: float) -> float:
	return steer_and_glide_toward(target_pos, delta, false)


func try_spawn_puff(world_pos: Vector3, delta: float) -> void:
	_particle_cooldown = maxf(_particle_cooldown - delta, 0.0)
	if particle_pool != null and _particle_cooldown <= 0.0:
		particle_pool.spawn_burst(world_pos, false, 2)
		_particle_cooldown = 0.22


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
	var plow_rock: float = sin(_anim_time * 14.0) * 0.035 if is_active else 0.0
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
		var pitch_target: float = 0.05 if is_moving else 0.0
		if _bump_timer > 0.0:
			pitch_target = -0.14 * (_bump_timer / 0.22)
		var roll_target: float = sin(_anim_time * 7.0) * (0.028 if _is_vacuuming else (0.014 if is_moving else 0.004))
		_robot_body.rotation.x = lerpf(_robot_body.rotation.x, pitch_target, minf(10.0 * delta, 1.0))
		_robot_body.rotation.z = lerpf(_robot_body.rotation.z, roll_target, minf(9.0 * delta, 1.0))
		var bob_amp: float = 0.009 if _is_vacuuming else (0.005 if is_moving else 0.002)
		_robot_body.position.y = absf(sin(_anim_time * 8.5)) * bob_amp
		var squash: float = 1.0 - (0.06 * (_bump_timer / 0.22)) if _bump_timer > 0.0 else 1.0
		_robot_body.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))

	if _status_beacon != null:
		var pulse_s: float = 1.0 + 0.07 * sin(_anim_time * (8.0 if _is_vacuuming else 3.5))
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
			model.scale = Vector3(1.38, 1.38, 1.38)
			add_child(model)
			PsxRetro.apply_to_node(model, 144.0, 0.28, Vector2(320.0, 180.0), PackedStringArray(["Status_Beacon"]))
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
