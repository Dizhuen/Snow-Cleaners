class_name ReportOverlay
extends Control
## In-game Issue & Edit Report Builder for Snow Cleaners (Godot 4.8 Mobile).
## Allows picking any active 3D object, shader, effect, or UI element (either by tapping
## directly on screen or from a live-scanned categorized catalog), assembling a structured
## list of edit requirements, and exporting a clean Markdown (.md) report file + clipboard copy.

signal closed

const CATEGORIES := [
	{"id": "objects", "label": "Объекты"},
	{"id": "shaders", "label": "Шейдеры"},
	{"id": "effects", "label": "Эффекты"},
	{"id": "ui", "label": "Интерфейс"},
]

const ISSUE_TYPES := ["Визуал/Шейдер", "Баг", "Баланс", "UI/UX", "Новое"]
const PRIORITIES := ["Низкий", "Средний", "Высокий"]

var _main_scene: Node = null
var _is_picking: bool = false
var _active_category: String = "objects"
var _catalog: Dictionary = {"objects": [], "shaders": [], "effects": [], "ui": []}
var _selected_target: Dictionary = {}
var _selected_type: String = "Визуал/Шейдер"
var _selected_priority: String = "Средний"
var _requirements: Array[Dictionary] = []
var _last_export_path: String = ""

# UI Nodes
var _backdrop: ColorRect = null
var _modal_panel: PanelContainer = null
var _picker_bar: PanelContainer = null
var _picker_hint_label: Label = null
var _cat_buttons: Dictionary = {}
var _catalog_list: VBoxContainer = null
var _target_title_label: Label = null
var _target_meta_label: Label = null
var _type_buttons: Dictionary = {}
var _prio_buttons: Dictionary = {}
var _note_edit: TextEdit = null
var _req_header_label: Label = null
var _req_list: VBoxContainer = null
var _status_label: Label = null
var _export_btn: Button = null
var _copy_btn: Button = null
var _clear_btn: Button = null


func _ready() -> void:
	name = "ReportOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 90
	_build_ui()


func setup(main_scene: Node) -> void:
	_main_scene = main_scene


func is_active() -> bool:
	return visible


func is_picking_mode() -> bool:
	return visible and _is_picking


func open_overlay() -> void:
	_is_picking = false
	visible = true
	_backdrop.visible = true
	_modal_panel.visible = true
	_picker_bar.visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	refresh_catalog()
	_refresh_requirements_ui()


func close_overlay() -> void:
	_is_picking = false
	visible = false
	_backdrop.visible = false
	_modal_panel.visible = false
	_picker_bar.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func start_screen_picker() -> void:
	if not visible:
		open_overlay()
	_is_picking = true
	_backdrop.visible = false
	_modal_panel.visible = false
	_picker_bar.visible = true
	_picker_hint_label.text = "🎯 Нажми на любой объект, снег, печку, эффект или элемент интерфейса"
	mouse_filter = Control.MOUSE_FILTER_STOP


