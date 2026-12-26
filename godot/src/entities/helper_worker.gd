class_name HelperWorker
extends CharacterBody3D
## Hired snow-clearing helper driven by StateMachine: clears LOOSE snow only and delivers to the nearest unlocked UnloadStation.

signal snow_delivered(amount: float, station: UnloadStation)

const STATE_SEEK: StringName = &"SeekSnow"
const STATE_CLEAR: StringName = &"ClearSnow"
const STATE_RETURN: StringName = &"ReturnToStation"
const STATE_IDLE: StringName = &"Idle"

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
var _particle_cooldown: float = 0.0
var _clump_cooldown: float = 0.0
var _anim_player: AnimationPlayer = null
var _current_clip: StringName = &""


class SeekSnowState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null or h.grid == null:
			return
		if h.carried_snow >= h.get_backpack_capacity() - 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
			return

		if not h.is_target_loose_valid():
			h.target_cell = h.grid.find_nearest_cell_of_type(h.global_position, SnowGridData.CELL_LOOSE)
			if h.target_cell.x < 0:
				if h.carried_snow > 0.05:
					transition_requested.emit(HelperWorker.STATE_RETURN, {})
				else:
					transition_requested.emit(HelperWorker.STATE_IDLE, {})
				return

		var target_pos: Vector3 = h.grid.cell_to_world(h.target_cell.x, h.target_cell.y)
		if h.move_toward_xz(target_pos, delta) <= 0.75:
			transition_requested.emit(HelperWorker.STATE_CLEAR, {})


class ClearSnowState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null or h.grid == null:
			return
		if not h.is_target_loose_valid():
			if h.carried_snow >= h.get_backpack_capacity() - 0.05:
				transition_requested.emit(HelperWorker.STATE_RETURN, {})
			else:
				transition_requested.emit(HelperWorker.STATE_SEEK, {})
			return

		var free_space: float = maxf(h.get_backpack_capacity() - h.carried_snow, 0.0)
		var rate: float = h.get_collect_rate() * delta
		var take: float = minf(rate, free_space)
		if take <= 0.0001:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
			return

		# Strictly is_shovel = false so helpers NEVER break dense crust
		var vol_scale: float = maxf(h.grid.get_cell_volume_scale(), 0.001)
		var res: Dictionary = h.grid.damage_cell(h.target_cell.x, h.target_cell.y, take / vol_scale, false)
		var got: float = float(res["collected"])
		if got > 0.0:
			h.carried_snow = minf(h.carried_snow + got, h.get_backpack_capacity())
			h.try_spawn_puff(h.grid.cell_to_world(h.target_cell.x, h.target_cell.y), delta)

		if h.carried_snow >= h.get_backpack_capacity() - 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
		elif not h.is_target_loose_valid():
			transition_requested.emit(HelperWorker.STATE_SEEK, {})


class ReturnToStationState extends State:
	func physics_update(delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null:
			return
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
	func physics_update(_delta: float) -> void:
		var h: HelperWorker = owner_actor as HelperWorker
		if h == null or h.grid == null:
			return
		h.velocity = Vector3.ZERO
		if h.find_nearest_unlocked_station() == null:
			return
		if h.carried_snow > 0.05:
			transition_requested.emit(HelperWorker.STATE_RETURN, {})
		else:
			var loose: Vector2i = h.grid.find_nearest_cell_of_type(h.global_position, SnowGridData.CELL_LOOSE)
			if loose.x >= 0:
				h.target_cell = loose
				transition_requested.emit(HelperWorker.STATE_SEEK, {})


func _ready() -> void:
	_build_visuals()
	_build_fsm()
	_update_animation()


func _physics_process(_delta: float) -> void:
	_update_animation()


func get_animation_player() -> AnimationPlayer:
	return _anim_player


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
	if grid != null:
		var ext: Vector2 = grid.get_world_half_extents()
		_arena_half_extents = Vector2(maxf(ext.x - 0.55, 1.0), maxf(ext.y - 0.55, 1.0))
	if _fsm != null:
		_fsm.transition_to(STATE_SEEK)
	_update_animation()


func set_helper_level(new_level: int) -> void:
	helper_level = maxi(new_level, 1)


func get_state_name() -> StringName:
	if _fsm == null or _fsm.current_state == null:
		return &""
	return StringName(_fsm.current_state.name)


func get_collect_rate() -> float:
	if config == null:
		return 4.5
	return config.get_helper_loose_rate(helper_level) * maxf(speed_multiplier, 0.1)


func get_backpack_capacity() -> float:
	if config == null:
		return 18.0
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


func move_toward_xz(target_pos: Vector3, delta: float) -> float:
	var diff := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	var dist: float = diff.length()
	if dist <= 0.01:
		velocity = Vector3.ZERO
		return 0.0
	var spd: float = (config.helper_move_speed if config != null else 4.0) * maxf(speed_multiplier, 0.1)
	var step_dist: float = minf(spd * delta, dist)
	var dir: Vector3 = diff / dist
	global_position = Vector3(
		clampf(global_position.x + dir.x * step_dist, -_arena_half_extents.x, _arena_half_extents.x),
		0.0,
		clampf(global_position.z + dir.z * step_dist, -_arena_half_extents.y, _arena_half_extents.y)
	)
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(10.0 * delta, 1.0))
	return maxf(dist - step_dist, 0.0)


