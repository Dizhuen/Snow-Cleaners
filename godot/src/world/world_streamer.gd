class_name WorldStreamer
extends RefCounted
## Ring-buffer open-world streaming coordinator with hysteresis for:
## - 8x8 m Snow Chunks (64x64 cells at 0.125 m; 4x4 chunks per 32x32 m sector)
## - 32x32 m Prop Sectors (async prefetch + unload hysteresis)

const SNOW_CHUNK_SIZE_M: float = 8.0
const PROP_SECTOR_SIZE_M: float = 32.0
const CHUNKS_PER_SECTOR_AXIS: int = 4

const SNOW_ACTIVE_RADIUS_M: float = 28.0
const SNOW_LOD_RADIUS_M: float = 16.0
const SNOW_UNLOAD_RADIUS_M: float = 36.0
const SNOW_POOL_CAPACITY: int = 64
const MAX_SNOW_UPLOADS_PER_FRAME: int = 4

const SECTOR_ACTIVE_RADIUS_M: float = 56.0
const SECTOR_PREFETCH_RADIUS_M: float = 80.0
const SECTOR_UNLOAD_RADIUS_M: float = 96.0
const MAX_SECTOR_INSTANTIATIONS_PER_FRAME: int = 1
const LOOKAHEAD_METERS: float = 3.0

var active_snow_chunks: Dictionary = {}   # Vector2i -> bool (true = HI LOD, false = LOW LOD)
var active_prop_sectors: Dictionary = {}  # Vector2i -> StringName (&"active" or &"prefetch")


static func world_to_snow_chunk(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / SNOW_CHUNK_SIZE_M)),
		int(floor(world_pos.z / SNOW_CHUNK_SIZE_M))
	)


static func world_to_prop_sector(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / PROP_SECTOR_SIZE_M)),
		int(floor(world_pos.z / PROP_SECTOR_SIZE_M))
	)


static func snow_chunk_to_prop_sector(chunk_coord: Vector2i) -> Vector2i:
	return Vector2i(
		int(floor(float(chunk_coord.x) / float(CHUNKS_PER_SECTOR_AXIS))),
		int(floor(float(chunk_coord.y) / float(CHUNKS_PER_SECTOR_AXIS)))
	)


static func snow_chunk_center(chunk_coord: Vector2i) -> Vector2:
	return Vector2(
		(float(chunk_coord.x) + 0.5) * SNOW_CHUNK_SIZE_M,
		(float(chunk_coord.y) + 0.5) * SNOW_CHUNK_SIZE_M
	)


static func prop_sector_center(sector_coord: Vector2i) -> Vector2:
	return Vector2(
		(float(sector_coord.x) + 0.5) * PROP_SECTOR_SIZE_M,
		(float(sector_coord.y) + 0.5) * PROP_SECTOR_SIZE_M
	)


func compute_focus_point(player_pos: Vector3, velocity: Vector3 = Vector3.ZERO) -> Vector2:
	var vel_xz := Vector2(velocity.x, velocity.z)
	var offset := Vector2.ZERO
	if vel_xz.length_squared() > 0.01:
		offset = vel_xz.normalized() * LOOKAHEAD_METERS
	return Vector2(player_pos.x, player_pos.z) + offset


## Updates active snow chunk & prop sector rings with hysteresis.
## Returns diff dictionary: {"snow_load": [], "snow_unload": [], "sector_prefetch": [], "sector_activate": [], "sector_unload": []}
func update_focus(player_pos: Vector3, velocity: Vector3 = Vector3.ZERO) -> Dictionary:
	var focus: Vector2 = compute_focus_point(player_pos, velocity)
	var snow_load: Array[Vector2i] = []
	var snow_unload: Array[Vector2i] = []
	var sector_prefetch: Array[Vector2i] = []
	var sector_activate: Array[Vector2i] = []
	var sector_unload: Array[Vector2i] = []

	# 1. Unload snow chunks beyond unload hysteresis radius
	var snow_unload_sq: float = SNOW_UNLOAD_RADIUS_M * SNOW_UNLOAD_RADIUS_M
	var existing_chunks: Array = active_snow_chunks.keys()
	for coord in existing_chunks:
		var c: Vector2i = coord as Vector2i
		if snow_chunk_center(c).distance_squared_to(focus) > snow_unload_sq:
			active_snow_chunks.erase(c)
			snow_unload.append(c)

	# 2. Load / update LOD for snow chunks within active radius (respecting pool cap)
	var center_chunk: Vector2i = world_to_snow_chunk(Vector3(focus.x, 0.0, focus.y))
	var chunk_span: int = int(ceil(SNOW_ACTIVE_RADIUS_M / SNOW_CHUNK_SIZE_M))
	var snow_active_sq: float = SNOW_ACTIVE_RADIUS_M * SNOW_ACTIVE_RADIUS_M
	var snow_lod_sq: float = SNOW_LOD_RADIUS_M * SNOW_LOD_RADIUS_M

	for dz in range(-chunk_span, chunk_span + 1):
		for dx in range(-chunk_span, chunk_span + 1):
			var c := Vector2i(center_chunk.x + dx, center_chunk.y + dz)
			var dist_sq: float = snow_chunk_center(c).distance_squared_to(focus)
			if dist_sq <= snow_active_sq:
				var is_hi: bool = dist_sq <= snow_lod_sq
				if not active_snow_chunks.has(c):
					if active_snow_chunks.size() < SNOW_POOL_CAPACITY:
						active_snow_chunks[c] = is_hi
						snow_load.append(c)
				else:
					active_snow_chunks[c] = is_hi

	# 3. Unload prop sectors beyond unload hysteresis radius
	var sector_unload_sq: float = SECTOR_UNLOAD_RADIUS_M * SECTOR_UNLOAD_RADIUS_M
	var existing_sectors: Array = active_prop_sectors.keys()
	for s_key in existing_sectors:
		var s: Vector2i = s_key as Vector2i
		if prop_sector_center(s).distance_squared_to(focus) > sector_unload_sq:
			active_prop_sectors.erase(s)
			sector_unload.append(s)

	# 4. Prefetch and activate prop sectors
	var center_sector: Vector2i = world_to_prop_sector(Vector3(focus.x, 0.0, focus.y))
	var sector_span: int = int(ceil(SECTOR_PREFETCH_RADIUS_M / PROP_SECTOR_SIZE_M))
	var sector_active_sq: float = SECTOR_ACTIVE_RADIUS_M * SECTOR_ACTIVE_RADIUS_M
	var sector_prefetch_sq: float = SECTOR_PREFETCH_RADIUS_M * SECTOR_PREFETCH_RADIUS_M

	for dz in range(-sector_span, sector_span + 1):
		for dx in range(-sector_span, sector_span + 1):
			var s := Vector2i(center_sector.x + dx, center_sector.y + dz)
			var dist_sq: float = prop_sector_center(s).distance_squared_to(focus)
			if dist_sq <= sector_active_sq:
				if active_prop_sectors.get(s, &"") != &"active":
					active_prop_sectors[s] = &"active"
					sector_activate.append(s)
			elif dist_sq <= sector_prefetch_sq:
				if not active_prop_sectors.has(s):
					active_prop_sectors[s] = &"prefetch"
					sector_prefetch.append(s)

	return {
		"snow_load": snow_load,
		"snow_unload": snow_unload,
		"sector_prefetch": sector_prefetch,
		"sector_activate": sector_activate,
		"sector_unload": sector_unload,
	}
