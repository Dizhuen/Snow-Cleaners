class_name WorldTerrain
extends RefCounted
## Flat 224x224 m snowfield & 10-sector progression registry (zero elevation, zero obstacles).

const DISTRICT_COUNT: int = 10

const DISTRICT_NAMES: PackedStringArray = [
	"Сектор 1",
	"Сектор 2",
	"Сектор 3",
	"Сектор 4",
	"Сектор 5",
	"Сектор 6",
	"Сектор 7",
	"Сектор 8",
	"Сектор 9",
	"Сектор 10",
]

const DISTRICT_REWARDS: PackedInt32Array = [
	150,
	250,
	450,
	700,
	1000,
	1500,
	2200,
	3000,
	4000,
	5500,
]


static func get_height(_wx: float, _wz: float) -> float:
	return 0.0


static func is_in_frozen_pond(_wx: float, _wz: float) -> bool:
	return false


static func get_district_id(wx: float, wz: float) -> int:
	var by: float = -wz
	if by > 56.0:
		return 8 if wx >= 14.0 else 9
	if by < -48.0:
		return 5
	if wx < -66.0:
		return 7
	if wx > 52.0:
		return 6
	if by > 16.0 and wx >= -8.0:
		return 4
	if wx < -12.0 and by > -16.0:
		return 3
	if by < -10.0:
		return 2
	if wx > 11.0:
		return 1
	return 0


static func get_district_name_by_id(district_id: int) -> String:
	var idx: int = clampi(district_id, 0, DISTRICT_NAMES.size() - 1)
	return DISTRICT_NAMES[idx]


static func get_district_reward(district_id: int) -> int:
	var idx: int = clampi(district_id, 0, DISTRICT_REWARDS.size() - 1)
	return DISTRICT_REWARDS[idx]


static func get_district_name(world_pos: Vector3) -> String:
	return get_district_name_by_id(get_district_id(world_pos.x, world_pos.z))
