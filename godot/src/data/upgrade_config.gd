class_name UpgradeConfig
extends Resource
## Data-driven balance and upgrade progression resource for Snow Cleaners (instant OBB contact collection, width upgrades, subtle snow slowdown).

const BRANCH_SHOVEL: StringName = &"shovel"
const BRANCH_BLOWER: StringName = &"blower"
const BRANCH_BACKPACK: StringName = &"backpack"
const BRANCH_STATION_RADIUS: StringName = &"station_radius"
const BRANCH_HELPER_HIRE: StringName = &"helper_hire"
const BRANCH_HELPER_UPGRADE: StringName = &"helper_upgrade"

@export_group("Economy")
@export var coins_per_loose_snow: float = 2.0
@export var unload_full_bonus: float = 1.10
@export var crust_to_loose_ratio: float = 1.5

@export_group("Shovel (Lvl 1..5)")
@export var shovel_costs: PackedInt32Array = PackedInt32Array([0, 40, 86, 185, 398])
@export var shovel_width: PackedFloat32Array = PackedFloat32Array([0.85, 1.10, 1.38, 1.68, 2.00])
@export var shovel_depth: float = 0.52
@export var shovel_forward_offset: float = 0.68
@export var shovel_crust_time: PackedFloat32Array = PackedFloat32Array([0.60, 0.50, 0.40, 0.32, 0.24])
@export var shovel_loose_rate: PackedFloat32Array = PackedFloat32Array([18.0, 22.0, 26.0, 32.0, 38.0])
@export var shovel_snow_slowdown: float = 0.84
@export var shovel_crust_slowdown: float = 0.76

@export_group("Snowblower (Lvl 0..5)")
@export var blower_costs: PackedInt32Array = PackedInt32Array([120, 180, 405, 911, 2050])
@export var blower_width: PackedFloat32Array = PackedFloat32Array([0.0, 1.25, 1.55, 1.90, 2.25, 2.65])
@export var blower_depth: float = 0.66
@export var blower_forward_offset: float = 0.78
@export var blower_loose_rate: PackedFloat32Array = PackedFloat32Array([0.0, 26.0, 32.0, 38.0, 46.0, 56.0])
@export var blower_snow_slowdown: float = 0.91

@export_group("Backpack (Lvl 1..5)")
@export var backpack_costs: PackedInt32Array = PackedInt32Array([0, 55, 140, 340, 820])
@export var backpack_capacity: PackedFloat32Array = PackedFloat32Array([25.0, 45.0, 70.0, 105.0, 150.0])

@export_group("Unload Stations (Lvl 1..5)")
@export var station_radius_costs: PackedInt32Array = PackedInt32Array([0, 75, 190, 480, 1150])
@export var station_radius_bonus: PackedFloat32Array = PackedFloat32Array([0.0, 0.7, 1.4, 2.2, 3.2])
@export var station_base_unload_radius: float = 2.6
@export var station_interact_radius: float = 6.2
@export var station_unload_rate: float = 28.0

@export_group("Helpers")
@export var helper_hire_costs: PackedInt32Array = PackedInt32Array([250, 950, 3200])
@export var helper_upgrade_costs: PackedInt32Array = PackedInt32Array([0, 300, 750, 1875, 4680])
@export var helper_loose_rate: PackedFloat32Array = PackedFloat32Array([4.5, 6.5, 8.5, 11.0, 14.0])
@export var helper_backpack_capacity: PackedFloat32Array = PackedFloat32Array([18.0, 28.0, 40.0, 55.0, 75.0])
@export var helper_move_speed: float = 4.0

@export_group("Interaction & Feel")
@export var tool_switch_hysteresis_sec: float = 0.25


func get_max_level(branch_id: StringName, max_helpers_override: int = -1) -> int:
	match branch_id:
		BRANCH_SHOVEL:
			return shovel_costs.size()
		BRANCH_BLOWER:
			return blower_costs.size()
		BRANCH_BACKPACK:
			return backpack_costs.size()
		BRANCH_STATION_RADIUS:
			return station_radius_costs.size()
		BRANCH_HELPER_HIRE:
			if max_helpers_override >= 0:
				return mini(max_helpers_override, helper_hire_costs.size())
			return helper_hire_costs.size()
		BRANCH_HELPER_UPGRADE:
			return helper_upgrade_costs.size()
		_:
			return 1


