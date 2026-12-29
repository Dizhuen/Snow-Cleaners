class_name SnowGridData
extends RefCounted
## Flat-array continuous snow heightmap model (loose snow + dense crust + carved snow berms) with dirty-rect tracking, area-normalized yield, and OBB tool contact.

const CELL_EMPTY: int = 0
const CELL_LOOSE: int = 1
const CELL_CRUST: int = 2
const CELL_BLOCKED: int = 3
const REFERENCE_CELL_SIZE: float = 0.25
const CHUNK_SIZE_CELLS: int = 64

var width: int = 0
var height: int = 0
var config: SnowConfig = null

var heights: PackedFloat32Array = PackedFloat32Array()
var berms: PackedFloat32Array = PackedFloat32Array()
var modifiers: PackedFloat32Array = PackedFloat32Array() # Extensible 4th GPU channel: salted/melted/compacted/footprints
var types: PackedByteArray = PackedByteArray()

var _total_snow_cells: int = 0
var _remaining_snow_cells: int = 0
var _origin_offset: Vector2 = Vector2.ZERO

var _is_dirty: bool = false
var _dirty_min_x: int = 0
var _dirty_min_z: int = 0
var _dirty_max_x: int = 0
var _dirty_max_z: int = 0
var _chunks_x: int = 1
var _chunks_z: int = 1
var _dirty_chunks: Dictionary = {}
var _dirty_chunk_rects: Dictionary = {} # Vector2i -> Rect2i in local chunk texel space (0..tex_w-1)
var _all_chunks_dirty: bool = false
var _modified_chunks: Dictionary = {} # Vector2i -> true (chunks touched by gameplay for SCV2 delta save)
var _dirty_save_chunks: Dictionary = {} # Vector2i -> true (chunks modified since last export_chunk_deltas)
var _cached_chunk_deltas: Dictionary = {} # Vector2i -> encoded delta dict
var _chunk_loose_counts: PackedInt32Array = PackedInt32Array()
var _chunk_snow_counts: PackedInt32Array = PackedInt32Array()
var _cell_districts: PackedByteArray = PackedByteArray()
var _district_total: PackedInt32Array = PackedInt32Array()
var _district_remaining: PackedInt32Array = PackedInt32Array()


func setup(grid_width: int, grid_height: int, snow_config: SnowConfig, world_center: Vector2 = Vector2.ZERO) -> void:
	width = maxi(grid_width, 1)
	height = maxi(grid_height, 1)
	config = snow_config if snow_config != null else SnowConfig.new()

	var total_cells: int = width * height
	heights.resize(total_cells)
	berms.resize(total_cells)
	modifiers.resize(total_cells)
	types.resize(total_cells)
	heights.fill(0.0)
	berms.fill(0.0)
	modifiers.fill(0.0)
	types.fill(CELL_EMPTY)

	_origin_offset = Vector2(
		world_center.x - float(width) * config.cell_size * 0.5,
		world_center.y - float(height) * config.cell_size * 0.5
	)
	_chunks_x = maxi(int(ceil(float(width) / float(CHUNK_SIZE_CELLS))), 1)
	_chunks_z = maxi(int(ceil(float(height) / float(CHUNK_SIZE_CELLS))), 1)
	_total_snow_cells = 0
	_remaining_snow_cells = 0
	_modified_chunks.clear()
	_dirty_save_chunks.clear()
	_cached_chunk_deltas.clear()
	_dirty_chunk_rects.clear()
	var num_chunks: int = _chunks_x * _chunks_z
	_chunk_loose_counts.resize(num_chunks)
	_chunk_snow_counts.resize(num_chunks)
	_chunk_loose_counts.fill(0)
	_chunk_snow_counts.fill(0)
	_cell_districts.clear()
	_district_total.clear()
	_district_remaining.clear()
	mark_all_dirty()


func get_cell_volume_scale() -> float:
	if config == null:
		return 1.0
	var ratio: float = maxf(config.cell_size, 0.01) / REFERENCE_CELL_SIZE
	return ratio * ratio


func populate_test_field(crust_ratio: float = 0.22) -> void:
	_modified_chunks.clear()
	_dirty_save_chunks.clear()
	_cached_chunk_deltas.clear()
	_chunk_loose_counts.fill(0)
	_chunk_snow_counts.fill(0)
	_total_snow_cells = 0
	_remaining_snow_cells = 0
	var clamped_ratio: float = clampf(crust_ratio, 0.0, 1.0)
	var csize: float = maxf(config.cell_size, 0.01)
	var ox: float = _origin_offset.x + 0.5 * csize
	var oz: float = _origin_offset.y + 0.5 * csize
	var center_x: float = _origin_offset.x + float(width) * csize * 0.5
	var center_z: float = _origin_offset.y + float(height) * csize * 0.5
	var inv_half_w: float = 1.0 / maxf(float(width) * csize * 0.5, 1.0)
	var inv_half_h: float = 1.0 / maxf(float(height) * csize * 0.5, 1.0)

	# Precompute X-axis trig tables to cut 896x896 open-world init time by >5x
	var sx_a := PackedFloat32Array()
	var cx_a := PackedFloat32Array()
	var sx_b := PackedFloat32Array()
	var cx_b := PackedFloat32Array()
	var edge_x := PackedFloat32Array()
	sx_a.resize(width)
	cx_a.resize(width)
	sx_b.resize(width)
	cx_b.resize(width)
	edge_x.resize(width)
	for cx in range(width):
		var wx: float = ox + float(cx) * csize
		var ax: float = wx * 0.34
		var bx: float = wx * 0.21 + 1.1
		sx_a[cx] = sin(ax)
		cx_a[cx] = cos(ax)
		sx_b[cx] = sin(bx)
		cx_b[cx] = cos(bx)
		edge_x[cx] = absf(wx - center_x) * inv_half_w

	berms.fill(0.0)
	modifiers.fill(0.0)
	var total: int = width * height
	for cz in range(height):
		var wz: float = oz + float(cz) * csize
		var az: float = wz * 0.22
		var bz: float = wz * 0.44
		var sza: float = sin(az)
		var cza: float = cos(az)
		var szb: float = sin(bz)
		var czb: float = cos(bz)
		var ez: float = absf(wz - center_z) * inv_half_h
		var row_off: int = cz * width
		var ch_z_row: int = (cz / CHUNK_SIZE_CELLS) * _chunks_x
		for cx in range(width):
			var idx: int = row_off + cx
			var c_idx: int = ch_z_row + (cx / CHUNK_SIZE_CELLS)
			var drift_a: float = (sx_a[cx] * cza + cx_a[cx] * sza) * 0.5 + 0.5
			var drift_b: float = (cx_b[cx] * czb + sx_b[cx] * szb) * 0.5 + 0.5
			var drift_wave: float = drift_a * 0.62 + drift_b * 0.38
			var ef: float = maxf(edge_x[cx], ez)
			var edge_bank: float = clampf((ef - 0.78) * 4.5, 0.0, 1.0) * 0.28
			_chunk_snow_counts[c_idx] += 1
			if drift_wave < clamped_ratio:
				types[idx] = CELL_CRUST
				heights[idx] = clampf(0.86 + 0.16 * drift_b + edge_bank * 0.45, 0.5, 1.0)
			else:
				types[idx] = CELL_LOOSE
				heights[idx] = clampf(0.56 + 0.42 * drift_wave + edge_bank, 0.45, 1.15)
				_chunk_loose_counts[c_idx] += 1

	_total_snow_cells = total
	_remaining_snow_cells = total
	mark_all_dirty()


