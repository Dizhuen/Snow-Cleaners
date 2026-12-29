class_name SettingsModal
extends Control
## Redesigned Nordic Frosted-Glass Settings & Reset Progress modal with 2-step reset confirmation
## and native percentage-based resolution scale control (40% - 100% of max device resolution).

signal sound_toggled(enabled: bool)
signal haptics_toggled(enabled: bool)
signal cycle_toggled(enabled: bool)
signal phase_advanced()
signal resolution_scale_changed(pct: int)
signal reset_progress_confirmed()
signal closed()

const RES_MIN_PCT: int = 40
const RES_MAX_PCT: int = 100
const RES_STEP_PCT: int = 5

var _sound_enabled: bool = true
var _haptics_enabled: bool = true
var _cycle_enabled: bool = true
var _phase_label: String = "День"
var _resolution_pct: int = 100
var _suppress_slider_signal: bool = false

var _main_card: PanelContainer = null
var _confirm_card: PanelContainer = null
var _sound_btn: Button = null
var _haptics_btn: Button = null
var _cycle_btn: Button = null
var _phase_btn: Button = null
var _res_label: Label = null
var _res_slider: HSlider = null


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func open_modal(
	sound_on: bool,
	haptics_on: bool,
	cycle_on: bool = true,
	phase_name: String = "День",
	resolution_pct: int = 100
) -> void:
	_sound_enabled = sound_on
	_haptics_enabled = haptics_on
	_cycle_enabled = cycle_on
	_phase_label = phase_name
	_resolution_pct = clampi(resolution_pct, RES_MIN_PCT, RES_MAX_PCT)
	_sync_toggle_buttons()
	if _main_card != null:
		_main_card.visible = true
	if _confirm_card != null:
		_confirm_card.visible = false
	visible = true


func set_phase_name(phase_name: String) -> void:
	_phase_label = phase_name
	_sync_toggle_buttons()


func set_resolution_pct(pct: int) -> void:
	_resolution_pct = clampi(pct, RES_MIN_PCT, RES_MAX_PCT)
	_sync_resolution_ui()


func close_modal() -> void:
	visible = false
	closed.emit()


func _build_ui() -> void:
	# Translucent backdrop dimmer
	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.04, 0.09, 0.58)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# --- Main Settings Card ---
	_main_card = PanelContainer.new()
	_main_card.custom_minimum_size = Vector2(440.0, 0.0)
	_main_card.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(22, Color(0.75, 0.90, 1.0, 0.45), Color(0.05, 0.10, 0.18, 0.95), 24.0, 20.0, 2)
	)
	center.add_child(_main_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_main_card.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "НАСТРОЙКИ"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(42.0, 42.0)
	UiTheme.style_button(close_btn, "glass", 12, 18)
	close_btn.pressed.connect(close_modal)
	header.add_child(close_btn)

	_sound_btn = Button.new()
	_sound_btn.custom_minimum_size = Vector2(0.0, 46.0)
	_sound_btn.pressed.connect(_on_sound_pressed)
	vbox.add_child(_sound_btn)

	_haptics_btn = Button.new()
	_haptics_btn.custom_minimum_size = Vector2(0.0, 46.0)
	_haptics_btn.pressed.connect(_on_haptics_pressed)
	vbox.add_child(_haptics_btn)

	_cycle_btn = Button.new()
	_cycle_btn.custom_minimum_size = Vector2(0.0, 46.0)
	_cycle_btn.pressed.connect(_on_cycle_pressed)
	vbox.add_child(_cycle_btn)

	_phase_btn = Button.new()
	_phase_btn.custom_minimum_size = Vector2(0.0, 46.0)
	_phase_btn.pressed.connect(_on_phase_pressed)
	vbox.add_child(_phase_btn)

	# --- Percentage Resolution Scale Control ---
	var res_box := PanelContainer.new()
	res_box.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(14, Color(0.65, 0.85, 1.0, 0.28), Color(0.08, 0.14, 0.24, 0.80), 14.0, 10.0, 1)
	)
	vbox.add_child(res_box)

	var res_vbox := VBoxContainer.new()
	res_vbox.add_theme_constant_override("separation", 8)
	res_box.add_child(res_vbox)

	_res_label = Label.new()
	_res_label.name = "ResolutionLabel"
	_res_label.add_theme_font_size_override("font_size", 16)
	_res_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
	res_vbox.add_child(_res_label)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 10)
	res_vbox.add_child(res_row)

	var minus_btn := Button.new()
	minus_btn.name = "ResolutionMinusButton"
	minus_btn.text = "−"
	minus_btn.custom_minimum_size = Vector2(42.0, 38.0)
	UiTheme.style_button(minus_btn, "glass", 10, 18)
	minus_btn.pressed.connect(func() -> void: _apply_resolution_pct(_resolution_pct - RES_STEP_PCT))
	res_row.add_child(minus_btn)

	_res_slider = HSlider.new()
	_res_slider.name = "ResolutionSlider"
	_res_slider.min_value = float(RES_MIN_PCT)
	_res_slider.max_value = float(RES_MAX_PCT)
	_res_slider.step = float(RES_STEP_PCT)
	_res_slider.value = float(_resolution_pct)
	_res_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_res_slider.value_changed.connect(_on_res_slider_changed)
	res_row.add_child(_res_slider)

	var plus_btn := Button.new()
	plus_btn.name = "ResolutionPlusButton"
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(42.0, 38.0)
	UiTheme.style_button(plus_btn, "glass", 10, 18)
	plus_btn.pressed.connect(func() -> void: _apply_resolution_pct(_resolution_pct + RES_STEP_PCT))
	res_row.add_child(plus_btn)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 4.0)
	vbox.add_child(spacer)

	var reset_btn := Button.new()
	reset_btn.name = "ResetProgressButton"
	reset_btn.text = "Сбросить прогресс"
	reset_btn.custom_minimum_size = Vector2(0.0, 46.0)
	UiTheme.style_button(reset_btn, "danger", 14, 17)
	reset_btn.pressed.connect(_on_reset_requested)
	vbox.add_child(reset_btn)

	# --- 2-Step Reset Confirmation Card ---
	_confirm_card = PanelContainer.new()
	_confirm_card.visible = false
	_confirm_card.custom_minimum_size = Vector2(420.0, 0.0)
	_confirm_card.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(22, Color(1.0, 0.45, 0.48, 0.72), Color(0.08, 0.07, 0.12, 0.96), 24.0, 22.0, 2)
	)
	center.add_child(_confirm_card)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 14)
	_confirm_card.add_child(cvbox)

	var ctitle := Label.new()
	ctitle.text = "СБРОСИТЬ ПРОГРЕСС?"
	ctitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctitle.add_theme_font_size_override("font_size", 21)
	ctitle.add_theme_color_override("font_color", Color(1.0, 0.72, 0.72, 1.0))
	cvbox.add_child(ctitle)

	var cdesc := Label.new()
	cdesc.text = "Все монеты, улучшения, открытые печки, помощники и расчищенный снег будут удалены безвозвратно."
	cdesc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cdesc.add_theme_font_size_override("font_size", 15)
	cdesc.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
	cvbox.add_child(cdesc)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	cvbox.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Отмена"
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.custom_minimum_size = Vector2(0.0, 48.0)
	UiTheme.style_button(cancel_btn, "glass", 14, 17)
	cancel_btn.pressed.connect(_on_cancel_reset)
	btn_row.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.name = "ConfirmResetButton"
	confirm_btn.text = "Да, сбросить"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(0.0, 48.0)
	UiTheme.style_button(confirm_btn, "danger", 14, 17)
	confirm_btn.pressed.connect(_on_confirm_reset)
	btn_row.add_child(confirm_btn)

	_sync_toggle_buttons()


