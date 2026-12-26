class_name FurnaceFastTravel
extends RefCounted
## Registry of open-world furnace/unload hubs across D0, D0b, D1, D2 (and extensible to D3..D8)
## with unlock state, safe spawn offsets, and instant fast-travel between unlocked furnaces.

const SAFE_SPAWN_OFFSET: Vector3 = Vector3(0.0, 0.0, 2.2)

var unlocked_furnaces: Dictionary = {} # StringName -> bool


func _init() -> void:
	reset()


func reset() -> void:
	unlocked_furnaces.clear()
	for f in get_all_furnaces():
		var fid: StringName = f["id"] as StringName
		unlocked_furnaces[fid] = bool(f.get("default_unlocked", false))


static func get_all_furnaces() -> Array[Dictionary]:
	return [
		# D0 — Cozy Courtyard Hub (4 furnaces)
		{
			"id": &"furnace_d0_hub",
			"district_id": &"D0",
			"name": "Печь дворика (Центр)",
			"world_pos": Vector3(-2.6, 0.0, -5.2),
			"unlock_cost": 0,
			"default_unlocked": true,
		},
		{
			"id": &"furnace_d0_east",
			"district_id": &"D0",
			"name": "Печь дворика (Восток)",
			"world_pos": Vector3(6.8, 0.0, -3.5),
			"unlock_cost": 90,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d0_west",
			"district_id": &"D0",
			"name": "Печь дворика (Запад)",
			"world_pos": Vector3(-7.2, 0.0, 3.8),
			"unlock_cost": 140,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d0_south",
			"district_id": &"D0",
			"name": "Печь у арки дворика",
			"world_pos": Vector3(4.5, 0.0, 5.2),
			"unlock_cost": 180,
			"default_unlocked": false,
		},
		# D0b — Lantern Alley (1 furnace)
		{
			"id": &"furnace_d0b_alley",
			"district_id": &"D0b",
			"name": "Печь Фонарного переулка",
			"world_pos": Vector3(28.0, 0.0, -4.4),
			"unlock_cost": 220,
			"default_unlocked": false,
		},
		# D1 — Old Cobblestone & Bakery Row (3 furnaces)
		{
			"id": &"furnace_d1_arch",
			"district_id": &"D1",
			"name": "Печь у Южной арки",
			"world_pos": Vector3(-4.0, 0.0, 14.0),
			"unlock_cost": 260,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d1_bakery",
			"district_id": &"D1",
			"name": "Печь Пекарного ряда",
			"world_pos": Vector3(18.0, 0.0, 22.0),
			"unlock_cost": 420,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d1_square",
			"district_id": &"D1",
			"name": "Печь Брусчатой площади",
			"world_pos": Vector3(38.0, 0.0, 34.0),
			"unlock_cost": 650,
			"default_unlocked": false,
		},
		# D2 — Pine Park & Frozen Pond (4 furnaces)
		{
			"id": &"furnace_d2_gate",
			"district_id": &"D2",
			"name": "Печь входа в парк",
			"world_pos": Vector3(-16.0, 0.0, 20.0),
			"unlock_cost": 720,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d2_pond_east",
			"district_id": &"D2",
			"name": "Печь восточного берега пруда",
			"world_pos": Vector3(-20.0, 0.0, -4.0),
			"unlock_cost": 980,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d2_pond_north",
			"district_id": &"D2",
			"name": "Печь северной аллеи парка",
			"world_pos": Vector3(-38.0, 0.0, -34.0),
			"unlock_cost": 1250,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d2_grove",
			"district_id": &"D2",
			"name": "Печь Сосновой рощи",
			"world_pos": Vector3(-54.0, 0.0, 10.0),
			"unlock_cost": 1480,
			"default_unlocked": false,
		},
		# D5 — Municipal Depot & Fleet Yard (4 furnaces)
		{
			"id": &"furnace_d5_west",
			"district_id": &"D5",
			"name": "Печь западного бокса депо",
			"world_pos": Vector3(-78.0, 0.0, 60.0),
			"unlock_cost": 1800,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d5_garage",
			"district_id": &"D5",
			"name": "Печь главного гаража депо",
			"world_pos": Vector3(-34.0, 0.0, 62.0),
			"unlock_cost": 2200,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d5_yard",
			"district_id": &"D5",
			"name": "Печь автопарка",
			"world_pos": Vector3(8.0, 0.0, 56.0),
			"unlock_cost": 2600,
			"default_unlocked": false,
		},
		{
			"id": &"furnace_d5_east",
			"district_id": &"D5",
			"name": "Печь восточных ворот депо",
			"world_pos": Vector3(38.0, 0.0, 64.0),
			"unlock_cost": 3100,
			"default_unlocked": false,
		},
		# D3 — Town Hall Square & Winter Fair (4 furnaces)
		{"id": &"furnace_d3_south", "district_id": &"D3", "name": "Печь южного входа ярмарки", "world_pos": Vector3(4.0, 0.0, -16.0), "unlock_cost": 1350, "default_unlocked": false},
		{"id": &"furnace_d3_square", "district_id": &"D3", "name": "Печь Ратушной площади", "world_pos": Vector3(18.0, 0.0, -32.0), "unlock_cost": 1650, "default_unlocked": false},
		{"id": &"furnace_d3_east", "district_id": &"D3", "name": "Печь торговых рядов", "world_pos": Vector3(38.0, 0.0, -24.0), "unlock_cost": 1950, "default_unlocked": false},
		{"id": &"furnace_d3_north", "district_id": &"D3", "name": "Печь у крыльца Ратуши", "world_pos": Vector3(22.0, 0.0, -48.0), "unlock_cost": 2300, "default_unlocked": false},
		# D4 — Alpine Chalet Alley (5 furnaces)
		{"id": &"furnace_d4_south", "district_id": &"D4", "name": "Печь южного шале", "world_pos": Vector3(68.0, 0.0, 56.0), "unlock_cost": 2800, "default_unlocked": false},
		{"id": &"furnace_d4_mid_south", "district_id": &"D4", "name": "Печь аллеи шале (Юг)", "world_pos": Vector3(72.0, 0.0, 24.0), "unlock_cost": 3200, "default_unlocked": false},
		{"id": &"furnace_d4_center", "district_id": &"D4", "name": "Печь центральной террасы", "world_pos": Vector3(70.0, 0.0, 0.0), "unlock_cost": 3600, "default_unlocked": false},
		{"id": &"furnace_d4_mid_north", "district_id": &"D4", "name": "Печь аллеи шале (Север)", "world_pos": Vector3(72.0, 0.0, -24.0), "unlock_cost": 4100, "default_unlocked": false},
		{"id": &"furnace_d4_north", "district_id": &"D4", "name": "Печь верхнего шале", "world_pos": Vector3(74.0, 0.0, -46.0), "unlock_cost": 4600, "default_unlocked": false},
		# D6 — Gondola Plaza (5 furnaces)
		{"id": &"furnace_d6_west", "district_id": &"D6", "name": "Печь западного подъёмника", "world_pos": Vector3(22.0, 0.0, -72.0), "unlock_cost": 6800, "default_unlocked": false},
		{"id": &"furnace_d6_center", "district_id": &"D6", "name": "Печь площади канатки", "world_pos": Vector3(48.0, 0.0, -84.0), "unlock_cost": 7900, "default_unlocked": false},
		{"id": &"furnace_d6_east", "district_id": &"D6", "name": "Печь восточной станции", "world_pos": Vector3(80.0, 0.0, -74.0), "unlock_cost": 9200, "default_unlocked": false},
		{"id": &"furnace_d6_upper_west", "district_id": &"D6", "name": "Печь верхней смотровой", "world_pos": Vector3(34.0, 0.0, -102.0), "unlock_cost": 10800, "default_unlocked": false},
		{"id": &"furnace_d6_upper_east", "district_id": &"D6", "name": "Печь восточного склона", "world_pos": Vector3(78.0, 0.0, -102.0), "unlock_cost": 12400, "default_unlocked": false},
		# D7 — Observatory Ridge & Lighthouse (5 furnaces)
		{"id": &"furnace_d7_east", "district_id": &"D7", "name": "Печь подъёма к обсерватории", "world_pos": Vector3(-6.0, 0.0, -72.0), "unlock_cost": 16000, "default_unlocked": false},
		{"id": &"furnace_d7_mid", "district_id": &"D7", "name": "Печь купола обсерватории", "world_pos": Vector3(-38.0, 0.0, -82.0), "unlock_cost": 19500, "default_unlocked": false},
		{"id": &"furnace_d7_west", "district_id": &"D7", "name": "Печь западного хребта", "world_pos": Vector3(-76.0, 0.0, -74.0), "unlock_cost": 23000, "default_unlocked": false},
		{"id": &"furnace_d7_beacon", "district_id": &"D7", "name": "Печь у зимнего Маяка", "world_pos": Vector3(-82.0, 0.0, -102.0), "unlock_cost": 28000, "default_unlocked": false},
		{"id": &"furnace_d7_summit", "district_id": &"D7", "name": "Печь вершины обсерватории", "world_pos": Vector3(-28.0, 0.0, -104.0), "unlock_cost": 34000, "default_unlocked": false},
		# D8 — Western Pine Forest (2 furnaces)
		{"id": &"furnace_d8_south", "district_id": &"D8", "name": "Печь южной просеки бора", "world_pos": Vector3(-80.0, 0.0, 18.0), "unlock_cost": 2400, "default_unlocked": false},
		{"id": &"furnace_d8_north", "district_id": &"D8", "name": "Печь северной поляны бора", "world_pos": Vector3(-80.0, 0.0, -28.0), "unlock_cost": 3100, "default_unlocked": false},
	]