func clear_spawn_area(world_pos: Vector3, radius: float) -> void:
	if radius <= 0.0:
		return
	var center: Vector2i = world_to_cell(world_pos)
	var rim_pad: float = maxf(config.cell_size * 2.5, 0.42)
	var cell_rad: int = int(ceil((radius + rim_pad) / maxf(config.cell_size, 0.01)))
	var inner_sq: float = radius * radius
	var rim_r: float = radius + rim_pad
	var rim_sq: float = rim_r * rim_r

	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)

	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
			var idx: int = cz * width + cx
			if dsq <= inner_sq:
				berms[idx] = 0.0
				var prev_ct: int = types[idx]
				if prev_ct == CELL_LOOSE or prev_ct == CELL_CRUST:
					types[idx] = CELL_EMPTY
					heights[idx] = 0.0
					_total_snow_cells = maxi(_total_snow_cells - 1, 0)
					_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
					var c_idx: int = (cz / CHUNK_SIZE_CELLS) * _chunks_x + (cx / CHUNK_SIZE_CELLS)
					_chunk_snow_counts[c_idx] = maxi(_chunk_snow_counts[c_idx] - 1, 0)
					if prev_ct == CELL_LOOSE:
						_chunk_loose_counts[c_idx] = maxi(_chunk_loose_counts[c_idx] - 1, 0)
					_mark_cell_dirty(cx, cz)
			elif dsq <= rim_sq and (types[idx] == CELL_LOOSE or types[idx] == CELL_CRUST):
				# Soft sloped snowbank edge around cleared pads
				var t: float = clampf((sqrt(dsq) - radius) / maxf(rim_r - radius, 0.01), 0.0, 1.0)
				heights[idx] = minf(heights[idx], lerpf(0.28, 1.0, t))
				_mark_cell_dirty(cx, cz)


func get_cell_index(cx: int, cz: int) -> int:
	if cx < 0 or cx >= width or cz < 0 or cz >= height:
		return -1
	return cz * width + cx


func world_to_cell(world_pos: Vector3) -> Vector2i:
	var inv_cell: float = 1.0 / maxf(config.cell_size, 0.01)
	var cx: int = int(floor((world_pos.x - _origin_offset.x) * inv_cell))
	var cz: int = int(floor((world_pos.z - _origin_offset.y) * inv_cell))
	return Vector2i(cx, cz)


func cell_to_world(cx: int, cz: int) -> Vector3:
	return Vector3(
		_origin_offset.x + (float(cx) + 0.5) * config.cell_size,
		0.0,
		_origin_offset.y + (float(cz) + 0.5) * config.cell_size
	)


