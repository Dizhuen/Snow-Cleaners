class_name OnboardingHint
extends PanelContainer
## Redesigned Nordic Frosted-Glass floating four-step onboarding pill.
## Automatically dismisses final step after 10s or crust break, and hides while modals are open.

const STEP_TEXTS: PackedStringArray = [
	"Ведите джойстик — снег убирается сам",
	"Зайдите в круг печки, чтобы выгрузить снег",
	"Подойдите к закрытой печке и нажмите на неё",
	"Голубой наст — для лопаты. Прокачайте снаряжение!",
]
const FINAL_STEP_AUTOHIDE_SEC: float = 10.0

var current_step: int = 0
var _label: Label = null
var _modal_suppressed: bool = false
var _final_step_timer: float = 0.0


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


func _process(delta: float) -> void:
	if current_step == STEP_TEXTS.size() - 1 and not _modal_suppressed:
		_final_step_timer += delta
		if _final_step_timer >= FINAL_STEP_AUTOHIDE_SEC:
			advance_to(STEP_TEXTS.size())


func reset_onboarding() -> void:
	current_step = 0
	_final_step_timer = 0.0
	_update_visibility()
	_refresh_text()


func advance_to(step_idx: int) -> void:
	if step_idx <= current_step:
		return
	current_step = step_idx
	if current_step == STEP_TEXTS.size() - 1:
		_final_step_timer = 0.0
	_update_visibility()
	_refresh_text()


func set_modal_suppressed(suppressed: bool) -> void:
	_modal_suppressed = suppressed
	_update_visibility()


func is_completed() -> bool:
	return current_step >= STEP_TEXTS.size()


func _update_visibility() -> void:
	visible = (current_step < STEP_TEXTS.size()) and not _modal_suppressed


func _refresh_text() -> void:
	if _label != null and current_step >= 0 and current_step < STEP_TEXTS.size():
		_label.text = "%d/%d · %s" % [current_step + 1, STEP_TEXTS.size(), STEP_TEXTS[current_step]]