func _sync_toggle_buttons() -> void:
	if _sound_btn != null:
		_sound_btn.text = "♪ Звук: ВКЛ" if _sound_enabled else "× Звук: ВЫКЛ"
		UiTheme.style_button(_sound_btn, "cyan" if _sound_enabled else "glass", 14, 17)
	if _haptics_btn != null:
		_haptics_btn.text = "◆ Вибрация: ВКЛ" if _haptics_enabled else "◇ Вибрация: ВЫКЛ"
		UiTheme.style_button(_haptics_btn, "mint" if _haptics_enabled else "glass", 14, 17)
	if _cycle_btn != null:
		_cycle_btn.text = "● Цикл дня/ночи: ВКЛ" if _cycle_enabled else "■ Цикл дня/ночи: ПАУЗА"
		UiTheme.style_button(_cycle_btn, "cyan" if _cycle_enabled else "glass", 14, 17)
	if _phase_btn != null:
		_phase_btn.text = "✦ Время суток: %s (сменить)" % _phase_label
		UiTheme.style_button(_phase_btn, "glass", 14, 17)
	_sync_resolution_ui()


func _sync_resolution_ui() -> void:
	if _res_slider != null:
		_suppress_slider_signal = true
		_res_slider.value = float(_resolution_pct)
		_suppress_slider_signal = false
	if _res_label != null:
		var win_sz: Vector2i = DisplayServer.window_get_size()
		if win_sz.x <= 0 or win_sz.y <= 0:
			win_sz = Vector2i(1280, 720)
		var eff_w: int = maxi(int(round(float(win_sz.x) * float(_resolution_pct) / 100.0)), 320)
		var eff_h: int = maxi(int(round(float(win_sz.y) * float(_resolution_pct) / 100.0)), 180)
		_res_label.text = "Разрешение 3D: %d%% (%dx%d)" % [_resolution_pct, eff_w, eff_h]


func _apply_resolution_pct(new_pct: int) -> void:
	var clamped: int = clampi(new_pct, RES_MIN_PCT, RES_MAX_PCT)
	if clamped == _resolution_pct:
		_sync_resolution_ui()
		return
	_resolution_pct = clamped
	_sync_resolution_ui()
	resolution_scale_changed.emit(_resolution_pct)


func _on_res_slider_changed(val: float) -> void:
	if _suppress_slider_signal:
		return
	_apply_resolution_pct(int(round(val)))


func _on_sound_pressed() -> void:
	_sound_enabled = not _sound_enabled
	_sync_toggle_buttons()
	sound_toggled.emit(_sound_enabled)


func _on_haptics_pressed() -> void:
	_haptics_enabled = not _haptics_enabled
	_sync_toggle_buttons()
	haptics_toggled.emit(_haptics_enabled)


func _on_cycle_pressed() -> void:
	_cycle_enabled = not _cycle_enabled
	_sync_toggle_buttons()
	cycle_toggled.emit(_cycle_enabled)


func _on_phase_pressed() -> void:
	phase_advanced.emit()


func _on_reset_requested() -> void:
	if _main_card != null:
		_main_card.visible = false
	if _confirm_card != null:
		_confirm_card.visible = true


func _on_cancel_reset() -> void:
	if _confirm_card != null:
		_confirm_card.visible = false
	if _main_card != null:
		_main_card.visible = true


func _on_confirm_reset() -> void:
	visible = false
	reset_progress_confirmed.emit()
