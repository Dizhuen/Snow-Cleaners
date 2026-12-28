class_name SettingsModal
extends Control
## Redesigned Nordic Frosted-Glass Settings & Reset Progress modal with 2-step reset confirmation.

signal sound_toggled(enabled: bool)
signal haptics_toggled(enabled: bool)
signal cycle_toggled(enabled: bool)
signal phase_advanced()
signal reset_progress_confirmed()
signal closed()

var _sound_enabled: bool = true
var _haptics_enabled: bool = true
var _cycle_enabled: bool = true
var _phase_label: String = "День"

var _main_card: PanelContainer = null
var _confirm_card: PanelContainer = null
var _sound_btn: Button = null
var _haptics_btn: Button = null
var _cycle_btn: Button = null
var _phase_btn: Button = null


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func open_modal(sound_on: bool, haptics_on: bool, cycle_on: bool = true, phase_name: String = "День") -> void:
	_sound_enabled = sound_on
	_haptics_enabled = haptics_on
	_cycle_enabled = cycle_on
	_phase_label = phase_name
	_sync_toggle_buttons()
	if _main_card != null:
		_main_card.visible = true
	if _confirm_card != null:
		_confirm_card.visible = false
	visible = true


func set_phase_name(phase_name: String) -> void:
	_phase_label = phase_name
	_sync_toggle_buttons()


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
	_main_card.custom_minimum_size = Vector2(400.0, 0.0)
	_main_card.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(22, Color(0.75, 0.90, 1.0, 0.45), Color(0.05, 0.10, 0.18, 0.95), 24.0, 20.0, 2)
	)
	center.add_child(_main_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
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
	_sound_btn.custom_minimum_size = Vector2(0.0, 48.0)
	_sound_btn.pressed.connect(_on_sound_pressed)
	vbox.add_child(_sound_btn)

	_haptics_btn = Button.new()
	_haptics_btn.custom_minimum_size = Vector2(0.0, 48.0)
	_haptics_btn.pressed.connect(_on_haptics_pressed)
	vbox.add_child(_haptics_btn)

	_cycle_btn = Button.new()
	_cycle_btn.custom_minimum_size = Vector2(0.0, 48.0)
	_cycle_btn.pressed.connect(_on_cycle_pressed)
	vbox.add_child(_cycle_btn)

	_phase_btn = Button.new()
	_phase_btn.custom_minimum_size = Vector2(0.0, 48.0)
	_phase_btn.pressed.connect(_on_phase_pressed)
	vbox.add_child(_phase_btn)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 6.0)
	vbox.add_child(spacer)

	var reset_btn := Button.new()
	reset_btn.name = "ResetProgressButton"
	reset_btn.text = "Сбросить прогресс"
	reset_btn.custom_minimum_size = Vector2(0.0, 48.0)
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
