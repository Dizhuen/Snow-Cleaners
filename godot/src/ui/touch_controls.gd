class_name TouchControls
extends Control
## Right-hand Android landscape action controls: tool toggle, auto-work, trailer hitch, and unload.

signal tool_switched(tool_id: int)
signal auto_work_toggled(enabled: bool)
signal hitch_pressed()
signal unload_pressed()

var _tool_btn: Button = null
var _auto_btn: Button = null
var _hitch_btn: Button = null
var _unload_btn: Button = null

var _auto_enabled: bool = true
var _blower_unlocked: bool = false
var _active_tool: int = ToolController.ToolType.SHOVEL


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()


func _build_buttons() -> void:
	var grid := GridContainer.new()
	grid.name = "ActionGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grid.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grid.grow_vertical = Control.GROW_DIRECTION_BEGIN
	grid.offset_right = -24.0
	grid.offset_bottom = -24.0
	add_child(grid)

	_auto_btn = _make_action_button("Авто: ВКЛ", Vector2(148.0, 62.0))
	_auto_btn.pressed.connect(_on_auto_pressed)
	grid.add_child(_auto_btn)

	_tool_btn = _make_action_button("Лопата", Vector2(148.0, 62.0))
	_tool_btn.pressed.connect(_on_tool_pressed)
	grid.add_child(_tool_btn)

	_hitch_btn = _make_action_button("Прицепить", Vector2(148.0, 62.0))
	_hitch_btn.pressed.connect(func() -> void: hitch_pressed.emit())
	grid.add_child(_hitch_btn)

	_unload_btn = _make_action_button("Выгрузить", Vector2(148.0, 62.0))
	_unload_btn.pressed.connect(func() -> void: unload_pressed.emit())
	grid.add_child(_unload_btn)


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


func update_hitch_state(is_hitched: bool, can_hitch: bool) -> void:
	if _hitch_btn == null:
		return
	if is_hitched:
		_hitch_btn.text = "Отцепить"
		_hitch_btn.disabled = false
	else:
		_hitch_btn.text = "Прицепить"
		_hitch_btn.disabled = not can_hitch


func update_unload_state(trailer_snow: float, trailer_cap: float, expected_coins: int) -> void:
	if _unload_btn == null:
		return
	var has_snow: bool = trailer_snow >= 0.5
	var is_full: bool = trailer_snow >= trailer_cap - 0.1
	_unload_btn.disabled = not has_snow
	if not has_snow:
		_unload_btn.text = "Выгрузить"
		_unload_btn.modulate = Color.WHITE
	elif is_full:
		_unload_btn.text = "Выгрузить\n+%s (+10%%)" % NumberFormatter.format_compact(float(expected_coins), 1)
		_unload_btn.modulate = Color(1.0, 0.92, 0.45, 1.0)
	else:
		_unload_btn.text = "Выгрузить\n+%s" % NumberFormatter.format_compact(float(expected_coins), 1)
		_unload_btn.modulate = Color.WHITE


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
