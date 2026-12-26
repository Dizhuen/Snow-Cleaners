class_name DistrictProgression
extends RefCounted
## Manages open-world district unlock progression, unlock gates, clearance tracking,
## and accessible-area boundary clamping across all 10 districts (D0, D0b, D1..D8).

const GATE_OPEN: StringName = &"open"
const GATE_LOCKED: StringName = &"locked"

var unlocked_districts: Dictionary = {}   # StringName -> bool
var district_clear_ratio: Dictionary = {} # StringName -> float (0.0..1.0)
var completed_districts: Dictionary = {}  # StringName -> bool
var opened_gates: Dictionary = {}         # StringName -> bool
var current_district_id: StringName = &"D0"


func _init() -> void:
	reset()


func reset() -> void:
	unlocked_districts.clear()
	district_clear_ratio.clear()
	completed_districts.clear()
	opened_gates.clear()
	for d in WorldDistricts.get_all_districts():
		var did: StringName = d["id"] as StringName
		unlocked_districts[did] = (did == &"D0")
		district_clear_ratio[did] = 0.0
		completed_districts[did] = false
	for gate in get_all_gates():
		var gid: StringName = gate["id"] as StringName
		opened_gates[gid] = false
	current_district_id = &"D0"


static func get_all_gates() -> Array[Dictionary]:
	return [
		{
			"id": &"gate_d0_d0b",
			"from_district": &"D0",
			"to_district": &"D0b",
			"world_pos": Vector3(10.0, 0.0, 0.0),
			"width_m": 4.2,
			"orientation": &"ew",
			"label": "Фонарный переулок",
		},
		{
			"id": &"gate_d0_d1",
			"from_district": &"D0",
			"to_district": &"D1",
			"world_pos": Vector3(-5.5, 0.0, 8.0),
			"width_m": 4.0,
			"orientation": &"ns",
			"label": "Старая брусчатка и Пекарный ряд",
		},
		{
			"id": &"gate_d1_d2",
			"from_district": &"D1",
			"to_district": &"D2",
			"world_pos": Vector3(-10.0, 0.0, 22.0),
			"width_m": 5.0,
			"orientation": &"ew",
			"label": "Сосновый парк и Замёрзший пруд",
		},
		{
			"id": &"gate_d0_d3",
			"from_district": &"D0",
			"to_district": &"D3",
			"world_pos": Vector3(0.0, 0.0, -8.0),
			"width_m": 5.0,
			"orientation": &"ns",
			"label": "Ратушная площадь",
		},
		{
			"id": &"gate_d1_d4",
			"from_district": &"D1",
			"to_district": &"D4",
			"world_pos": Vector3(48.0, 0.0, 20.0),
			"width_m": 5.0,
			"orientation": &"ew",
			"label": "Аллея горных шале",
		},
		{
			"id": &"gate_d1_d5",
			"from_district": &"D1",
			"to_district": &"D5",
			"world_pos": Vector3(12.0, 0.0, 44.0),
			"width_m": 6.0,
			"orientation": &"ns",
			"label": "Муниципальное депо",
		},
		{
			"id": &"gate_d3_d6",
			"from_district": &"D3",
			"to_district": &"D6",
			"world_pos": Vector3(24.0, 0.0, -56.0),
			"width_m": 6.0,
			"orientation": &"ns",
			"label": "Площадь канатной дороги",
		},
		{
			"id": &"gate_d2_d7",
			"from_district": &"D2",
			"to_district": &"D7",
			"world_pos": Vector3(-30.0, 0.0, -56.0),
			"width_m": 6.0,
			"orientation": &"ns",
			"label": "Хребет обсерватории",
		},
		{
			"id": &"gate_d2_d8",
			"from_district": &"D2",
			"to_district": &"D8",
			"world_pos": Vector3(-64.0, 0.0, -4.0),
			"width_m": 5.0,
			"orientation": &"ew",
			"label": "Западный сосновый бор",
		},
	]


