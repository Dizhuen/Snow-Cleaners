class_name ToolController
extends Node
## Manages player snow-clearing tools (Shovel + unlockable Snowblower), exact OBB blade contact, auto-selection hysteresis, and backpack.

enum ToolType {
	SHOVEL = 0,
	BLOWER = 1,
}

signal active_tool_changed(tool_id: int)
signal backpack_changed(current: float, max_cap: float)
signal snow_collected(amount: float)
signal tool_dimensions_changed()

@export var config: UpgradeConfig = null

var shovel_level: int = 1
var blower_level: int = 0
var backpack_level: int = 1
var crust_breaker_level: int = 1
var backpack_snow: float = 0.0
var full_bonus_armed: bool = false

var active_tool: int = ToolType.SHOVEL
var auto_work_enabled: bool = true
var auto_tool_select: bool = true
var speed_multiplier: float = 1.0

var _pending_tool: int = ToolType.SHOVEL
const POST_SWITCH_COOLDOWN_SEC: float = 0.90

var _switch_timer: float = 0.0
var _post_switch_cooldown: float = 0.0
var _particle_cooldown: float = 0.0
var _clump_cooldown: float = 0.0


func setup(upgrade_config: UpgradeConfig) -> void:
	config = upgrade_config if upgrade_config != null else UpgradeConfig.new()
	reset_state()


func reset_state() -> void:
	shovel_level = 1
	blower_level = 0
	backpack_level = 1
	crust_breaker_level = 1
	backpack_snow = 0.0
	full_bonus_armed = false
	active_tool = ToolType.SHOVEL
	auto_work_enabled = true
	auto_tool_select = true
	speed_multiplier = 1.0
	_pending_tool = ToolType.SHOVEL
	_switch_timer = 0.0
	_particle_cooldown = 0.0
	_clump_cooldown = 0.0
	_emit_backpack()
	_emit_tool()
	tool_dimensions_changed.emit()


func is_blower_unlocked() -> bool:
	return blower_level >= 1


func get_backpack_capacity() -> float:
	if config == null:
		return 25.0
	return config.get_backpack_capacity(backpack_level)


func get_backpack_free_space() -> float:
	return maxf(get_backpack_capacity() - backpack_snow, 0.0)


func is_backpack_full() -> bool:
	return get_backpack_free_space() <= 0.01


func get_active_tool_half_extents() -> Vector2:
	if config == null:
		return Vector2(0.36, 0.24)
	if active_tool == ToolType.BLOWER and is_blower_unlocked():
		return config.get_blower_obb_half_extents(blower_level)
	return config.get_shovel_obb_half_extents(shovel_level)


func get_active_tool_forward_offset() -> float:
	if config == null:
		return 0.68
	if active_tool == ToolType.BLOWER and is_blower_unlocked():
		return config.blower_forward_offset
	return config.shovel_forward_offset


func get_active_work_radius() -> float:
	var he: Vector2 = get_active_tool_half_extents()
	return maxf(he.x, he.y)


func get_active_loose_rate() -> float:
	if config == null:
		return 5.5
	var mult: float = maxf(speed_multiplier, 0.1)
	if active_tool == ToolType.BLOWER and is_blower_unlocked():
		return config.get_blower_loose_rate(blower_level) * mult
	return config.get_shovel_loose_rate(shovel_level) * mult


func set_auto_work(enabled: bool) -> void:
	auto_work_enabled = enabled


func set_manual_tool(tool_id: int) -> bool:
	if tool_id == ToolType.BLOWER and not is_blower_unlocked():
		return false
	auto_tool_select = false
	_pending_tool = tool_id
	_switch_timer = 0.0
	if active_tool != tool_id:
		active_tool = tool_id
		_emit_tool()
	return true


func enable_auto_tool_select() -> void:
	auto_tool_select = true
	_switch_timer = 0.0


func toggle_manual_tool() -> int:
	if not is_blower_unlocked():
		return active_tool
	if not auto_tool_select and active_tool == ToolType.BLOWER:
		enable_auto_tool_select()
		return active_tool
	var next_tool: int = ToolType.BLOWER if active_tool == ToolType.SHOVEL else ToolType.SHOVEL
	set_manual_tool(next_tool)
	return active_tool


