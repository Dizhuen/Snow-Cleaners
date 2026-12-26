class_name SparseSnowWorld
extends RefCounted
## Open-World Sparse Chunked Snow Simulation (SnowGridData v2).
## - Chunk size: 64x64 cells at 0.125 m/cell = 8.0 x 8.0 m per chunk.
## - Three chunk states:
##     STATE_PRISTINE (0): 0 bytes allocated in RAM / disk (synthesized deterministically on demand).
##     STATE_MODIFIED (1): quantized uint8 PackedByteArray layers (heights, crust, slush, berms = 4 B/cell = 16 KB/chunk).
##     STATE_CLEARED  (2): arrays freed; only marker + cleared timestamp stored (5 bytes on disk in SCV2).
## - Supports multi-layer snow (loose, crust/ice, slush, lateral plow berms), heat melt zones,
##   lazy blizzard regrowth catch-up, and direct SaveManager v2 ZSTD delta export/import.

const CELL_SIZE_M: float = 0.125
const CHUNK_CELLS: int = 64
const CHUNK_SIZE_M: float = 8.0
const CELLS_PER_CHUNK: int = CHUNK_CELLS * CHUNK_CELLS # 4096
const BYTES_PER_MODIFIED_CHUNK: int = CELLS_PER_CHUNK * 4 # 16384 bytes (heights, crust, slush, berms)

const STATE_PRISTINE: int = 0
const STATE_MODIFIED: int = 1
const STATE_CLEARED: int = 2

const MAX_LOOSE_HEIGHT_M: float = 0.50
const MAX_BERM_HEIGHT_M: float = 0.32
const AUTO_FINISH_U8: int = 20 # ~0.08 normalized height

var world_seed: int = 20261226
var _chunk_states: Dictionary = {}       # Vector2i -> int (STATE_MODIFIED or STATE_CLEARED)
var _chunk_data: Dictionary = {}         # Vector2i -> Dictionary {heights, crust, slush, berms, remaining, last_tick}
var _cleared_timestamps: Dictionary = {} # Vector2i -> float (timestamp when compacted to STATE_CLEARED)
var _dirty_chunks: Dictionary = {}       # Vector2i -> bool (needs GPU upload)


static func world_to_chunk_coord(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / CHUNK_SIZE_M)),
		int(floor(world_pos.z / CHUNK_SIZE_M))
	)


static func world_to_cell_global(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / CELL_SIZE_M)),
		int(floor(world_pos.z / CELL_SIZE_M))
	)


static func cell_global_to_chunk_and_local(gx: int, gz: int) -> Dictionary:
	var cx: int = int(floor(float(gx) / float(CHUNK_CELLS)))
	var cz: int = int(floor(float(gz) / float(CHUNK_CELLS)))
	var lx: int = gx - cx * CHUNK_CELLS
	var lz: int = gz - cz * CHUNK_CELLS
	return {
		"chunk": Vector2i(cx, cz),
		"lx": lx,
		"lz": lz,
		"idx": lz * CHUNK_CELLS + lx,
	}


func get_chunk_state(coord: Vector2i) -> int:
	return int(_chunk_states.get(coord, STATE_PRISTINE))


func get_allocated_chunk_count() -> int:
	return _chunk_data.size()


func get_allocated_ram_bytes() -> int:
	return _chunk_data.size() * BYTES_PER_MODIFIED_CHUNK


func get_dirty_chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in _dirty_chunks.keys():
		out.append(k as Vector2i)
	return out


func clear_dirty_flag(coord: Vector2i) -> void:
	_dirty_chunks.erase(coord)


