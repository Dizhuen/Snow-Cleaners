class_name HelperFleetManager
extends RefCounted
## Open-world helper fleet manager (M3):
## - 5 helper archetypes (Vacuum Snowbot, Auger Bot, Thermal/Salt Bot, Cargo Drone, Plow Bot)
## - Global cap <= 12 helpers, visible cap <= 3 helpers per district
## - Dual simulation modes: SIM_MODE_FULL (active district) & SIM_MODE_STATISTICAL (1 Hz off-screen)

const SIM_MODE_FULL: int = 0
const SIM_MODE_STATISTICAL: int = 1
const STATISTICAL_TICK_SEC: float = 1.0
const COINS_PER_SNOW_UNIT: float = 2.0

const TYPE_VACUUM: StringName = &"vacuum_bot"
const TYPE_AUGER: StringName = &"auger_bot"
const TYPE_THERMAL_SALT: StringName = &"thermal_salt_bot"
const TYPE_CARGO_DRONE: StringName = &"cargo_drone"
const TYPE_PLOW: StringName = &"plow_bot"

var helpers: Array[Dictionary] = []
var _next_uid: int = 1
var _stat_accum_sec: float = 0.0


static func get_all_archetypes() -> Array[Dictionary]:
	return [
		{
			"type_id": TYPE_VACUUM,
			"name": "Snowbot-пылесос",
			"hire_cost": 250,
			"snow_rate": 6.5,
			"backpack_cap": 24.0,
			"can_break_crust": false,
			"can_salt_black_ice": false,
			"district_yield_bonus": 0.0,
			"tint": Color(0.28, 0.80, 0.96),
		},
		{
			"type_id": TYPE_AUGER,
			"name": "Шнековый бот",
			"hire_cost": 1200,
			"snow_rate": 11.5,
			"backpack_cap": 36.0,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"district_yield_bonus": 0.0,
			"tint": Color(0.95, 0.72, 0.22),
		},
		{
			"type_id": TYPE_THERMAL_SALT,
			"name": "Соляной/термо-бот",
			"hire_cost": 2800,
			"snow_rate": 14.0,
			"backpack_cap": 30.0,
			"can_break_crust": true,
			"can_salt_black_ice": true,
			"district_yield_bonus": 0.0,
			"tint": Color(0.96, 0.36, 0.22),
		},
		{
			"type_id": TYPE_CARGO_DRONE,
			"name": "Дрон-транспортировщик",
			"hire_cost": 4500,
			"snow_rate": 8.0,
			"backpack_cap": 65.0,
			"can_break_crust": false,
			"can_salt_black_ice": false,
			"district_yield_bonus": 0.25,
			"tint": Color(0.68, 0.45, 0.96),
		},
		{
			"type_id": TYPE_PLOW,
			"name": "Бот-отвал",
			"hire_cost": 7200,
			"snow_rate": 19.0,
			"backpack_cap": 50.0,
			"can_break_crust": true,
			"can_salt_black_ice": false,
			"district_yield_bonus": 0.0,
			"tint": Color(0.32, 0.56, 0.88),
		},
	]


static func get_archetype(type_id: StringName) -> Dictionary:
	for a in get_all_archetypes():
		if a["type_id"] == type_id:
			return a
	return {}


func reset() -> void:
	helpers.clear()
	_next_uid = 1
	_stat_accum_sec = 0.0


func get_total_count() -> int:
	return helpers.size()


func can_hire(type_id: StringName, district_id: StringName, coins: int, progression: DistrictProgression = null) -> Dictionary:
	if helpers.size() >= WorldDistricts.MAX_ACTIVE_HELPERS_WORLD:
		return {"ok": false, "reason": "fleet_cap_reached"}
	var arch: Dictionary = get_archetype(type_id)
	if arch.is_empty():
		return {"ok": false, "reason": "unknown_type"}
	if progression != null and not progression.is_district_unlocked(district_id):
		return {"ok": false, "reason": "district_locked"}
	var cost: int = int(arch["hire_cost"])
	if coins < cost:
		return {"ok": false, "reason": "insufficient_coins", "cost": cost}
	return {"ok": true, "reason": "ok", "cost": cost}