func block_aabb_xz(min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	## Marks building/obstacle footprint interior as CELL_BLOCKED so snow never traps inside walls.
	if max_x <= min_x or max_z <= min_z:
		return
	var c0: Vector2i = world_to_cell(Vector3(min_x, 0.0, min_z))
	var c1: Vector2i = world_to_cell(Vector3(max_x, 0.0, max_z))
	var x0: int = clampi(c0.x, 0, width - 1)
	var x1: int = clampi(c1.x, 0, width - 1)
	var z0: int = clampi(c0.y, 0, height - 1)
	var z1: int = clampi(c1.y, 0, height - 1)
	for cz in range(z0, z1 + 1):
		var row_off: int = cz * width
		for cx in range(x0, x1 + 1):
			var idx: int = row_off + cx
			var prev_t: int = types[idx]
			if prev_t == CELL_LOOSE or prev_t == CELL_CRUST:
				_total_snow_cells = maxi(_total_snow_cells - 1, 0)
				_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
				var c_idx: int = (cz / CHUNK_SIZE_CELLS) * _chunks_x + (cx / CHUNK_SIZE_CELLS)
				_chunk_snow_counts[c_idx] = maxi(_chunk_snow_counts[c_idx] - 1, 0)
				if prev_t == CELL_LOOSE:
					_chunk_loose_counts[c_idx] = maxi(_chunk_loose_counts[c_idx] - 1, 0)
			types[idx] = CELL_BLOCKED
			heights[idx] = 0.0
			berms[idx] = 0.0
			_mark_cell_dirty(cx, cz)


func block_ellipse_xz(center_x: float, center_z: float, radius_x: float, radius_z: float) -> void:
	## Masks an elliptical non-snow area (such as the D2 frozen skating pond) as CELL_BLOCKED.
	if radius_x <= 0.01 or radius_z <= 0.01:
		return
	var c0: Vector2i = world_to_cell(Vector3(center_x - radius_x, 0.0, center_z - radius_z))
	var c1: Vector2i = world_to_cell(Vector3(center_x + radius_x, 0.0, center_z + radius_z))
	var x0: int = clampi(c0.x, 0, width - 1)
	var x1: int = clampi(c1.x, 0, width - 1)
	var z0: int = clampi(c0.y, 0, height - 1)
	var z1: int = clampi(c1.y, 0, height - 1)
	var inv_rx: float = 1.0 / radius_x
	var inv_rz: float = 1.0 / radius_z
	for cz in range(z0, z1 + 1):
		var wz: float = _origin_offset.y + (float(cz) + 0.5) * config.cell_size
		var dz: float = (wz - center_z) * inv_rz
		var dz2: float = dz * dz
		if dz2 > 1.0:
			continue
		var row_off: int = cz * width
		for cx in range(x0, x1 + 1):
			var wx: float = _origin_offset.x + (float(cx) + 0.5) * config.cell_size
			var dx: float = (wx - center_x) * inv_rx
			if dx * dx + dz2 <= 1.0:
				var idx: int = row_off + cx
				var prev_t: int = types[idx]
				if prev_t == CELL_LOOSE or prev_t == CELL_CRUST:
					_total_snow_cells = maxi(_total_snow_cells - 1, 0)
					_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
					var c_idx: int = (cz / CHUNK_SIZE_CELLS) * _chunks_x + (cx / CHUNK_SIZE_CELLS)
					_chunk_snow_counts[c_idx] = maxi(_chunk_snow_counts[c_idx] - 1, 0)
					if prev_t == CELL_LOOSE:
						_chunk_loose_counts[c_idx] = maxi(_chunk_loose_counts[c_idx] - 1, 0)
				types[idx] = CELL_BLOCKED
				heights[idx] = 0.0
				berms[idx] = 0.0
				_mark_cell_dirty(cx, cz)


func get_origin_offset() -> Vector2:
	return _origin_offset


func get_world_size() -> Vector2:
	return Vector2(float(width) * config.cell_size, float(height) * config.cell_size)


func get_world_half_extents() -> Vector2:
	return get_world_size() * 0.5


func get_total_snow_cells() -> int:
	return _total_snow_cells


func get_remaining_snow_cells() -> int:
	return _remaining_snow_cells


func get_clear_ratio() -> float:
	if _total_snow_cells <= 0:
		return 1.0
	return clampf(1.0 - float(_remaining_snow_cells) / float(_total_snow_cells), 0.0, 1.0)


func is_last_five_active() -> bool:
	return _remaining_snow_cells > 0 and get_clear_ratio() >= config.last_five_threshold


func is_dirty() -> bool:
	return _is_dirty


func get_dirty_rect() -> Rect2i:
	if not _is_dirty:
		return Rect2i()
	return Rect2i(
		_dirty_min_x,
		_dirty_min_z,
		_dirty_max_x - _dirty_min_x + 1,
		_dirty_max_z - _dirty_min_z + 1
	)


func get_chunk_grid_size() -> Vector2i:
	return Vector2i(_chunks_x, _chunks_z)


func get_dirty_chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not _is_dirty:
		return out
	if _all_chunks_dirty:
		for cz in range(_chunks_z):
			for cx in range(_chunks_x):
				out.append(Vector2i(cx, cz))
		return out
	for coord in _dirty_chunks.keys():
		out.append(coord as Vector2i)
	return out


func get_dirty_chunk_rect(coord: Vector2i) -> Rect2i:
	## Returns tight dirty texel Rect2i for chunk, or Rect2i(-1, -1, 0, 0) if full chunk rebuild is required.
	if _all_chunks_dirty or not _dirty_chunk_rects.has(coord):
		return Rect2i(-1, -1, 0, 0)
	return _dirty_chunk_rects[coord] as Rect2i


func clear_dirty_chunk(coord: Vector2i) -> void:
	if _all_chunks_dirty:
		_all_chunks_dirty = false
		for cz in range(_chunks_z):
			for cx in range(_chunks_x):
				var c := Vector2i(cx, cz)
				if c != coord:
					_dirty_chunks[c] = true
	_dirty_chunks.erase(coord)
	_dirty_chunk_rects.erase(coord)
	if _dirty_chunks.is_empty():
		_is_dirty = false


func get_chunk_snow_count(coord: Vector2i) -> int:
	if coord.x < 0 or coord.x >= _chunks_x or coord.y < 0 or coord.y >= _chunks_z:
		return 0
	return _chunk_snow_counts[coord.y * _chunks_x + coord.x]


func get_chunk_loose_count(coord: Vector2i) -> int:
	if coord.x < 0 or coord.x >= _chunks_x or coord.y < 0 or coord.y >= _chunks_z:
		return 0
	return _chunk_loose_counts[coord.y * _chunks_x + coord.x]


func clear_dirty() -> void:
	_is_dirty = false
	_all_chunks_dirty = false
	_dirty_chunks.clear()
	_dirty_chunk_rects.clear()


func mark_all_dirty() -> void:
	_is_dirty = true
	_all_chunks_dirty = true
	_dirty_chunks.clear()
	_dirty_chunk_rects.clear()
	_dirty_min_x = 0
	_dirty_min_z = 0
	_dirty_max_x = maxi(width - 1, 0)
	_dirty_max_z = maxi(height - 1, 0)


func damage_cell(cx: int, cz: int, amount: float, can_break_crust: bool) -> Dictionary:
	var result: Dictionary = {
		"collected": 0.0,
		"crust_broken": false,
		"cell_cleared": false,
	}
	var idx: int = get_cell_index(cx, cz)
	if idx == -1 or amount <= 0.0:
		return result

	if berms[idx] > 0.0:
		berms[idx] = maxf(berms[idx] - amount * 0.9, 0.0)
		_mark_cell_dirty(cx, cz)

	var cell_type: int = types[idx]
	if cell_type == CELL_EMPTY or cell_type == CELL_BLOCKED:
		return result

	if cell_type == CELL_CRUST:
		if not can_break_crust:
			return result
		var next_h: float = heights[idx] - amount
		var ch_coord := Vector2i(cx / CHUNK_SIZE_CELLS, cz / CHUNK_SIZE_CELLS)
		if next_h <= 0.0:
			types[idx] = CELL_LOOSE
			heights[idx] = config.crust_to_loose_ratio
			_chunk_loose_counts[ch_coord.y * _chunks_x + ch_coord.x] += 1
			result["crust_broken"] = true
		else:
			heights[idx] = next_h
		_modified_chunks[ch_coord] = true
		_dirty_save_chunks[ch_coord] = true
		_mark_cell_dirty(cx, cz)
		return result

	# Loose snow collection (normalized by cell area relative to 0.25m reference grid)
	var prev_h: float = heights[idx]
	var remaining: float = prev_h - amount
	if remaining < config.auto_finish_threshold:
		remaining = 0.0

	var delta_h: float = prev_h - remaining
	heights[idx] = remaining
	var ch_coord_l := Vector2i(cx / CHUNK_SIZE_CELLS, cz / CHUNK_SIZE_CELLS)
	if remaining <= 0.0:
		types[idx] = CELL_EMPTY
		berms[idx] = 0.0
		_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
		var c_idx_l: int = ch_coord_l.y * _chunks_x + ch_coord_l.x
		_chunk_snow_counts[c_idx_l] = maxi(_chunk_snow_counts[c_idx_l] - 1, 0)
		_chunk_loose_counts[c_idx_l] = maxi(_chunk_loose_counts[c_idx_l] - 1, 0)
		if idx < _cell_districts.size():
			var d_id: int = _cell_districts[idx]
			if d_id < _district_remaining.size():
				_district_remaining[d_id] = maxi(_district_remaining[d_id] - 1, 0)
		result["cell_cleared"] = true

	result["collected"] = delta_h * get_cell_volume_scale()
	_modified_chunks[ch_coord_l] = true
	_dirty_save_chunks[ch_coord_l] = true
	_mark_cell_dirty(cx, cz)
	return result


func clear_radius(world_pos: Vector3, radius: float, amount: float, can_break_crust: bool) -> Dictionary:
	var summary: Dictionary = {
		"collected": 0.0,
		"crust_broken": 0,
		"cells_cleared": 0,
	}
	if radius <= 0.0 or amount <= 0.0:
		return summary

	var outer_r: float = radius * 1.32
	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(outer_r / maxf(config.cell_size, 0.01)))
	var radius_sq: float = radius * radius
	var outer_sq: float = outer_r * outer_r

	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)

	var total_displaced: float = 0.0
	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
			if dsq <= radius_sq:
				var dist_norm: float = sqrt(dsq) / maxf(radius, 0.01)
				var falloff: float = 1.0 if dist_norm <= 0.72 else lerpf(1.0, 0.32, (dist_norm - 0.72) / 0.28)
				var r: Dictionary = damage_cell(cx, cz, amount * falloff, can_break_crust)
				var got: float = float(r["collected"])
				summary["collected"] = float(summary["collected"]) + got
				total_displaced += got
				if bool(r["crust_broken"]):
					summary["crust_broken"] = int(summary["crust_broken"]) + 1
				if bool(r["cell_cleared"]):
					summary["cells_cleared"] = int(summary["cells_cleared"]) + 1

	if total_displaced > 0.01 and config.berm_push_ratio > 0.0:
		_push_berm_ring(world_pos, radius, outer_r, radius_sq, outer_sq, min_x, max_x, min_z, max_z, total_displaced)

	return summary


