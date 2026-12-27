class_name TouchControls
extends Control
## Minimal right-hand Android landscape tool switcher (visible only after Snowblower is unlocked).

signal tool_switched(tool_id: int)

var _tool_btn: Button = null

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

	_tool_btn = Button.new()
	_tool_btn.text = "⛏ Лопата"
	_tool_btn.custom_minimum_size = Vector2(176.0, 56.0)
	_tool_btn.visible = false
	UiTheme.style_button(_tool_btn, "cyan", 16, 17)
	_tool_btn.pressed.connect(_on_tool_pressed)
	vbox.add_child(_tool_btn)


func update_tool_state(active_tool: int, blower_unlocked: bool, _auto_select: bool) -> void:
	_active_tool = active_tool
	_blower_unlocked = blower_unlocked
	if _tool_btn == null:
		return
	_tool_btn.visible = blower_unlocked
	if not blower_unlocked:
		return
	if active_tool == ToolController.ToolType.BLOWER:
		_tool_btn.text = "❄ Уборщик"
		UiTheme.style_button(_tool_btn, "cyan", 16, 17)
	else:
		_tool_btn.text = "⛏ Лопата"
		UiTheme.style_button(_tool_btn, "glass", 16, 17)


func _on_tool_pressed() -> void:
	if not _blower_unlocked:
		return
	var next_tool: int = ToolController.ToolType.BLOWER if _active_tool == ToolController.ToolType.SHOVEL else ToolController.ToolType.SHOVEL
	tool_switched.emit(next_tool)
