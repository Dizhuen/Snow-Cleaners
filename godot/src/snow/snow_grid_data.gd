class_name SnowGridData
extends RefCounted
## Flat-array snow grid data model (loose snow + dense crust) with per-chunk dirty flags.

const CELL_EMPTY: int = 0
const CELL_LOOSE: int = 1
const CELL_CRUST: int = 2
const CELL_BLOCKED: int = 3

var width: int = 0
var height: int = 0
var chunk_cols: int = 0
var chunk_rows: int = 0
var config: SnowConfig = null

var heights: PackedFloat32Array = PackedFloat32Array()
var types: PackedByteArray = PackedByteArray()
var dirty_chunks: PackedByteArray = PackedByteArray()

var _total_snow_cells: int = 0
var _remaining_snow_cells: int = 0
var _origin_offset: Vector2 = Vector2.ZERO


func setup(grid_width: int, grid_height: int, snow_config: SnowConfig) -> void:
	width = maxi(grid_width, 1)
	height = maxi(grid_height, 1)
	config = snow_config if snow_config != null else SnowConfig.new()

	var total_cells: int = width * height
	heights.resize(total_cells)
	types.resize(total_cells)
	heights.fill(0.0)
	types.fill(CELL_EMPTY)

	var csize: int = maxi(config.chunk_size, 1)
	chunk_cols = int(ceil(float(width) / float(csize)))
	chunk_rows = int(ceil(float(height) / float(csize)))
	dirty_chunks.resize(chunk_cols * chunk_rows)
	dirty_chunks.fill(1)

	_origin_offset = Vector2(
		-float(width) * config.cell_size * 0.5,
		-float(height) * config.cell_size * 0.5
	)
	_total_snow_cells = 0
	_remaining_snow_cells = 0


func populate_test_field(crust_ratio: float = 0.35) -> void:
	_total_snow_cells = 0
	_remaining_snow_cells = 0
	var clamped_ratio: float = clampf(crust_ratio, 0.0, 1.0)

	for cz in range(height):
		for cx in range(width):
			var idx: int = cz * width + cx
			# Deterministic banded pattern so dense crust forms readable drifts
			var wave: float = sin(float(cx) * 0.23) * cos(float(cz) * 0.19) * 0.5 + 0.5
			if wave < clamped_ratio:
				types[idx] = CELL_CRUST
				heights[idx] = 1.0
			else:
				types[idx] = CELL_LOOSE
				heights[idx] = 0.75 + 0.25 * fmod(float((cx * 7 + cz * 13) % 10), 10.0) * 0.1
			_total_snow_cells += 1
			_remaining_snow_cells += 1

	dirty_chunks.fill(1)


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


func get_chunk_index_for_cell(cx: int, cz: int) -> int:
	var csize: int = maxi(config.chunk_size, 1)
	var chx: int = cx / csize
	var chz: int = cz / csize
	return chz * chunk_cols + chx


func get_chunk_count() -> int:
	return chunk_cols * chunk_rows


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


func damage_cell(cx: int, cz: int, amount: float, is_shovel: bool) -> Dictionary:
	var result: Dictionary = {
		"collected": 0.0,
		"crust_broken": false,
		"cell_cleared": false,
	}
	var idx: int = get_cell_index(cx, cz)
	if idx == -1 or amount <= 0.0:
		return result

	var cell_type: int = types[idx]
	if cell_type == CELL_EMPTY or cell_type == CELL_BLOCKED:
		return result

	if cell_type == CELL_CRUST:
		if not is_shovel:
			return result
		var next_h: float = heights[idx] - amount
		if next_h <= 0.0:
			# Crust shatters into richer loose snow pile
			types[idx] = CELL_LOOSE
			heights[idx] = config.crust_to_loose_ratio
			result["crust_broken"] = true
		else:
			heights[idx] = next_h
		_mark_chunk_dirty(cx, cz)
		return result

	# Loose snow collection
	var prev_h: float = heights[idx]
	var remaining: float = prev_h - amount
	if remaining < config.auto_finish_threshold:
		remaining = 0.0

	var delta_collected: float = prev_h - remaining
	heights[idx] = remaining
	if remaining <= 0.0:
		types[idx] = CELL_EMPTY
		_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
		result["cell_cleared"] = true

	result["collected"] = delta_collected
	_mark_chunk_dirty(cx, cz)
	return result


func clear_radius(world_pos: Vector3, radius: float, amount: float, is_shovel: bool) -> Dictionary:
	var summary: Dictionary = {
		"collected": 0.0,
		"crust_broken": 0,
		"cells_cleared": 0,
	}
	if radius <= 0.0 or amount <= 0.0:
		return summary

	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(radius / maxf(config.cell_size, 0.01)))
	var radius_sq: float = radius * radius

	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)

	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			if dx * dx + dz * dz <= radius_sq:
				var r: Dictionary = damage_cell(cx, cz, amount, is_shovel)
				summary["collected"] = float(summary["collected"]) + float(r["collected"])
				if bool(r["crust_broken"]):
					summary["crust_broken"] = int(summary["crust_broken"]) + 1
				if bool(r["cell_cleared"]):
					summary["cells_cleared"] = int(summary["cells_cleared"]) + 1

	return summary


func _mark_chunk_dirty(cx: int, cz: int) -> void:
	var ch_idx: int = get_chunk_index_for_cell(cx, cz)
	if ch_idx >= 0 and ch_idx < dirty_chunks.size():
		dirty_chunks[ch_idx] = 1