static func get_district_requirements(district_id: StringName) -> Dictionary:
	var info: Dictionary = WorldDistricts.get_district_by_id(district_id)
	var base_coins: int = int(info.get("unlock_coins", 0))
	var base_stars: int = int(info.get("unlock_stars", 0))
	match district_id:
		&"D0":
			return {"coins": 0, "stars": 0, "prereq_district": &"", "prereq_clear_ratio": 0.0, "auto_with": &""}
		&"D0b":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D0", "prereq_clear_ratio": 0.0, "auto_with": &"D1"}
		&"D1":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D0", "prereq_clear_ratio": 0.60, "auto_with": &""}
		&"D2":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D1", "prereq_clear_ratio": 0.0, "auto_with": &""}
		&"D3":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D1", "prereq_clear_ratio": 0.40, "auto_with": &""}
		&"D4":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D2", "prereq_clear_ratio": 0.0, "auto_with": &""}
		&"D5":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D1", "prereq_clear_ratio": 0.0, "auto_with": &""}
		&"D6":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D3", "prereq_clear_ratio": 0.0, "auto_with": &""}
		&"D7":
			return {"coins": base_coins, "stars": base_stars, "prereq_district": &"D6", "prereq_clear_ratio": 0.0, "auto_with": &""}
		&"D8":
			return {"coins": base_coins, "stars": 0, "prereq_district": &"D2", "prereq_clear_ratio": 0.0, "auto_with": &""}
		_:
			return {"coins": base_coins, "stars": base_stars, "prereq_district": &"", "prereq_clear_ratio": 0.0, "auto_with": &""}


func is_district_unlocked(district_id: StringName) -> bool:
	return bool(unlocked_districts.get(district_id, false))


func get_unlocked_district_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for d in WorldDistricts.get_all_districts():
		var did: StringName = d["id"] as StringName
		if is_district_unlocked(did):
			out.append(did)
	return out


func is_gate_open(gate_id: StringName) -> bool:
	return bool(opened_gates.get(gate_id, false))


func set_district_clear_ratio(district_id: StringName, ratio: float) -> bool:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	district_clear_ratio[district_id] = clamped
	if clamped >= 0.999 and not bool(completed_districts.get(district_id, false)):
		completed_districts[district_id] = true
		var info: Dictionary = WorldDistricts.get_district_by_id(district_id)
		var mult: float = float(info.get("completion_mult", 1.0))
		if EventBus != null:
			EventBus.district_completed.emit(district_id, mult)
		return true
	return false


func get_district_clear_ratio(district_id: StringName) -> float:
	return float(district_clear_ratio.get(district_id, 0.0))


func can_unlock_district(district_id: StringName, coins: int, stars: int = 0) -> Dictionary:
	var info: Dictionary = WorldDistricts.get_district_by_id(district_id)
	if info.is_empty():
		return {"ok": false, "reason": "unknown_district", "cost_coins": 0, "cost_stars": 0}
	if is_district_unlocked(district_id):
		return {"ok": false, "reason": "already_unlocked", "cost_coins": 0, "cost_stars": 0}

	var req: Dictionary = get_district_requirements(district_id)
	var cost_coins: int = int(req["coins"])
	var cost_stars: int = int(req["stars"])
	var prereq_id: StringName = req["prereq_district"] as StringName
	var prereq_ratio: float = float(req["prereq_clear_ratio"])

	if prereq_id != &"" and not is_district_unlocked(prereq_id):
		return {"ok": false, "reason": "prereq_locked", "cost_coins": cost_coins, "cost_stars": cost_stars}
	if prereq_id != &"" and prereq_ratio > 0.0 and get_district_clear_ratio(prereq_id) + 0.0001 < prereq_ratio:
		return {"ok": false, "reason": "prereq_clear_insufficient", "cost_coins": cost_coins, "cost_stars": cost_stars}
	if coins < cost_coins:
		return {"ok": false, "reason": "insufficient_coins", "cost_coins": cost_coins, "cost_stars": cost_stars}
	if stars < cost_stars:
		return {"ok": false, "reason": "insufficient_stars", "cost_coins": cost_coins, "cost_stars": cost_stars}
	return {"ok": true, "reason": "ok", "cost_coins": cost_coins, "cost_stars": cost_stars}


