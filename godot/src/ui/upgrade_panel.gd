class_name UpgradePanel
extends PanelContainer
## Redesigned Nordic Frosted-Glass upgrade modal with individual cards, level bars, and coin header.

signal upgrade_purchased(branch_id: StringName, new_level: int)
signal closed()

const BRANCH_ORDER: Array[StringName] = [
	UpgradeConfig.BRANCH_SHOVEL,
	UpgradeConfig.BRANCH_BLOWER,
	UpgradeConfig.BRANCH_BACKPACK,
	UpgradeConfig.BRANCH_STATION_RADIUS,
	UpgradeConfig.BRANCH_HELPER_HIRE,
	UpgradeConfig.BRANCH_HELPER_UPGRADE,
]

const BRANCH_TITLES: Dictionary = {
	&"shovel": "Лопата",
	&"blower": "Снегоуборщик",
	&"backpack": "Рюкзак",
	&"station_radius": "Зона печек",
	&"helper_hire": "Робот-помощник",
	&"helper_upgrade": "Навык роботов",
}

const BRANCH_ICONS: Dictionary = {
	&"shovel": "⛏",
	&"blower": "❄",
	&"backpack": "🎒",
	&"station_radius": "🔥",
	&"helper_hire": "🤖",
	&"helper_upgrade": "⚡",
}

var _config: UpgradeConfig = null
var _max_helpers: int = 1
var _coins: int = 0
var _levels: Dictionary = {}
var _rows: Dictionary = {}
var _header_coins_lbl: Label = null


func _ready() -> void:
	visible = false
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		close_panel()
		get_viewport().set_input_as_handled()


func configure(config: UpgradeConfig, max_helpers: int) -> void:
	_config = config if config != null else UpgradeConfig.new()
	_max_helpers = max_helpers


func refresh(coins: int, levels: Dictionary) -> void:
	_coins = coins
	_levels = levels.duplicate()
	if _header_coins_lbl != null:
		_header_coins_lbl.text = "● %s" % NumberFormatter.format_compact(float(_coins), 1)
	if _config == null:
		return
	for branch_id in BRANCH_ORDER:
		_refresh_row(branch_id)


func open_panel() -> void:
	visible = true


func close_panel() -> void:
	visible = false
	closed.emit()


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func has_affordable_upgrade(coins: int, levels: Dictionary) -> bool:
	if _config == null:
		return false
	var helpers_hired: int = int(levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0))
	for branch_id in BRANCH_ORDER:
		if branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE and helpers_hired <= 0:
			continue
		var cur_lvl: int = int(levels.get(branch_id, 0))
		var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
		if cost >= 0 and coins >= cost:
			return true
	return false


func _build_ui() -> void:
	custom_minimum_size = Vector2(560.0, 0.0)
	add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(22, Color(0.75, 0.90, 1.0, 0.44), Color(0.05, 0.10, 0.18, 0.94), 22.0, 18.0, 2)
	)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	add_child(vbox)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "УЛУЧШЕНИЯ"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
	header.add_child(title)

	var coin_pill := PanelContainer.new()
	coin_pill.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(12, Color(0.98, 0.80, 0.30, 0.72), Color(0.16, 0.13, 0.05, 0.86), 12.0, 5.0, 1)
	)
	_header_coins_lbl = Label.new()
	_header_coins_lbl.text = "● 0"
	_header_coins_lbl.add_theme_font_size_override("font_size", 18)
	_header_coins_lbl.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	coin_pill.add_child(_header_coins_lbl)
	header.add_child(coin_pill)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44.0, 44.0)
	UiTheme.style_button(close_btn, "glass", 12, 18)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# Cards container
	for branch_id in BRANCH_ORDER:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			UiTheme.make_glass_panel(14, Color(0.70, 0.86, 1.0, 0.22), UiTheme.COL_GLASS_CARD, 14.0, 10.0, 1)
		)
		vbox.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 5)
		row.add_child(info_col)

		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 8)
		info_col.add_child(title_row)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 17)
		name_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
		title_row.add_child(name_lbl)

		var lvl_lbl := Label.new()
		lvl_lbl.add_theme_font_size_override("font_size", 14)
		lvl_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
		title_row.add_child(lvl_lbl)

		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0.0, 8.0)
		bar.max_value = 100.0
		bar.show_percentage = false
		UiTheme.style_progress_bar(bar, UiTheme.COL_CYAN, 4)
		info_col.add_child(bar)

		var buy_btn := Button.new()
		buy_btn.custom_minimum_size = Vector2(142.0, 44.0)
		UiTheme.style_button(buy_btn, "gold", 12, 16)
		buy_btn.pressed.connect(_on_buy_pressed.bind(branch_id))
		row.add_child(buy_btn)

		_rows[branch_id] = {
			"name": name_lbl,
			"level": lvl_lbl,
			"bar": bar,
			"button": buy_btn,
		}


func _refresh_row(branch_id: StringName) -> void:
	if not _rows.has(branch_id):
		return
	var row_dict: Dictionary = _rows[branch_id]
	var name_lbl: Label = row_dict["name"] as Label
	var lvl_lbl: Label = row_dict["level"] as Label
	var bar: ProgressBar = row_dict["bar"] as ProgressBar
	var btn: Button = row_dict["button"] as Button

	var cur_lvl: int = int(_levels.get(branch_id, 0))
	var max_lvl: int = maxi(_config.get_max_level(branch_id, _max_helpers), 1)
	var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
	var icon: String = String(BRANCH_ICONS.get(branch_id, "•"))
	var title: String = String(BRANCH_TITLES.get(branch_id, String(branch_id)))

	if branch_id == UpgradeConfig.BRANCH_BLOWER and cur_lvl == 0:
		name_lbl.text = "%s %s" % [icon, title]
		lvl_lbl.text = "Не куплен"
	elif branch_id == UpgradeConfig.BRANCH_SHOVEL:
		name_lbl.text = "%s %s (%.2fм)" % [icon, title, _config.get_shovel_width(cur_lvl)]
		lvl_lbl.text = "Ур. %d/%d" % [cur_lvl, max_lvl]
	elif branch_id == UpgradeConfig.BRANCH_BLOWER:
		name_lbl.text = "%s %s (%.2fм)" % [icon, title, _config.get_blower_width(cur_lvl)]
		lvl_lbl.text = "Ур. %d/%d" % [cur_lvl, max_lvl]
	else:
		name_lbl.text = "%s %s" % [icon, title]
		lvl_lbl.text = "Ур. %d/%d" % [cur_lvl, max_lvl]

	bar.value = clampf(float(cur_lvl) / float(max_lvl) * 100.0, 0.0, 100.0)

	var helpers_hired: int = int(_levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0))
	if branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE and helpers_hired <= 0:
		btn.text = "Нужен робот"
		btn.disabled = true
		return

	if cost < 0 or cur_lvl >= max_lvl:
		btn.text = "МАКС"
		btn.disabled = true
		UiTheme.style_progress_bar(bar, UiTheme.COL_MINT, 4)
	else:
		var verb: String = "Открыть " if (branch_id == UpgradeConfig.BRANCH_BLOWER and cur_lvl == 0) else "● "
		btn.text = "%s%s" % [verb, NumberFormatter.format_compact(float(cost), 1)]
		btn.disabled = _coins < cost


func _on_buy_pressed(branch_id: StringName) -> void:
	if _config == null:
		return
	var cur_lvl: int = int(_levels.get(branch_id, 0))
	var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
	if cost < 0 or _coins < cost:
		return
	upgrade_purchased.emit(branch_id, cur_lvl + 1)
