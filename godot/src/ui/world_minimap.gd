class_name WorldMinimap
extends Control
## Lightweight 2D tactical minimap & objective compass for the 224x224 m open world.
## Uses pure CanvasItem._draw() at 10 Hz with MOUSE_FILTER_IGNORE so it never blocks camera gestures.

const MAP_SIZE: float = 148.0
const WORLD_MIN_X: float = -112.0
const WORLD_MAX_X: float = 112.0
const WORLD_MIN_Z: float = -126.0
const WORLD_MAX_Z: float = 98.0

var _player_pos: Vector3 = Vector3.ZERO
var _player_facing: Vector3 = Vector3(0.0, 0.0, -1.0)
var _camera_yaw: float = 0.0
var _stations: Array[UnloadStation] = []
var _helpers: Array[HelperWorker] = []
var _coins: int = 0
var _backpack_ratio: float = 0.0
var _completed_districts_count: int = 0
var _pulse_time: float = 0.0
var _redraw_accum: float = 0.0

var _compass_label: Label = null
var _compass_target_pos: Vector3 = Vector3.ZERO
var _has_compass_target: bool = false
var _compass_color: Color = Color(1.0, 0.78, 0.25, 1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END
	offset_right = -18.0
	offset_top = 82.0
	offset_left = -18.0 - MAP_SIZE
	offset_bottom = 82.0 + MAP_SIZE + 28.0
	custom_minimum_size = Vector2(MAP_SIZE, MAP_SIZE + 28.0)

	_compass_label = Label.new()
	_compass_label.name = "CompassLabel"
	_compass_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_label.position = Vector2(0.0, MAP_SIZE + 4.0)
	_compass_label.size = Vector2(MAP_SIZE, 24.0)
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.add_theme_font_size_override("font_size", 13)
	_compass_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 0.95))
	add_child(_compass_label)


func update_state(
	player_pos: Vector3,
	player_facing: Vector3,
	camera_yaw: float,
	stations: Array[UnloadStation],
	helpers: Array[HelperWorker],
	coins: int,
	backpack_ratio: float,
	completed_districts_count: int,
	delta: float
) -> void:
	_player_pos = player_pos
	_player_facing = player_facing
	_camera_yaw = camera_yaw
	_stations = stations
	_helpers = helpers
	_coins = coins
	_backpack_ratio = backpack_ratio
	_completed_districts_count = completed_districts_count
	_pulse_time += delta
	_redraw_accum += delta
	if _redraw_accum >= 0.10:
		_redraw_accum = 0.0
		_update_compass_objective()
		queue_redraw()


func _update_compass_objective() -> void:
	_has_compass_target = false
	var best_st: UnloadStation = null
	var best_dist: float = INF

	if _backpack_ratio >= 0.85:
		# Direct player to nearest unlocked stove to unload snow!
		for st in _stations:
			if is_instance_valid(st) and st.is_unlocked:
				var d: float = st.get_distance_xz(_player_pos)
				if d < best_dist:
					best_dist = d
					best_st = st
		if best_st != null:
			_has_compass_target = true
			_compass_target_pos = best_st.global_position
			_compass_color = Color(1.0, 0.52, 0.18, 1.0)
			if _compass_label != null:
				_compass_label.text = "К печке: %d м" % int(round(best_dist))
			return

	# Otherwise highlight nearest affordable locked stove
	for st in _stations:
		if is_instance_valid(st) and not st.is_unlocked and _coins >= st.unlock_cost:
			var d: float = st.get_distance_xz(_player_pos)
			if d < best_dist:
				best_dist = d
				best_st = st
	if best_st != null:
		_has_compass_target = true
		_compass_target_pos = best_st.global_position
		_compass_color = Color(1.0, 0.86, 0.25, 1.0)
		if _compass_label != null:
			_compass_label.text = "Новая печка: %d м" % int(round(best_dist))
		return

	if _compass_label != null:
		_compass_label.text = "Районы: %d/%d" % [_completed_districts_count, WorldTerrain.DISTRICT_COUNT]


func _world_to_map(wx: float, wz: float) -> Vector2:
	var nx: float = clampf((wx - WORLD_MIN_X) / (WORLD_MAX_X - WORLD_MIN_X), 0.0, 1.0)
	var nz: float = clampf((wz - WORLD_MIN_Z) / (WORLD_MAX_Z - WORLD_MIN_Z), 0.0, 1.0)
	return Vector2(nx * MAP_SIZE, nz * MAP_SIZE)