func hire_helper(type_id: StringName, district_id: StringName, coins: int, progression: DistrictProgression = null) -> Dictionary:
	var check: Dictionary = can_hire(type_id, district_id, coins, progression)
	if not bool(check["ok"]):
		return check
	var cost: int = int(check["cost"])
	var uid: int = _next_uid
	_next_uid += 1
	var entry: Dictionary = {
		"uid": uid,
		"type_id": type_id,
		"district_id": district_id,
		"level": 1,
		"sim_mode": SIM_MODE_STATISTICAL,
		"world_pos": _default_spawn_for_district(district_id),
		"heading_rad": 0.0,
		"carried_snow": 0.0,
		"state": &"patrol",
	}
	helpers.append(entry)
	return {
		"ok": true,
		"reason": "hired",
		"uid": uid,
		"cost": cost,
		"remaining_coins": coins - cost,
	}


func assign_helper_to_district(helper_uid: int, district_id: StringName, progression: DistrictProgression = null) -> Dictionary:
	if progression != null and not progression.is_district_unlocked(district_id):
		return {"ok": false, "reason": "district_locked"}
	for h in helpers:
		if int(h["uid"]) == helper_uid:
			h["district_id"] = district_id
			return {"ok": true, "reason": "assigned", "uid": helper_uid, "district_id": district_id}
	return {"ok": false, "reason": "unknown_helper"}


func upgrade_helper(helper_uid: int, coins: int) -> Dictionary:
	for h in helpers:
		if int(h["uid"]) == helper_uid:
			var lvl: int = int(h["level"])
			if lvl >= 5:
				return {"ok": false, "reason": "max_level"}
			var arch: Dictionary = get_archetype(h["type_id"] as StringName)
			var base_cost: int = int(arch.get("hire_cost", 250))
			var cost: int = int(round(float(base_cost) * (0.65 * float(lvl))))
			if coins < cost:
				return {"ok": false, "reason": "insufficient_coins", "cost": cost}
			h["level"] = lvl + 1
			return {"ok": true, "reason": "upgraded", "uid": helper_uid, "new_level": lvl + 1, "cost": cost, "remaining_coins": coins - cost}
	return {"ok": false, "reason": "unknown_helper"}


