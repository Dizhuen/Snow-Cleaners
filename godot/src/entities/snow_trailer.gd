class_name SnowTrailer
extends CharacterBody3D
## Towable portable snow trailer with soft hitching (Risk R-02), deposit radius, and +10% full-unload bonus.

signal trailer_changed(current: float, max_cap: float)
signal trailer_unloaded(coins_earned: int, was_full: bool)
signal hitch_changed(is_hitched: bool)

@export var config: UpgradeConfig = null
@export var tow_follow_speed: float = 7.5
@export var min_hitch_distance: float = 1.65

var trailer_level: int = 1
var current_snow: float = 0.0
var is_hitched: bool = false
var income_multiplier: float = 1.0

var _tow_target: PlayerController = null
var _arena_half_extents: Vector2 = Vector2(9.2, 7.2)

@onready var snow_pile_mesh: MeshInstance3D = $VisualRoot/SnowPileMesh
@onready var hitch_indicator: MeshInstance3D = $VisualRoot/HitchIndicator


func _ready() -> void:
	if config == null:
		config = UpgradeConfig.new()
	_update_visuals()


func setup(upgrade_config: UpgradeConfig, half_extents: Vector2) -> void:
	config = upgrade_config if upgrade_config != null else UpgradeConfig.new()
	_arena_half_extents = Vector2(
		maxf(half_extents.x - 0.85, 1.0),
		maxf(half_extents.y - 0.85, 1.0)
	)
	reset_state()


func reset_state() -> void:
	trailer_level = 1
	current_snow = 0.0
	income_multiplier = 1.0
	detach()
	_update_visuals()
	_emit_changed()


func get_capacity() -> float:
	if config == null:
		return 60.0
	return config.get_trailer_capacity(trailer_level)


func get_free_space() -> float:
	return maxf(get_capacity() - current_snow, 0.0)


func has_space() -> bool:
	return get_free_space() > 0.05


func is_full() -> bool:
	return not has_space()


func set_level(new_level: int) -> void:
	trailer_level = maxi(new_level, 1)
	_update_visuals()
	_emit_changed()


func add_snow(amount: float) -> float:
	if amount <= 0.001:
		return 0.0
	var accepted: float = minf(amount, get_free_space())
	if accepted <= 0.0:
		return 0.0
	current_snow = minf(current_snow + accepted, get_capacity())
	_update_visuals()
	_emit_changed()
	return accepted


func preview_unload_coins() -> int:
	if current_snow <= 0.001 or config == null:
		return 0
	var was_full: bool = is_full()
	var bonus: float = config.unload_full_bonus if was_full else 1.0
	return maxi(int(round(current_snow * config.coins_per_loose_snow * income_multiplier * bonus)), 1)


func unload() -> int:
	if current_snow <= 0.001 or config == null:
		return 0
	var was_full: bool = is_full()
	var coins: int = preview_unload_coins()
	current_snow = 0.0
	_update_visuals()
	_emit_changed()
	trailer_unloaded.emit(coins, was_full)
	if EventBus != null:
		EventBus.trailer_unloaded.emit(coins, was_full)
	return coins


func can_hitch(player: PlayerController) -> bool:
	if player == null or config == null:
		return false
	var d: float = Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	return d <= config.trailer_hitch_radius


func can_deposit(world_pos: Vector3) -> bool:
	if config == null:
		return false
	var d: float = Vector2(world_pos.x - global_position.x, world_pos.z - global_position.z).length()
	return d <= config.trailer_deposit_radius


func toggle_hitch(player: PlayerController) -> bool:
	if is_hitched:
		detach()
		return false
	if can_hitch(player):
		is_hitched = true
		_tow_target = player
		_update_visuals()
		hitch_changed.emit(true)
		return true
	return false


func detach() -> void:
	var changed: bool = is_hitched
	is_hitched = false
	_tow_target = null
	velocity = Vector3.ZERO
	_update_visuals()
	if changed:
		hitch_changed.emit(false)


func _physics_process(delta: float) -> void:
	if not is_hitched or _tow_target == null or not is_instance_valid(_tow_target):
		velocity = Vector3.ZERO
		return

	var to_player := Vector3(
		_tow_target.global_position.x - global_position.x,
		0.0,
		_tow_target.global_position.z - global_position.z
	)
	var dist: float = to_player.length()

	# Anti-snag safety (Risk R-02): auto-detach if stretched beyond threshold
	if config != null and dist > config.trailer_auto_detach_dist:
		detach()
		return

	if dist > min_hitch_distance:
		var dir: Vector3 = to_player / dist
		var desired_pos: Vector3 = _tow_target.global_position - dir * min_hitch_distance
		var step: Vector3 = desired_pos - global_position
		velocity = Vector3(step.x, 0.0, step.z) * tow_follow_speed
		move_and_slide()
		var target_yaw: float = atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(8.0 * delta, 1.0))
	else:
		velocity = Vector3.ZERO

	global_position = Vector3(
		clampf(global_position.x, -_arena_half_extents.x, _arena_half_extents.x),
		0.0,
		clampf(global_position.z, -_arena_half_extents.y, _arena_half_extents.y)
	)


func _update_visuals() -> void:
	if snow_pile_mesh != null:
		var ratio: float = clampf(current_snow / maxf(get_capacity(), 1.0), 0.0, 1.0)
		snow_pile_mesh.visible = ratio > 0.02
		snow_pile_mesh.scale = Vector3(1.0, maxf(ratio, 0.06), 1.0)
		snow_pile_mesh.position.y = 0.42 + ratio * 0.28
	if hitch_indicator != null:
		hitch_indicator.visible = is_hitched


func _emit_changed() -> void:
	var cap: float = get_capacity()
	trailer_changed.emit(current_snow, cap)
	if EventBus != null:
		EventBus.trailer_changed.emit(current_snow, cap)
