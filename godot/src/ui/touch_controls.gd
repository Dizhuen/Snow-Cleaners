class_name TouchControls
extends Control
## Redesigned right-hand Android landscape action controls (Nordic Frosted-Glass pills).

signal tool_switched(tool_id: int)
signal auto_work_toggled(enabled: bool)

var _tool_btn: Button = null
var _auto_btn: Button = null

var _auto_enabled: bool = true
var _blower_unlocked: bool = false
var _active_tool: int = ToolController.ToolType.SHOVEL


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()


func _build_buttons() -> void:
	var vbox := VBoxContainer.new()
	vbox.name = "ActionStack"
	vbox.add_theme_constant_override("separation", 12)
	vbox.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	vbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	vbox.grow_vertical = Control.GROW_DIRECTION_BEGIN
	vbox.offset_right = -20.0
	vbox.offset_bottom = -20.0
	add_child(vbox)

	_auto_btn = Button.new()
	_auto_btn.text = "● Авто: ВКЛ"
	_auto_btn.custom_minimum_size = Vector2(164.0, 54.0)
	UiTheme.style_button(_auto_btn, "mint", 16, 17)
	_auto_btn.pressed.connect(_on_auto_pressed)
	vbox.add_child(_auto_btn)

	_tool_btn = Button.new()
	_tool_btn.text = "⛏ Лопата"
	_tool_btn.custom_minimum_size = Vector2(164.0, 56.0)
	UiTheme.style_button(_tool_btn, "cyan", 16, 17)
	_tool_btn.pressed.connect(_on_tool_pressed)
	vbox.add_child(_tool_btn)


func update_tool_state(active_tool: int, blower_unlocked: bool, auto_select: bool) -> void:
	_active_tool = active_tool
	_blower_unlocked = blower_unlocked
	if _tool_btn == null:
		return
	if not blower_unlocked:
		_tool_btn.text = "⛏ Лопата"
		_tool_btn.disabled = true
	else:
		_tool_btn.disabled = false
		var mode_tag: String = " · А" if auto_select else ""
		if active_tool == ToolController.ToolType.BLOWER:
			_tool_btn.text = "❄ Снегоуб." + mode_tag
			UiTheme.style_button(_tool_btn, "cyan", 16, 17)
		else:
			_tool_btn.text = "⛏ Лопата" + mode_tag
			UiTheme.style_button(_tool_btn, "glass", 16, 17)


func _on_auto_pressed() -> void:
	_auto_enabled = not _auto_enabled
	if _auto_btn != null:
		_auto_btn.text = "● Авто: ВКЛ" if _auto_enabled else "○ Авто: ВЫКЛ"
		UiTheme.style_button(_auto_btn, "mint" if _auto_enabled else "glass", 16, 17)
	auto_work_toggled.emit(_auto_enabled)


func _on_tool_pressed() -> void:
	if not _blower_unlocked:
		return
	var next_tool: int = ToolController.ToolType.BLOWER if _active_tool == ToolController.ToolType.SHOVEL else ToolController.ToolType.SHOVEL
	tool_switched.emit(next_tool)