func add_snow(amount: float) -> float:
	if amount <= 0.0001:
		return 0.0
	var cap: float = get_backpack_capacity()
	var added: float = minf(amount, maxf(cap - backpack_snow, 0.0))
	if added <= 0.0001:
		return 0.0
	backpack_snow = minf(backpack_snow + added, cap)
	if backpack_snow >= cap * 0.98:
		full_bonus_armed = true
	snow_collected.emit(added)
	if EventBus != null:
		EventBus.snow_collected.emit(added)
	_emit_backpack()
	return added


func extract_snow(max_amount: float) -> float:
	if backpack_snow <= 0.001 or max_amount <= 0.001:
		return 0.0
	var moved: float = minf(backpack_snow, max_amount)
	backpack_snow = maxf(backpack_snow - moved, 0.0)
	if backpack_snow < 0.01:
		backpack_snow = 0.0
		full_bonus_armed = false
	_emit_backpack()
	return moved


func apply_upgrade(branch_id: StringName, new_level: int) -> void:
	match branch_id:
		UpgradeConfig.BRANCH_SHOVEL:
			shovel_level = maxi(new_level, 1)
			tool_dimensions_changed.emit()
		UpgradeConfig.BRANCH_BLOWER:
			blower_level = maxi(new_level, 0)
			if blower_level == 1 and auto_tool_select:
				_switch_timer = 0.0
			tool_dimensions_changed.emit()
		UpgradeConfig.BRANCH_BACKPACK:
			backpack_level = maxi(new_level, 1)
			full_bonus_armed = backpack_snow >= get_backpack_capacity() * 0.98
			_emit_backpack()
		UpgradeConfig.BRANCH_CRUST_BREAKER:
			crust_breaker_level = maxi(new_level, 1)


func tick_work(
	delta: float,
	grid: SnowGridData,
	particle_pool: SnowParticlePool,
	player_pos: Vector3,
	facing_dir: Vector3,
	is_manual_trigger: bool = false,
	clump_pool: SnowClumpPool = null,
	player_node: Node3D = null
) -> Dictionary:
	var empty_result: Dictionary = {
		"collected": 0.0,
		"crust_broken": 0,
		"cells_cleared": 0,
		"did_work": false,
		"work_center": player_pos,
		"move_speed_scale": 1.0,
	}
	if grid == null or config == null or delta <= 0.0:
		return empty_result
	if not auto_work_enabled and not is_manual_trigger:
		return empty_result

	var flat_facing := Vector3(facing_dir.x, 0.0, facing_dir.z)
	if flat_facing.length_squared() < 0.001:
		flat_facing = Vector3(0.0, 0.0, -1.0)
	else:
		flat_facing = flat_facing.normalized()

	# Auto-tool selection with hysteresis using the tool blade contact box
	if auto_tool_select:
		_update_auto_tool(delta, grid, player_pos, flat_facing)

	var is_shovel: bool = (active_tool == ToolType.SHOVEL) or not is_blower_unlocked()
	var work_center: Vector3 = player_pos + flat_facing * get_active_tool_forward_offset()
	var half_extents: Vector2 = get_active_tool_half_extents()
	var free_space: float = get_backpack_free_space()
	if free_space <= 0.01:
		empty_result["backpack_full"] = true
		empty_result["work_center"] = work_center
		return empty_result
	# Instant snow collection on blade/auger contact (capped strictly by remaining backpack space)
	var crust_damage: float = (10.0 * config.get_crust_damage_mult(crust_breaker_level)) if is_shovel else 0.0
	var loose_budget: float = free_space

	var res: Dictionary = grid.work_obb_budgeted(
		work_center,
		flat_facing,
		half_extents.x,
		half_extents.y,
		crust_damage,
		loose_budget,
		is_shovel
	)

	var collected: float = float(res["collected"])
	var crust_broken: int = int(res["crust_broken"])
	var cells_cleared: int = int(res["cells_cleared"])
	var hit_crust: bool = bool(res["hit_crust"])
	var hit_loose: bool = bool(res["hit_loose"])

	if collected > 0.0:
		add_snow(collected)

	_particle_cooldown = maxf(_particle_cooldown - delta, 0.0)
	if particle_pool != null and _particle_cooldown <= 0.0 and (hit_crust or hit_loose or crust_broken > 0):
		particle_pool.spawn_burst(work_center, hit_crust or crust_broken > 0, 4 if crust_broken > 0 else 2)
		_particle_cooldown = 0.08

	_clump_cooldown = maxf(_clump_cooldown - delta, 0.0)
	if clump_pool != null and player_node != null and _clump_cooldown <= 0.0 and (collected > 0.02 or crust_broken > 0):
		clump_pool.spawn_collect_clump(work_center, player_node, Vector3(0.0, 0.96, 0.0), crust_broken > 0)
		_clump_cooldown = 0.075 if active_tool == ToolType.BLOWER else 0.10

	var did_work: bool = hit_crust or hit_loose or crust_broken > 0
	var move_speed_scale: float = 1.0
	if did_work:
		if is_shovel:
			move_speed_scale = config.get_shovel_slowdown_scale(shovel_level, hit_crust or crust_broken > 0)
		else:
			move_speed_scale = config.get_blower_slowdown_scale(blower_level)
		move_speed_scale = lerpf(move_speed_scale, 1.0, config.get_snow_drag_reduction(crust_breaker_level))

	return {
		"collected": collected,
		"crust_broken": crust_broken,
		"cells_cleared": cells_cleared,
		"did_work": did_work,
		"work_center": work_center,
		"move_speed_scale": move_speed_scale,
	}