func try_spawn_puff(world_pos: Vector3, delta: float) -> void:
	_particle_cooldown = maxf(_particle_cooldown - delta, 0.0)
	if particle_pool != null and _particle_cooldown <= 0.0:
		particle_pool.spawn_burst(world_pos, false, 2)
		_particle_cooldown = 0.22


func try_spawn_unload_clump(station: UnloadStation, delta: float) -> void:
	_clump_cooldown = maxf(_clump_cooldown - delta, 0.0)
	if clump_pool != null and station != null and _clump_cooldown <= 0.0:
		clump_pool.spawn_unload_clump(global_position + Vector3(0.0, 0.85, 0.0), station.get_intake_world_position())
		_clump_cooldown = 0.12


func step_simulation(delta: float) -> void:
	if _fsm != null and _fsm.current_state != null:
		_fsm.current_state.physics_update(delta)
	_update_animation()


func _setup_model_animation_player(root_node: Node) -> AnimationPlayer:
	if root_node == null:
		return null
	var players: Array[Node] = root_node.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return null
	var ap: AnimationPlayer = players[0] as AnimationPlayer
	if ap == null:
		return null
	for anim_name: StringName in ap.get_animation_list():
		var anim: Animation = ap.get_animation(anim_name)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
	return ap


func _update_animation() -> void:
	if _anim_player == null:
		return
	var state_name: StringName = get_state_name()
	var target_clip: StringName = &"Idle"
	if state_name == STATE_CLEAR:
		target_clip = &"Work"
	elif state_name == STATE_SEEK or state_name == STATE_RETURN:
		target_clip = &"Walk"
	if _current_clip != target_clip and _anim_player.has_animation(target_clip):
		_anim_player.play(target_clip, 0.14)
		_current_clip = target_clip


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
	var model_scene: PackedScene = load("res://assets/models/helper_worker/helper_worker.glb") as PackedScene
	if model_scene != null:
		var model: Node3D = model_scene.instantiate() as Node3D
		if model != null:
			model.name = "HelperModel"
			add_child(model)
			_anim_player = _setup_model_animation_player(model)
		var shovel_scene: PackedScene = load("res://assets/models/snow_shovel/snow_shovel.glb") as PackedScene
		if shovel_scene != null:
			var shovel: Node3D = shovel_scene.instantiate() as Node3D
			if shovel != null:
				shovel.name = "HelperShovel"
				shovel.position = Vector3(0.0, 0.02, 0.52)
				shovel.scale = Vector3(0.68, 0.75, 0.75)
				add_child(shovel)
		return
	var body := MeshInstance3D.new()
	body.name = "BodyMesh"
	var cap := CapsuleMesh.new()
	cap.radius = 0.26
	cap.height = 0.90
	body.mesh = cap
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.66, 0.44, 1.0)
	mat.roughness = 0.85
	body.material_override = mat
	body.position = Vector3(0.0, 0.48, 0.0)
	add_child(body)
