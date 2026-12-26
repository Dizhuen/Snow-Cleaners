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


func clear_spawn_area(world_pos: Vector3, radius: float) -> void:
	if radius <= 0.0:
		return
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
				var idx: int = cz * width + cx
				if types[idx] == CELL_LOOSE or types[idx] == CELL_CRUST:
					types[idx] = CELL_EMPTY
					heights[idx] = 0.0
					_total_snow_cells = maxi(_total_snow_cells - 1, 0)
					_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
					_mark_chunk_dirty(cx, cz)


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


func get_world_half_extents() -> Vector2:
	return Vector2(float(width) * config.cell_size * 0.5, float(height) * config.cell_size * 0.5)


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


func work_radius_budgeted(
	world_pos: Vector3,
	radius: float,
	crust_damage: float,
	loose_budget: float,
	is_shovel: bool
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

	var center: Vector2i = world_to_cell(world_pos)
	var cell_rad: int = int(ceil(radius / maxf(config.cell_size, 0.01)))
	var radius_sq: float = radius * radius

	var min_x: int = maxi(center.x - cell_rad, 0)
	var max_x: int = mini(center.x + cell_rad, width - 1)
	var min_z: int = maxi(center.y - cell_rad, 0)
	var max_z: int = mini(center.y + cell_rad, height - 1)

	var remaining_loose_budget: float = maxf(loose_budget, 0.0)

	for cz in range(min_z, max_z + 1):
		for cx in range(min_x, max_x + 1):
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			if dx * dx + dz * dz > radius_sq:
				continue
			var idx: int = cz * width + cx
			var ctype: int = types[idx]
			if ctype == CELL_CRUST:
				if is_shovel and crust_damage > 0.0:
					summary["hit_crust"] = true
					var rc: Dictionary = damage_cell(cx, cz, crust_damage, true)
					if bool(rc["crust_broken"]):
						summary["crust_broken"] = int(summary["crust_broken"]) + 1
			elif ctype == CELL_LOOSE and remaining_loose_budget > 0.0001:
				var take: float = minf(remaining_loose_budget, heights[idx])
				var rl: Dictionary = damage_cell(cx, cz, take, is_shovel)
				var got: float = float(rl["collected"])
				if got > 0.0:
					summary["hit_loose"] = true
					summary["collected"] = float(summary["collected"]) + got
					remaining_loose_budget = maxf(remaining_loose_budget - got, 0.0)
				if bool(rl["cell_cleared"]):
					summary["cells_cleared"] = int(summary["cells_cleared"]) + 1

	return summary


func melt_radius(world_pos: Vector3, radius: float) -> Dictionary:
	var summary: Dictionary = {
		"melted_cells": 0,
		"snow_value": 0.0,
	}
	if radius <= 0.0:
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
				var idx: int = cz * width + cx
				var ctype: int = types[idx]
				if ctype == CELL_LOOSE or ctype == CELL_CRUST:
					var val: float = config.crust_to_loose_ratio if ctype == CELL_CRUST else heights[idx]
					types[idx] = CELL_EMPTY
					heights[idx] = 0.0
					_remaining_snow_cells = maxi(_remaining_snow_cells - 1, 0)
					summary["melted_cells"] = int(summary["melted_cells"]) + 1
					summary["snow_value"] = float(summary["snow_value"]) + val
					_mark_chunk_dirty(cx, cz)

	return summary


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


func find_nearest_cell_of_type(world_pos: Vector3, cell_type: int) -> Vector2i:
	var best_cell := Vector2i(-1, -1)
	var best_dist_sq: float = INF
	for cz in range(height):
		var row_off: int = cz * width
		for cx in range(width):
			if types[row_off + cx] != cell_type:
				continue
			var cpos: Vector3 = cell_to_world(cx, cz)
			var dx: float = cpos.x - world_pos.x
			var dz: float = cpos.z - world_pos.z
			var dsq: float = dx * dx + dz * dz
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


func _mark_chunk_dirty(cx: int, cz: int) -> void:
	var ch_idx: int = get_chunk_index_for_cell(cx, cz)
	if ch_idx >= 0 and ch_idx < dirty_chunks.size():
		dirty_chunks[ch_idx] = 1