func _draw() -> void:
	var map_rect := Rect2(Vector2.ZERO, Vector2(MAP_SIZE, MAP_SIZE))
	# Frosted dark-blue minimap backing & crisp border
	draw_rect(map_rect, Color(0.08, 0.13, 0.21, 0.78), true)
	draw_rect(map_rect, Color(0.75, 0.88, 1.0, 0.55), false, 2.0)

	# Subtle main road guides
	var p_n: Vector2 = _world_to_map(10.5, -68.0)
	var p_s: Vector2 = _world_to_map(10.5, 72.0)
	draw_line(p_n, p_s, Color(0.65, 0.76, 0.88, 0.25), 2.0)
	var p_w: Vector2 = _world_to_map(-76.0, 14.0)
	var p_e: Vector2 = _world_to_map(68.0, 14.0)
	draw_line(p_w, p_e, Color(0.65, 0.76, 0.88, 0.25), 2.0)

	# D2 Frozen Pond landmark
	var pond_p: Vector2 = _world_to_map(-38.0, -6.0)
	draw_circle(pond_p, 8.5, Color(0.48, 0.82, 0.96, 0.45))

	# Stations (unlocked = warm orange, locked = cyan, affordable locked = pulsing gold)
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 5.0)
	for st in _stations:
		if not is_instance_valid(st):
			continue
		var sp: Vector2 = _world_to_map(st.global_position.x, st.global_position.z)
		if st.is_unlocked:
			draw_circle(sp, 4.2, Color(1.0, 0.56, 0.18, 0.95))
			draw_arc(sp, 4.2, 0.0, TAU, 12, Color(1.0, 0.92, 0.72, 0.9), 1.2)
		elif _coins >= st.unlock_cost:
			var r: float = 4.2 + pulse * 2.2
			draw_circle(sp, r, Color(1.0, 0.86, 0.22, 0.95))
		else:
			var pts := PackedVector2Array([
				sp + Vector2(0.0, -3.6),
				sp + Vector2(3.6, 0.0),
				sp + Vector2(0.0, 3.6),
				sp + Vector2(-3.6, 0.0),
			])
			draw_colored_polygon(pts, Color(0.55, 0.86, 1.0, 0.82))

	# Helper workers (mint dots)
	for h in _helpers:
		if not is_instance_valid(h):
			continue
		var hp: Vector2 = _world_to_map(h.global_position.x, h.global_position.z)
		draw_circle(hp, 2.8, Color(0.35, 0.95, 0.65, 0.95))

	# Compass line to active objective (nearest stove or affordable station)
	var pp: Vector2 = _world_to_map(_player_pos.x, _player_pos.z)
	if _has_compass_target:
		var tp: Vector2 = _world_to_map(_compass_target_pos.x, _compass_target_pos.z)
		draw_line(pp, tp, Color(_compass_color.r, _compass_color.g, _compass_color.b, 0.55), 1.6)

	# Camera view direction wedge
	var cam_fwd := Vector2(-sin(_camera_yaw), -cos(_camera_yaw)).normalized()
	var cone_l: Vector2 = pp + cam_fwd.rotated(-0.42) * 16.0
	var cone_r: Vector2 = pp + cam_fwd.rotated(0.42) * 16.0
	draw_colored_polygon(PackedVector2Array([pp, cone_l, cone_r]), Color(1.0, 1.0, 1.0, 0.16))

	# Player directional triangle
	var fwd2 := Vector2(_player_facing.x, _player_facing.z)
	if fwd2.length_squared() < 0.001:
		fwd2 = Vector2(0.0, -1.0)
	else:
		fwd2 = fwd2.normalized()
	var right2 := Vector2(-fwd2.y, fwd2.x)
	var tri := PackedVector2Array([
		pp + fwd2 * 6.5,
		pp - fwd2 * 4.5 + right2 * 4.2,
		pp - fwd2 * 4.5 - right2 * 4.2,
	])
	draw_colored_polygon(tri, Color(1.0, 1.0, 1.0, 1.0))

	# Backing pill for compass label
	var lbl_rect := Rect2(Vector2(0.0, MAP_SIZE + 3.0), Vector2(MAP_SIZE, 24.0))
	draw_rect(lbl_rect, Color(0.08, 0.13, 0.21, 0.78), true)
	draw_rect(lbl_rect, Color(_compass_color.r, _compass_color.g, _compass_color.b, 0.60), false, 1.5)