func cancel_screen_picker() -> void:
	_is_picking = false
	_picker_bar.visible = false
	_backdrop.visible = true
	_modal_panel.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if not visible or not _is_picking:
		return
	var tap_pos := Vector2(-1.0, -1.0)
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			tap_pos = st.position
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			tap_pos = mb.position
	if tap_pos.x < 0.0:
		return
	if _picker_bar != null and _picker_bar.visible and _picker_bar.get_global_rect().has_point(tap_pos):
		return
	accept_event()
	var picked: Dictionary = pick_at_screen_position(tap_pos)
	cancel_screen_picker()
	if not picked.is_empty():
		_select_target(picked)
		_set_status("Выбрано с экрана: %s" % String(picked.get("label", "Объект")), UiTheme.COL_MINT)
	else:
		_set_status("Не удалось определить объект в этой точке — выбери из списка слева", UiTheme.COL_GOLD)


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.05, 0.10, 0.68)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	# Compact top banner shown while picking an object directly on screen
	_picker_bar = PanelContainer.new()
	_picker_bar.name = "PickerBar"
	_picker_bar.visible = false
	_picker_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_picker_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_picker_bar.offset_top = 74.0
	_picker_bar.offset_bottom = 128.0
	_picker_bar.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(16, UiTheme.COL_CYAN, Color(0.05, 0.10, 0.19, 0.94), 18.0, 10.0, 2)
	)
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 14)
	_picker_hint_label = Label.new()
	_picker_hint_label.add_theme_font_size_override("font_size", 16)
	_picker_hint_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
	p_row.add_child(_picker_hint_label)
	var cancel_pick_btn := Button.new()
	cancel_pick_btn.text = "Отмена"
	cancel_pick_btn.custom_minimum_size = Vector2(96, 36)
	UiTheme.style_button(cancel_pick_btn, "danger", 10, 15)
	cancel_pick_btn.pressed.connect(cancel_screen_picker)
	p_row.add_child(cancel_pick_btn)
	_picker_bar.add_child(p_row)
	add_child(_picker_bar)

	# Main Report Builder Modal (responsive 92% width x 88% height for 1280x720 landscape)
	_modal_panel = PanelContainer.new()
	_modal_panel.name = "ReportModal"
	_modal_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_panel.anchor_left = 0.03
	_modal_panel.anchor_top = 0.04
	_modal_panel.anchor_right = 0.97
	_modal_panel.anchor_bottom = 0.96
	_modal_panel.offset_left = 0.0
	_modal_panel.offset_top = 0.0
	_modal_panel.offset_right = 0.0
	_modal_panel.offset_bottom = 0.0
	_modal_panel.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(20, UiTheme.COL_CYAN, Color(0.05, 0.09, 0.17, 0.96), 18.0, 14.0, 2)
	)
	add_child(_modal_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	_modal_panel.add_child(main_vbox)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "РЕПОРТ ПРАВОК · Инспектор сцены"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var pick_btn := Button.new()
	pick_btn.name = "ScreenPickButton"
	pick_btn.text = "🎯 Выбрать на экране"
	pick_btn.custom_minimum_size = Vector2(204, 40)
	UiTheme.style_button(pick_btn, "cyan", 12, 15)
	pick_btn.pressed.connect(start_screen_picker)
	header.add_child(pick_btn)

	var refresh_btn := Button.new()
	refresh_btn.text = "↻ Обновить"
	refresh_btn.custom_minimum_size = Vector2(116, 40)
	UiTheme.style_button(refresh_btn, "glass", 12, 14)
	refresh_btn.pressed.connect(func() -> void:
		refresh_catalog()
		_set_status("Список активных объектов и шейдеров обновлён", UiTheme.COL_CYAN)
	)
	header.add_child(refresh_btn)

	var close_btn := Button.new()
	close_btn.name = "CloseReportButton"
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 40)
	UiTheme.style_button(close_btn, "danger", 12, 18)
	close_btn.pressed.connect(close_overlay)
	header.add_child(close_btn)

	# Body split: Left (live catalog) | Right (inspector + requirement composer + list)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	main_vbox.add_child(body)

	# LEFT COLUMN
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(400, 0)
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 0.85
	left_col.add_theme_constant_override("separation", 8)
	body.add_child(left_col)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	left_col.add_child(tab_row)
	for cat_entry: Dictionary in CATEGORIES:
		var cid: String = String(cat_entry["id"])
		var btn := Button.new()
		btn.text = String(cat_entry["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.pressed.connect(func() -> void: _set_category(cid))
		tab_row.add_child(btn)
		_cat_buttons[cid] = btn

	var catalog_scroll := ScrollContainer.new()
	catalog_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	catalog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(catalog_scroll)

	_catalog_list = VBoxContainer.new()
	_catalog_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog_list.add_theme_constant_override("separation", 6)
	catalog_scroll.add_child(_catalog_list)

	# RIGHT COLUMN
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.25
	right_col.add_theme_constant_override("separation", 8)
	body.add_child(right_col)

	# Selected target inspector box
	var target_card := PanelContainer.new()
	target_card.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(12, Color(0.45, 0.82, 1.0, 0.45), UiTheme.COL_GLASS_CARD, 12.0, 8.0, 1)
	)
	right_col.add_child(target_card)
	var target_vbox := VBoxContainer.new()
	target_vbox.add_theme_constant_override("separation", 4)
	target_card.add_child(target_vbox)

	_target_title_label = Label.new()
	_target_title_label.text = "Цель не выбрана — выбери слева или нажми «🎯 Выбрать на экране»"
	_target_title_label.add_theme_font_size_override("font_size", 16)
	_target_title_label.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	_target_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target_vbox.add_child(_target_title_label)

	_target_meta_label = Label.new()
	_target_meta_label.text = "Здесь появятся путь узла, скрипт, активные шейдеры и параметры."
	_target_meta_label.add_theme_font_size_override("font_size", 13)
	_target_meta_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
	_target_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target_vbox.add_child(_target_meta_label)

	# Issue type & priority selectors
	var type_row := HBoxContainer.new()
	type_row.add_theme_constant_override("separation", 6)
	right_col.add_child(type_row)
	for t: String in ISSUE_TYPES:
		var tb := Button.new()
		tb.text = t
		tb.custom_minimum_size = Vector2(0, 32)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func() -> void: _set_issue_type(t))
		type_row.add_child(tb)
		_type_buttons[t] = tb

	var prio_row := HBoxContainer.new()
	prio_row.add_theme_constant_override("separation", 6)
	right_col.add_child(prio_row)
	var prio_lbl := Label.new()
	prio_lbl.text = "Приоритет:"
	prio_lbl.add_theme_font_size_override("font_size", 14)
	prio_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
	prio_row.add_child(prio_lbl)
	for p: String in PRIORITIES:
		var pb := Button.new()
		pb.text = p
		pb.custom_minimum_size = Vector2(90, 30)
		pb.pressed.connect(func() -> void: _set_priority(p))
		prio_row.add_child(pb)
		_prio_buttons[p] = pb

	# Requirement text input + Add button
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 8)
	right_col.add_child(input_row)

	_note_edit = TextEdit.new()
	_note_edit.name = "RequirementInput"
	_note_edit.placeholder_text = "Опиши, что нужно поправить (например: уменьшить пикселизацию снега вдали, сдвинуть кнопку, поменять цвет...)"
	_note_edit.custom_minimum_size = Vector2(0, 74)
	_note_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note_edit.add_theme_font_size_override("font_size", 15)
	_note_edit.add_theme_stylebox_override(
		"normal",
		UiTheme.make_glass_panel(10, UiTheme.COL_GLASS_BORDER, Color(0.04, 0.07, 0.13, 0.95), 10.0, 8.0, 1)
	)
	input_row.add_child(_note_edit)

	var add_btn := Button.new()
	add_btn.name = "AddRequirementButton"
	add_btn.text = "+ Добавить\nв список"
	add_btn.custom_minimum_size = Vector2(124, 74)
	UiTheme.style_button(add_btn, "mint", 12, 15)
	add_btn.pressed.connect(_on_add_requirement_pressed)
	input_row.add_child(add_btn)

	# Requirements list header & scroll
	var req_hdr_row := HBoxContainer.new()
	right_col.add_child(req_hdr_row)
	_req_header_label = Label.new()
	_req_header_label.text = "Список требований (0)"
	_req_header_label.add_theme_font_size_override("font_size", 15)
	_req_header_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
	_req_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	req_hdr_row.add_child(_req_header_label)

	_clear_btn = Button.new()
	_clear_btn.text = "Очистить"
	_clear_btn.custom_minimum_size = Vector2(96, 28)
	UiTheme.style_button(_clear_btn, "glass", 8, 13)
	_clear_btn.pressed.connect(func() -> void:
		_requirements.clear()
		_refresh_requirements_ui()
		_set_status("Список требований очищен", UiTheme.COL_TEXT_MUTED)
	)
	req_hdr_row.add_child(_clear_btn)

	var req_scroll := ScrollContainer.new()
	req_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	req_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(req_scroll)

	_req_list = VBoxContainer.new()
	_req_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_req_list.add_theme_constant_override("separation", 6)
	req_scroll.add_child(_req_list)

	# Footer: Status + Copy + Export
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	main_vbox.add_child(footer)

	_status_label = Label.new()
	_status_label.text = "Выбери объект или эффект, добавь правки и нажми «Экспорт (.md)»"
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_status_label)

	_copy_btn = Button.new()
	_copy_btn.name = "CopyReportButton"
	_copy_btn.text = "📋 Копировать"
	_copy_btn.custom_minimum_size = Vector2(148, 44)
	UiTheme.style_button(_copy_btn, "glass", 12, 15)
	_copy_btn.pressed.connect(_on_copy_pressed)
	footer.add_child(_copy_btn)

	_export_btn = Button.new()
	_export_btn.name = "ExportReportButton"
	_export_btn.text = "💾 Экспорт (.md)"
	_export_btn.custom_minimum_size = Vector2(174, 44)
	UiTheme.style_button(_export_btn, "gold", 12, 16)
	_export_btn.pressed.connect(_on_export_pressed)
	footer.add_child(_export_btn)

	_refresh_selector_styles()