func _ensure_modified_chunk(coord: Vector2i, now_sec: float = 0.0) -> Dictionary:
	if _chunk_data.has(coord):
		return _chunk_data[coord] as Dictionary

	var state: int = get_chunk_state(coord)
	var heights := PackedByteArray()
	var crust := PackedByteArray()
	var slush := PackedByteArray()
	var berms := PackedByteArray()
	heights.resize(CELLS_PER_CHUNK)
	crust.resize(CELLS_PER_CHUNK)
	slush.resize(CELLS_PER_CHUNK)
	berms.resize(CELLS_PER_CHUNK)

	var remaining: int = 0
	var prev_tick: float = now_sec
	if state == STATE_CLEARED:
		heights.fill(0)
		crust.fill(0)
		slush.fill(0)
		berms.fill(0)
		prev_tick = float(_cleared_timestamps.get(coord, now_sec))
		_cleared_timestamps.erase(coord)
	else:
		# Deterministic pristine synthesis from chunk coordinate & district crust profile
		var center := Vector3((float(coord.x) + 0.5) * CHUNK_SIZE_M, 0.0, (float(coord.y) + 0.5) * CHUNK_SIZE_M)
		var district: Dictionary = WorldDistricts.get_district_at(center)
		var crust_ratio: float = float(district.get("crust_ratio", 0.25))
		var crust_thresh: int = clampi(int(crust_ratio * 255.0), 0, 255)
		var base_hash: int = (coord.x * 73856093) ^ (coord.y * 19349663) ^ world_seed
		slush.fill(0)
		berms.fill(0)
		for i in range(CELLS_PER_CHUNK):
			var h_val: int = abs((base_hash + i * 2654435761) >> 16) & 255
			var loose_u8: int = 180 + (h_val % 65) # 0.70..0.96 normalized depth
			heights[i] = loose_u8
			crust[i] = (140 + (h_val % 95)) if (h_val < crust_thresh) else 0
			remaining += 1

	var rec: Dictionary = {
		"heights": heights,
		"crust": crust,
		"slush": slush,
		"berms": berms,
		"remaining": remaining,
		"last_tick": prev_tick,
	}
	_chunk_data[coord] = rec
	_chunk_states[coord] = STATE_MODIFIED
	return rec


func _mark_dirty_with_border(coord: Vector2i, lx: int, lz: int) -> void:
	_dirty_chunks[coord] = true
	var dx: int = -1 if lx == 0 else (1 if lx == CHUNK_CELLS - 1 else 0)
	var dz: int = -1 if lz == 0 else (1 if lz == CHUNK_CELLS - 1 else 0)
	if dx != 0:
		_dirty_chunks[Vector2i(coord.x + dx, coord.y)] = true
	if dz != 0:
		_dirty_chunks[Vector2i(coord.x, coord.y + dz)] = true
	if dx != 0 and dz != 0:
		_dirty_chunks[Vector2i(coord.x + dx, coord.y + dz)] = true


func _try_compact_if_cleared(coord: Vector2i) -> void:
	if not _chunk_data.has(coord):
		return
	var rec: Dictionary = _chunk_data[coord] as Dictionary
	if int(rec["remaining"]) > 0:
		return
	var berms: PackedByteArray = rec["berms"]
	for i in range(CELLS_PER_CHUNK):
		if berms[i] > 0:
			return
	# Fully cleared: free 16 KB arrays and store only STATE_CLEARED marker + timestamp
	_cleared_timestamps[coord] = float(rec.get("last_tick", 0.0))
	_chunk_data.erase(coord)
	_chunk_states[coord] = STATE_CLEARED
	_dirty_chunks[coord] = true


