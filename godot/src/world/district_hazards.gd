class_name DistrictHazards
extends RefCounted
## Environmental gameplay hazards for Milestone M2 districts (D0b, D1, D2):
## 1. Black Ice zones in D2 (Pine Park & Frozen Pond): slippery low-traction surfaces
##    neutralized by Tier 5 Salt Spreader or Tier 6 Thermal Lance.
## 2. Roof Avalanche zones in D0b (Lantern Alley) & D1 (Old Cobblestone / Bakery Row):
##    telegraphed snow drops from cottage eaves that deposit real loose snow into SparseSnowWorld.

const BLACK_ICE_FRICTION_SCALE: float = 0.22
const BLACK_ICE_SPEED_BOOST: float = 1.28
const SALTED_FRICTION_SCALE: float = 1.0

var black_ice_zones: Array[Dictionary] = []
var roof_avalanche_zones: Array[Dictionary] = []
var permafrost_zones: Array[Dictionary] = []


func _init() -> void:
	reset()


func reset() -> void:
	black_ice_zones = [
		{
			"id": &"ice_d2_pond_center",
			"district_id": &"D2",
			"bounds": Rect2(-44.0, -18.0, 20.0, 32.0),
			"salted": false,
			"salt_progress": 0.0,
		},
		{
			"id": &"ice_d2_north_path",
			"district_id": &"D2",
			"bounds": Rect2(-52.0, -40.0, 16.0, 12.0),
			"salted": false,
			"salt_progress": 0.0,
		},
		{
			"id": &"ice_d2_south_bridge",
			"district_id": &"D2",
			"bounds": Rect2(-32.0, 20.0, 14.0, 10.0),
			"salted": false,
			"salt_progress": 0.0,
		},
	]

	roof_avalanche_zones = [
		{
			"id": &"roof_d0b_north_eave",
			"district_id": &"D0b",
			"center": Vector3(22.0, 0.0, -5.5),
			"radius": 2.4,
			"cooldown": 38.0,
			"warning_duration": 2.5,
			"timer": 18.0,
			"is_warning": false,
			"drop_amount": 0.65,
		},
		{
			"id": &"roof_d0b_south_eave",
			"district_id": &"D0b",
			"center": Vector3(36.0, 0.0, 5.5),
			"radius": 2.4,
			"cooldown": 44.0,
			"warning_duration": 2.5,
			"timer": 28.0,
			"is_warning": false,
			"drop_amount": 0.65,
		},
		{
			"id": &"roof_d1_bakery_west",
			"district_id": &"D1",
			"center": Vector3(6.0, 0.0, 14.5),
			"radius": 2.8,
			"cooldown": 40.0,
			"warning_duration": 2.5,
			"timer": 22.0,
			"is_warning": false,
			"drop_amount": 0.72,
		},
		{
			"id": &"roof_d1_bakery_east",
			"district_id": &"D1",
			"center": Vector3(30.0, 0.0, 28.5),
			"radius": 2.8,
			"cooldown": 46.0,
			"warning_duration": 2.5,
			"timer": 34.0,
			"is_warning": false,
			"drop_amount": 0.72,
		},
	]

	permafrost_zones = [
		{
			"id": &"perma_d7_ridge_west",
			"district_id": &"D7",
			"bounds": Rect2(-82.0, -98.0, 28.0, 26.0),
			"crystals_remaining": 6,
		},
		{
			"id": &"perma_d7_observatory_core",
			"district_id": &"D7",
			"bounds": Rect2(-52.0, -96.0, 26.0, 24.0),
			"crystals_remaining": 8,
		},
		{
			"id": &"perma_d7_lighthouse_cliff",
			"district_id": &"D7",
			"bounds": Rect2(-20.0, -104.0, 24.0, 24.0),
			"crystals_remaining": 10,
		},
	]


## Samples black ice traction at world_pos.
func sample_traction(world_pos: Vector3) -> Dictionary:
	var p := Vector2(world_pos.x, world_pos.z)
	for zone in black_ice_zones:
		var rect: Rect2 = zone["bounds"] as Rect2
		if rect.has_point(p):
			var is_salted: bool = bool(zone["salted"])
			if is_salted:
				return {
					"on_black_ice": false,
					"zone_id": zone["id"],
					"friction_scale": SALTED_FRICTION_SCALE,
					"speed_boost": 1.0,
					"requires_salt": false,
				}
			return {
				"on_black_ice": true,
				"zone_id": zone["id"],
				"friction_scale": BLACK_ICE_FRICTION_SCALE,
				"speed_boost": BLACK_ICE_SPEED_BOOST,
				"requires_salt": true,
			}
	return {
		"on_black_ice": false,
		"zone_id": &"",
		"friction_scale": 1.0,
		"speed_boost": 1.0,
		"requires_salt": false,
	}