func _set_category(cat_id: String) -> void:
	_active_category = cat_id
	_refresh_selector_styles()
	_rebuild_catalog_buttons()


func _set_issue_type(t: String) -> void:
	_selected_type = t
	_refresh_selector_styles()


func _set_priority(p: String) -> void:
	_selected_priority = p
	_refresh_selector_styles()


func _refresh_selector_styles() -> void:
	for cid: String in _cat_buttons.keys():
		var btn: Button = _cat_buttons[cid] as Button
		UiTheme.style_button(btn, "cyan" if cid == _active_category else "glass", 10, 14)
	for t: String in _type_buttons.keys():
		var btn: Button = _type_buttons[t] as Button
		UiTheme.style_button(btn, "cyan" if t == _selected_type else "glass", 8, 13)
	for p: String in _prio_buttons.keys():
		var btn: Button = _prio_buttons[p] as Button
		var variant := "glass"
		if p == _selected_priority:
			variant = "danger" if p == "Высокий" else ("gold" if p == "Средний" else "mint")
		UiTheme.style_button(btn, variant, 8, 13)


func _set_status(msg: String, color: Color = UiTheme.COL_TEXT_MUTED) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", color)


func refresh_catalog() -> void:
	_catalog = scan_active_scene(_main_scene)
	_rebuild_catalog_buttons()
	if _selected_target.is_empty():
		var objs: Array = _catalog.get("objects", []) as Array
		if not objs.is_empty():
			_select_target(objs[0] as Dictionary)


