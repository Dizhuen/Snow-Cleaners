class_name WorldMinimap
extends Control
## Interactive 192x192 m Open-World Minimap (M2) with district unlock coloring,
## frozen pond & black-ice indicators, roof-avalanche warning pings, player marker,
## and tappable furnace fast-travel icons.

signal fast_travel_requested(furnace_id: StringName)

const FURNACE_HIT_RADIUS_PX: float = 14.0
const COLOR_BG: Color = Color(0.08, 0.11, 0.16, 0.88)
const COLOR_BORDER: Color = Color(0.55, 0.72, 0.88, 0.85)
const COLOR_DISTRICT_LOCKED: Color = Color(0.18, 0.22, 0.28, 0.85)
const COLOR_DISTRICT_UNLOCKED: Color = Color(0.32, 0.48, 0.64, 0.90)
const COLOR_DISTRICT_COMPLETED: Color = Color(0.84, 0.72, 0.34, 0.92)
const COLOR_BLACK_ICE: Color = Color(0.16, 0.56, 0.78, 0.85)
const COLOR_FURNACE_LOCKED: Color = Color(0.45, 0.45, 0.50, 0.85)
const COLOR_FURNACE_UNLOCKED: Color = Color(1.0, 0.58, 0.18, 1.0)
const COLOR_WARNING: Color = Color(1.0, 0.26, 0.20, 0.92)
const COLOR_PLAYER: Color = Color(0.22, 0.96, 0.54, 1.0)

var progression: DistrictProgression = null
var fast_travel: FurnaceFastTravel = null
var hazards: DistrictHazards = null
var player_world_pos: Vector3 = Vector3.ZERO
var player_facing: Vector3 = Vector3(0.0, 0.0, -1.0)


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(180.0, 180.0)
	mouse_filter = Control.MOUSE_FILTER_STOP


func configure(
	prog: DistrictProgression,
	ft: FurnaceFastTravel,
	hz: DistrictHazards = null
) -> void:
	progression = prog
	fast_travel = ft
	hazards = hz
	queue_redraw()


func update_player_marker(world_pos: Vector3, facing_dir: Vector3 = Vector3(0.0, 0.0, -1.0)) -> void:
	player_world_pos = world_pos
	player_facing = facing_dir
	queue_redraw()


func world_to_minimap(world_pos: Vector3) -> Vector2:
	var s: Vector2 = size if size.x > 1.0 and size.y > 1.0 else custom_minimum_size
	var nx: float = (world_pos.x - WorldDistricts.WORLD_MIN_X) / WorldDistricts.WORLD_WIDTH_M
	var nz: float = (world_pos.z - WorldDistricts.WORLD_MIN_Z) / WorldDistricts.WORLD_DEPTH_M
	return Vector2(clampf(nx, 0.0, 1.0) * s.x, clampf(nz, 0.0, 1.0) * s.y)


func minimap_to_world(local_pos: Vector2) -> Vector3:
	var s: Vector2 = size if size.x > 1.0 and size.y > 1.0 else custom_minimum_size
	var nx: float = clampf(local_pos.x / maxf(s.x, 1.0), 0.0, 1.0)
	var nz: float = clampf(local_pos.y / maxf(s.y, 1.0), 0.0, 1.0)
	return Vector3(
		WorldDistricts.WORLD_MIN_X + nx * WorldDistricts.WORLD_WIDTH_M,
		0.0,
		WorldDistricts.WORLD_MIN_Z + nz * WorldDistricts.WORLD_DEPTH_M
	)


func find_furnace_at_point(local_pos: Vector2) -> StringName:
	if fast_travel == null:
		return &""
	var best_id: StringName = &""
	var best_dist_sq: float = FURNACE_HIT_RADIUS_PX * FURNACE_HIT_RADIUS_PX
	for f in fast_travel.get_unlocked_furnaces():
		var fpos: Vector2 = world_to_minimap(f["world_pos"] as Vector3)
		var d_sq: float = fpos.distance_squared_to(local_pos)
		if d_sq <= best_dist_sq:
			best_dist_sq = d_sq
			best_id = f["id"] as StringName
	return best_id


func handle_tap(local_pos: Vector2) -> StringName:
	var fid: StringName = find_furnace_at_point(local_pos)
	if fid != &"":
		fast_travel_requested.emit(fid)
	return fid


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if handle_tap(mb.position) != &"":
				accept_event()
	elif event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed:
			if handle_tap(touch.position) != &"":
				accept_event()


func _draw() -> void:
	var s: Vector2 = size if size.x > 1.0 and size.y > 1.0 else custom_minimum_size
	draw_rect(Rect2(Vector2.ZERO, s), COLOR_BG, true)

	# 1. Draw all 10 districts color-coded by progression state
	for d in WorldDistricts.get_all_districts():
		var did: StringName = d["id"] as StringName
		var rect: Rect2 = d["bounds"] as Rect2
		var p0: Vector2 = world_to_minimap(Vector3(rect.position.x, 0.0, rect.position.y))
		var p1: Vector2 = world_to_minimap(Vector3(rect.end.x, 0.0, rect.end.y))
		var col: Color = COLOR_DISTRICT_LOCKED
		if progression != null:
			if bool(progression.completed_districts.get(did, false)):
				col = COLOR_DISTRICT_COMPLETED
			elif progression.is_district_unlocked(did):
				col = COLOR_DISTRICT_UNLOCKED
		elif did == &"D0":
			col = COLOR_DISTRICT_UNLOCKED
		var draw_r := Rect2(p0, p1 - p0)
		draw_rect(draw_r, col, true)
		draw_rect(draw_r, Color(0.06, 0.09, 0.14, 0.75), false, 1.0)

	# 2. Draw unsalted black ice zones
	if hazards != null:
		for zone in hazards.black_ice_zones:
			if bool(zone["salted"]):
				continue
			var r: Rect2 = zone["bounds"] as Rect2
			var p0: Vector2 = world_to_minimap(Vector3(r.position.x, 0.0, r.position.y))
			var p1: Vector2 = world_to_minimap(Vector3(r.end.x, 0.0, r.end.y))
			draw_rect(Rect2(p0, p1 - p0), COLOR_BLACK_ICE, true)

		# 3. Draw active roof-avalanche warning pings
		for warn in hazards.get_active_warnings():
			var wp: Vector2 = world_to_minimap(warn["center"] as Vector3)
			draw_circle(wp, 5.5, COLOR_WARNING)

	# 4. Draw furnaces (orange = unlocked fast-travel, gray = locked)
	for f in FurnaceFastTravel.get_all_furnaces():
		var fid: StringName = f["id"] as StringName
		var fp: Vector2 = world_to_minimap(f["world_pos"] as Vector3)
		var is_open: bool = fast_travel != null and fast_travel.is_furnace_unlocked(fid)
		draw_circle(fp, 4.2 if is_open else 2.8, COLOR_FURNACE_UNLOCKED if is_open else COLOR_FURNACE_LOCKED)

	# 5. Draw player marker
	var pp: Vector2 = world_to_minimap(player_world_pos)
	draw_circle(pp, 4.5, COLOR_PLAYER)

	# Outer border
	draw_rect(Rect2(Vector2.ZERO, s), COLOR_BORDER, false, 2.0)
