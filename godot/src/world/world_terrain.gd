class_name WorldTerrain
extends RefCounted
## Exact analytical 224x224 m (+ alpine rim) heightfield & 10-district progression registry matching winter_world.glb.
## Blender (x, y, z_up) maps to Godot (x, y_up, -y), so Blender y = -Godot z.

const DISTRICT_COUNT: int = 10

const DISTRICT_NAMES: PackedStringArray = [
	"Уютный двор",
	"Фонарный пер.",
	"Пекарная ул.",
	"Парк у пруда",
	"Ярмарочная пл.",
	"Депо",
	"Альпийские шале",
	"Сосновый лес",
	"Канатная станция",
	"Обсерватория",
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


static func get_height(wx: float, wz: float) -> float:
	var by: float = -wz
	var h: float = 0.0

	# D7 Observatory Ridge (North-West: by > 54, x < 24)
	if by > 54.0 and wx < 24.0:
		var ty: float = clampf((by - 54.0) / 52.0, 0.0, 1.0)
		var tx: float = clampf((24.0 - wx) / 48.0, 0.0, 1.0)
		h += 7.5 * (ty * ty * (3.0 - 2.0 * ty)) * (tx * tx * (3.0 - 2.0 * tx))

	# D6 Cable Car Ridge (North-East: by > 58, x > 14)
	if by > 58.0 and wx > 14.0:
		var ty2: float = clampf((by - 58.0) / 54.0, 0.0, 1.0)
		var tx2: float = clampf((wx - 14.0) / 40.0, 0.0, 1.0)
		h += 6.0 * (ty2 * ty2 * (3.0 - 2.0 * ty2)) * (tx2 * tx2 * (3.0 - 2.0 * tx2))

	# D4 Alpine Chalet Hillside (East: x > 48, -58 < by < 62)
	if wx > 48.0 and by > -58.0 and by < 62.0:
		var tx3: float = clampf((wx - 48.0) / 46.0, 0.0, 1.0)
		h += 3.2 * (tx3 * tx3 * (3.0 - 2.0 * tx3))

	# D2 Frozen Pond depression & gentle West Park undulation
	var dpx: float = (wx + 38.0) / 13.0
	var dpy: float = (by - 6.0) / 17.0
	var dp: float = sqrt(dpx * dpx + dpy * dpy)
	if dp < 1.0:
		h -= 0.35 * (1.0 - dp * dp)
	elif wx > -70.0 and wx < -14.0 and by > -42.0 and by < 52.0:
		h += 0.32 * maxf(0.0, sin(wx * 0.09) * cos(by * 0.08))

	# D8 Western Pine Forest
	if wx < -68.0 and by > -48.0 and by < 58.0:
		var tx4: float = clampf((-68.0 - wx) / 36.0, 0.0, 1.0)
		h += 2.0 * tx4 + 0.55 * sin(wx * 0.07) * cos(by * 0.09) * tx4

	# Outer alpine framing rim
	var dx: float = maxf(0.0, absf(wx) - 110.0)
	var dy_n: float = maxf(0.0, by - 122.0)
	var dy_s: float = maxf(0.0, -94.0 - by)
	var d_out: float = sqrt(dx * dx + maxf(dy_n, dy_s) * maxf(dy_n, dy_s))
	if d_out > 0.0:
		var rim: float = pow(d_out, 1.28) * 0.14 + 2.2 * sin(wx * 0.05) * cos(by * 0.06) * minf(1.0, d_out / 24.0)
		if by < -92.0:
			rim *= 0.20
		h += maxf(0.0, rim)

	return h


static func is_in_frozen_pond(wx: float, wz: float) -> bool:
	var by: float = -wz
	var dpx: float = (wx + 38.0) / 12.6
	var dpy: float = (by - 6.0) / 16.4
	return (dpx * dpx + dpy * dpy) <= 1.0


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