func unlock_district(district_id: StringName, coins: int, stars: int = 0) -> Dictionary:
	var check: Dictionary = can_unlock_district(district_id, coins, stars)
	if not bool(check["ok"]):
		return check

	var cost_coins: int = int(check["cost_coins"])
	unlocked_districts[district_id] = true
	_sync_gates_for_unlocked_districts()

	if EventBus != null:
		EventBus.district_unlocked.emit(district_id, cost_coins)

	# Master Plan rule: D0b ("Фонарный переулок") also unlocks automatically when D1 unlocks
	if district_id == &"D1" and not is_district_unlocked(&"D0b"):
		unlocked_districts[&"D0b"] = true
		_sync_gates_for_unlocked_districts()
		if EventBus != null:
			EventBus.district_unlocked.emit(&"D0b", 0)

	return {
		"ok": true,
		"reason": "unlocked",
		"cost_coins": cost_coins,
		"cost_stars": int(check["cost_stars"]),
		"remaining_coins": coins - cost_coins,
		"remaining_stars": stars - int(check["cost_stars"]),
	}


func _sync_gates_for_unlocked_districts() -> void:
	for gate in get_all_gates():
		var gid: StringName = gate["id"] as StringName
		var from_d: StringName = gate["from_district"] as StringName
		var to_d: StringName = gate["to_district"] as StringName
		if is_district_unlocked(from_d) and is_district_unlocked(to_d):
			opened_gates[gid] = true


func is_world_pos_accessible(world_pos: Vector3) -> bool:
	var d: Dictionary = WorldDistricts.get_district_at(world_pos)
	if d.is_empty():
		return false
	return is_district_unlocked(d["id"] as StringName)


func clamp_to_unlocked_bounds(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	if is_world_pos_accessible(to_pos):
		return to_pos
	# Try sliding along X or Z independently so player glides smoothly along locked gates
	var slide_x := Vector3(to_pos.x, to_pos.y, from_pos.z)
	if is_world_pos_accessible(slide_x):
		return slide_x
	var slide_z := Vector3(from_pos.x, to_pos.y, to_pos.z)
	if is_world_pos_accessible(slide_z):
		return slide_z
	return from_pos


func update_player_district(world_pos: Vector3) -> StringName:
	var d: Dictionary = WorldDistricts.get_district_at(world_pos)
	if d.is_empty():
		return current_district_id
	var did: StringName = d["id"] as StringName
	if did != current_district_id:
		current_district_id = did
		if EventBus != null:
			EventBus.district_changed.emit(did)
	return current_district_id


func serialize() -> Dictionary:
	var unlocked_list: Array[String] = []
	for k in unlocked_districts.keys():
		if bool(unlocked_districts[k]):
			unlocked_list.append(String(k))
	var completed_list: Array[String] = []
	for k in completed_districts.keys():
		if bool(completed_districts[k]):
			completed_list.append(String(k))
	var ratios_out: Dictionary = {}
	for k in district_clear_ratio.keys():
		ratios_out[String(k)] = float(district_clear_ratio[k])
	return {
		"unlocked": unlocked_list,
		"completed": completed_list,
		"clear_ratios": ratios_out,
		"current_district": String(current_district_id),
	}


func deserialize(data: Dictionary) -> void:
	reset()
	var unlocked_val: Variant = data.get("unlocked", [])
	if typeof(unlocked_val) == TYPE_ARRAY:
		for item in unlocked_val as Array:
			unlocked_districts[StringName(String(item))] = true
	unlocked_districts[&"D0"] = true
	var completed_val: Variant = data.get("completed", [])
	if typeof(completed_val) == TYPE_ARRAY:
		for item in completed_val as Array:
			completed_districts[StringName(String(item))] = true
	var ratios_val: Variant = data.get("clear_ratios", {})
	if typeof(ratios_val) == TYPE_DICTIONARY:
		for k in (ratios_val as Dictionary).keys():
			district_clear_ratio[StringName(String(k))] = clampf(float((ratios_val as Dictionary)[k]), 0.0, 1.0)
	current_district_id = StringName(String(data.get("current_district", "D0")))
	_sync_gates_for_unlocked_districts()