func _rebuild_catalog_buttons() -> void:
	if _catalog_list == null:
		return
	for ch: Node in _catalog_list.get_children():
		ch.queue_free()
	var items: Array = _catalog.get(_active_category, []) as Array
	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Нет активных элементов в этой категории"
		empty_lbl.add_theme_font_size_override("font_size", 14)
		empty_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
		_catalog_list.add_child(empty_lbl)
		return
	var sel_id: String = String(_selected_target.get("id", ""))
	for raw_item in items:
		var item: Dictionary = raw_item as Dictionary
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 42)
		btn.text = "%s\n%s" % [String(item.get("label", "Объект")), String(item.get("subtitle", ""))]
		var is_sel: bool = String(item.get("id", "")) == sel_id
		UiTheme.style_button(btn, "cyan" if is_sel else "glass", 10, 13)
		btn.pressed.connect(func() -> void:
			_select_target(item)
			_rebuild_catalog_buttons()
		)
		_catalog_list.add_child(btn)


func _select_target(target: Dictionary) -> void:
	_selected_target = target.duplicate(true)
	if _target_title_label != null:
		_target_title_label.text = "🎯 %s  [%s]" % [
			String(target.get("label", "Объект")),
			String(target.get("category_label", "Сцена"))
		]
	if _target_meta_label != null:
		var lines: PackedStringArray = PackedStringArray()
		var npath: String = String(target.get("node_path", ""))
		if not npath.is_empty():
			lines.append("Узел: %s (%s)" % [npath, String(target.get("class_name", "Node"))])
		var scr: String = String(target.get("script_path", ""))
		if not scr.is_empty():
			lines.append("Скрипт: %s" % scr)
		var shaders: Array = target.get("shaders", []) as Array
		if not shaders.is_empty():
			lines.append("Шейдеры: %s" % ", ".join(PackedStringArray(shaders)))
		var params: Dictionary = target.get("shader_params", {}) as Dictionary
		if not params.is_empty():
			var p_parts: PackedStringArray = PackedStringArray()
			var count: int = 0
			for k in params.keys():
				if count >= 6:
					break
				p_parts.append("%s=%s" % [String(k), str(params[k])])
				count += 1
			lines.append("Параметры: %s" % ", ".join(p_parts))
		_target_meta_label.text = "\n".join(lines) if not lines.is_empty() else "Общий системный элемент"


func _on_add_requirement_pressed() -> void:
	var note: String = _note_edit.text.strip_edges() if _note_edit != null else ""
	if note.is_empty():
		_set_status("Напиши текст требования перед добавлением", UiTheme.COL_GOLD)
		return
	var target: Dictionary = _selected_target
	if target.is_empty():
		target = {
			"id": "general_game",
			"label": "Общее по игре",
			"category_label": "Общее",
			"node_path": "/root/Main",
			"class_name": "Node3D",
			"script_path": "res://src/scenes/main.gd",
			"shaders": [],
			"shader_params": {},
		}
	add_requirement(target, _selected_type, _selected_priority, note)
	if _note_edit != null:
		_note_edit.text = ""
	_set_status("Добавлено в репорт (%d шт.)" % _requirements.size(), UiTheme.COL_MINT)


func add_requirement(target: Dictionary, issue_type: String, priority: String, note: String) -> void:
	_requirements.append({
		"target": target.duplicate(true),
		"issue_type": issue_type,
		"priority": priority,
		"note": note.strip_edges(),
		"timestamp": Time.get_time_string_from_system(),
	})
	_refresh_requirements_ui()


func remove_requirement(index: int) -> void:
	if index >= 0 and index < _requirements.size():
		_requirements.remove_at(index)
		_refresh_requirements_ui()


func get_requirements() -> Array[Dictionary]:
	return _requirements


func _refresh_requirements_ui() -> void:
	if _req_header_label != null:
		_req_header_label.text = "Список требований (%d)" % _requirements.size()
	if _req_list == null:
		return
	for ch: Node in _req_list.get_children():
		ch.queue_free()
	if _requirements.is_empty():
		var empty := Label.new()
		empty.text = "Список пока пуст — выбери объект/шейдер и добавь первую правку."
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
		_req_list.add_child(empty)
		return
	for i in range(_requirements.size()):
		var req: Dictionary = _requirements[i]
		var target: Dictionary = req.get("target", {}) as Dictionary
		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			UiTheme.make_glass_panel(10, UiTheme.COL_GLASS_BORDER, Color(0.08, 0.13, 0.22, 0.92), 10.0, 6.0, 1)
		)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
		lbl.text = "#%d [%s · %s] %s\n%s" % [
			i + 1,
			String(req.get("issue_type", "Правка")),
			String(req.get("priority", "Средний")),
			String(target.get("label", "Объект")),
			String(req.get("note", ""))
		]
		row.add_child(lbl)

		var del_btn := Button.new()
		del_btn.text = "✕"
		del_btn.custom_minimum_size = Vector2(32, 32)
		UiTheme.style_button(del_btn, "danger", 8, 13)
		var idx: int = i
		del_btn.pressed.connect(func() -> void: remove_requirement(idx))
		row.add_child(del_btn)
		_req_list.add_child(card)


