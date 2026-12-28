class_name FreeOrbitCamera
extends Node
## Genshin-style free 3rd-person orbit camera for Android touch & Desktop:
## - Close-to-wide third-person framing behind character (2.4m .. 14.0m, default 5.5m, FOV 52 deg)
## - Full 360-deg horizontal yaw + free vertical pitch (-22 deg sky/horizon .. +78 deg top-down)
## - 1-finger drag (outside joystick/UI): orbit yaw + pitch
## - 2-finger pinch + drag: smooth zoom in/out + orbit
## - Desktop: Left/Right/Middle mouse drag (orbit), mouse wheel (zoom), Q/E (yaw), R/F (zoom)

@export var min_distance: float = 2.4
@export var max_distance: float = 14.0
@export var default_distance: float = 5.5

@export var min_pitch_deg: float = -22.0
@export var max_pitch_deg: float = 78.0
@export var default_pitch_deg: float = 16.0

@export var default_fov: float = 52.0
@export var camera_far: float = 320.0
@export var min_camera_height: float = 0.35

@export var touch_yaw_sensitivity: float = 0.0062
@export var touch_pitch_sensitivity: float = 0.22
@export var pinch_zoom_sensitivity: float = 0.022
@export var mouse_yaw_sensitivity: float = 0.0055
@export var mouse_pitch_sensitivity: float = 0.20
@export var wheel_zoom_step: float = 0.9

@export var follow_smooth: float = 12.0
@export var orbit_smooth: float = 14.0
@export var zoom_smooth: float = 12.0
@export var focus_height_close: float = 1.22
@export var focus_height_far: float = 0.95

var _target_node: Node3D = null
var _rig_node: Node3D = null
var _camera: Camera3D = null

var yaw: float = 0.0
var pitch_deg: float = 16.0
var distance: float = 5.5

var _target_yaw: float = 0.0
var _target_pitch_deg: float = 16.0
var _target_distance: float = 5.5
var _smoothed_focus: Vector3 = Vector3.ZERO

# Multi-touch & mouse gesture tracking
var _touches: Dictionary = {} # int touch_idx -> Vector2 pos
var _touch_start_pos: Dictionary = {} # int touch_idx -> Vector2 start_pos
var _touch_moved: Dictionary = {} # int touch_idx -> bool
var _prev_pinch_dist: float = 0.0

var _mouse_orbiting: bool = false
var _mouse_left_down: bool = false
var _mouse_left_start: Vector2 = Vector2.ZERO
var _mouse_left_moved: bool = false


func setup(target_node: Node3D, rig_node: Node3D, camera_node: Camera3D) -> void:
	_target_node = target_node
	_rig_node = rig_node
	_camera = camera_node

	yaw = 0.0
	_target_yaw = 0.0
	pitch_deg = default_pitch_deg
	_target_pitch_deg = default_pitch_deg
	distance = default_distance
	_target_distance = default_distance

	if _rig_node != null:
		_rig_node.top_level = true
	if _camera != null:
		_camera.fov = default_fov
		_camera.far = camera_far
	if _target_node != null:
		_smoothed_focus = _compute_desired_focus()
		_apply_camera_transform()


func add_orbit(delta_yaw_rad: float, delta_pitch_deg: float = 0.0) -> void:
	_target_yaw = wrapf(_target_yaw + delta_yaw_rad, -PI, PI)
	_target_pitch_deg = clampf(_target_pitch_deg + delta_pitch_deg, min_pitch_deg, max_pitch_deg)


func add_zoom(delta_distance: float) -> void:
	_target_distance = clampf(_target_distance + delta_distance, min_distance, max_distance)


func get_yaw() -> float:
	return yaw


func get_pitch_deg() -> float:
	return pitch_deg


func get_distance() -> float:
	return distance


func get_camera() -> Camera3D:
	return _camera


func get_move_vector_xz(input_dir: Vector2) -> Vector3:
	## Maps 2D screen/joystick input into world XZ aligned with current camera yaw.
	## At yaw=0 (camera on +Z looking toward -Z): input.x -> +X, input.y -> +Z.
	var cos_y: float = cos(yaw)
	var sin_y: float = sin(yaw)
	return Vector3(
		input_dir.x * cos_y + input_dir.y * sin_y,
		0.0,
		-input_dir.x * sin_y + input_dir.y * cos_y
	)