## Clears a circular radius with optional crust damage and lateral plow berm bias.
## Returns Dictionary: {"collected": float, "crust_broken": int, "cells_cleared": int}
func work_radius(
	world_pos: Vector3,
	radius_m: float,
	can_break_crust: bool = true,
	loose_budget: float = 9999.0,
	lateral_push_dir: Vector2 = Vector2.ZERO,
	now_sec: float = 0.0
) -> Dictionary:
	var collected: float = 0.0
	var crust_broken: int = 0
	var cells_cleared: int = 0
	var r_cells: int = int(ceil(radius_m / CELL_SIZE_M))
	var center_cell: Vector2i = world_to_cell_global(world_pos)
	var r_sq: float = radius_m * radius_m
	var touched_chunks: Dictionary = {}

	for dz in range(-r_cells, r_cells + 1):
		for dx in range(-r_cells, r_cells + 1):
			var gx: int = center_cell.x + dx
			var gz: int = center_cell.y + dz
			var cx_m: float = (float(gx) + 0.5) * CELL_SIZE_M
			var cz_m: float = (float(gz) + 0.5) * CELL_SIZE_M
			var dist_sq: float = (cx_m - world_pos.x) * (cx_m - world_pos.x) + (cz_m - world_pos.z) * (cz_m - world_pos.z)
			if dist_sq > r_sq:
				continue

			var loc: Dictionary = cell_global_to_chunk_and_local(gx, gz)
			var c_coord: Vector2i = loc["chunk"]
			if get_chunk_state(c_coord) == STATE_CLEARED:
				continue
			var rec: Dictionary = _ensure_modified_chunk(c_coord, now_sec)
			rec["last_tick"] = now_sec
			var idx: int = int(loc["idx"])
			var heights: PackedByteArray = rec["heights"]
			var crust: PackedByteArray = rec["crust"]
			var berms: PackedByteArray = rec["berms"]

			var h_u8: int = heights[idx]
			var cr_u8: int = crust[idx]
			var b_u8: int = berms[idx]
			if h_u8 == 0 and cr_u8 == 0 and b_u8 == 0:
				continue

			if cr_u8 > 0:
				if not can_break_crust:
					continue
				crust[idx] = 0
				crust_broken += 1
				h_u8 = mini(255, h_u8 + int(float(cr_u8) * 0.5))
				heights[idx] = h_u8

			var vol: float = (float(h_u8) / 255.0) * MAX_LOOSE_HEIGHT_M * 0.25 + (float(b_u8) / 255.0) * MAX_BERM_HEIGHT_M * 0.25
			if collected + vol > loose_budget and loose_budget < 9998.0:
				continue

			var was_present: bool = heights[idx] > 0
			heights[idx] = 0
			berms[idx] = 0
			collected += vol
			if was_present:
				rec["remaining"] = maxi(0, int(rec["remaining"]) - 1)
				cells_cleared += 1

			# Optional lateral plow berm push across cell/chunk borders
			if lateral_push_dir.length_squared() > 0.01 and h_u8 > 40:
				var push_gx: int = gx + int(round(lateral_push_dir.normalized().x))
				var push_gz: int = gz + int(round(lateral_push_dir.normalized().y))
				var ploc: Dictionary = cell_global_to_chunk_and_local(push_gx, push_gz)
				var pc: Vector2i = ploc["chunk"]
				var prec: Dictionary = _ensure_modified_chunk(pc, now_sec)
				var pidx: int = int(ploc["idx"])
				var pberms: PackedByteArray = prec["berms"]
				pberms[pidx] = mini(255, pberms[pidx] + int(float(h_u8) * 0.25))
				_mark_dirty_with_border(pc, int(ploc["lx"]), int(ploc["lz"]))

			_mark_dirty_with_border(c_coord, int(loc["lx"]), int(loc["lz"]))
			touched_chunks[c_coord] = true

	for tc in touched_chunks.keys():
		_try_compact_if_cleared(tc as Vector2i)

	return {
		"collected": collected,
		"crust_broken": crust_broken,
		"cells_cleared": cells_cleared,
	}