static func get_furnace_by_id(furnace_id: StringName) -> Dictionary:
	for f in get_all_furnaces():
		if f["id"] == furnace_id:
			return f
	return {}


static func get_furnaces_in_district(district_id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in get_all_furnaces():
		if f["district_id"] == district_id:
			out.append(f)
	return out


func is_furnace_unlocked(furnace_id: StringName) -> bool:
	return bool(unlocked_furnaces.get(furnace_id, false))


func unlock_furnace(furnace_id: StringName) -> bool:
	var info: Dictionary = get_furnace_by_id(furnace_id)
	if info.is_empty() or is_furnace_unlocked(furnace_id):
		return false
	unlocked_furnaces[furnace_id] = true
	if EventBus != null:
		EventBus.station_unlocked.emit(furnace_id, int(info.get("unlock_cost", 0)))
	return true


func get_unlocked_furnaces() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in get_all_furnaces():
		if is_furnace_unlocked(f["id"] as StringName):
			out.append(f)
	return out


func can_fast_travel(target_furnace_id: StringName, progression: DistrictProgression = null) -> Dictionary:
	var info: Dictionary = get_furnace_by_id(target_furnace_id)
	if info.is_empty():
		return {"ok": false, "reason": "unknown_furnace"}
	if not is_furnace_unlocked(target_furnace_id):
		return {"ok": false, "reason": "furnace_locked"}
	var did: StringName = info["district_id"] as StringName
	if progression != null and not progression.is_district_unlocked(did):
		return {"ok": false, "reason": "district_locked"}
	return {"ok": true, "reason": "ok"}


func execute_fast_travel(target_furnace_id: StringName, progression: DistrictProgression = null) -> Dictionary:
	var check: Dictionary = can_fast_travel(target_furnace_id, progression)
	if not bool(check["ok"]):
		return check
	var info: Dictionary = get_furnace_by_id(target_furnace_id)
	var base_pos: Vector3 = info["world_pos"] as Vector3
	var did: StringName = info["district_id"] as StringName
	var spawn_pos: Vector3 = base_pos + SAFE_SPAWN_OFFSET
	if progression != null:
		progression.update_player_district(spawn_pos)
	return {
		"ok": true,
		"reason": "teleported",
		"furnace_id": target_furnace_id,
		"district_id": did,
		"spawn_pos": spawn_pos,
		"furnace_name": String(info.get("name", "")),
	}


func serialize() -> Array[String]:
	var out: Array[String] = []
	for k in unlocked_furnaces.keys():
		if bool(unlocked_furnaces[k]):
			out.append(String(k))
	return out


func deserialize(ids: Array) -> void:
	reset()
	for item in ids:
		unlocked_furnaces[StringName(String(item))] = true
	unlocked_furnaces[&"furnace_d0_hub"] = true