func handle_input(
	event: InputEvent,
	tap_callback: Callable = Callable(),
	blocked_touch_idx: int = -1,
	blocked_rect: Rect2 = Rect2()
) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.index == blocked_touch_idx:
			_touches.erase(touch.index)
			_touch_start_pos.erase(touch.index)
			_touch_moved.erase(touch.index)
			return
		if touch.pressed:
			# Never capture touches starting inside the left-hand joystick zone
			if blocked_rect.size.x > 0.0 and blocked_rect.has_point(touch.position):
				return
			_touches[touch.index] = touch.position
			_touch_start_pos[touch.index] = touch.position
			_touch_moved[touch.index] = false
			if _touches.size() == 2:
				_prev_pinch_dist = _compute_pinch_distance()
		else:
			if not _touches.has(touch.index):
				return
			var was_moved: bool = bool(_touch_moved.get(touch.index, false))
			_touches.erase(touch.index)
			_touch_start_pos.erase(touch.index)
			_touch_moved.erase(touch.index)
			_prev_pinch_dist = _compute_pinch_distance() if _touches.size() == 2 else 0.0
			# Trigger world tap (e.g. unlock station) only on a clean tap, not after dragging
			if not was_moved and _touches.is_empty() and tap_callback.is_valid():
				tap_callback.call(touch.position)

	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		if drag.index == blocked_touch_idx:
			_touches.erase(drag.index)
			return
		if not _touches.has(drag.index):
			return
		_touches[drag.index] = drag.position
		var start_p: Vector2 = _touch_start_pos.get(drag.index, drag.position) as Vector2
		if start_p.distance_squared_to(drag.position) > 64.0:
			_touch_moved[drag.index] = true

		if _touches.size() >= 2:
			var cur_pinch: float = _compute_pinch_distance()
			if _prev_pinch_dist > 1.0 and cur_pinch > 1.0:
				var pinch_delta: float = cur_pinch - _prev_pinch_dist
				add_zoom(-pinch_delta * pinch_zoom_sensitivity)
			_prev_pinch_dist = cur_pinch
			add_orbit(-drag.relative.x * touch_yaw_sensitivity * 0.45, drag.relative.y * touch_pitch_sensitivity * 0.45)
		else:
			add_orbit(-drag.relative.x * touch_yaw_sensitivity, drag.relative.y * touch_pitch_sensitivity)

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_mouse_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			add_zoom(-wheel_zoom_step)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			add_zoom(wheel_zoom_step)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_left_down = true
				_mouse_left_start = mb.position
				_mouse_left_moved = false
			else:
				var was_drag: bool = _mouse_left_moved
				_mouse_left_down = false
				_mouse_left_moved = false
				if not was_drag and tap_callback.is_valid():
					tap_callback.call(mb.position)

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _mouse_orbiting:
			add_orbit(-mm.relative.x * mouse_yaw_sensitivity, mm.relative.y * mouse_pitch_sensitivity)
		elif _mouse_left_down:
			if _mouse_left_start.distance_squared_to(mm.position) > 36.0:
				_mouse_left_moved = true
			if _mouse_left_moved:
				add_orbit(-mm.relative.x * mouse_yaw_sensitivity, mm.relative.y * mouse_pitch_sensitivity)


func step_camera(delta: float) -> void:
	if _target_node == null or _rig_node == null or _camera == null:
		return

	# Desktop keyboard orbit & zoom helpers (Q/E rotate, R/F zoom)
	var yaw_key: float = 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		yaw_key -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		yaw_key += 1.0
	if absf(yaw_key) > 0.01:
		add_orbit(yaw_key * 2.2 * delta, 0.0)

	var zoom_key: float = 0.0
	if Input.is_physical_key_pressed(KEY_R):
		zoom_key -= 1.0
	if Input.is_physical_key_pressed(KEY_F):
		zoom_key += 1.0
	if absf(zoom_key) > 0.01:
		add_zoom(zoom_key * 8.0 * delta)

	var orbit_t: float = 1.0 - exp(-orbit_smooth * delta)
	var zoom_t: float = 1.0 - exp(-zoom_smooth * delta)
	var follow_t: float = 1.0 - exp(-follow_smooth * delta)

	yaw = lerp_angle(yaw, _target_yaw, orbit_t)
	pitch_deg = lerpf(pitch_deg, _target_pitch_deg, orbit_t)
	distance = lerpf(distance, _target_distance, zoom_t)

	var desired_focus: Vector3 = _compute_desired_focus()
	_smoothed_focus = _smoothed_focus.lerp(desired_focus, follow_t)
	_apply_camera_transform()


func _compute_desired_focus() -> Vector3:
	if _target_node == null:
		return Vector3.ZERO
	var span: float = maxf(max_distance - min_distance, 0.01)
	var zoom_ratio: float = clampf((distance - min_distance) / span, 0.0, 1.0)
	var focus_y: float = lerpf(focus_height_close, focus_height_far, zoom_ratio)
	return _target_node.global_position + Vector3(0.0, focus_y, 0.0)


func _apply_camera_transform() -> void:
	if _rig_node == null or _camera == null:
		return
	var pitch_rad: float = deg_to_rad(pitch_deg)
	var horiz: float = cos(pitch_rad) * distance
	var vert: float = sin(pitch_rad) * distance
	var offset := Vector3(sin(yaw) * horiz, vert, cos(yaw) * horiz)
	var desired_pos: Vector3 = _smoothed_focus + offset

	# Genshin-style ground floor slide: when tilting upward toward the sky, keep camera smoothly above ground
	var floor_y: float = (_target_node.global_position.y if _target_node != null else 0.0) + min_camera_height
	if desired_pos.y < floor_y:
		desired_pos.y = floor_y

	# Spring-arm collision pullback against obstacles (excludes player & stays clear of flat ground)
	if _target_node != null and _target_node.get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = _target_node.get_world_3d().direct_space_state
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(_smoothed_focus, desired_pos, 1)
			if _target_node is CollisionObject3D:
				query.exclude = [(_target_node as CollisionObject3D).get_rid()]
			var hit: Dictionary = space.intersect_ray(query)
			if not hit.is_empty():
				var hit_pos: Vector3 = hit.get("position", desired_pos) as Vector3
				var to_cam: Vector3 = (desired_pos - _smoothed_focus).normalized()
				var safe_dist: float = maxf(_smoothed_focus.distance_to(hit_pos) - 0.35, 1.2)
				desired_pos = _smoothed_focus + to_cam * safe_dist
				if desired_pos.y < floor_y:
					desired_pos.y = floor_y

	_rig_node.global_position = desired_pos
	_camera.look_at(_smoothed_focus, Vector3.UP)


func _compute_pinch_distance() -> float:
	if _touches.size() < 2:
		return 0.0
	var vals: Array = _touches.values()
	return (vals[0] as Vector2).distance_to(vals[1] as Vector2)
