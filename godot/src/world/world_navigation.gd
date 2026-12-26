class_name WorldNavigation
extends RefCounted
## Open-world 192x192 m AStarGrid2D navigation mesh (1.0 m cell step) for helper bots & vehicles.
## Supports obstacle footprints, locked-district blocking, and black-ice traversal weights.

const CELL_SIZE_M: float = 1.0
const GRID_W: int = 192
const GRID_H: int = 192
const BLACK_ICE_WEIGHT: float = 3.5

var astar: AStarGrid2D = null


func _init() -> void:
	rebuild()


func rebuild() -> void:
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, GRID_W, GRID_H)
	astar.cell_size = Vector2(CELL_SIZE_M, CELL_SIZE_M)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.update()


static func world_to_nav_cell(world_pos: Vector3) -> Vector2i:
	var gx: int = clampi(int(floor((world_pos.x - WorldDistricts.WORLD_MIN_X) / CELL_SIZE_M)), 0, GRID_W - 1)
	var gz: int = clampi(int(floor((world_pos.z - WorldDistricts.WORLD_MIN_Z) / CELL_SIZE_M)), 0, GRID_H - 1)
	return Vector2i(gx, gz)


static func nav_cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(
		WorldDistricts.WORLD_MIN_X + (float(cell.x) + 0.5) * CELL_SIZE_M,
		0.0,
		WorldDistricts.WORLD_MIN_Z + (float(cell.y) + 0.5) * CELL_SIZE_M
	)


func mark_rect_solid(world_rect: Rect2, solid: bool = true) -> void:
	var c0: Vector2i = world_to_nav_cell(Vector3(world_rect.position.x, 0.0, world_rect.position.y))
	var c1: Vector2i = world_to_nav_cell(Vector3(world_rect.end.x - 0.01, 0.0, world_rect.end.y - 0.01))
	for z in range(c0.y, c1.y + 1):
		for x in range(c0.x, c1.x + 1):
			astar.set_point_solid(Vector2i(x, z), solid)


func mark_rect_weight(world_rect: Rect2, weight_scale: float) -> void:
	var c0: Vector2i = world_to_nav_cell(Vector3(world_rect.position.x, 0.0, world_rect.position.y))
	var c1: Vector2i = world_to_nav_cell(Vector3(world_rect.end.x - 0.01, 0.0, world_rect.end.y - 0.01))
	var w: float = maxf(weight_scale, 1.0)
	for z in range(c0.y, c1.y + 1):
		for x in range(c0.x, c1.x + 1):
			astar.set_point_weight_scale(Vector2i(x, z), w)


func sync_locked_districts(progression: DistrictProgression) -> void:
	if progression == null:
		return
	for d in WorldDistricts.get_all_districts():
		var did: StringName = d["id"] as StringName
		var rect: Rect2 = d["bounds"] as Rect2
		var is_locked: bool = not progression.is_district_unlocked(did)
		mark_rect_solid(rect, is_locked)


func sync_black_ice_weights(hazards: DistrictHazards) -> void:
	if hazards == null:
		return
	for zone in hazards.black_ice_zones:
		var rect: Rect2 = zone["bounds"] as Rect2
		var is_salted: bool = bool(zone["salted"])
		mark_rect_weight(rect, 1.0 if is_salted else BLACK_ICE_WEIGHT)


func is_world_pos_solid(world_pos: Vector3) -> bool:
	return astar.is_point_solid(world_to_nav_cell(world_pos))


func find_path(from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array:
	var start_cell: Vector2i = world_to_nav_cell(from_pos)
	var end_cell: Vector2i = world_to_nav_cell(to_pos)
	if astar.is_point_solid(start_cell) or astar.is_point_solid(end_cell):
		return PackedVector3Array()
	var id_path: Array[Vector2i] = astar.get_id_path(start_cell, end_cell)
	var out := PackedVector3Array()
	out.resize(id_path.size())
	for i in range(id_path.size()):
		out[i] = nav_cell_to_world(id_path[i])
	return out


## Convenience sync combining district locks and black-ice traversal weights.
func rebuild_from_progression(progression: DistrictProgression, hazards: DistrictHazards) -> void:
	if progression != null:
		sync_locked_districts(progression)
	if hazards != null:
		sync_black_ice_weights(hazards)


## Finds the nearest non-solid cell within max_r cells of `cell`.
func find_nearest_walkable_cell(cell: Vector2i, max_r: int = 6) -> Vector2i:
	if not astar.is_in_boundsv(cell):
		cell = Vector2i(clampi(cell.x, 0, GRID_W - 1), clampi(cell.y, 0, GRID_H - 1))
	if not astar.is_point_solid(cell):
		return cell
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var c := Vector2i(cell.x + dx, cell.y + dy)
				if astar.is_in_boundsv(c) and not astar.is_point_solid(c):
					return c
	return cell


## Computes an A* path with nearest-walkable fallback and simple waypoint thinning.
func find_path_smoothed(from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array:
	var c0: Vector2i = find_nearest_walkable_cell(world_to_nav_cell(from_pos), 6)
	var c1: Vector2i = find_nearest_walkable_cell(world_to_nav_cell(to_pos), 6)
	var raw: PackedVector2Array = astar.get_point_path(c0, c1)
	var out := PackedVector3Array()
	if raw.is_empty():
		return out
	var last_dir := Vector2.ZERO
	for i in range(raw.size()):
		var pt := Vector2(raw[i].x, raw[i].y)
		if i == 0 or i == raw.size() - 1:
			out.append(nav_cell_to_world(Vector2i(int(round(pt.x)), int(round(pt.y)))))
		else:
			var prev := Vector2(raw[i - 1].x, raw[i - 1].y)
			var d: Vector2 = (pt - prev).normalized()
			if d.dot(last_dir) < 0.98:
				out.append(nav_cell_to_world(Vector2i(int(round(pt.x)), int(round(pt.y)))))
				last_dir = d
	return out
