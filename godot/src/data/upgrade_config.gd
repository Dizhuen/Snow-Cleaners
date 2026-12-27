class_name UpgradeConfig
extends Resource
## Rebalanced 10-branch open-world progression resource for Snow Cleaners (224x224m, 10 districts).
## All starter branches begin at Level 1; unlockable branches (blower, helper_hire) begin at Level 0.

const BRANCH_SHOVEL: StringName = &"shovel"
const BRANCH_BLOWER: StringName = &"blower"
const BRANCH_CRUST_BREAKER: StringName = &"crust_breaker"
const BRANCH_BACKPACK: StringName = &"backpack"
const BRANCH_MOVE_SPEED: StringName = &"move_speed"
const BRANCH_SNOW_VALUE: StringName = &"snow_value"
const BRANCH_UNLOAD_SPEED: StringName = &"unload_speed"
const BRANCH_STATION_RADIUS: StringName = &"station_radius"
const BRANCH_HELPER_HIRE: StringName = &"helper_hire"
const BRANCH_HELPER_UPGRADE: StringName = &"helper_upgrade"

@export_group("Economy")
@export var coins_per_loose_snow: float = 2.0
@export var unload_full_bonus: float = 1.10
@export var crust_to_loose_ratio: float = 1.5

@export_group("Shovel (Lvl 1..10)")
@export var shovel_costs: PackedInt32Array = PackedInt32Array([0, 40, 95, 220, 480, 1050, 2200, 4600, 9500, 19000])
@export var shovel_width: PackedFloat32Array = PackedFloat32Array([0.85, 1.12, 1.40, 1.70, 2.02, 2.34, 2.66, 2.98, 3.30, 3.60])
@export var shovel_depth: float = 0.56
@export var shovel_forward_offset: float = 0.70
@export var shovel_crust_time: PackedFloat32Array = PackedFloat32Array([0.60, 0.50, 0.40, 0.32, 0.26, 0.21, 0.17, 0.14, 0.12, 0.10])
@export var shovel_loose_rate: PackedFloat32Array = PackedFloat32Array([18.0, 23.0, 29.0, 36.0, 44.0, 54.0, 65.0, 76.0, 86.0, 96.0])
@export var shovel_snow_slowdown: float = 0.84
@export var shovel_crust_slowdown: float = 0.76

@export_group("Snowblower (Lvl 0..10)")
@export var blower_costs: PackedInt32Array = PackedInt32Array([120, 220, 480, 1050, 2200, 4500, 9000, 18000, 35000, 68000])
@export var blower_width: PackedFloat32Array = PackedFloat32Array([0.0, 1.25, 1.60, 1.98, 2.38, 2.78, 3.18, 3.58, 4.00, 4.40, 4.80])
@export var blower_depth: float = 0.72
@export var blower_forward_offset: float = 0.82
@export var blower_loose_rate: PackedFloat32Array = PackedFloat32Array([0.0, 28.0, 36.0, 46.0, 58.0, 72.0, 88.0, 104.0, 120.0, 134.0, 150.0])
@export var blower_snow_slowdown: float = 0.91

@export_group("Icebreaker / Crust Mastery (Lvl 1..8)")
@export var crust_breaker_costs: PackedInt32Array = PackedInt32Array([0, 80, 210, 520, 1250, 3000, 7200, 16500])
@export var crust_damage_mult: PackedFloat32Array = PackedFloat32Array([1.0, 1.30, 1.65, 2.00, 2.40, 2.80, 3.15, 3.50])
@export var snow_drag_reduction: PackedFloat32Array = PackedFloat32Array([0.0, 0.18, 0.34, 0.50, 0.65, 0.78, 0.90, 1.00])

@export_group("Backpack (Lvl 1..10)")
@export var backpack_costs: PackedInt32Array = PackedInt32Array([0, 55, 140, 320, 720, 1550, 3300, 6800, 14000, 28000])
@export var backpack_capacity: PackedFloat32Array = PackedFloat32Array([25.0, 50.0, 90.0, 150.0, 240.0, 370.0, 540.0, 740.0, 960.0, 1200.0])

@export_group("Winter Boots / Move Speed (Lvl 1..8)")
@export var move_speed_costs: PackedInt32Array = PackedInt32Array([0, 65, 175, 420, 980, 2200, 4900, 11000])
@export var move_speed_values: PackedFloat32Array = PackedFloat32Array([5.4, 6.0, 6.6, 7.2, 7.8, 8.4, 9.0, 9.6])

@export_group("Snow Value Multiplier (Lvl 1..10)")
@export var snow_value_costs: PackedInt32Array = PackedInt32Array([0, 90, 240, 580, 1350, 3100, 6900, 15000, 32000, 65000])
@export var snow_value_mult: PackedFloat32Array = PackedFloat32Array([1.0, 1.25, 1.55, 1.90, 2.30, 2.75, 3.25, 3.80, 4.40, 5.20])

@export_group("Turbo Unload & Full Bonus (Lvl 1..8)")
@export var unload_speed_costs: PackedInt32Array = PackedInt32Array([0, 70, 185, 460, 1100, 2600, 6000, 13500])
@export var unload_rate_values: PackedFloat32Array = PackedFloat32Array([45.0, 75.0, 120.0, 185.0, 275.0, 390.0, 540.0, 720.0])
@export var unload_full_bonus_values: PackedFloat32Array = PackedFloat32Array([1.10, 1.15, 1.20, 1.25, 1.30, 1.35, 1.42, 1.50])