## Applies heat source melt (furnaces, thermal bots, hot springs): loose -> slush -> evaporate.
func apply_heat_source(world_pos: Vector3, radius_m: float, melt_strength: float, dt: float, now_sec: float = 0.0) -> int:
	var melted_cells: int = 0
	var r_cells: int = int(ceil(radius_m / CELL_SIZE_M))
	var center_cell: Vector2i = world_to_cell_global(world_pos)
	var r_sq: float = radius_m * radius_m
	var delta_u8: int = maxi(1, int(round(melt_strength * dt * 255.0)))
	var touched: Dictionary = {}

	for dz in range(-r_cells, r_cells + 1):
		for dx in range(-r_cells, r_cells + 1):
			var gx: int = center_cell.x + dx
			var gz: int = center_cell.y + dz
			var cx_m: float = (float(gx) + 0.5) * CELL_SIZE_M
			var cz_m: float = (float(gz) + 0.5) * CELL_SIZE_M
			if (cx_m - world_pos.x) * (cx_m - world_pos.x) + (cz_m - world_pos.z) * (cz_m - world_pos.z) > r_sq:
				continue
			var loc: Dictionary = cell_global_to_chunk_and_local(gx, gz)
			var c_coord: Vector2i = loc["chunk"]
			if get_chunk_state(c_coord) == STATE_CLEARED:
				continue
			var rec: Dictionary = _ensure_modified_chunk(c_coord, now_sec)
			rec["last_tick"] = now_sec
			var idx: int = int(loc["idx"])
			var heights: PackedByteArray = rec["heights"]
			var crust: PackedByteArray = rec["crust"]
			var slush: PackedByteArray = rec["slush"]

			if crust[idx] > 0:
				crust[idx] = maxi(0, crust[idx] - delta_u8)
			if heights[idx] > 0:
				var prev: int = heights[idx]
				var nxt: int = maxi(0, prev - delta_u8)
				if nxt < AUTO_FINISH_U8:
					nxt = 0
				heights[idx] = nxt
				slush[idx] = mini(255, slush[idx] + int(float(prev - nxt) * 0.5))
				if nxt == 0 and prev > 0:
					rec["remaining"] = maxi(0, int(rec["remaining"]) - 1)
					melted_cells += 1
				_mark_dirty_with_border(c_coord, int(loc["lx"]), int(loc["lz"]))
				touched[c_coord] = true
			elif slush[idx] > 0:
				slush[idx] = maxi(0, slush[idx] - delta_u8)
				_mark_dirty_with_border(c_coord, int(loc["lx"]), int(loc["lz"]))

	for tc in touched.keys():
		_try_compact_if_cleared(tc as Vector2i)
	return melted_cells


## Deposits fresh loose snow in a circle (e.g. roof avalanches in D0b/D1).
## Automatically uncompacts STATE_CLEARED chunks and returns count of cells that gained snow.
func deposit_snow_circle(world_pos: Vector3, radius_m: float, add_amount_norm: float, now_sec: float = 0.0) -> int:
	var add_u8: int = clampi(int(round(add_amount_norm * 255.0)), 1, 235)
	var r_cells: int = int(ceil(radius_m / CELL_SIZE_M))
	var center_cell: Vector2i = world_to_cell_global(world_pos)
	var r_sq: float = radius_m * radius_m
	var added_cells: int = 0

	for dz in range(-r_cells, r_cells + 1):
		for dx in range(-r_cells, r_cells + 1):
			var gx: int = center_cell.x + dx
			var gz: int = center_cell.y + dz
			var cx_m: float = (float(gx) + 0.5) * CELL_SIZE_M
			var cz_m: float = (float(gz) + 0.5) * CELL_SIZE_M
			var dist_sq: float = (cx_m - world_pos.x) * (cx_m - world_pos.x) + (cz_m - world_pos.z) * (cz_m - world_pos.z)
			if dist_sq > r_sq:
				continue
			var loc: Dictionary = cell_global_to_chunk_and_local(gx, gz)
			var c_coord: Vector2i = loc["chunk"]
			var rec: Dictionary = _ensure_modified_chunk(c_coord, now_sec)
			rec["last_tick"] = now_sec
			var idx: int = int(loc["idx"])
			var heights: PackedByteArray = rec["heights"]
			var prev: int = heights[idx]
			var falloff: float = clampf(1.0 - sqrt(dist_sq) / maxf(radius_m, 0.05) * 0.45, 0.35, 1.0)
			var nxt: int = mini(245, prev + maxi(1, int(round(float(add_u8) * falloff))))
			if nxt > prev:
				heights[idx] = nxt
				if prev == 0:
					rec["remaining"] = int(rec["remaining"]) + 1
				added_cells += 1
				_mark_dirty_with_border(c_coord, int(loc["lx"]), int(loc["lz"]))
	return added_cells


