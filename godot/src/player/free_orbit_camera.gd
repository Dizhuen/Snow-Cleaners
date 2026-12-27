class_name FreeOrbitCamera
extends Node
## Rewritten-from-scratch free 3D orbit camera for Android touch & Desktop:
## - 1-finger drag (outside joystick/UI): free 360-deg yaw + smooth pitch tilt
## - 2-finger pinch + drag: smooth zoom in/out + orbit
## - Desktop: Right/Middle mouse drag (yaw + pitch), mouse wheel (zoom), Q/E (yaw), R/F (zoom)

@export var min_distance: float = 11.5
@export var max_distance: float = 38.0
@export var default_distance: float = 20.0

@export var min_pitch_deg: float = 32.0
@export var max_pitch_deg: float = 74.0
@export var default_pitch_deg: float = 52.0

@export var default_fov: float = 32.0
@export var camera_far: float = 135.0

@export var touch_yaw_sensitivity: float = 0.0068
@export var touch_pitch_sensitivity: float = 0.24
@export var pinch_zoom_sensitivity: float = 0.045
@export var mouse_yaw_sensitivity: float = 0.0065
@export var mouse_pitch_sensitivity: float = 0.22
@export var wheel_zoom_step: float = 2.4

@export var follow_smooth: float = 10.0
@export var orbit_smooth: float = 12.0
@export var zoom_smooth: float = 10.0
@export var focus_height_offset: float = 0.65

var _target_node: Node3D = null
var _rig_node: Node3D = null
var _camera: Camera3D = null

var yaw: float = 0.0
var pitch_deg: float = 52.0
var distance: float = 20.0

var _target_yaw: float = 0.0
var _target_pitch_deg: float = 52.0
var _target_distance: float = 20.0
var _smoothed_focus: Vector3 = Vector3.ZERO

# Multi-touch & mouse gesture tracking
var _touches: Dictionary = {} # int touch_idx -> Vector2 pos
var _touch_start_pos: Dictionary = {} # int touch_idx -> Vector2 start_pos
var _touch_moved: Dictionary = {} # int touch_idx -> bool
var _prev_pinch_dist: float = 0.0
var _mouse_orbiting: bool = false

# Cinematic opening swoop-in & dynamic gameplay juice
var _intro_active: bool = false
var _intro_t: float = 0.0
var _intro_dur: float = 1.65
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0
var _combo_zoom_offset: float = 0.0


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
		_smoothed_focus = _target_node.global_position + Vector3(0.0, focus_height_offset, 0.0)
		_apply_camera_transform()


func play_intro_swoop(duration_sec: float = 1.65) -> void:
	_intro_active = true
	_intro_t = 0.0
	_intro_dur = maxf(duration_sec, 0.25)
	yaw = _target_yaw + 0.36
	pitch_deg = clampf(_target_pitch_deg - 15.0, min_pitch_deg, max_pitch_deg)
	distance = clampf(_target_distance + 10.5, min_distance, max_distance)
	_apply_camera_transform()


func cancel_intro_swoop() -> void:
	_intro_active = false


func add_shake(trauma: float) -> void:
	_shake_trauma = clampf(_shake_trauma + trauma, 0.0, 1.0)


func set_combo_zoom(zoom_offset: float) -> void:
	_combo_zoom_offset = clampf(zoom_offset, -2.5, 2.5)


func add_orbit(delta_yaw_rad: float, delta_pitch_deg: float = 0.0) -> void:
	_intro_active = false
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
			add_orbit(-drag.relative.x * touch_yaw_sensitivity * 0.5, drag.relative.y * touch_pitch_sensitivity * 0.5)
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
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and tap_callback.is_valid():
			tap_callback.call(mb.position)

	elif event is InputEventMouseMotion and _mouse_orbiting:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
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
		add_orbit(yaw_key * 2.0 * delta, 0.0)

	var zoom_key: float = 0.0
	if Input.is_physical_key_pressed(KEY_R):
		zoom_key -= 1.0
	if Input.is_physical_key_pressed(KEY_F):
		zoom_key += 1.0
	if absf(zoom_key) > 0.01:
		add_zoom(zoom_key * 14.0 * delta)

	_shake_time += delta
	_shake_trauma = maxf(_shake_trauma - 2.4 * delta, 0.0)

	var eff_orbit_smooth: float = 2.6 if _intro_active else orbit_smooth
	var eff_zoom_smooth: float = 2.4 if _intro_active else zoom_smooth
	if _intro_active:
		_intro_t += delta
		if _intro_t >= _intro_dur:
			_intro_active = false

	var orbit_t: float = 1.0 - exp(-eff_orbit_smooth * delta)
	var zoom_t: float = 1.0 - exp(-eff_zoom_smooth * delta)
	var follow_t: float = 1.0 - exp(-follow_smooth * delta)

	yaw = lerp_angle(yaw, _target_yaw, orbit_t)
	pitch_deg = lerpf(pitch_deg, _target_pitch_deg, orbit_t)
	distance = lerpf(distance, clampf(_target_distance + _combo_zoom_offset, min_distance, max_distance), zoom_t)

	var desired_focus: Vector3 = _target_node.global_position + Vector3(0.0, focus_height_offset, 0.0)
	_smoothed_focus = _smoothed_focus.lerp(desired_focus, follow_t)
	_apply_camera_transform()


func _apply_camera_transform() -> void:
	if _rig_node == null or _camera == null:
		return
	var pitch_rad: float = deg_to_rad(pitch_deg)
	var horiz: float = cos(pitch_rad) * distance
	var vert: float = sin(pitch_rad) * distance
	var offset := Vector3(sin(yaw) * horiz, vert, cos(yaw) * horiz)
	var desired_pos: Vector3 = _smoothed_focus + offset
	# Spring-arm collision pullback: prevent camera from clipping inside roofs, walls, or trees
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
				var safe_dist: float = maxf(_smoothed_focus.distance_to(hit_pos) - 0.60, 4.5)
				desired_pos = _smoothed_focus + to_cam * safe_dist
	var shake_mag: float = _shake_trauma * _shake_trauma * 0.28
	var shake_off := Vector3(
		sin(_shake_time * 43.0) * shake_mag,
		cos(_shake_time * 37.0) * shake_mag * 0.7,
		sin(_shake_time * 51.0 + 1.3) * shake_mag
	)
	_rig_node.global_position = desired_pos + shake_off
	_camera.look_at(_smoothed_focus + shake_off * 0.35, Vector3.UP)


func _compute_pinch_distance() -> float:
	if _touches.size() < 2:
		return 0.0
	var vals: Array = _touches.values()
	return (vals[0] as Vector2).distance_to(vals[1] as Vector2)
