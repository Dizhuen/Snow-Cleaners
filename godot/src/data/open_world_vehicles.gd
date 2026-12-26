class_name OpenWorldVehicles
extends RefCounted
## Authoritative Open-World Vehicle registry & controller for Milestone M3 (Tiers 7..9):
## - Tier 7: Мини-квадроцикл (24 000 coins + 1★)
## - Tier 8: Мини-погрузчик (48 000 coins + 3★)
## - Tier 9: Солеразбрасыватель (85 000 coins + 5★)

const TIER_MINI_ATV: int = 7
const TIER_SKID_STEER: int = 8
const TIER_SALT_TRUCK: int = 9
const TIER_SNOWCAT: int = 10
const TIER_ROTARY_BLOWER: int = 11
const TIER_SOLAR_HARVESTER: int = 12

var unlocked_vehicles: Dictionary = {} # StringName -> bool
var mounted_vehicle_id: StringName = &""


static func get_all_vehicle_specs() -> Array[Dictionary]:
	return [
		{
			"tier": TIER_MINI_ATV,
			"id": &"mini_atv_plow",
			"name": "Мини-квадроцикл",
			"unlock_coins": 24000,
			"unlock_stars": 1,
			"work_radius": 2.40,
			"move_speed": 8.2,
			"backpack_bonus": 120.0,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"heat_power": 0.0,
			"berm_push_strength": 0.65,
		},
		{
			"tier": TIER_SKID_STEER,
			"id": &"skid_steer_loader",
			"name": "Мини-погрузчик",
			"unlock_coins": 48000,
			"unlock_stars": 3,
			"work_radius": 2.85,
			"move_speed": 7.4,
			"backpack_bonus": 260.0,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"heat_power": 0.0,
			"berm_push_strength": 0.85,
		},
		{
			"tier": TIER_SALT_TRUCK,
			"id": &"salt_spreader_truck",
			"name": "Солеразбрасыватель",
			"unlock_coins": 85000,
			"unlock_stars": 5,
			"work_radius": 3.30,
			"move_speed": 7.8,
			"backpack_bonus": 400.0,
			"can_break_crust": true,
			"can_salt_black_ice": true,
			"heat_power": 0.50,
			"berm_push_strength": 0.25,
		},
		{
			"tier": TIER_SNOWCAT,
			"id": &"tracked_snowcat",
			"name": "Гусеничный ратрак",
			"unlock_coins": 155000,
			"unlock_stars": 8,
			"work_radius": 3.80,
			"move_speed": 8.4,
			"backpack_bonus": 650.0,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"can_break_permafrost": true,
			"heat_power": 0.25,
			"berm_push_strength": 0.90,
		},
		{
			"tier": TIER_ROTARY_BLOWER,
			"id": &"rotary_snowblower",
			"name": "Роторный очиститель",
			"unlock_coins": 290000,
			"unlock_stars": 12,
			"work_radius": 4.30,
			"move_speed": 8.8,
			"backpack_bonus": 950.0,
			"can_break_crust": true,
			"can_salt_black_ice": true,
			"can_break_permafrost": true,
			"heat_power": 0.65,
			"berm_push_strength": 0.45,
		},
		{
			"tier": TIER_SOLAR_HARVESTER,
			"id": &"solar_thermo_harvester",
			"name": "Солнечный термо-комбайн",
			"unlock_coins": 600000,
			"unlock_stars": 18,
			"work_radius": 4.90,
			"move_speed": 9.4,
			"backpack_bonus": 1400.0,
			"can_break_crust": true,
			"can_salt_black_ice": true,
			"can_break_permafrost": true,
			"heat_power": 1.40,
			"berm_push_strength": 0.20,
		},
	]


static func get_vehicle_spec(vehicle_id: StringName) -> Dictionary:
	for v in get_all_vehicle_specs():
		if v["id"] == vehicle_id:
			return v
	return {}


func is_vehicle_unlocked(vehicle_id: StringName) -> bool:
	return bool(unlocked_vehicles.get(vehicle_id, false))