## Lazy blizzard regrowth catch-up when a chunk becomes active again.
func apply_lazy_blizzard_regrowth(coord: Vector2i, now_sec: float, rate_per_sec: float, storm_intensity: float, max_regrowth_u8: int = 96) -> int:
	var state: int = get_chunk_state(coord)
	if state == STATE_PRISTINE or storm_intensity <= 0.001:
		return 0
	var rec: Dictionary = _ensure_modified_chunk(coord, now_sec)
	var elapsed: float = maxf(0.0, now_sec - float(rec["last_tick"]))
	rec["last_tick"] = now_sec
	var add_u8: int = mini(max_regrowth_u8, int(round(elapsed * rate_per_sec * storm_intensity * 255.0)))
	if add_u8 <= 0:
		return 0
	var heights: PackedByteArray = rec["heights"]
	var added_cells: int = 0
	for i in range(CELLS_PER_CHUNK):
		var prev: int = heights[i]
		var nxt: int = mini(245, prev + add_u8)
		if prev == 0 and nxt > 0:
			rec["remaining"] = int(rec["remaining"]) + 1
			added_cells += 1
		heights[i] = nxt
	_dirty_chunks[coord] = true
	return added_cells


## Packs a 66x66 RGBA8 padded buffer (R=loose, G=crust, B=berm, A=slush) for GPU upload.
func pack_chunk_rgba8(coord: Vector2i, out_bytes: PackedByteArray, now_sec: float = 0.0) -> bool:
	var padded: int = CHUNK_CELLS + 2
	var expected: int = padded * padded * 4
	if out_bytes.size() != expected:
		out_bytes.resize(expected)
	if get_chunk_state(coord) == STATE_CLEARED:
		out_bytes.fill(0)
		return false

	var rec: Dictionary = _ensure_modified_chunk(coord, now_sec)
	var heights: PackedByteArray = rec["heights"]
	var crust: PackedByteArray = rec["crust"]
	var slush: PackedByteArray = rec["slush"]
	var berms: PackedByteArray = rec["berms"]
	var has_snow: bool = int(rec["remaining"]) > 0

	for py in range(padded):
		var lz: int = clampi(py - 1, 0, CHUNK_CELLS - 1)
		var row_off: int = lz * CHUNK_CELLS
		var out_row: int = py * padded * 4
		for px in range(padded):
			var lx: int = clampi(px - 1, 0, CHUNK_CELLS - 1)
			var idx: int = row_off + lx
			var o: int = out_row + px * 4
			out_bytes[o] = heights[idx]
			out_bytes[o + 1] = crust[idx]
			out_bytes[o + 2] = berms[idx]
			out_bytes[o + 3] = slush[idx] & 0x3F
	return has_snow


## Exports modified/cleared chunks into SaveManager v2 SCV2 dictionary format (PRISTINE omitted = 0 B).
func export_deltas_for_save_v2() -> Dictionary:
	var deltas: Dictionary = {}
	for k in _chunk_states.keys():
		var coord: Vector2i = k as Vector2i
		var state: int = int(_chunk_states[coord])
		if state == STATE_CLEARED:
			deltas[coord] = {"state": SaveManager.CHUNK_FLAG_CLEARED}
		elif state == STATE_MODIFIED and _chunk_data.has(coord):
			var rec: Dictionary = _chunk_data[coord] as Dictionary
			var packed := PackedByteArray()
			packed.resize(BYTES_PER_MODIFIED_CHUNK)
			var h: PackedByteArray = rec["heights"]
			var c: PackedByteArray = rec["crust"]
			var s: PackedByteArray = rec["slush"]
			var b: PackedByteArray = rec["berms"]
			for i in range(CELLS_PER_CHUNK):
				var off: int = i * 4
				packed[off] = h[i]
				packed[off + 1] = c[i]
				packed[off + 2] = s[i]
				packed[off + 3] = b[i]
			deltas[coord] = {
				"state": SaveManager.CHUNK_FLAG_MODIFIED,
				"data": packed,
			}
	return deltas


