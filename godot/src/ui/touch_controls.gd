class_name TouchControls
extends Control
## Right-hand Android landscape action controls: camera rotation buttons, auto-work toggle, and tool switch.

signal tool_switched(tool_id: int)
signal auto_work_toggled(enabled: bool)
signal camera_rotate_requested(delta_rad: float)

const CAM_SNAP_STEP_RAD: float = PI * 0.25 # 45 degrees per tap

var _tool_btn: Button = null
var _auto_btn: Button = null
var _cam_left_btn: Button = null
var _cam_right_btn: Button = null

var _auto_enabled: bool = true
var _blower_unlocked: bool = false
var _active_tool: int = ToolController.ToolType.SHOVEL


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()


func _build_buttons() -> void:
	var vbox := VBoxContainer.new()
	vbox.name = "ActionStack"
	vbox.add_theme_constant_override("separation", 10)
	vbox.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	vbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	vbox.grow_vertical = Control.GROW_DIRECTION_BEGIN
	vbox.offset_right = -24.0
	vbox.offset_bottom = -24.0
	add_child(vbox)

	var cam_hbox := HBoxContainer.new()
	cam_hbox.name = "CameraRotateRow"
	cam_hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(cam_hbox)

	_cam_left_btn = _make_action_button("⟲", Vector2(74.0, 52.0))
	_cam_left_btn.add_theme_font_size_override("font_size", 24)
	_cam_left_btn.pressed.connect(_on_cam_left_pressed)
	cam_hbox.add_child(_cam_left_btn)

	_cam_right_btn = _make_action_button("⟳", Vector2(74.0, 52.0))
	_cam_right_btn.add_theme_font_size_override("font_size", 24)
	_cam_right_btn.pressed.connect(_on_cam_right_pressed)
	cam_hbox.add_child(_cam_right_btn)

	_auto_btn = _make_action_button("Авто: ВКЛ", Vector2(156.0, 58.0))
	_auto_btn.pressed.connect(_on_auto_pressed)
	vbox.add_child(_auto_btn)

	_tool_btn = _make_action_button("Лопата", Vector2(156.0, 58.0))
	_tool_btn.pressed.connect(_on_tool_pressed)
	vbox.add_child(_tool_btn)


func _make_action_button(label_text: String, min_sz: Vector2) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 18)
	return btn


func update_tool_state(active_tool: int, blower_unlocked: bool, auto_select: bool) -> void:
	_active_tool = active_tool
	_blower_unlocked = blower_unlocked
	if _tool_btn == null:
		return
	if not blower_unlocked:
		_tool_btn.text = "Лопата"
		_tool_btn.disabled = true
	else:
		_tool_btn.disabled = false
		var mode_tag: String = " (А)" if auto_select else ""
		if active_tool == ToolController.ToolType.BLOWER:
			_tool_btn.text = "Снегоуб." + mode_tag
		else:
			_tool_btn.text = "Лопата" + mode_tag


func _on_cam_left_pressed() -> void:
	camera_rotate_requested.emit(-CAM_SNAP_STEP_RAD)


func _on_cam_right_pressed() -> void:
	camera_rotate_requested.emit(CAM_SNAP_STEP_RAD)


func _on_auto_pressed() -> void:
	_auto_enabled = not _auto_enabled
	if _auto_btn != null:
		_auto_btn.text = "Авто: ВКЛ" if _auto_enabled else "Авто: ВЫКЛ"
	auto_work_toggled.emit(_auto_enabled)


func _on_tool_pressed() -> void:
	if not _blower_unlocked:
		return
	var next_tool: int = ToolController.ToolType.BLOWER if _active_tool == ToolController.ToolType.SHOVEL else ToolController.ToolType.SHOVEL
	tool_switched.emit(next_tool)