## Neutralizes black ice zones overlapping the circle (world_pos, radius_m) when using salt/thermal tools.
## Returns number of black ice zones newly neutralized.
func neutralize_black_ice(world_pos: Vector3, radius_m: float, strength: float = 1.0) -> int:
	var p := Vector2(world_pos.x, world_pos.z)
	var neutralized: int = 0
	for zone in black_ice_zones:
		if bool(zone["salted"]):
			continue
		var rect: Rect2 = zone["bounds"] as Rect2
		var closest := Vector2(
			clampf(p.x, rect.position.x, rect.end.x),
			clampf(p.y, rect.position.y, rect.end.y)
		)
		if p.distance_squared_to(closest) <= radius_m * radius_m:
			zone["salt_progress"] = clampf(float(zone["salt_progress"]) + strength, 0.0, 1.0)
			if float(zone["salt_progress"]) >= 1.0:
				zone["salted"] = true
				neutralized += 1
	return neutralized


## Advances all roof avalanche zones; deposits real loose snow into SparseSnowWorld on drop.
## Returns array of events: {"type": "warning"|"drop", "zone_id": StringName, "center": Vector3, "hit_player": bool, "cells_added": int}
func tick_roof_avalanches(
	delta: float,
	snow_world: SparseSnowWorld,
	player_pos: Vector3,
	now_sec: float = 0.0
) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if delta <= 0.0:
		return events

	for zone in roof_avalanche_zones:
		var t: float = float(zone["timer"]) - delta
		var warn_dur: float = float(zone["warning_duration"])
		var was_warning: bool = bool(zone["is_warning"])
		var center: Vector3 = zone["center"] as Vector3
		var radius: float = float(zone["radius"])

		if t <= warn_dur and t > 0.0 and not was_warning:
			zone["is_warning"] = true
			zone["timer"] = t
			events.append({
				"type": "warning",
				"zone_id": zone["id"],
				"center": center,
				"radius": radius,
				"hit_player": false,
				"cells_added": 0,
			})
		elif t <= 0.0:
			zone["is_warning"] = false
			zone["timer"] = float(zone["cooldown"])
			var cells_added: int = 0
			if snow_world != null:
				cells_added = snow_world.deposit_snow_circle(center, radius, float(zone["drop_amount"]), now_sec)
			var flat_dist: float = Vector2(player_pos.x - center.x, player_pos.z - center.z).length()
			events.append({
				"type": "drop",
				"zone_id": zone["id"],
				"center": center,
				"radius": radius,
				"hit_player": flat_dist <= radius,
				"cells_added": cells_added,
			})
		else:
			zone["timer"] = t
	return events


func get_active_warnings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for zone in roof_avalanche_zones:
		if bool(zone["is_warning"]):
			out.append({
				"zone_id": zone["id"],
				"center": zone["center"],
				"radius": zone["radius"],
				"time_left": float(zone["timer"]),
			})
	return out


## Mines permafrost in D7 when using Tier 10..12 vehicles; yields Frost Crystals.
func mine_permafrost(world_pos: Vector3, radius_m: float, can_break_permafrost: bool) -> Dictionary:
	if not can_break_permafrost:
		return {"broken": 0, "frost_crystals_earned": 0}
	var p := Vector2(world_pos.x, world_pos.z)
	var broken: int = 0
	var crystals: int = 0
	for zone in permafrost_zones:
		var rem: int = int(zone["crystals_remaining"])
		if rem <= 0:
			continue
		var rect: Rect2 = zone["bounds"] as Rect2
		var closest := Vector2(
			clampf(p.x, rect.position.x, rect.end.x),
			clampf(p.y, rect.position.y, rect.end.y)
		)
		if p.distance_squared_to(closest) <= radius_m * radius_m:
			zone["crystals_remaining"] = rem - 1
			broken += 1
			crystals += 1
	return {"broken": broken, "frost_crystals_earned": crystals}
