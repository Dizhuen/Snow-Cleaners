class_name OpenWorldTools
extends RefCounted
## Authoritative Open-World Tool Tier registry (Tiers 1..6 active in M2:
## Tier 1 Shovel, Tier 2 Wide Scraper, Tier 3 Snowblower, Tier 4 Two-Stage Auger,
## Tier 5 Salt Spreader, Tier 6 Thermal Lance) and SparseSnowWorld work execution.

const TIER_SHOVEL: int = 1
const TIER_WIDE_SCRAPER: int = 2
const TIER_SNOWBLOWER: int = 3
const TIER_TWO_STAGE_AUGER: int = 4
const TIER_SALT_SPREADER: int = 5
const TIER_THERMAL_LANCE: int = 6

var unlocked_tiers: Dictionary = {1: true}
var active_tier: int = TIER_SHOVEL


static func get_all_tool_specs() -> Array[Dictionary]:
	return [
		{
			"tier": TIER_SHOVEL,
			"id": &"shovel",
			"name": "Стартовая лопата",
			"unlock_coins": 0,
			"unlock_stars": 0,
			"work_radius": 0.95,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"heat_power": 0.0,
			"berm_push_strength": 0.30,
			"backpack_fill_ratio": 1.0,
			"move_speed_scale": 0.84,
		},
		{
			"tier": TIER_WIDE_SCRAPER,
			"id": &"wide_scraper",
			"name": "Широкий скребок",
			"unlock_coins": 480,
			"unlock_stars": 0,
			"work_radius": 1.35,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"heat_power": 0.0,
			"berm_push_strength": 0.60,
			"backpack_fill_ratio": 0.85,
			"move_speed_scale": 0.88,
		},
		{
			"tier": TIER_SNOWBLOWER,
			"id": &"snowblower",
			"name": "Снегоуборщик",
			"unlock_coins": 120,
			"unlock_stars": 0,
			"work_radius": 1.45,
			"can_break_crust": false,
			"can_salt_black_ice": false,
			"heat_power": 0.0,
			"berm_push_strength": 0.0,
			"backpack_fill_ratio": 1.0,
			"move_speed_scale": 0.91,
		},
		{
			"tier": TIER_TWO_STAGE_AUGER,
			"id": &"two_stage_auger",
			"name": "Двухступенчатый шнек",
			"unlock_coins": 3200,
			"unlock_stars": 0,
			"work_radius": 1.70,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"heat_power": 0.0,
			"berm_push_strength": 0.15,
			"backpack_fill_ratio": 1.0,
			"move_speed_scale": 0.93,
		},
		{
			"tier": TIER_SALT_SPREADER,
			"id": &"salt_spreader",
			"name": "Разбрасыватель соли",
			"unlock_coins": 5800,
			"unlock_stars": 0,
			"work_radius": 1.85,
			"can_break_crust": true,
			"can_salt_black_ice": true,
			"heat_power": 0.35,
			"berm_push_strength": 0.0,
			"backpack_fill_ratio": 0.65,
			"move_speed_scale": 0.94,
		},
		{
			"tier": TIER_THERMAL_LANCE,
			"id": &"thermal_lance",
			"name": "Термокопьё",
			"unlock_coins": 12500,
			"unlock_stars": 0,
			"work_radius": 2.00,
			"can_break_crust": true,
			"can_salt_black_ice": true,
			"heat_power": 0.95,
			"berm_push_strength": 0.0,
			"backpack_fill_ratio": 0.35,
			"move_speed_scale": 0.96,
		},
	]


static func get_tool_spec(tier: int) -> Dictionary:
	for spec in get_all_tool_specs():
		if int(spec["tier"]) == tier:
			return spec
	return {}


func is_tier_unlocked(tier: int) -> bool:
	return bool(unlocked_tiers.get(tier, false))


func unlock_tier(tier: int, coins: int, stars: int = 0) -> Dictionary:
	var spec: Dictionary = get_tool_spec(tier)
	if spec.is_empty():
		return {"ok": false, "reason": "unknown_tier"}
	if is_tier_unlocked(tier):
		return {"ok": false, "reason": "already_unlocked"}
	var cost_coins: int = int(spec["unlock_coins"])
	var cost_stars: int = int(spec["unlock_stars"])
	if coins < cost_coins:
		return {"ok": false, "reason": "insufficient_coins", "cost_coins": cost_coins}
	if stars < cost_stars:
		return {"ok": false, "reason": "insufficient_stars", "cost_stars": cost_stars}
	unlocked_tiers[tier] = true
	return {
		"ok": true,
		"reason": "unlocked",
		"tier": tier,
		"cost_coins": cost_coins,
		"remaining_coins": coins - cost_coins,
	}


func equip_tier(tier: int) -> bool:
	if not is_tier_unlocked(tier):
		return false
	active_tier = tier
	if EventBus != null:
		EventBus.active_tool_changed.emit(tier)
	return true


## Executes tool work on SparseSnowWorld and DistrictHazards for the active (or specified) tier.
func apply_tool_work(
	snow_world: SparseSnowWorld,
	hazards: DistrictHazards,
	work_center: Vector3,
	facing_dir: Vector3,
	delta: float,
	free_backpack_space: float,
	now_sec: float = 0.0,
	tier_override: int = -1
) -> Dictionary:
	var tier: int = active_tier if tier_override < 0 else tier_override
	var spec: Dictionary = get_tool_spec(tier)
	if spec.is_empty() or snow_world == null:
		return {"collected": 0.0, "crust_broken": 0, "cells_cleared": 0, "melted_cells": 0, "ice_neutralized": 0}

	var radius: float = float(spec["work_radius"])
	var can_break_crust: bool = bool(spec["can_break_crust"])
	var can_salt_ice: bool = bool(spec["can_salt_black_ice"])
	var heat_power: float = float(spec["heat_power"])
	var berm_push: float = float(spec["berm_push_strength"])
	var fill_ratio: float = float(spec["backpack_fill_ratio"])

	var lateral_dir := Vector2.ZERO
	if berm_push > 0.01:
		var flat := Vector2(facing_dir.x, facing_dir.z)
		if flat.length_squared() < 0.001:
			flat = Vector2(0.0, -1.0)
		else:
			flat = flat.normalized()
		# Push laterally to the right of blade motion
		lateral_dir = Vector2(-flat.y, flat.x)

	var effective_budget: float = free_backpack_space / maxf(fill_ratio, 0.1)
	var work_res: Dictionary = snow_world.work_radius(
		work_center,
		radius,
		can_break_crust,
		effective_budget,
		lateral_dir,
		now_sec
	)

	var melted_cells: int = 0
	if heat_power > 0.01:
		melted_cells = snow_world.apply_heat_source(work_center, radius * 1.15, heat_power, maxf(delta, 0.016), now_sec)

	var ice_neutralized: int = 0
	if can_salt_ice and hazards != null:
		var salt_strength: float = 1.0 if tier == TIER_THERMAL_LANCE else 0.55
		ice_neutralized = hazards.neutralize_black_ice(work_center, radius * 1.25, salt_strength)

	return {
		"tier": tier,
		"collected": float(work_res["collected"]) * fill_ratio,
		"crust_broken": int(work_res["crust_broken"]),
		"cells_cleared": int(work_res["cells_cleared"]),
		"melted_cells": melted_cells,
		"ice_neutralized": ice_neutralized,
		"move_speed_scale": float(spec["move_speed_scale"]),
	}