func unlock_vehicle(vehicle_id: StringName, coins: int, stars: int) -> Dictionary:
	var spec: Dictionary = get_vehicle_spec(vehicle_id)
	if spec.is_empty():
		return {"ok": false, "reason": "unknown_vehicle"}
	if is_vehicle_unlocked(vehicle_id):
		return {"ok": false, "reason": "already_unlocked"}
	var req_coins: int = int(spec["unlock_coins"])
	var req_stars: int = int(spec["unlock_stars"])
	if coins < req_coins:
		return {"ok": false, "reason": "insufficient_coins", "cost_coins": req_coins}
	if stars < req_stars:
		return {"ok": false, "reason": "insufficient_stars", "cost_stars": req_stars}
	unlocked_vehicles[vehicle_id] = true
	return {
		"ok": true,
		"reason": "unlocked",
		"vehicle_id": vehicle_id,
		"remaining_coins": coins - req_coins,
		"remaining_stars": stars - req_stars,
	}


func mount_vehicle(vehicle_id: StringName) -> bool:
	if not is_vehicle_unlocked(vehicle_id):
		return false
	mounted_vehicle_id = vehicle_id
	if EventBus != null:
		EventBus.vehicle_mounted.emit(vehicle_id)
	return true


func dismount_vehicle() -> StringName:
	if mounted_vehicle_id == &"":
		return &""
	var prev: StringName = mounted_vehicle_id
	mounted_vehicle_id = &""
	if EventBus != null:
		EventBus.vehicle_dismounted.emit(prev)
	return prev


func get_active_move_speed(base_foot_speed: float = 5.4) -> float:
	if mounted_vehicle_id == &"":
		return base_foot_speed
	var spec: Dictionary = get_vehicle_spec(mounted_vehicle_id)
	return float(spec.get("move_speed", base_foot_speed))


func get_active_backpack_bonus() -> float:
	if mounted_vehicle_id == &"":
		return 0.0
	var spec: Dictionary = get_vehicle_spec(mounted_vehicle_id)
	return float(spec.get("backpack_bonus", 0.0))


func apply_vehicle_work(
	snow_world: SparseSnowWorld,
	hazards: DistrictHazards,
	work_center: Vector3,
	facing_dir: Vector3,
	delta: float,
	free_backpack_space: float,
	now_sec: float = 0.0
) -> Dictionary:
	if mounted_vehicle_id == &"" or snow_world == null:
		return {"collected": 0.0, "crust_broken": 0, "cells_cleared": 0, "melted_cells": 0, "ice_neutralized": 0}
	var spec: Dictionary = get_vehicle_spec(mounted_vehicle_id)
	var radius: float = float(spec["work_radius"])
	var can_break_crust: bool = bool(spec["can_break_crust"])
	var can_salt: bool = bool(spec["can_salt_black_ice"])
	var heat_power: float = float(spec["heat_power"])
	var berm_push: float = float(spec["berm_push_strength"])

	var lateral := Vector2.ZERO
	if berm_push > 0.01:
		var flat := Vector2(facing_dir.x, facing_dir.z)
		flat = Vector2(0.0, -1.0) if flat.length_squared() < 0.001 else flat.normalized()
		lateral = Vector2(-flat.y, flat.x)

	var work_res: Dictionary = snow_world.work_radius(
		work_center,
		radius,
		can_break_crust,
		free_backpack_space,
		lateral,
		now_sec
	)
	var melted: int = 0
	if heat_power > 0.01:
		melted = snow_world.apply_heat_source(work_center, radius * 1.15, heat_power, maxf(delta, 0.016), now_sec)
	var ice_neut: int = 0
	if can_salt and hazards != null:
		ice_neut = hazards.neutralize_black_ice(work_center, radius * 1.30, 1.0)
	var crystals: int = 0
	if bool(spec.get("can_break_permafrost", false)) and hazards != null:
		var pm: Dictionary = hazards.mine_permafrost(work_center, radius * 1.15, true)
		crystals = int(pm["frost_crystals_earned"])

	return {
		"vehicle_id": mounted_vehicle_id,
		"collected": float(work_res["collected"]),
		"crust_broken": int(work_res["crust_broken"]),
		"cells_cleared": int(work_res["cells_cleared"]),
		"melted_cells": melted,
		"ice_neutralized": ice_neut,
		"frost_crystals_earned": crystals,
	}
