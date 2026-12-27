class_name TouchJoystick
extends Control
## Floating landscape touch/mouse virtual joystick (Nordic Frosted-Glass ring + cyan accent).

signal direction_changed(dir: Vector2)

@export var max_radius: float = 72.0
@export var deadzone: float = 0.14
@export var ring_color: Color = Color(0.75, 0.92, 1.0, 0.55)
@export var knob_color: Color = Color(0.95, 0.99, 1.0, 0.92)

var tap_interceptor: Callable = Callable()

var _active: bool = false
var _touch_index: int = -1
var _base_pos: Vector2 = Vector2.ZERO
var _knob_offset: Vector2 = Vector2.ZERO
var _last_drawn_knob: Vector2 = Vector2.ZERO
var _current_dir: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		reset_joystick()


func get_direction() -> Vector2:
	return _current_dir


func get_active_touch_index() -> int:
	return _touch_index if _active else -1


func reset_joystick() -> void:
	_active = false
	_touch_index = -1
	_knob_offset = Vector2.ZERO
	_last_drawn_knob = Vector2.ZERO
	if _current_dir != Vector2.ZERO:
		_current_dir = Vector2.ZERO
		direction_changed.emit(Vector2.ZERO)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed and not _active:
			var screen_pos: Vector2 = global_position + touch.position
			if tap_interceptor.is_valid() and bool(tap_interceptor.call(screen_pos)):
				accept_event()
				return
			_start_drag(touch.index, touch.position)
			accept_event()
		elif (not touch.pressed or touch.canceled) and _active and touch.index == _touch_index:
			reset_joystick()
			accept_event()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		if _active and drag.index == _touch_index:
			_update_drag(drag.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not _active:
				var screen_pos: Vector2 = global_position + mb.position
				if tap_interceptor.is_valid() and bool(tap_interceptor.call(screen_pos)):
					accept_event()
					return
				_start_drag(-2, mb.position)
				accept_event()
			elif not mb.pressed and _active and _touch_index == -2:
				reset_joystick()
				accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _active and _touch_index == -2:
			_update_drag(mm.position)
			accept_event()


func _start_drag(index: int, local_pos: Vector2) -> void:
	_active = true
	_touch_index = index
	_base_pos = local_pos
	_knob_offset = Vector2.ZERO
	_last_drawn_knob = Vector2.ZERO
	_current_dir = Vector2.ZERO
	direction_changed.emit(Vector2.ZERO)
	queue_redraw()


func _update_drag(local_pos: Vector2) -> void:
	var delta: Vector2 = local_pos - _base_pos
	var dist: float = delta.length()
	var clamped_dist: float = minf(dist, max_radius)
	var dir_norm: Vector2 = delta / dist if dist > 0.001 else Vector2.ZERO
	_knob_offset = dir_norm * clamped_dist

	var strength: float = clamped_dist / maxf(max_radius, 1.0)
	var next_dir: Vector2 = Vector2.ZERO
	if strength >= deadzone:
		var remapped: float = clampf((strength - deadzone) / maxf(1.0 - deadzone, 0.01), 0.0, 1.0)
		next_dir = dir_norm * remapped

	if not next_dir.is_equal_approx(_current_dir):
		_current_dir = next_dir
		direction_changed.emit(_current_dir)
	if _knob_offset.distance_squared_to(_last_drawn_knob) >= 1.5:
		_last_drawn_knob = _knob_offset
		queue_redraw()


func _draw() -> void:
	if _active:
		draw_circle(_base_pos, max_radius, Color(0.06, 0.11, 0.19, 0.42))
		draw_arc(_base_pos, max_radius, 0.0, TAU, 40, ring_color, 2.5, true)
		var kp: Vector2 = _base_pos + _knob_offset
		draw_circle(kp, max_radius * 0.40, Color(0.28, 0.78, 0.98, 0.25))
		draw_circle(kp, max_radius * 0.34, knob_color)
		draw_arc(kp, max_radius * 0.34, 0.0, TAU, 24, Color(0.28, 0.78, 0.98, 0.75), 2.0, true)
	else:
		var rest := Vector2(maxf(size.x * 0.28, 96.0), maxf(size.y - 104.0, 96.0))
		draw_circle(rest, max_radius * 0.72, Color(0.06, 0.11, 0.19, 0.20))
		draw_arc(rest, max_radius * 0.72, 0.0, TAU, 36, Color(0.80, 0.92, 1.0, 0.24), 2.0, true)
		draw_circle(rest, max_radius * 0.24, Color(0.92, 0.97, 1.0, 0.30))
