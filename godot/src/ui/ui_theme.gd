class_name UiTheme
extends RefCounted
## Cohesive Nordic Frosted-Glass UI design system for Snow Cleaners (Godot 4.8 Mobile).
## Provides consistent rounded glass panels, crisp borders, soft shadows, and styled buttons.

const COL_GLASS_BG := Color(0.06, 0.11, 0.19, 0.84)
const COL_GLASS_CARD := Color(0.10, 0.16, 0.27, 0.88)
const COL_GLASS_BORDER := Color(0.76, 0.90, 1.0, 0.34)
const COL_SHADOW := Color(0.01, 0.03, 0.07, 0.42)

const COL_TEXT_PRIMARY := Color(0.95, 0.98, 1.0, 1.0)
const COL_TEXT_MUTED := Color(0.72, 0.83, 0.95, 0.90)

const COL_GOLD := Color(0.98, 0.78, 0.26, 1.0)
const COL_GOLD_BG := Color(0.86, 0.60, 0.12, 0.95)
const COL_GOLD_HOVER := Color(0.96, 0.70, 0.18, 1.0)
const COL_GOLD_PRESSED := Color(0.72, 0.48, 0.08, 1.0)

const COL_CYAN := Color(0.28, 0.78, 0.98, 1.0)
const COL_CYAN_BG := Color(0.14, 0.46, 0.72, 0.92)
const COL_CYAN_HOVER := Color(0.20, 0.56, 0.84, 0.98)

const COL_MINT := Color(0.24, 0.86, 0.56, 1.0)
const COL_MINT_BG := Color(0.13, 0.54, 0.38, 0.92)

const COL_DANGER := Color(0.92, 0.32, 0.36, 1.0)
const COL_DANGER_BG := Color(0.68, 0.18, 0.22, 0.94)
const COL_DANGER_HOVER := Color(0.82, 0.24, 0.28, 1.0)


static func make_glass_panel(
	radius: int = 16,
	border_color: Color = COL_GLASS_BORDER,
	bg_color: Color = COL_GLASS_BG,
	pad_x: float = 14.0,
	pad_y: float = 10.0,
	border_width: int = 2
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_color = COL_SHADOW
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0.0, 3.0)
	return sb


static func style_button(
	btn: Button,
	variant: String = "glass",
	radius: int = 14,
	font_size: int = 17
) -> void:
	if btn == null:
		return
	btn.add_theme_font_size_override("font_size", font_size)
	btn.focus_mode = Control.FOCUS_NONE

	var bg_n := Color(0.13, 0.21, 0.34, 0.90)
	var bg_h := Color(0.19, 0.29, 0.44, 0.96)
	var bg_p := Color(0.09, 0.15, 0.25, 0.95)
	var bdr := COL_GLASS_BORDER
	var txt := COL_TEXT_PRIMARY

	match variant:
		"gold":
			bg_n = COL_GOLD_BG
			bg_h = COL_GOLD_HOVER
			bg_p = COL_GOLD_PRESSED
			bdr = Color(1.0, 0.90, 0.52, 0.85)
			txt = Color(0.10, 0.07, 0.02, 1.0)
		"cyan":
			bg_n = COL_CYAN_BG
			bg_h = COL_CYAN_HOVER
			bg_p = Color(0.10, 0.36, 0.58, 0.95)
			bdr = Color(0.62, 0.90, 1.0, 0.78)
		"mint":
			bg_n = COL_MINT_BG
			bg_h = Color(0.18, 0.66, 0.46, 0.98)
			bg_p = Color(0.10, 0.42, 0.29, 0.95)
			bdr = Color(0.56, 0.98, 0.76, 0.78)
		"danger":
			bg_n = COL_DANGER_BG
			bg_h = COL_DANGER_HOVER
			bg_p = Color(0.52, 0.12, 0.16, 0.96)
			bdr = Color(1.0, 0.64, 0.66, 0.75)

	var sb_n := make_glass_panel(radius, bdr, bg_n, 14.0, 8.0, 2)
	var sb_h := make_glass_panel(radius, bdr.lightened(0.18), bg_h, 14.0, 8.0, 2)
	var sb_p := make_glass_panel(radius, bdr, bg_p, 14.0, 8.0, 2)
	sb_p.shadow_size = 3
	var sb_d := make_glass_panel(radius, Color(0.45, 0.55, 0.68, 0.24), Color(0.10, 0.14, 0.21, 0.58), 14.0, 8.0, 1)
	sb_d.shadow_size = 0

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("disabled", sb_d)
	btn.add_theme_color_override("font_color", txt)
	btn.add_theme_color_override("font_hover_color", txt)
	btn.add_theme_color_override("font_pressed_color", txt)
	btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.70, 0.80, 0.65))


static func style_progress_bar(bar: ProgressBar, fill_color: Color = COL_CYAN, radius: int = 8) -> void:
	if bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.06, 0.12, 0.75)
	bg.border_color = Color(0.68, 0.85, 1.0, 0.28)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(radius)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(maxi(radius - 1, 2))

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