func work_radius_budgeted(
	world_pos: Vector3,
	radius: float,
	crust_damage: float,
	loose_budget: float,
	can_break_crust: bool
) -> Dictionary:
	var summary: Dictionary = {
		"collected": 0.0,
		"crust_broken": 0,
		"cells_cleared": 0,
		"hit_crust": false,
		"hit_loose": false,
	}
	if radius <= 0.0:
		return summary

	var outer_r: float = radius * 1.32
	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(outer_r / maxf(config.cell_size, 0.01)))
	var radius_sq: float = radius * radius
	var outer_sq: float = outer_r * outer_r

	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)

	var remaining_loose_budget: float = maxf(loose_budget, 0.0)
	var vol_scale: float = maxf(get_cell_volume_scale(), 0.001)

	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
			if dsq > radius_sq:
				continue
			var idx: int = cz * width + cx
			if berms[idx] > 0.0:
				berms[idx] = 0.0
				_mark_cell_dirty(cx, cz)
			var ctype: int = types[idx]
			if ctype == CELL_CRUST:
				summary["hit_crust"] = true
				if can_break_crust and crust_damage > 0.0:
					var rc: Dictionary = damage_cell(cx, cz, crust_damage, true)
					if bool(rc["crust_broken"]):
						summary["crust_broken"] = int(summary["crust_broken"]) + 1
			elif ctype == CELL_LOOSE and remaining_loose_budget > 0.0001:
				var dist_norm: float = sqrt(dsq) / maxf(radius, 0.01)
				var falloff: float = 1.0 if dist_norm <= 0.72 else lerpf(1.0, 0.45, (dist_norm - 0.72) / 0.28)
				var max_h_from_budget: float = remaining_loose_budget / vol_scale
				var take_h: float = minf(max_h_from_budget, heights[idx] * falloff)
				if take_h <= 0.0001:
					take_h = minf(max_h_from_budget, heights[idx])
				var rl: Dictionary = damage_cell(cx, cz, take_h, can_break_crust)
				var got: float = float(rl["collected"])
				if got > 0.0:
					summary["hit_loose"] = true
					summary["collected"] = float(summary["collected"]) + got
					remaining_loose_budget = maxf(remaining_loose_budget - got, 0.0)
				if bool(rl["cell_cleared"]):
					summary["cells_cleared"] = int(summary["cells_cleared"]) + 1

	var total_collected: float = float(summary["collected"])
	if total_collected > 0.01 and config.berm_push_ratio > 0.0:
		_push_berm_ring(world_pos, radius, outer_r, radius_sq, outer_sq, min_x, max_x, min_z, max_z, total_collected)

	return summary


func work_obb_budgeted(
	world_center: Vector3,
	forward_dir: Vector3,
	half_width: float,
	half_depth: float,
	crust_damage: float,
	loose_budget: float,
	can_break_crust: bool
) -> Dictionary:
	var summary: Dictionary = {
		"collected": 0.0,
		"crust_broken": 0,
		"cells_cleared": 0,
		"hit_crust": false,
		"hit_loose": false,
	}
	if half_width <= 0.0 or half_depth <= 0.0:
		return summary

	var fwd := Vector2(forward_dir.x, forward_dir.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector2(0.0, -1.0)
	else:
		fwd = fwd.normalized()
	var right := Vector2(-fwd.y, fwd.x)

	var berm_margin: float = 0.28
	var outer_hw: float = half_width + berm_margin
	var outer_hd: float = half_depth + berm_margin

	var aabb_hx: float = absf(right.x) * outer_hw + absf(fwd.x) * outer_hd
	var aabb_hz: float = absf(right.y) * outer_hw + absf(fwd.y) * outer_hd

	var min_cell: Vector2i = world_to_cell(Vector3(world_center.x - aabb_hx, 0.0, world_center.z - aabb_hz))
	var max_cell: Vector2i = world_to_cell(Vector3(world_center.x + aabb_hx, 0.0, world_center.z + aabb_hz))

	var min_x: int = clampi(min_cell.x - 1, 0, width - 1)
	var max_x: int = clampi(max_cell.x + 1, 0, width - 1)
	var min_z: int = clampi(min_cell.y - 1, 0, height - 1)
	var max_z: int = clampi(max_cell.y + 1, 0, height - 1)

	var remaining_loose_budget: float = maxf(loose_budget, 0.0)
	var vol_scale: float = maxf(get_cell_volume_scale(), 0.001)

	for cz in range(min_z, max_z + 1):
		var row_off: int = cz * width
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_center.x
			var dz: float = cpos.z - world_center.z
			var local_x: float = dx * right.x + dz * right.y
			var local_z: float = dx * fwd.x + dz * fwd.y
			if absf(local_x) > half_width or absf(local_z) > half_depth:
				continue

			var idx: int = row_off + cx
			if berms[idx] > 0.0:
				berms[idx] = 0.0
				_mark_cell_dirty(cx, cz)

			var ctype: int = types[idx]
			if ctype == CELL_CRUST:
				summary["hit_crust"] = true
				if can_break_crust and crust_damage > 0.0:
					var rc: Dictionary = damage_cell(cx, cz, crust_damage, true)
					if bool(rc["crust_broken"]):
						summary["crust_broken"] = int(summary["crust_broken"]) + 1
			elif ctype == CELL_LOOSE and remaining_loose_budget > 0.0001:
				var max_h_from_budget: float = remaining_loose_budget / vol_scale
				var take_h: float = minf(max_h_from_budget, heights[idx])
				var rl: Dictionary = damage_cell(cx, cz, take_h, can_break_crust)
				var got: float = float(rl["collected"])
				if got > 0.0:
					summary["hit_loose"] = true
					summary["collected"] = float(summary["collected"]) + got
					remaining_loose_budget = maxf(remaining_loose_budget - got, 0.0)
				if bool(rl["cell_cleared"]):
					summary["cells_cleared"] = int(summary["cells_cleared"]) + 1

	var total_collected: float = float(summary["collected"])
	if total_collected > 0.005 and config.berm_push_ratio > 0.0:
		_push_berm_obb(
			world_center,
			right,
			fwd,
			half_width,
			half_depth,
			berm_margin,
			min_x,
			max_x,
			min_z,
			max_z,
			total_collected
		)

	return summary


func has_cell_type_in_obb(
	world_center: Vector3,
	forward_dir: Vector3,
	half_width: float,
	half_depth: float,
	cell_type: int
) -> bool:
	if half_width <= 0.0 or half_depth <= 0.0:
		return false

	var fwd := Vector2(forward_dir.x, forward_dir.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector2(0.0, -1.0)
	else:
		fwd = fwd.normalized()
	var right := Vector2(-fwd.y, fwd.x)

	var aabb_hx: float = absf(right.x) * half_width + absf(fwd.x) * half_depth
	var aabb_hz: float = absf(right.y) * half_width + absf(fwd.y) * half_depth

	var min_cell: Vector2i = world_to_cell(Vector3(world_center.x - aabb_hx, 0.0, world_center.z - aabb_hz))
	var max_cell: Vector2i = world_to_cell(Vector3(world_center.x + aabb_hx, 0.0, world_center.z + aabb_hz))

	var min_x: int = clampi(min_cell.x - 1, 0, width - 1)
	var max_x: int = clampi(max_cell.x + 1, 0, width - 1)
	var min_z: int = clampi(min_cell.y - 1, 0, height - 1)
	var max_z: int = clampi(max_cell.y + 1, 0, height - 1)

	for cz in range(min_z, max_z + 1):
		var row_off: int = cz * width
		for cx in range(min_x, max_x + 1):
			if types[row_off + cx] != cell_type:
				continue
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_center.x
			var dz: float = cpos.z - world_center.z
			var local_x: float = dx * right.x + dz * right.y
			var local_z: float = dx * fwd.x + dz * fwd.y
			if absf(local_x) <= half_width and absf(local_z) <= half_depth:
				return true
	return false


func has_cell_type_in_radius(world_pos: Vector3, radius: float, cell_type: int) -> bool:
	if radius <= 0.0:
		return false
	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(radius / maxf(config.cell_size, 0.01)))
	var radius_sq: float = radius * radius

	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)

	for cz in range(min_z, max_z + 1):
		var row_off: int = cz * width
		for cx in range(min_x, max_x + 1):
			if types[row_off + cx] != cell_type:
				continue
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			if dx * dx + dz * dz <= radius_sq:
				return true
	return false


