class_name WorldDistricts
extends RefCounted
## Authoritative 10-district open-world registry for Snow-Cleaners (192x192 m = 36,864 m^2).
## Exact non-overlapping, gap-free partition anchored around Zone 0 (Cozy Courtyard Hub).

const WORLD_MIN_X: float = -96.0
const WORLD_MAX_X: float = 96.0
const WORLD_MIN_Z: float = -112.0
const WORLD_MAX_Z: float = 80.0
const WORLD_WIDTH_M: float = 192.0
const WORLD_DEPTH_M: float = 192.0
const WORLD_AREA_M2: float = 36864.0
const MAX_VISIBLE_HELPERS_PER_DISTRICT: int = 3
const MAX_ACTIVE_HELPERS_WORLD: int = 12


static func get_all_districts() -> Array[Dictionary]:
	return [
		{
			"id": &"D0",
			"name": "Уютный дворик",
			"bounds": Rect2(-10.0, -8.0, 20.0, 16.0),
			"unlock_coins": 0,
			"unlock_stars": 0,
			"min_tool_tier": 1,
			"completion_mult": 1.25,
			"furnace_count": 4,
			"crust_ratio": 0.22,
			"has_black_ice": false,
			"has_permafrost": false,
		},
		{
			"id": &"D0b",
			"name": "Фонарный переулок",
			"bounds": Rect2(10.0, -8.0, 38.0, 16.0),
			"unlock_coins": 250,
			"unlock_stars": 0,
			"min_tool_tier": 1,
			"completion_mult": 1.10,
			"furnace_count": 1,
			"crust_ratio": 0.26,
			"has_black_ice": false,
			"has_permafrost": false,
		},
		{
			"id": &"D1",
			"name": "Старая брусчатка и Пекарный ряд",
			"bounds": Rect2(-10.0, 8.0, 58.0, 36.0),
			"unlock_coins": 180,
			"unlock_stars": 0,
			"min_tool_tier": 1,
			"completion_mult": 1.25,
			"furnace_count": 3,
			"crust_ratio": 0.28,
			"has_black_ice": false,
			"has_permafrost": false,
		},
		{
			"id": &"D2",
			"name": "Сосновый парк и Замёрзший пруд",
			"bounds": Rect2(-64.0, -56.0, 54.0, 100.0),
			"unlock_coins": 850,
			"unlock_stars": 0,
			"min_tool_tier": 4,
			"completion_mult": 1.30,
			"furnace_count": 4,
			"crust_ratio": 0.30,
			"has_black_ice": true,
			"has_permafrost": false,
		},
		{
			"id": &"D3",
			"name": "Ратушная площадь и Зимняя ярмарка",
			"bounds": Rect2(-10.0, -56.0, 58.0, 48.0),
			"unlock_coins": 1200,
			"unlock_stars": 0,
			"min_tool_tier": 4,
			"completion_mult": 1.35,
			"furnace_count": 4,
			"crust_ratio": 0.40,
			"has_black_ice": true,
			"has_permafrost": false,
		},
		{
			"id": &"D4",
			"name": "Аллея горных шале",
			"bounds": Rect2(48.0, -56.0, 48.0, 136.0),
			"unlock_coins": 3500,
			"unlock_stars": 0,
			"min_tool_tier": 5,
			"completion_mult": 1.40,
			"furnace_count": 5,
			"crust_ratio": 0.35,
			"has_black_ice": true,
			"has_permafrost": false,
		},
		{
			"id": &"D5",
			"name": "Муниципальное депо и автопарк",
			"bounds": Rect2(-96.0, 44.0, 144.0, 36.0),
			"unlock_coins": 6500,
			"unlock_stars": 0,
			"min_tool_tier": 5,
			"completion_mult": 1.45,
			"furnace_count": 4,
			"crust_ratio": 0.42,
			"has_black_ice": true,
			"has_permafrost": false,
		},
		{
			"id": &"D6",
			"name": "Площадь канатной дороги",
			"bounds": Rect2(10.0, -112.0, 86.0, 56.0),
			"unlock_coins": 18000,
			"unlock_stars": 0,
			"min_tool_tier": 7,
			"completion_mult": 1.55,
			"furnace_count": 5,
			"crust_ratio": 0.36,
			"has_black_ice": true,
			"has_permafrost": false,
		},
		{
			"id": &"D7",
			"name": "Хребет обсерватории и Маяк",
			"bounds": Rect2(-96.0, -112.0, 106.0, 56.0),
			"unlock_coins": 45000,
			"unlock_stars": 15,
			"min_tool_tier": 8,
			"completion_mult": 1.75,
			"furnace_count": 5,
			"crust_ratio": 0.48,
			"has_black_ice": true,
			"has_permafrost": true,
		},
		{
			"id": &"D8",
			"name": "Западный сосновый бор",
			"bounds": Rect2(-96.0, -56.0, 32.0, 100.0),
			"unlock_coins": 5000,
			"unlock_stars": 0,
			"min_tool_tier": 4,
			"completion_mult": 1.20,
			"furnace_count": 2,
			"crust_ratio": 0.24,
			"has_black_ice": false,
			"has_permafrost": false,
		},
	]


static func get_district_by_id(district_id: StringName) -> Dictionary:
	for d in get_all_districts():
		if d["id"] == district_id:
			return d
	return {}


static func get_district_at(world_pos: Vector3) -> Dictionary:
	var p := Vector2(world_pos.x, world_pos.z)
	for d in get_all_districts():
		var rect: Rect2 = d["bounds"] as Rect2
		if p.x >= rect.position.x and p.x < rect.end.x and p.y >= rect.position.y and p.y < rect.end.y:
			return d
	# Include exact max boundary on outer world edges
	for d in get_all_districts():
		var rect: Rect2 = d["bounds"] as Rect2
		if p.x >= rect.position.x and p.x <= rect.end.x and p.y >= rect.position.y and p.y <= rect.end.y:
			return d
	return {}


static func get_total_world_area() -> float:
	var total: float = 0.0
	for d in get_all_districts():
		var rect: Rect2 = d["bounds"] as Rect2
		total += rect.size.x * rect.size.y
	return total