@export_group("Unload Stations (Lvl 1..8)")
@export var station_radius_costs: PackedInt32Array = PackedInt32Array([0, 75, 190, 460, 1080, 2500, 5600, 12500])
@export var station_radius_bonus: PackedFloat32Array = PackedFloat32Array([0.0, 0.8, 1.6, 2.5, 3.6, 4.8, 6.1, 7.5])
@export var station_base_unload_radius: float = 2.6
@export var station_interact_radius: float = 6.2
@export var station_unload_rate: float = 45.0

@export_group("Helpers (Up to 6 Robots, Lvl 1..8)")
@export var helper_hire_costs: PackedInt32Array = PackedInt32Array([250, 750, 1900, 4500, 10500, 24000])
@export var helper_upgrade_costs: PackedInt32Array = PackedInt32Array([0, 300, 750, 1800, 4200, 9500, 21000, 46000])
@export var helper_loose_rate: PackedFloat32Array = PackedFloat32Array([5.0, 8.0, 11.5, 15.5, 20.0, 25.0, 31.0, 38.0])
@export var helper_backpack_capacity: PackedFloat32Array = PackedFloat32Array([20.0, 35.0, 55.0, 80.0, 110.0, 145.0, 185.0, 240.0])
@export var helper_move_speed: float = 4.2
@export var helper_move_speed_per_level: float = 0.45

@export_group("Interaction & Feel")
@export var tool_switch_hysteresis_sec: float = 0.25


static func get_default_levels() -> Dictionary:
	return {
		BRANCH_SHOVEL: 1,
		BRANCH_BLOWER: 0,
		BRANCH_CRUST_BREAKER: 1,
		BRANCH_BACKPACK: 1,
		BRANCH_MOVE_SPEED: 1,
		BRANCH_SNOW_VALUE: 1,
		BRANCH_UNLOAD_SPEED: 1,
		BRANCH_STATION_RADIUS: 1,
		BRANCH_HELPER_HIRE: 0,
		BRANCH_HELPER_UPGRADE: 1,
	}


func get_max_level(branch_id: StringName, max_helpers_override: int = -1) -> int:
	match branch_id:
		BRANCH_SHOVEL:
			return shovel_costs.size()
		BRANCH_BLOWER:
			return blower_costs.size()
		BRANCH_CRUST_BREAKER:
			return crust_breaker_costs.size()
		BRANCH_BACKPACK:
			return backpack_costs.size()
		BRANCH_MOVE_SPEED:
			return move_speed_costs.size()
		BRANCH_SNOW_VALUE:
			return snow_value_costs.size()
		BRANCH_UNLOAD_SPEED:
			return unload_speed_costs.size()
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
		BRANCH_CRUST_BREAKER:
			return crust_breaker_costs[clampi(current_level, 0, crust_breaker_costs.size() - 1)]
		BRANCH_BACKPACK:
			return backpack_costs[clampi(current_level, 0, backpack_costs.size() - 1)]
		BRANCH_MOVE_SPEED:
			return move_speed_costs[clampi(current_level, 0, move_speed_costs.size() - 1)]
		BRANCH_SNOW_VALUE:
			return snow_value_costs[clampi(current_level, 0, snow_value_costs.size() - 1)]
		BRANCH_UNLOAD_SPEED:
			return unload_speed_costs[clampi(current_level, 0, unload_speed_costs.size() - 1)]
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
	var bonus: float = float(maxi(level - 1, 0)) * 0.015
	return clampf(base + bonus, 0.65, 0.98)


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
	var bonus: float = float(maxi(level - 1, 0)) * 0.012
	return clampf(blower_snow_slowdown + bonus, 0.78, 0.99)


func get_crust_damage_mult(level: int) -> float:
	var idx: int = clampi(level - 1, 0, crust_damage_mult.size() - 1)
	return crust_damage_mult[idx]


func get_snow_drag_reduction(level: int) -> float:
	var idx: int = clampi(level - 1, 0, snow_drag_reduction.size() - 1)
	return clampf(snow_drag_reduction[idx], 0.0, 1.0)


func get_backpack_capacity(level: int) -> float:
	var idx: int = clampi(level - 1, 0, backpack_capacity.size() - 1)
	return maxf(backpack_capacity[idx], 1.0)


func get_player_move_speed(level: int) -> float:
	var idx: int = clampi(level - 1, 0, move_speed_values.size() - 1)
	return move_speed_values[idx]


func get_snow_value_mult(level: int) -> float:
	var idx: int = clampi(level - 1, 0, snow_value_mult.size() - 1)
	return snow_value_mult[idx]


func get_unload_rate(level: int) -> float:
	var idx: int = clampi(level - 1, 0, unload_rate_values.size() - 1)
	return unload_rate_values[idx]


func get_unload_full_bonus(level: int) -> float:
	var idx: int = clampi(level - 1, 0, unload_full_bonus_values.size() - 1)
	return unload_full_bonus_values[idx]


func get_station_radius_bonus(level: int) -> float:
	var idx: int = clampi(level - 1, 0, station_radius_bonus.size() - 1)
	return maxf(station_radius_bonus[idx], 0.0)


func get_helper_loose_rate(level: int) -> float:
	var idx: int = clampi(level - 1, 0, helper_loose_rate.size() - 1)
	return helper_loose_rate[idx]


func get_helper_backpack_capacity(level: int) -> float:
	var idx: int = clampi(level - 1, 0, helper_backpack_capacity.size() - 1)
	return maxf(helper_backpack_capacity[idx], 1.0)


func get_helper_move_speed(level: int) -> float:
	return helper_move_speed + float(maxi(level - 1, 0)) * helper_move_speed_per_level