func sample_snow_height(world_pos: Vector3) -> float:
	var c: Vector2i = world_to_cell(world_pos)
	var idx: int = get_cell_index(c.x, c.y)
	if idx == -1:
		return 0.0
	return heights[idx]


func find_nearest_cell_of_type(world_pos: Vector3, cell_type: int) -> Vector2i:
	## Chunk-indexed fast path for open-world loose snow + expanding ring search fallback.
	var center: Vector2i = world_to_cell(world_pos)
	var cx0: int = clampi(center.x, 0, width - 1)
	var cz0: int = clampi(center.y, 0, height - 1)
	if types[cz0 * width + cx0] == cell_type:
		return Vector2i(cx0, cz0)

	var use_chunk_index: bool = (cell_type == CELL_LOOSE and width * height > 4096 and _total_snow_cells > 0)
	var best_cell := Vector2i(-1, -1)
	var best_dist_sq: float = INF
	var max_r: int = maxi(maxi(cx0, width - 1 - cx0), maxi(cz0, height - 1 - cz0))
	var ring_limit: int = mini(max_r, 10) if use_chunk_index else max_r
	var stop_r: int = ring_limit

	for r in range(1, ring_limit + 1):
		if r > stop_r:
			break
		var min_x: int = maxi(cx0 - r, 0)
		var max_x: int = mini(cx0 + r, width - 1)
		var min_z: int = maxi(cz0 - r, 0)
		var max_z: int = mini(cz0 + r, height - 1)

		# Top & bottom edges of ring r (zero temporary Array allocations)
		for side_z in range(2):
			var edge_z: int = (cz0 - r) if side_z == 0 else (cz0 + r)
			if edge_z < 0 or edge_z >= height:
				continue
			var row_off: int = edge_z * width
			var dz: int = edge_z - cz0
			var dz_sq: int = dz * dz
			for cx in range(min_x, max_x + 1):
				if types[row_off + cx] != cell_type:
					continue
				var dx: int = cx - cx0
				var dsq: float = float(dx * dx + dz_sq)
				if dsq < best_dist_sq:
					best_dist_sq = dsq
					best_cell = Vector2i(cx, edge_z)

		# Left & right edges of ring r (excluding corners already checked)
		for side_x in range(2):
			var edge_x: int = (cx0 - r) if side_x == 0 else (cx0 + r)
			if edge_x < 0 or edge_x >= width:
				continue
			var dx: int = edge_x - cx0
			var dx_sq: int = dx * dx
			for cz in range(min_z + 1, max_z):
				if types[cz * width + edge_x] != cell_type:
					continue
				var dz: int = cz - cz0
				var dsq: float = float(dx_sq + dz * dz)
				if dsq < best_dist_sq:
					best_dist_sq = dsq
					best_cell = Vector2i(edge_x, cz)

		if best_cell.x >= 0 and stop_r == ring_limit:
			# Only need to check up to Euclidean radius ceil(sqrt(best_dist_sq))
			stop_r = mini(ring_limit, int(ceil(sqrt(best_dist_sq))))

	if best_cell.x >= 0 or not use_chunk_index:
		return best_cell

	# Open-world chunk-indexed search: check 14x14 chunk counters instead of scanning 100k+ empty cells!
	var candidates: Array[Vector3i] = [] # (min_dist_sq, ch_x, ch_z)
	for ch_z in range(_chunks_z):
		var z0: int = ch_z * CHUNK_SIZE_CELLS
		var z1: int = mini(z0 + CHUNK_SIZE_CELLS - 1, height - 1)
		var dz_min: int = 0
		if cz0 < z0:
			dz_min = z0 - cz0
		elif cz0 > z1:
			dz_min = cz0 - z1
		var dz_min_sq: int = dz_min * dz_min
		var ch_row: int = ch_z * _chunks_x
		for ch_x in range(_chunks_x):
			if _chunk_loose_counts[ch_row + ch_x] <= 0:
				continue
			var x0: int = ch_x * CHUNK_SIZE_CELLS
			var x1: int = mini(x0 + CHUNK_SIZE_CELLS - 1, width - 1)
			var dx_min: int = 0
			if cx0 < x0:
				dx_min = x0 - cx0
			elif cx0 > x1:
				dx_min = cx0 - x1
			candidates.append(Vector3i(dx_min * dx_min + dz_min_sq, ch_x, ch_z))

	if candidates.is_empty():
		return Vector2i(-1, -1)

	candidates.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.x < b.x)

	for cand in candidates:
		if float(cand.x) >= best_dist_sq:
			break
		var sx: int = cand.y * CHUNK_SIZE_CELLS
		var sz: int = cand.z * CHUNK_SIZE_CELLS
		var ex: int = mini(sx + CHUNK_SIZE_CELLS, width)
		var ez: int = mini(sz + CHUNK_SIZE_CELLS, height)
		for cz in range(sz, ez):
			var row_off: int = cz * width
			var dz: int = cz - cz0
			var dz_sq: int = dz * dz
			if float(dz_sq) >= best_dist_sq:
				continue
			for cx in range(sx, ex):
				if types[row_off + cx] != CELL_LOOSE:
					continue
				var dx: int = cx - cx0
				var dsq: float = float(dx * dx + dz_sq)
				if dsq < best_dist_sq:
					best_dist_sq = dsq
					best_cell = Vector2i(cx, cz)

	return best_cell


