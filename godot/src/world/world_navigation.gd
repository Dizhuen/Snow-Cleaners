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