func _update_auto_tool(delta: float, grid: SnowGridData, player_pos: Vector3, flat_facing: Vector3) -> void:
	if _post_switch_cooldown > 0.0:
		_post_switch_cooldown = maxf(_post_switch_cooldown - delta, 0.0)
		return
	if not is_blower_unlocked():
		if active_tool != ToolType.SHOVEL:
			active_tool = ToolType.SHOVEL
			_emit_tool()
		_pending_tool = ToolType.SHOVEL
		_switch_timer = 0.0
		return

	var shovel_he: Vector2 = config.get_shovel_obb_half_extents(shovel_level)
	var blower_he: Vector2 = config.get_blower_obb_half_extents(blower_level)
	var scan_hw: float = maxf(shovel_he.x, blower_he.x)
	var scan_hd: float = maxf(shovel_he.y, blower_he.y) + 0.08
	var scan_offset: float = (config.shovel_forward_offset + config.blower_forward_offset) * 0.5
	var scan_center: Vector3 = player_pos + flat_facing * scan_offset

	var has_crust: bool = grid.has_cell_type_in_obb(scan_center, flat_facing, scan_hw, scan_hd, SnowGridData.CELL_CRUST)
	var has_loose: bool = grid.has_cell_type_in_obb(scan_center, flat_facing, scan_hw, scan_hd, SnowGridData.CELL_LOOSE)

	var desired: int = active_tool
	if has_crust:
		desired = ToolType.SHOVEL
	elif has_loose:
		desired = ToolType.BLOWER

	if desired == active_tool:
		_pending_tool = active_tool
		_switch_timer = 0.0
		return

	if desired != _pending_tool:
		_pending_tool = desired
		_switch_timer = 0.0

	_switch_timer += delta
	if _switch_timer >= config.tool_switch_hysteresis_sec:
		active_tool = desired
		_switch_timer = 0.0
		_post_switch_cooldown = POST_SWITCH_COOLDOWN_SEC
		_emit_tool()


func _emit_backpack() -> void:
	var cap: float = get_backpack_capacity()
	backpack_changed.emit(backpack_snow, cap)
	if EventBus != null:
		EventBus.backpack_changed.emit(backpack_snow, cap)


func _emit_tool() -> void:
	active_tool_changed.emit(active_tool)
	if EventBus != null:
		EventBus.active_tool_changed.emit(active_tool)