func get_remaining_cell_positions(max_count: int = 24) -> PackedVector3Array:
	var out := PackedVector3Array()
	if _remaining_snow_cells <= 0 or max_count <= 0:
		return out
	var step: int = maxi(1, _remaining_snow_cells / max_count)
	var seen: int = 0
	for cz in range(height):
		var row_off: int = cz * width
		for cx in range(width):
			var ctype: int = types[row_off + cx]
			if ctype == CELL_LOOSE or ctype == CELL_CRUST:
				if seen % step == 0:
					out.append(cell_to_world(cx, cz))
					if out.size() >= max_count:
						return out
				seen += 1
	return out


func _push_berm_obb(
	world_center: Vector3,
	right: Vector2,
	fwd: Vector2,
	half_width: float,
	half_depth: float,
	berm_margin: float,
	min_x: int,
	max_x: int,
	min_z: int,
	max_z: int,
	displaced: float
) -> void:
	var push_strength: float = clampf(displaced * config.berm_push_ratio * 0.22, 0.02, 0.24)
	var inv_margin: float = 1.0 / maxf(berm_margin, 0.01)
	for cz in range(min_z, max_z + 1):
		var row_off: int = cz * width
		for cx in range(min_x, max_x + 1):
			var idx: int = row_off + cx
			if types[idx] == CELL_EMPTY or types[idx] == CELL_BLOCKED:
				continue
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_center.x
			var dz: float = cpos.z - world_center.z
			var local_x: float = dx * right.x + dz * right.y
			var local_z: float = dx * fwd.x + dz * fwd.y
			var ox: float = maxf(absf(local_x) - half_width, 0.0)
			var oz: float = maxf(absf(local_z) - half_depth, 0.0)
			if ox <= 0.0 and oz <= 0.0:
				continue
			var out_dist: float = sqrt(ox * ox + oz * oz)
			if out_dist > 0.0 and out_dist <= berm_margin:
				var u: float = clampf(out_dist * inv_margin, 0.0, 1.0)
				var bell: float = sin(u * PI)
				var next_berm: float = minf(berms[idx] + push_strength * bell, 1.0)
				if next_berm > berms[idx] + 0.001:
					berms[idx] = next_berm
					_mark_cell_dirty(cx, cz)


func _push_berm_ring(
	world_pos: Vector3,
	inner_r: float,
	outer_r: float,
	inner_sq: float,
	outer_sq: float,
	min_x: int,
	max_x: int,
	min_z: int,
	max_z: int,
	displaced: float
) -> void:
	var ring_width: float = maxf(outer_r - inner_r, 0.05)
	var push_strength: float = clampf(displaced * config.berm_push_ratio * 0.14, 0.02, 0.24)
	for cz in range(min_z, max_z + 1):
		var row_off: int = cz * width
		for cx in range(min_x, max_x + 1):
			var idx: int = row_off + cx
			if types[idx] == CELL_EMPTY or types[idx] == CELL_BLOCKED:
				continue
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
			if dsq > inner_sq and dsq <= outer_sq:
				var dist: float = sqrt(dsq)
				var u: float = clampf((dist - inner_r) / ring_width, 0.0, 1.0)
				# Bell curve peaking just outside the carved edge
				var bell: float = sin(u * PI)
				var next_berm: float = minf(berms[idx] + push_strength * bell, 1.0)
				if next_berm > berms[idx] + 0.001:
					berms[idx] = next_berm
					_mark_cell_dirty(cx, cz)


func _mark_cell_dirty(cx: int, cz: int) -> void:
	if not _is_dirty:
		_is_dirty = true
		_dirty_min_x = cx
		_dirty_max_x = cx
		_dirty_min_z = cz
		_dirty_max_z = cz
	else:
		if cx < _dirty_min_x:
			_dirty_min_x = cx
		if cx > _dirty_max_x:
			_dirty_max_x = cx
		if cz < _dirty_min_z:
			_dirty_min_z = cz
		if cz > _dirty_max_z:
			_dirty_max_z = cz
	if _all_chunks_dirty:
		return
	var ch_x: int = cx / CHUNK_SIZE_CELLS
	var ch_z: int = cz / CHUNK_SIZE_CELLS
	var lx: int = cx - ch_x * CHUNK_SIZE_CELLS
	var lz: int = cz - ch_z * CHUNK_SIZE_CELLS
	var tx: int = lx + 1
	var tz: int = lz + 1
	_mark_chunk_texel_dirty(Vector2i(ch_x, ch_z), tx, tz)
	# Also clamp-pad outer map edges (texel 0 or tex_w-1 when on world border)
	if cx == 0:
		_mark_chunk_texel_dirty(Vector2i(ch_x, ch_z), 0, tz)
	elif cx == width - 1:
		_mark_chunk_texel_dirty(Vector2i(ch_x, ch_z), tx + 1, tz)
	if cz == 0:
		_mark_chunk_texel_dirty(Vector2i(ch_x, ch_z), tx, 0)
	elif cz == height - 1:
		_mark_chunk_texel_dirty(Vector2i(ch_x, ch_z), tx, tz + 1)

	var left_edge: bool = (lx == 0 and ch_x > 0)
	var right_edge: bool = (lx == CHUNK_SIZE_CELLS - 1 and ch_x + 1 < _chunks_x)
	var top_edge: bool = (lz == 0 and ch_z > 0)
	var bottom_edge: bool = (lz == CHUNK_SIZE_CELLS - 1 and ch_z + 1 < _chunks_z)
	if left_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x - 1, ch_z), CHUNK_SIZE_CELLS + 1, tz)
	if right_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x + 1, ch_z), 0, tz)
	if top_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x, ch_z - 1), tx, CHUNK_SIZE_CELLS + 1)
	if bottom_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x, ch_z + 1), tx, 0)
	if left_edge and top_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x - 1, ch_z - 1), CHUNK_SIZE_CELLS + 1, CHUNK_SIZE_CELLS + 1)
	if right_edge and top_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x + 1, ch_z - 1), 0, CHUNK_SIZE_CELLS + 1)
	if left_edge and bottom_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x - 1, ch_z + 1), CHUNK_SIZE_CELLS + 1, 0)
	if right_edge and bottom_edge:
		_mark_chunk_texel_dirty(Vector2i(ch_x + 1, ch_z + 1), 0, 0)


func _mark_chunk_texel_dirty(coord: Vector2i, tx: int, tz: int) -> void:
	_dirty_chunks[coord] = true
	if not _dirty_chunk_rects.has(coord):
		_dirty_chunk_rects[coord] = Rect2i(tx, tz, 1, 1)
	else:
		var r: Rect2i = _dirty_chunk_rects[coord] as Rect2i
		var min_x: int = mini(r.position.x, tx)
		var min_z: int = mini(r.position.y, tz)
		var max_x: int = maxi(r.position.x + r.size.x - 1, tx)
		var max_z: int = maxi(r.position.y + r.size.y - 1, tz)
		_dirty_chunk_rects[coord] = Rect2i(min_x, min_z, max_x - min_x + 1, max_z - min_z + 1)