func _on_copy_pressed() -> void:
	if _requirements.is_empty():
		_set_status("Сначала добавь хотя бы одно требование в список", UiTheme.COL_GOLD)
		return
	var md: String = build_markdown_report()
	DisplayServer.clipboard_set(md)
	_set_status("📋 Репорт (%d прав.) скопирован в буфер обмена — можно сразу вставить в чат!" % _requirements.size(), UiTheme.COL_MINT)


func _on_export_pressed() -> void:
	if _requirements.is_empty():
		_set_status("Сначала добавь хотя бы одно требование в список", UiTheme.COL_GOLD)
		return
	var res: Dictionary = export_report_to_file()
	if bool(res.get("ok", false)):
		var out_path: String = String(res.get("path", ""))
		_last_export_path = out_path
		DisplayServer.clipboard_set(String(res.get("content", "")))
		_set_status("✅ Сохранено: %s (+ скопировано в буфер)" % out_path, UiTheme.COL_MINT)
	else:
		_set_status("Ошибка экспорта: %s" % String(res.get("error", "unknown")), UiTheme.COL_DANGER)


func export_report_to_file(custom_dir: String = "") -> Dictionary:
	var md: String = build_markdown_report()
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var fname: String = "snow_cleaners_report_%04d%02d%02d_%02d%02d%02d.md" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
	]

	var candidate_dirs: PackedStringArray = PackedStringArray()
	if not custom_dir.is_empty():
		candidate_dirs.append(custom_dir)
	else:
		var dl_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if not dl_dir.is_empty():
			candidate_dirs.append(dl_dir.path_join("SnowCleaners_Reports"))
		candidate_dirs.append(ProjectSettings.globalize_path("user://reports"))

	for dir_path: String in candidate_dirs:
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(dir_path)
		if mk_err != OK and not DirAccess.dir_exists_absolute(dir_path):
			continue
		var full_path: String = dir_path.path_join(fname)
		var f: FileAccess = FileAccess.open(full_path, FileAccess.WRITE)
		if f != null:
			f.store_string(md)
			f.close()
			return {"ok": true, "path": full_path, "content": md}

	return {"ok": false, "path": "", "error": "Не удалось открыть каталог для записи", "content": md}


func build_markdown_report() -> String:
	var lines: PackedStringArray = PackedStringArray()
	var dt_str: String = Time.get_datetime_string_from_system(false, true)
	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
	lines.append("# Snow Cleaners — Репорт правок")
	lines.append("")
	lines.append("- **Дата:** %s" % dt_str)
	lines.append("- **Движок:** Godot %s | **ОС:** %s | **Разрешение:** %dx%d" % [
		Engine.get_version_info().get("string", "4.8"),
		OS.get_name(),
		int(vp_size.x),
		int(vp_size.y),
	])

	if _main_scene != null:
		var snap: PackedStringArray = PackedStringArray()
		if _main_scene.get("player") != null:
			var pl: Node3D = _main_scene.get("player") as Node3D
			if pl != null:
				snap.append("Игрок: (%.2f, %.2f, %.2f)" % [pl.global_position.x, pl.global_position.y, pl.global_position.z])
			var oc = pl.get("orbit_camera") if pl != null else null
			if oc != null:
				var dist_v = oc.get("distance")
				snap.append("Камера dist=%.2f" % (float(dist_v) if dist_v != null else 0.0))
		if _main_scene.get("lookdev") != null:
			var ld = _main_scene.get("lookdev")
			if ld.has_method("get_phase_name"):
				snap.append("Время суток: %s" % String(ld.get_phase_name()))
		if _main_scene.get("coins") != null:
			snap.append("Монеты: %d" % int(_main_scene.get("coins")))
		if not snap.is_empty():
			lines.append("- **Контекст сцены:** %s" % " | ".join(snap))

	lines.append("- **Всего требований:** %d" % _requirements.size())
	lines.append("")
	lines.append("## Список требований по правкам")
	lines.append("")

	for i in range(_requirements.size()):
		var req: Dictionary = _requirements[i]
		var target: Dictionary = req.get("target", {}) as Dictionary
		lines.append("### %d. [%s | %s] %s" % [
			i + 1,
			String(req.get("issue_type", "Правка")),
			String(req.get("priority", "Средний")),
			String(target.get("label", "Объект")),
		])
		lines.append("- **Требование:** %s" % String(req.get("note", "")))
		var npath: String = String(target.get("node_path", ""))
		if not npath.is_empty():
			lines.append("- **Узел:** `%s` (`%s`)" % [npath, String(target.get("class_name", "Node"))])
		var scr: String = String(target.get("script_path", ""))
		if not scr.is_empty():
			lines.append("- **Скрипт:** `%s`" % scr)
		var shaders: Array = target.get("shaders", []) as Array
		if not shaders.is_empty():
			lines.append("- **Шейдеры:** `%s`" % "`, `".join(PackedStringArray(shaders)))
		var wpos = target.get("world_pos", null)
		if wpos is Vector3:
			var v: Vector3 = wpos as Vector3
			lines.append("- **Позиция в мире:** `(%.2f, %.2f, %.2f)`" % [v.x, v.y, v.z])
		var params: Dictionary = target.get("shader_params", {}) as Dictionary
		if not params.is_empty():
			var p_items: PackedStringArray = PackedStringArray()
			for k in params.keys():
				p_items.append("`%s=%s`" % [String(k), str(params[k])])
			lines.append("- **Активные параметры шейдера:** %s" % ", ".join(p_items))
		lines.append("")

	return "\n".join(lines)