## Restores modified/cleared chunks from SaveManager.load_world_v2()["chunks"].
func import_deltas_from_save_v2(deltas: Dictionary, now_sec: float = 0.0) -> void:
	_chunk_states.clear()
	_chunk_data.clear()
	_cleared_timestamps.clear()
	_dirty_chunks.clear()
	for k in deltas.keys():
		if not (k is Vector2i):
			continue
		var coord: Vector2i = k as Vector2i
		var rec_in: Dictionary = deltas[coord] as Dictionary
		var st: int = int(rec_in.get("state", 0))
		if st == SaveManager.CHUNK_FLAG_CLEARED:
			_chunk_states[coord] = STATE_CLEARED
			_cleared_timestamps[coord] = now_sec
			_dirty_chunks[coord] = true
		elif st == SaveManager.CHUNK_FLAG_MODIFIED:
			var packed: PackedByteArray = rec_in.get("data", PackedByteArray())
			if packed.size() != BYTES_PER_MODIFIED_CHUNK:
				continue
			var h := PackedByteArray()
			var c := PackedByteArray()
			var s := PackedByteArray()
			var b := PackedByteArray()
			h.resize(CELLS_PER_CHUNK)
			c.resize(CELLS_PER_CHUNK)
			s.resize(CELLS_PER_CHUNK)
			b.resize(CELLS_PER_CHUNK)
			var remaining: int = 0
			for i in range(CELLS_PER_CHUNK):
				var off: int = i * 4
				h[i] = packed[off]
				c[i] = packed[off + 1]
				s[i] = packed[off + 2]
				b[i] = packed[off + 3]
				if h[i] > 0:
					remaining += 1
			_chunk_data[coord] = {
				"heights": h,
				"crust": c,
				"slush": s,
				"berms": b,
				"remaining": remaining,
				"last_tick": now_sec,
			}
			_chunk_states[coord] = STATE_MODIFIED
			_dirty_chunks[coord] = true


## Deposits thin blizzard snow drift on outer open-world chunks outside heated furnace radii.
func add_snow_drift(
	world_pos: Vector3,
	radius: float,
	amount: float,
	exclude_furnaces: Array[Vector3] = [],
	exclude_radius: float = 4.5,
	max_height: float = 0.35,
	now_sec: float = 0.0
) -> int:
	if radius <= 0.0 or amount <= 0.0:
		return 0
	var ex_r_sq: float = exclude_radius * exclude_radius
	for fpos in exclude_furnaces:
		var fx: float = world_pos.x - fpos.x
		var fz: float = world_pos.z - fpos.z
		if fx * fx + fz * fz <= ex_r_sq:
			return 0
	var coord: Vector2i = world_to_chunk(world_pos)
	if not is_valid_chunk(coord):
		return 0
	if get_chunk_state(coord) == STATE_PRISTINE:
		return 0
	var rec: Dictionary = _ensure_modified_chunk(coord, now_sec)
	var h: PackedByteArray = rec["heights"] as PackedByteArray
	var local: Vector2i = world_to_local_cell(world_pos)
	var r_cells: int = maxi(1, int(ceil(radius / CELL_SIZE_M)))
	var max_byte: int = clampi(int(round(max_height * 255.0)), 1, 255)
	var add_byte: int = maxi(1, int(round(amount * 255.0)))
	var added: int = 0
	for dy in range(-r_cells, r_cells + 1):
		for dx in range(-r_cells, r_cells + 1):
			var cx: int = local.x + dx
			var cy: int = local.y + dy
			if cx < 0 or cx >= CHUNK_CELLS or cy < 0 or cy >= CHUNK_CELLS:
				continue
			if dx * dx + dy * dy > r_cells * r_cells:
				continue
			var idx: int = cy * CHUNK_CELLS + cx
			if h[idx] < max_byte:
				if h[idx] == 0:
					rec["remaining"] = int(rec["remaining"]) + 1
					added += 1
				h[idx] = mini(max_byte, h[idx] + add_byte)
	if added > 0:
		_chunk_states[coord] = STATE_MODIFIED
		_dirty_chunks[coord] = true
	return added