## Re-accumulates light loose snow drifts during blizzards outside heated furnace radii.
## Caps regrown drift height at max_height (<= 0.35) so cleared streets never reset to 100% buried.
func add_snow_drift(
	world_pos: Vector3,
	radius: float,
	amount: float,
	exclude_furnaces: Array[Vector3] = [],
	exclude_radius: float = 4.5,
	max_height: float = 0.35
) -> int:
	if radius <= 0.0 or amount <= 0.0 or config == null:
		return 0
	var cs: float = config.cell_size
	var center: Vector2i = world_to_cell(world_pos)
	var r_cells: int = maxi(1, int(ceil(radius / cs)))
	var r_sq: float = radius * radius
	var ex_r_sq: float = exclude_radius * exclude_radius
	var added_cells: int = 0
	var min_x: int = maxi(0, center.x - r_cells)
	var max_x: int = mini(width - 1, center.x + r_cells)
	var min_y: int = maxi(0, center.y - r_cells)
	var max_y: int = mini(height - 1, center.y + r_cells)

	for cy in range(min_y, max_y + 1):
		for cx in range(min_x, max_x + 1):
			var idx: int = cy * width + cx
			if types[idx] == CELL_BLOCKED:
				continue
			var wp: Vector3 = cell_to_world(cx, cy)
			var dx: float = wp.x - world_pos.x
			var dz: float = wp.z - world_pos.z
			if dx * dx + dz * dz > r_sq:
				continue
			var heated: bool = false
			for fpos in exclude_furnaces:
				var fx: float = wp.x - fpos.x
				var fz: float = wp.z - fpos.z
				if fx * fx + fz * fz <= ex_r_sq:
					heated = true
					break
			if heated:
				continue
			var cur_h: float = heights[idx]
			if cur_h >= max_height:
				continue
			var was_empty: bool = (cur_h <= 0.001)
			var new_h: float = minf(max_height, cur_h + amount)
			heights[idx] = new_h
			if was_empty and new_h > 0.001:
				types[idx] = CELL_LOOSE
				_remaining_snow_cells += 1
				var c_idx_d: int = (cy / CHUNK_SIZE_CELLS) * _chunks_x + (cx / CHUNK_SIZE_CELLS)
				_chunk_snow_counts[c_idx_d] += 1
				_chunk_loose_counts[c_idx_d] += 1
				added_cells += 1
			var ch_d := Vector2i(cx / CHUNK_SIZE_CELLS, cy / CHUNK_SIZE_CELLS)
			_modified_chunks[ch_d] = true
			_dirty_save_chunks[ch_d] = true
			_mark_cell_dirty(cx, cy)
	return added_cells


func rebuild_district_stats() -> void:
	## Assigns each cell to one of the 10 WorldTerrain districts and tallies O(1) totals/remaining.
	var total: int = width * height
	_cell_districts.resize(total)
	_district_total.resize(WorldTerrain.DISTRICT_COUNT)
	_district_remaining.resize(WorldTerrain.DISTRICT_COUNT)
	_district_total.fill(0)
	_district_remaining.fill(0)
	var csize: float = maxf(config.cell_size, 0.01)
	var ox: float = _origin_offset.x + 0.5 * csize
	var oz: float = _origin_offset.y + 0.5 * csize
	for cz in range(height):
		var wz: float = oz + float(cz) * csize
		var row_off: int = cz * width
		for cx in range(width):
			var idx: int = row_off + cx
			var wx: float = ox + float(cx) * csize
			var d_id: int = WorldTerrain.get_district_id(wx, wz)
			_cell_districts[idx] = d_id
			var ct: int = types[idx]
			if ct == CELL_LOOSE or ct == CELL_CRUST:
				_district_total[d_id] += 1
				_district_remaining[d_id] += 1


func get_district_clear_ratio(district_id: int) -> float:
	if district_id < 0 or district_id >= _district_total.size():
		return get_clear_ratio()
	var tot: int = _district_total[district_id]
	if tot <= 0:
		return 1.0
	var rem: int = _district_remaining[district_id]
	return clampf(1.0 - float(rem) / float(tot), 0.0, 1.0)


func get_district_remaining(district_id: int) -> int:
	if district_id < 0 or district_id >= _district_remaining.size():
		return 0
	return _district_remaining[district_id]


func export_chunk_deltas() -> Dictionary:
	## Incrementally encodes only chunks modified since last export for zero-hitch SCV2 autosave.
	## Encoding per cell (1 byte): 0 = empty/blocked, 1..127 = loose height, 128..254 = crust height.
	for key in _dirty_save_chunks.keys():
		var coord: Vector2i = key as Vector2i
		var sx: int = coord.x * CHUNK_SIZE_CELLS
		var sz: int = coord.y * CHUNK_SIZE_CELLS
		var cw: int = mini(CHUNK_SIZE_CELLS, width - sx)
		var ch: int = mini(CHUNK_SIZE_CELLS, height - sz)
		if cw <= 0 or ch <= 0:
			continue
		var c_idx: int = coord.y * _chunks_x + coord.x
		if c_idx >= 0 and c_idx < _chunk_snow_counts.size() and _chunk_snow_counts[c_idx] == 0:
			_cached_chunk_deltas[coord] = {"state": 1} # SaveManager.CHUNK_FLAG_CLEARED
			continue
		var buf := PackedByteArray()
		buf.resize(cw * ch)
		var any_snow: bool = false
		var p_idx: int = 0
		for lz in range(ch):
			var row_off: int = (sz + lz) * width + sx
			for lx in range(cw):
				var idx: int = row_off + lx
				var ct: int = types[idx]
				var b: int = 0
				if ct == CELL_LOOSE:
					b = clampi(int(round(heights[idx] * 100.0)), 1, 127)
					any_snow = true
				elif ct == CELL_CRUST:
					b = 128 + clampi(int(round(heights[idx] * 120.0)), 1, 126)
					any_snow = true
				buf[p_idx] = b
				p_idx += 1
		if not any_snow:
			_cached_chunk_deltas[coord] = {"state": 1}
		else:
			_cached_chunk_deltas[coord] = {"state": 2, "data": buf}
	_dirty_save_chunks.clear()
	return _cached_chunk_deltas.duplicate(false)


