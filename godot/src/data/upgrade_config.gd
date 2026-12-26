class_name UpgradeConfig
extends Resource
## Data-driven balance and upgrade progression resource for Snow Cleaners (docs/GDD.md).

const BRANCH_SHOVEL: StringName = &"shovel"
const BRANCH_BLOWER: StringName = &"blower"
const BRANCH_BACKPACK: StringName = &"backpack"
const BRANCH_TRAILER: StringName = &"trailer"
const BRANCH_HELPER_HIRE: StringName = &"helper_hire"
const BRANCH_HELPER_UPGRADE: StringName = &"helper_upgrade"

@export_group("Economy")
@export var coins_per_loose_snow: float = 2.0
@export var unload_full_bonus: float = 1.10
@export var manhole_coins_per_snow: float = 1.5
@export var crust_to_loose_ratio: float = 1.5

@export_group("Shovel (Lvl 1..5)")
@export var shovel_costs: PackedInt32Array = PackedInt32Array([0, 40, 86, 185, 398])
@export var shovel_radius: PackedFloat32Array = PackedFloat32Array([1.1, 1.3, 1.5, 1.7, 1.9])
@export var shovel_crust_time: PackedFloat32Array = PackedFloat32Array([0.65, 0.55, 0.45, 0.35, 0.25])
@export var shovel_loose_rate: PackedFloat32Array = PackedFloat32Array([2.0, 2.75, 3.5, 4.25, 5.0])

@export_group("Snowblower (Lvl 0..5)")
@export var blower_costs: PackedInt32Array = PackedInt32Array([120, 180, 405, 911, 2050])
@export var blower_width: PackedFloat32Array = PackedFloat32Array([0.0, 1.2, 1.5, 1.8, 2.1, 2.4])
@export var blower_loose_rate: PackedFloat32Array = PackedFloat32Array([0.0, 4.5, 6.8, 9.2, 11.6, 14.0])

@export_group("Backpack (Lvl 1..5)")
@export var backpack_costs: PackedInt32Array = PackedInt32Array([0, 60, 150, 375, 940])
@export var backpack_capacity: PackedFloat32Array = PackedFloat32Array([15.0, 25.0, 35.0, 45.0, 55.0])

@export_group("Trailer (Lvl 1..5)")
@export var trailer_costs: PackedInt32Array = PackedInt32Array([0, 100, 260, 675, 1750])
@export var trailer_capacity: PackedFloat32Array = PackedFloat32Array([60.0, 105.0, 150.0, 195.0, 240.0])

@export_group("Helpers")
@export var helper_hire_costs: PackedInt32Array = PackedInt32Array([250, 950, 3200])
@export var helper_upgrade_costs: PackedInt32Array = PackedInt32Array([0, 300, 750, 1875, 4680])
@export var helper_loose_rate: PackedFloat32Array = PackedFloat32Array([1.8, 2.6, 3.4, 4.2, 5.0])
@export var helper_backpack_capacity: PackedFloat32Array = PackedFloat32Array([10.0, 15.0, 20.0, 25.0, 30.0])
@export var helper_move_speed: float = 3.8

@export_group("Interaction & Feel")
@export var tool_switch_hysteresis_sec: float = 0.25
@export var trailer_deposit_radius: float = 2.2
@export var trailer_hitch_radius: float = 2.5
@export var trailer_auto_detach_dist: float = 4.0
@export var manhole_hint_radius: float = 5.5


func get_max_level(branch_id: StringName, max_helpers_override: int = -1) -> int:
	match branch_id:
		BRANCH_SHOVEL:
			return shovel_costs.size()
		BRANCH_BLOWER:
			return blower_costs.size()
		BRANCH_BACKPACK:
			return backpack_costs.size()
		BRANCH_TRAILER:
			return trailer_costs.size()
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
		BRANCH_TRAILER:
			return trailer_costs[clampi(current_level, 0, trailer_costs.size() - 1)]
		BRANCH_HELPER_HIRE:
			return helper_hire_costs[clampi(current_level, 0, helper_hire_costs.size() - 1)]
		BRANCH_HELPER_UPGRADE:
			return helper_upgrade_costs[clampi(current_level, 0, helper_upgrade_costs.size() - 1)]
		_:
			return -1


func get_shovel_radius(level: int) -> float:
	var idx: int = clampi(level - 1, 0, shovel_radius.size() - 1)
	return shovel_radius[idx]


func get_shovel_crust_dps(level: int) -> float:
	var idx: int = clampi(level - 1, 0, shovel_crust_time.size() - 1)
	return 1.0 / maxf(shovel_crust_time[idx], 0.05)


func get_shovel_loose_rate(level: int) -> float:
	var idx: int = clampi(level - 1, 0, shovel_loose_rate.size() - 1)
	return shovel_loose_rate[idx]


func get_blower_radius(level: int) -> float:
	var idx: int = clampi(level, 0, blower_width.size() - 1)
	return blower_width[idx] * 0.5


func get_blower_loose_rate(level: int) -> float:
	var idx: int = clampi(level, 0, blower_loose_rate.size() - 1)
	return blower_loose_rate[idx]


func get_backpack_capacity(level: int) -> float:
	var idx: int = clampi(level - 1, 0, backpack_capacity.size() - 1)
	return maxf(backpack_capacity[idx], 1.0)


func get_trailer_capacity(level: int) -> float:
	var idx: int = clampi(level - 1, 0, trailer_capacity.size() - 1)
	return maxf(trailer_capacity[idx], 1.0)


func get_helper_loose_rate(level: int) -> float:
	var idx: int = clampi(level - 1, 0, helper_loose_rate.size() - 1)
	return helper_loose_rate[idx]


func get_helper_backpack_capacity(level: int) -> float:
	var idx: int = clampi(level - 1, 0, helper_backpack_capacity.size() - 1)
	return maxf(helper_backpack_capacity[idx], 1.0)