func pick_at_screen_position(screen_pos: Vector2) -> Dictionary:
	if _main_scene == null:
		return {}

	# 1. Check visible HUD controls first (excluding ReportOverlay itself)
	var hud_layer: Node = _main_scene.get_node_or_null("GameHUD")
	if hud_layer != null:
		var ui_hit: Control = _find_deepest_control_at(hud_layer, screen_pos)
		if ui_hit != null:
			return _describe_node(ui_hit, "ui", "Интерфейс", "UI: %s" % ui_hit.name)

	# 2. 3D raycast & projected bounds picking
	var player_node: Node = _main_scene.get_node_or_null("Player")
	var cam: Camera3D = player_node.get("camera_3d") as Camera3D if player_node != null else null
	if cam == null:
		cam = get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		return {}

	var ray_orig: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos)

	# 2a. Physics raycast across all layers (stations, player, helpers)
	var world_3d: World3D = cam.get_world_3d()
	if world_3d != null:
		var q := PhysicsRayQueryParameters3D.create(ray_orig, ray_orig + ray_dir * 120.0, 0xFFFFFFFF)
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var col: Object = hit.get("collider", null)
			var entity_node: Node = _resolve_entity_owner(col)
			if entity_node != null:
				return _describe_node(entity_node, "objects", "Объекты", _friendly_entity_name(entity_node))

	# 2b. Screen-space AABB projection check for key 3D models (player, tools, stations, helpers)
	var best_node: Node3D = null
	var best_dist_sq: float = 42.0 * 42.0
	for cand_node: Node3D in _collect_pickable_3d_entities():
		if not cand_node.is_visible_in_tree():
			continue
		var center: Vector3 = cand_node.global_position + Vector3(0.0, 0.85, 0.0)
		if cam.is_position_behind(center):
			continue
		var sp: Vector2 = cam.unproject_position(center)
		var d2: float = sp.distance_squared_to(screen_pos)
		if d2 < best_dist_sq:
			best_dist_sq = d2
			best_node = cand_node
	if best_node != null:
		return _describe_node(best_node, "objects", "Объекты", _friendly_entity_name(best_node))

	# 2c. Ground plane (y = 0) intersection -> Snow / Crust / FlatGround / DistantSnow / Sky
	if ray_dir.y < -0.02:
		var t: float = -ray_orig.y / ray_dir.y
		if t > 0.0 and t < 260.0:
			var hit_xz := Vector2(ray_orig.x + ray_dir.x * t, ray_orig.z + ray_dir.z * t)
			var snow_grid = _main_scene.get("_snow_grid")
			var dist_from_player: float = 0.0
			if player_node is Node3D:
				var p3: Vector3 = (player_node as Node3D).global_position
				dist_from_player = hit_xz.distance_to(Vector2(p3.x, p3.z))
			if dist_from_player > 42.0:
				var distant_node: Node = _main_scene.get_node_or_null("SnowBlanketRenderer/DistantSnowHorizon")
				if distant_node != null:
					return _describe_node(distant_node, "objects", "Объекты", "Дальний снег / Горизонт")
			if snow_grid != null and snow_grid.has_method("get_snow_at_world"):
				var snow_val: float = float(snow_grid.get_snow_at_world(hit_xz))
				if snow_val > 0.04:
					var sren: Node = _main_scene.get_node_or_null("SnowBlanketRenderer")
					if sren != null:
						return _describe_node(sren, "objects", "Объекты", "Снежный покров / Наст")
			var fg: Node = _main_scene.get_node_or_null("FlatGround")
			if fg != null:
				return _describe_node(fg, "objects", "Объекты", "Промёрзшая земля (расчищено)")

	var ld: Node = _main_scene.get_node_or_null("WinterLookdev")
	if ld != null:
		return _describe_node(ld, "effects", "Эффекты", "Небо / Освещение / День-Ночь")
	return {}