func apply_chunk_deltas(deltas: Dictionary) -> void:
	## Restores saved SCV2 chunk deltas onto a freshly populated & masked grid.
	if deltas.is_empty():
		return
	for key in deltas.keys():
		if not (key is Vector2i):
			continue
		var coord: Vector2i = key as Vector2i
		var rec_v: Variant = deltas[key]
		if typeof(rec_v) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = rec_v as Dictionary
		var state: int = int(rec.get("state", 0))
		var sx: int = coord.x * CHUNK_SIZE_CELLS
		var sz: int = coord.y * CHUNK_SIZE_CELLS
		var cw: int = mini(CHUNK_SIZE_CELLS, width - sx)
		var ch: int = mini(CHUNK_SIZE_CELLS, height - sz)
		if cw <= 0 or ch <= 0:
			continue
		_modified_chunks[coord] = true
		_dirty_save_chunks[coord] = true
		var c_idx_a: int = coord.y * _chunks_x + coord.x
		if state == 1:
			for lz in range(ch):
				var row_off: int = (sz + lz) * width + sx
				for lx in range(cw):
					var idx: int = row_off + lx
					var prev_t_a: int = types[idx]
					if prev_t_a == CELL_LOOSE or prev_t_a == CELL_CRUST:
						types[idx] = CELL_EMPTY
						heights[idx] = 0.0
						berms[idx] = 0.0
						_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
						if idx < _cell_districts.size():
							var d_id: int = _cell_districts[idx]
							if d_id < _district_remaining.size():
								_district_remaining[d_id] = maxi(_district_remaining[d_id] - 1, 0)
						_mark_cell_dirty(sx + lx, sz + lz)
			if c_idx_a >= 0 and c_idx_a < _chunk_snow_counts.size():
				_chunk_snow_counts[c_idx_a] = 0
				_chunk_loose_counts[c_idx_a] = 0
		elif state == 2:
			var buf: PackedByteArray = rec.get("data", PackedByteArray())
			if buf.size() < cw * ch:
				continue
			var p_idx: int = 0
			var chunk_snow: int = 0
			var chunk_loose: int = 0
			for lz in range(ch):
				var row_off: int = (sz + lz) * width + sx
				for lx in range(cw):
					var idx: int = row_off + lx
					var b: int = buf[p_idx]
					p_idx += 1
					if types[idx] == CELL_BLOCKED:
						continue
					var was_snow: bool = (types[idx] == CELL_LOOSE or types[idx] == CELL_CRUST)
					if b == 0:
						types[idx] = CELL_EMPTY
						heights[idx] = 0.0
						berms[idx] = 0.0
						if was_snow:
							_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
							if idx < _cell_districts.size():
								var d_id: int = _cell_districts[idx]
								if d_id < _district_remaining.size():
									_district_remaining[d_id] = maxi(_district_remaining[d_id] - 1, 0)
					elif b < 128:
						types[idx] = CELL_LOOSE
						heights[idx] = float(b) * 0.01
						berms[idx] = 0.0
						chunk_snow += 1
						chunk_loose += 1
					else:
						types[idx] = CELL_CRUST
						heights[idx] = float(b - 128) / 120.0
						berms[idx] = 0.0
						chunk_snow += 1
					_mark_cell_dirty(sx + lx, sz + lz)
			if c_idx_a >= 0 and c_idx_a < _chunk_snow_counts.size():
				_chunk_snow_counts[c_idx_a] = chunk_snow
				_chunk_loose_counts[c_idx_a] = chunk_loose


# === Extensible Snow Mechanics API (Snow Engine v2) ===

func add_snow_radius(world_pos: Vector3, radius: float, amount: float, as_crust: bool = false) -> int:
	## Deposits fresh snow or icy crust in a soft radial mound (for snowfalls, blizzards, or snowplows).
	if radius <= 0.0 or amount <= 0.0:
		return 0
	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(radius / maxf(config.cell_size, 0.01)))
	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)
	var r_sq: float = radius * radius
	var affected: int = 0

	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
			if dsq > r_sq:
				continue
			var idx: int = cz * width + cx
			if types[idx] == CELL_BLOCKED:
				continue
			var falloff: float = 1.0 - sqrt(dsq) / radius
			var add_h: float = amount * (0.35 + 0.65 * falloff)
			var prev_t: int = types[idx]
			var c_idx: int = (cz / CHUNK_SIZE_CELLS) * _chunks_x + (cx / CHUNK_SIZE_CELLS)
			if prev_t == CELL_EMPTY:
				types[idx] = CELL_CRUST if as_crust else CELL_LOOSE
				heights[idx] = clampf(add_h, 0.05, 1.0 if as_crust else 1.45)
				_remaining_snow_cells += 1
				_chunk_snow_counts[c_idx] += 1
				if not as_crust:
					_chunk_loose_counts[c_idx] += 1
				if idx < _cell_districts.size():
					var d_id: int = _cell_districts[idx]
					if d_id < _district_remaining.size():
						_district_remaining[d_id] += 1
			else:
				var max_cap: float = 1.0 if types[idx] == CELL_CRUST else 1.45
				heights[idx] = clampf(heights[idx] + add_h, 0.0, max_cap)
			modifiers[idx] = maxf(modifiers[idx] - falloff * 0.4, 0.0)
			_mark_cell_dirty(cx, cz)
			affected += 1
	return affected


func apply_heat_or_salt(world_pos: Vector3, radius: float, melt_amount: float, modifier_boost: float = 0.45) -> Dictionary:
	## Melts snow/crust softly and marks wet/salted surface modifier in channel A (for heated roads, salt trucks, or stoves).
	var result := {"melted": 0.0, "cells_cleared": 0, "cells_affected": 0}
	if radius <= 0.0:
		return result
	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(radius / maxf(config.cell_size, 0.01)))
	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)
	var r_sq: float = radius * radius

	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
			if dsq > r_sq:
				continue
			var idx: int = cz * width + cx
			var t: int = types[idx]
			if t != CELL_LOOSE and t != CELL_CRUST:
				continue
			var falloff: float = 1.0 - sqrt(dsq) / radius
			modifiers[idx] = clampf(modifiers[idx] + modifier_boost * falloff, 0.0, 1.0)
			if melt_amount > 0.0:
				var dmg: Dictionary = damage_cell(cx, cz, melt_amount * falloff, true)
				result["melted"] = float(result["melted"]) + float(dmg["collected"])
				if bool(dmg["cell_cleared"]):
					result["cells_cleared"] = int(result["cells_cleared"]) + 1
			else:
				_mark_cell_dirty(cx, cz)
			result["cells_affected"] = int(result["cells_affected"]) + 1
	return result


func stamp_modifier_radius(world_pos: Vector3, radius: float, modifier_value: float) -> int:
	## Stamps channel-A surface modifier (footprints, tire tracks, compaction) without destroying snow cells.
	if radius <= 0.0:
		return 0
	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(radius / maxf(config.cell_size, 0.01)))
	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)
	var r_sq: float = radius * radius
	var stamped: int = 0
	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
			if dsq > r_sq:
				continue
			var idx: int = cz * width + cx
			if types[idx] == CELL_LOOSE or types[idx] == CELL_CRUST:
				var falloff: float = 1.0 - sqrt(dsq) / radius
				modifiers[idx] = clampf(maxf(modifiers[idx], modifier_value * falloff), 0.0, 1.0)
				_mark_cell_dirty(cx, cz)
				stamped += 1
	return stamped


func apply_brush(brush: Dictionary) -> Dictionary:
	## Unified extensible snow brush dispatcher for tools, weather, salt, heat, and future mechanics.
	var mode: String = String(brush.get("mode", "clear"))
	var pos: Vector3 = brush.get("pos", Vector3.ZERO) as Vector3
	var radius: float = float(brush.get("radius", 1.0))
	match mode:
		"add_snow":
			var added: int = add_snow_radius(pos, radius, float(brush.get("amount", 0.35)), bool(brush.get("as_crust", false)))
			return {"cells_affected": added}
		"melt":
			return apply_heat_or_salt(pos, radius, float(brush.get("melt_amount", 0.4)), float(brush.get("modifier_boost", 0.45)))
		"modifier":
			var stamped: int = stamp_modifier_radius(pos, radius, float(brush.get("modifier_value", 0.6)))
			return {"cells_affected": stamped}
		_:
			return clear_radius(pos, radius, float(brush.get("strength", 1.0)), bool(brush.get("can_break_crust", true)))
