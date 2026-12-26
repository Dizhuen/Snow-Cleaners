class_name OnboardingHint
extends PanelContainer
## Four-step isolation onboarding banner (<= 12 words per step, docs/GDD.md).

const STEP_TEXTS: PackedStringArray = [
	"Ведите джойстик — снег убирается сам",
	"Подойдите к прицепу и выгрузите снег",
	"Голубой наст — для лопаты. Откопайте парящий люк",
	"Прицепите прицеп, чтобы подвезти его ближе",
]

var current_step: int = 0
var _label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 18)
	margin.add_child(_label)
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
		_label.text = STEP_TEXTS[current_step]