func _find_deepest_control_at(node: Node, pos: Vector2) -> Control:
	if node == self:
		return null
	var best: Control = null
	var children: Array[Node] = node.get_children()
	for i in range(children.size() - 1, -1, -1):
		var ch: Node = children[i]
		if ch == self:
			continue
		if ch is Control:
			var c: Control = ch as Control
			if not c.visible:
				continue
			var deeper: Control = _find_deepest_control_at(c, pos)
			if deeper != null:
				return deeper
			if c.get_global_rect().has_point(pos):
				if c is Button or c is PanelContainer or c.name == "WorldMinimap":
					best = c
					break
		else:
			var deeper2: Control = _find_deepest_control_at(ch, pos)
			if deeper2 != null:
				return deeper2
	return best


func _resolve_entity_owner(obj: Object) -> Node:
	if obj == null:
		return null
	if obj.has_meta("unload_station"):
		return obj.get_meta("unload_station") as Node
	var cur: Node = obj as Node
	while cur != null and cur != _main_scene:
		if cur is PlayerController or cur is UnloadStation or cur is HelperWorker:
			return cur
		cur = cur.get_parent()
	return obj as Node


func _collect_pickable_3d_entities() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if _main_scene == null:
		return out
	var pl: Node3D = _main_scene.get_node_or_null("Player") as Node3D
	if pl != null:
		out.append(pl)
	var stations = _main_scene.get("_stations")
	if stations is Array:
		for st in stations:
			if st is Node3D:
				out.append(st as Node3D)
	var helpers = _main_scene.get("_helpers")
	if helpers is Array:
		for hw in helpers:
			if hw is Node3D:
				out.append(hw as Node3D)
	return out


func _friendly_entity_name(node: Node) -> String:
	if node is PlayerController:
		return "Персонаж (Player)"
	if node is UnloadStation:
		var st: UnloadStation = node as UnloadStation
		return "Печка %s (%s)" % [st.name, "активна" if st.is_unlocked else "закрыта"]
	if node is HelperWorker:
		return "Робот-помощник (%s)" % node.name
	if node.name == "SnowBlanketRenderer":
		return "Снежный покров / Наст"
	if node.name == "DistantSnowHorizon":
		return "Дальний снег / Горизонт"
	if node.name == "FlatGround":
		return "Промёрзшая земля"
	return node.name


func scan_active_scene(main_scene: Node) -> Dictionary:
	var result: Dictionary = {"objects": [], "shaders": [], "effects": [], "ui": []}
	if main_scene == null:
		return result

	# 1. Core 3D Objects
	var pl: Node = main_scene.get_node_or_null("Player")
	if pl != null:
		result["objects"].append(_describe_node(pl, "objects", "Объекты", "Персонаж (Player)"))
		var shovel = pl.get("shovel_blade_mesh")
		if shovel is Node:
			result["objects"].append(_describe_node(shovel as Node, "objects", "Объекты", "Лопата (Shovel)"))
		var blower = pl.get("blower_body_mesh")
		if blower is Node:
			result["objects"].append(_describe_node(blower as Node, "objects", "Объекты", "Снегоуборщик (Snowblower)"))

	var sren: Node = main_scene.get_node_or_null("SnowBlanketRenderer")
	if sren != null:
		result["objects"].append(_describe_node(sren, "objects", "Объекты", "Снежный покров / Наст"))
		var dist_h: Node = sren.get_node_or_null("DistantSnowHorizon")
		if dist_h != null:
			result["objects"].append(_describe_node(dist_h, "objects", "Объекты", "Дальний снег / Горизонт"))

	var ww: Node = main_scene.get_node_or_null("WinterWorld")
	if ww != null:
		result["objects"].append(_describe_node(ww, "objects", "Объекты", "Деревня и окружение (WinterWorld v10)"))
	var fg: Node = main_scene.get_node_or_null("FlatGround")
	if fg != null:
		result["objects"].append(_describe_node(fg, "objects", "Объекты", "Промёрзшая земля"))

	var stations = main_scene.get("_stations")
	if stations is Array and not stations.is_empty():
		var shown_st: int = 0
		for st in stations:
			if st is Node and shown_st < 4:
				result["objects"].append(_describe_node(st as Node, "objects", "Объекты", _friendly_entity_name(st as Node)))
				shown_st += 1

	var helpers = main_scene.get("_helpers")
	if helpers is Array:
		for hw in helpers:
			if hw is Node:
				result["objects"].append(_describe_node(hw as Node, "objects", "Объекты", _friendly_entity_name(hw as Node)))

	# 2. Effects & Systems
	var fx_specs := [
		["WinterLookdev", "Небо / Освещение / Цикл дня-ночи"],
		["WinterAtmosphereFX", "Атмосфера / Туман / Дым печек"],
		["SnowParticlePool", "Частицы снега и звёздочки"],
		["SnowClumpPool", "Летящие комки снега"],
		["GameSoundBank", "Звуки и хаптика"],
	]
	for spec in fx_specs:
		var fx_n: Node = main_scene.get_node_or_null(String(spec[0]))
		if fx_n != null:
			result["effects"].append(_describe_node(fx_n, "effects", "Эффекты", String(spec[1])))
	if pl != null and pl.get("orbit_camera") is Node:
		result["effects"].append(_describe_node(pl.get("orbit_camera") as Node, "effects", "Эффекты", "Свободная 3D-камера (FreeOrbitCamera)"))

	# 3. Active Shaders (deduplicated across live scene tree)
	var seen_shaders: Dictionary = {}
	_collect_shaders_recursive(main_scene, seen_shaders)
	for sh_path: String in seen_shaders.keys():
		var info: Dictionary = seen_shaders[sh_path] as Dictionary
		result["shaders"].append({
			"id": "shader:" + sh_path,
			"label": sh_path.get_file(),
			"subtitle": sh_path,
			"category_label": "Шейдеры",
			"node_path": String(info.get("sample_node", "")),
			"class_name": "ShaderMaterial",
			"script_path": sh_path,
			"shaders": [sh_path],
			"shader_params": info.get("params", {}),
		})

	# 4. UI Elements
	var hud_root: Node = main_scene.get_node_or_null("GameHUD/RootControl")
	if hud_root != null:
		var ui_specs := [
			["TopRow", "Верхняя панель HUD"],
			["TopRow/DistrictPill", "Индикатор сектора и прогресса"],
			["TopRow/BackpackPill", "Индикатор рюкзака"],
			["TopRow/CoinsPill", "Счётчик монет"],
			["WorldMinimap", "Миникарта и стрелка к печке"],
			["VirtualJoystick", "Виртуальный джойстик"],
			["TouchControls", "Кнопка переключения инструмента"],
			["UpgradePanel", "Окно апгрейдов"],
			["SettingsModal", "Окно настроек"],
		]
		for us in ui_specs:
			var un: Node = hud_root.get_node_or_null(String(us[0]))
			if un != null:
				result["ui"].append(_describe_node(un, "ui", "Интерфейс", String(us[1])))

	return result