func get_helpers_in_district(district_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h in helpers:
		if h["district_id"] == district_id:
			out.append(h)
	return out


## Returns at most MAX_VISIBLE_HELPERS_PER_DISTRICT (3) helpers for 3D rendering in the district.
func get_visible_helpers_in_district(district_id: StringName) -> Array[Dictionary]:
	var all_in: Array[Dictionary] = get_helpers_in_district(district_id)
	var limit: int = mini(all_in.size(), WorldDistricts.MAX_VISIBLE_HELPERS_PER_DISTRICT)
	var out: Array[Dictionary] = []
	for i in range(limit):
		out.append(all_in[i])
	return out


## Refreshes SIM_MODE_FULL vs SIM_MODE_STATISTICAL flags and ticks 1 Hz statistical simulation
## for off-screen / capped helpers.
func tick_fleet(
	delta: float,
	active_district_id: StringName,
	progression: DistrictProgression = null,
	physical_active_uids: Dictionary = {}
) -> Dictionary:
	# 1. Assign sim modes: first 3 helpers in active_district_id -> FULL, all others -> STATISTICAL
	var visible_in_active: int = 0
	for h in helpers:
		if h["district_id"] == active_district_id and visible_in_active < WorldDistricts.MAX_VISIBLE_HELPERS_PER_DISTRICT:
			h["sim_mode"] = SIM_MODE_FULL
			visible_in_active += 1
		else:
			h["sim_mode"] = SIM_MODE_STATISTICAL

	# 2. Statistical 1 Hz accumulator for off-screen helpers
	_stat_accum_sec += maxf(delta, 0.0)
	var stat_ticks: int = 0
	var total_snow: float = 0.0
	var total_coins: int = 0

	while _stat_accum_sec >= STATISTICAL_TICK_SEC:
		_stat_accum_sec -= STATISTICAL_TICK_SEC
		stat_ticks += 1

		# Precompute per-district cargo-drone yield bonus
		var drone_bonus_by_dist: Dictionary = {}
		for h in helpers:
			var did: StringName = h["district_id"] as StringName
			var arch: Dictionary = get_archetype(h["type_id"] as StringName)
			var bonus: float = float(arch.get("district_yield_bonus", 0.0))
			if bonus > 0.0:
				drone_bonus_by_dist[did] = float(drone_bonus_by_dist.get(did, 0.0)) + bonus

		for h in helpers:
			if int(h["sim_mode"]) != SIM_MODE_STATISTICAL:
				continue
			var did: StringName = h["district_id"] as StringName
			var arch: Dictionary = get_archetype(h["type_id"] as StringName)
			var lvl: int = int(h["level"])
			var lvl_mult: float = 1.0 + float(lvl - 1) * 0.25
			var drone_mult: float = 1.0 + minf(float(drone_bonus_by_dist.get(did, 0.0)), 0.75)
			var cleared_snow: float = float(arch.get("snow_rate", 6.0)) * lvl_mult * drone_mult * STATISTICAL_TICK_SEC
			total_snow += cleared_snow
			total_coins += int(round(cleared_snow * COINS_PER_SNOW_UNIT))

			if progression != null:
				var d_info: Dictionary = WorldDistricts.get_district_by_id(did)
				var rect: Rect2 = d_info.get("bounds", Rect2(0, 0, 20, 16)) as Rect2
				var area_m2: float = maxf(rect.size.x * rect.size.y, 1.0)
				var delta_ratio: float = cleared_snow / (area_m2 * 1.5)
				progression.set_district_clear_ratio(did, progression.get_district_clear_ratio(did) + delta_ratio)

	return {
		"stat_ticks": stat_ticks,
		"snow_cleared": total_snow,
		"coins_earned": total_coins,
	}


func serialize() -> Dictionary:
	var list_out: Array[Dictionary] = []
	for h in helpers:
		list_out.append({
			"uid": int(h["uid"]),
			"type_id": String(h["type_id"]),
			"district_id": String(h["district_id"]),
			"level": int(h["level"]),
		})
	return {
		"next_uid": _next_uid,
		"helpers": list_out,
	}


func deserialize(data: Dictionary) -> void:
	reset()
	_next_uid = maxi(1, int(data.get("next_uid", 1)))
	var list_val: Variant = data.get("helpers", [])
	if typeof(list_val) == TYPE_ARRAY:
		for item in list_val as Array:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = item as Dictionary
			helpers.append({
				"uid": int(d.get("uid", _next_uid)),
				"type_id": StringName(String(d.get("type_id", "vacuum_bot"))),
				"district_id": StringName(String(d.get("district_id", "D0"))),
				"level": maxi(1, int(d.get("level", 1))),
				"sim_mode": SIM_MODE_STATISTICAL,
			})


static func _default_spawn_for_district(district_id: StringName) -> Vector3:
	var d_info: Dictionary = WorldDistricts.get_district_by_id(district_id)
	var b: Rect2 = d_info.get("bounds", Rect2(-10, -8, 20, 16)) as Rect2
	var c: Vector2 = b.get_center()
	return Vector3(c.x, 0.0, c.y)


func set_helper_runtime_state(uid: int, pos: Vector3, heading: float, carried: float, state_name: StringName) -> void:
	for entry in helpers:
		if int(entry["uid"]) == uid:
			entry["world_pos"] = pos
			entry["heading_rad"] = heading
			entry["carried_snow"] = carried
			entry["state"] = state_name
			return