func get_next_upgrade_cost(branch_id: StringName, current_level: int, max_helpers_override: int = -1) -> int:
	var max_lvl: int = get_max_level(branch_id, max_helpers_override)
	if current_level >= max_lvl:
		return -1
	match branch_id:
		BRANCH_SHOVEL:
			return shovel_costs[clampi(current_level, 0, shovel_costs.size() - 1)]
		BRANCH_BLOWER:
			return blower_costs[clampi(current_level, 0, blower_costs.size() - 1)]
		BRANCH_BACKPACK:
			return backpack_costs[clampi(current_level, 0, backpack_costs.size() - 1)]
		BRANCH_STATION_RADIUS:
			return station_radius_costs[clampi(current_level, 0, station_radius_costs.size() - 1)]
		BRANCH_HELPER_HIRE:
			return helper_hire_costs[clampi(current_level, 0, helper_hire_costs.size() - 1)]
		BRANCH_HELPER_UPGRADE:
			return helper_upgrade_costs[clampi(current_level, 0, helper_upgrade_costs.size() - 1)]
		_:
			return -1


func get_shovel_width(level: int) -> float:
	var idx: int = clampi(level - 1, 0, shovel_width.size() - 1)
	return shovel_width[idx]


func get_shovel_radius(level: int) -> float:
	return get_shovel_width(level) * 0.5


func get_shovel_obb_half_extents(level: int) -> Vector2:
	return Vector2(get_shovel_width(level) * 0.5, maxf(shovel_depth, 0.1) * 0.5)


func get_shovel_crust_dps(level: int) -> float:
	var idx: int = clampi(level - 1, 0, shovel_crust_time.size() - 1)
	return 1.0 / maxf(shovel_crust_time[idx], 0.05)


func get_shovel_loose_rate(level: int) -> float:
	var idx: int = clampi(level - 1, 0, shovel_loose_rate.size() - 1)
	return shovel_loose_rate[idx]


func get_shovel_slowdown_scale(level: int, hit_crust: bool) -> float:
	var base: float = shovel_crust_slowdown if hit_crust else shovel_snow_slowdown
	var bonus: float = float(maxi(level - 1, 0)) * 0.02
	return clampf(base + bonus, 0.65, 0.96)


func get_blower_width(level: int) -> float:
	var idx: int = clampi(level, 0, blower_width.size() - 1)
	return blower_width[idx]


func get_blower_radius(level: int) -> float:
	return get_blower_width(level) * 0.5


func get_blower_obb_half_extents(level: int) -> Vector2:
	return Vector2(get_blower_width(level) * 0.5, maxf(blower_depth, 0.1) * 0.5)


func get_blower_loose_rate(level: int) -> float:
	var idx: int = clampi(level, 0, blower_loose_rate.size() - 1)
	return blower_loose_rate[idx]


func get_blower_slowdown_scale(level: int) -> float:
	var bonus: float = float(maxi(level - 1, 0)) * 0.015
	return clampf(blower_snow_slowdown + bonus, 0.78, 0.97)


func get_backpack_capacity(level: int) -> float:
	var idx: int = clampi(level - 1, 0, backpack_capacity.size() - 1)
	return maxf(backpack_capacity[idx], 1.0)


func get_station_radius_bonus(level: int) -> float:
	var idx: int = clampi(level - 1, 0, station_radius_bonus.size() - 1)
	return maxf(station_radius_bonus[idx], 0.0)


func get_helper_loose_rate(level: int) -> float:
	var idx: int = clampi(level - 1, 0, helper_loose_rate.size() - 1)
	return helper_loose_rate[idx]


func get_helper_backpack_capacity(level: int) -> float:
	var idx: int = clampi(level - 1, 0, helper_backpack_capacity.size() - 1)
	return maxf(helper_backpack_capacity[idx], 1.0)