func _collect_shaders_recursive(node: Node, seen: Dictionary) -> void:
	if node == self:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var mats: Array[Material] = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.get_surface_override_material(s)
				if sm == null:
					sm = mi.mesh.surface_get_material(s)
				if sm != null:
					mats.append(sm)
		for m in mats:
			if m is ShaderMaterial:
				var smat: ShaderMaterial = m as ShaderMaterial
				if smat.shader != null and not smat.shader.resource_path.is_empty():
					var sp: String = smat.shader.resource_path
					if not seen.has(sp):
						seen[sp] = {
							"sample_node": str(mi.get_path()) if mi.is_inside_tree() else mi.name,
							"params": _extract_shader_params(smat),
						}
	for ch: Node in node.get_children():
		_collect_shaders_recursive(ch, seen)


func _describe_node(node: Node, cat_id: String, cat_label: String, label: String) -> Dictionary:
	var shaders_map: Dictionary = {}
	_collect_shaders_recursive(node, shaders_map)
	var shader_list: Array = []
	var merged_params: Dictionary = {}
	for sp: String in shaders_map.keys():
		shader_list.append(sp)
		var p: Dictionary = (shaders_map[sp] as Dictionary).get("params", {}) as Dictionary
		for k in p.keys():
			if not merged_params.has(k):
				merged_params[k] = p[k]

	var scr_path: String = ""
	var scr: Script = node.get_script() as Script
	if scr != null:
		scr_path = scr.resource_path

	var npath: String = str(node.get_path()) if node.is_inside_tree() else node.name
	var subtitle: String = shader_list[0].get_file() if not shader_list.is_empty() else (scr_path.get_file() if not scr_path.is_empty() else node.get_class())
	var out: Dictionary = {
		"id": "%s:%s" % [cat_id, npath],
		"label": label,
		"subtitle": subtitle,
		"category_label": cat_label,
		"node_path": npath,
		"class_name": node.get_class(),
		"script_path": scr_path,
		"shaders": shader_list,
		"shader_params": merged_params,
	}
	if node is Node3D:
		out["world_pos"] = (node as Node3D).global_position
	return out


func _extract_shader_params(smat: ShaderMaterial) -> Dictionary:
	var out: Dictionary = {}
	if smat == null or smat.shader == null:
		return out
	var uniforms: Array = smat.shader.get_shader_uniform_list()
	for u in uniforms:
		if not (u is Dictionary):
			continue
		var u_dict: Dictionary = u as Dictionary
		var uname: String = String(u_dict.get("name", ""))
		var utype: int = int(u_dict.get("type", TYPE_NIL))
		if uname.is_empty() or utype == TYPE_OBJECT:
			continue
		var val = smat.get_shader_parameter(uname)
		if val == null:
			continue
		if val is float:
			out[uname] = snappedf(float(val), 0.01)
		elif val is Vector2:
			var v2: Vector2 = val as Vector2
			out[uname] = "(%.1f, %.1f)" % [v2.x, v2.y]
		elif val is Color:
			var c: Color = val as Color
			out[uname] = "#%s" % c.to_html(false)
		elif val is bool or val is int:
			out[uname] = val
	return out
