class_name OnboardingHint
extends PanelContainer
## Redesigned Nordic Frosted-Glass floating four-step onboarding pill.

const STEP_TEXTS: PackedStringArray = [
	"Ведите джойстик — снег убирается сам",
	"Зайдите в круг печки, чтобы выгрузить снег",
	"Подойдите к закрытой печке и нажмите на неё",
	"Голубой наст — для лопаты. Прокачайте снаряжение!",
]

var current_step: int = 0
var _label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(14, Color(0.50, 0.84, 1.0, 0.45), Color(0.06, 0.12, 0.21, 0.80), 18.0, 8.0, 1)
	)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
	add_child(_label)
	reset_onboarding()


func reset_onboarding() -> void:
	current_step = 0
	visible = true
	_refresh_text()


func advance_to(step_idx: int) -> void:
	if step_idx <= current_step:
		return
	current_step = step_idx
	if current_step >= STEP_TEXTS.size():
		visible = false
	else:
		visible = true
		_refresh_text()


func is_completed() -> bool:
	return current_step >= STEP_TEXTS.size()


func _refresh_text() -> void:
	if _label != null and current_step >= 0 and current_step < STEP_TEXTS.size():
		_label.text = "%d/%d · %s" % [current_step + 1, STEP_TEXTS.size(), STEP_TEXTS[current_step]]
