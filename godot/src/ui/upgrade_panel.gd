class_name UpgradePanel
extends PanelContainer
## Redesigned 3-tab Nordic Frosted-Glass upgrade modal for the 10-branch 224x224m open-world progression.

signal upgrade_purchased(branch_id: StringName, new_level: int)
signal closed()

const TAB_TOOLS: int = 0
const TAB_CHARACTER: int = 1
const TAB_AUTOMATION: int = 2

const TAB_NAMES: PackedStringArray = ["Инструменты", "Персонаж", "Печки и Роботы"]

const TAB_BRANCHES: Array = [
	[
		UpgradeConfig.BRANCH_SHOVEL,
		UpgradeConfig.BRANCH_BLOWER,
		UpgradeConfig.BRANCH_CRUST_BREAKER,
	],
	[
		UpgradeConfig.BRANCH_BACKPACK,
		UpgradeConfig.BRANCH_MOVE_SPEED,
		UpgradeConfig.BRANCH_SNOW_VALUE,
		UpgradeConfig.BRANCH_UNLOAD_SPEED,
	],
	[
		UpgradeConfig.BRANCH_STATION_RADIUS,
		UpgradeConfig.BRANCH_HELPER_HIRE,
		UpgradeConfig.BRANCH_HELPER_UPGRADE,
	],
]

const ALL_BRANCHES: Array[StringName] = [
	UpgradeConfig.BRANCH_SHOVEL,
	UpgradeConfig.BRANCH_BLOWER,
	UpgradeConfig.BRANCH_CRUST_BREAKER,
	UpgradeConfig.BRANCH_BACKPACK,
	UpgradeConfig.BRANCH_MOVE_SPEED,
	UpgradeConfig.BRANCH_SNOW_VALUE,
	UpgradeConfig.BRANCH_UNLOAD_SPEED,
	UpgradeConfig.BRANCH_STATION_RADIUS,
	UpgradeConfig.BRANCH_HELPER_HIRE,
	UpgradeConfig.BRANCH_HELPER_UPGRADE,
]

const BRANCH_TITLES: Dictionary = {
	&"shovel": "Лопата",
	&"blower": "Снегоуборщик",
	&"crust_breaker": "Ледоруб и тяга",
	&"backpack": "Рюкзак",
	&"move_speed": "Зимние ботинки",
	&"snow_value": "Цена снега",
	&"unload_speed": "Турбо-выгрузка",
	&"station_radius": "Зона печек",
	&"helper_hire": "Робот-помощник",
	&"helper_upgrade": "Навык роботов",
}

const BRANCH_ICONS: Dictionary = {
	&"shovel": "⛏",
	&"blower": "❄",
	&"crust_breaker": "⚡",
	&"backpack": "🎒",
	&"move_speed": "👢",
	&"snow_value": "💰",
	&"unload_speed": "🌀",
	&"station_radius": "🔥",
	&"helper_hire": "🤖",
	&"helper_upgrade": "⚙",
}

var _config: UpgradeConfig = null
var _max_helpers: int = 6
var _coins: int = 0
var _levels: Dictionary = {}
var _rows: Dictionary = {}
var _tab_buttons: Array[Button] = []
var _active_tab: int = TAB_TOOLS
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
	for branch_id in ALL_BRANCHES:
		_refresh_row(branch_id)
	_refresh_tab_badges()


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
	for branch_id in ALL_BRANCHES:
		if _is_branch_affordable(branch_id, coins, levels):
			return true
	return false


func _is_branch_affordable(branch_id: StringName, coins: int, levels: Dictionary) -> bool:
	var helpers_hired: int = int(levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0))
	if branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE and helpers_hired <= 0:
		return false
	var default_lvl: int = 0 if (branch_id == UpgradeConfig.BRANCH_BLOWER or branch_id == UpgradeConfig.BRANCH_HELPER_HIRE) else 1
	var cur_lvl: int = int(levels.get(branch_id, default_lvl))
	var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
	return cost >= 0 and coins >= cost


func _build_ui() -> void:
	custom_minimum_size = Vector2(590.0, 0.0)
	add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(22, Color(0.75, 0.90, 1.0, 0.44), Color(0.05, 0.10, 0.18, 0.95), 22.0, 18.0, 2)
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
		UiTheme.make_glass_panel(12, Color(0.98, 0.80, 0.30, 0.72), Color(0.16, 0.13, 0.05, 0.88), 14.0, 6.0, 1)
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

	# 3 Category Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tab_row)
	_tab_buttons.clear()
	for i in range(TAB_NAMES.size()):
		var tb := Button.new()
		tb.text = TAB_NAMES[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0.0, 40.0)
		tb.pressed.connect(_select_tab.bind(i))
		tab_row.add_child(tb)
		_tab_buttons.append(tb)

	# Build all 10 cards (shown/hidden by active tab)
	for tab_idx in range(TAB_BRANCHES.size()):
		for branch_id in TAB_BRANCHES[tab_idx]:
			var card := PanelContainer.new()
			card.add_theme_stylebox_override(
				"panel",
				UiTheme.make_glass_panel(14, Color(0.70, 0.86, 1.0, 0.24), UiTheme.COL_GLASS_CARD, 14.0, 10.0, 1)
			)
			vbox.add_child(card)

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			card.add_child(row)

			var info_col := VBoxContainer.new()
			info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_col.add_theme_constant_override("separation", 4)
			row.add_child(info_col)

			var title_row := HBoxContainer.new()
			title_row.add_theme_constant_override("separation", 8)
			info_col.add_child(title_row)

			var name_lbl := Label.new()
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.add_theme_font_size_override("font_size", 16)
			name_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
			title_row.add_child(name_lbl)

			var lvl_lbl := Label.new()
			lvl_lbl.add_theme_font_size_override("font_size", 14)
			lvl_lbl.add_theme_color_override("font_color", UiTheme.COL_CYAN)
			title_row.add_child(lvl_lbl)

			var stat_lbl := Label.new()
			stat_lbl.add_theme_font_size_override("font_size", 13)
			stat_lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_MUTED)
			info_col.add_child(stat_lbl)

			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(0.0, 7.0)
			bar.max_value = 100.0
			bar.show_percentage = false
			UiTheme.style_progress_bar(bar, UiTheme.COL_CYAN, 3)
			info_col.add_child(bar)

			var buy_btn := Button.new()
			buy_btn.custom_minimum_size = Vector2(146.0, 46.0)
			UiTheme.style_button(buy_btn, "gold", 12, 16)
			buy_btn.pressed.connect(_on_buy_pressed.bind(branch_id))
			row.add_child(buy_btn)

			_rows[branch_id] = {
				"card": card,
				"tab": tab_idx,
				"name": name_lbl,
				"level": lvl_lbl,
				"stat": stat_lbl,
				"bar": bar,
				"button": buy_btn,
			}

	_select_tab(TAB_TOOLS)


func _select_tab(tab_idx: int) -> void:
	_active_tab = clampi(tab_idx, 0, TAB_NAMES.size() - 1)
	for branch_id in _rows.keys():
		var rd: Dictionary = _rows[branch_id]
		var card: PanelContainer = rd["card"] as PanelContainer
		if card != null:
			card.visible = (int(rd["tab"]) == _active_tab)
	for i in range(_tab_buttons.size()):
		UiTheme.style_button(_tab_buttons[i], "cyan" if i == _active_tab else "glass", 12, 15)
	_refresh_tab_badges()


func _refresh_tab_badges() -> void:
	for i in range(_tab_buttons.size()):
		var tb: Button = _tab_buttons[i]
		var any_afford: bool = false
		if _config != null:
			for bid in TAB_BRANCHES[i]:
				if _is_branch_affordable(bid, _coins, _levels):
					any_afford = true
					break
		tb.text = ("★ " if any_afford else "") + TAB_NAMES[i]


func _format_branch_stat(branch_id: StringName, cur_lvl: int, max_lvl: int) -> String:
	var nxt: int = mini(cur_lvl + 1, max_lvl)
	var is_max: bool = cur_lvl >= max_lvl
	match branch_id:
		UpgradeConfig.BRANCH_SHOVEL:
			return "Ширина: %.2f м%s" % [_config.get_shovel_width(cur_lvl), "" if is_max else " → %.2f м" % _config.get_shovel_width(nxt)]
		UpgradeConfig.BRANCH_BLOWER:
			if cur_lvl == 0:
				return "Автосбор рыхлого снега (%.2f м)" % _config.get_blower_width(1)
			return "Ширина: %.2f м%s" % [_config.get_blower_width(cur_lvl), "" if is_max else " → %.2f м" % _config.get_blower_width(nxt)]
		UpgradeConfig.BRANCH_CRUST_BREAKER:
			var dr_c: int = int(round(_config.get_snow_drag_reduction(cur_lvl) * 100.0))
			var dr_n: int = int(round(_config.get_snow_drag_reduction(nxt) * 100.0))
			return "Наст ×%.1f · Анти-вязкость %d%%%s" % [_config.get_crust_damage_mult(cur_lvl), dr_c, "" if is_max else " → %d%%" % dr_n]
		UpgradeConfig.BRANCH_BACKPACK:
			return "Вместимость: %d%s" % [int(round(_config.get_backpack_capacity(cur_lvl))), "" if is_max else " → %d" % int(round(_config.get_backpack_capacity(nxt)))]
		UpgradeConfig.BRANCH_MOVE_SPEED:
			return "Скорость: %.1f м/с%s" % [_config.get_player_move_speed(cur_lvl), "" if is_max else " → %.1f м/с" % _config.get_player_move_speed(nxt)]
		UpgradeConfig.BRANCH_SNOW_VALUE:
			return "Доход со снега: ×%.2f%s" % [_config.get_snow_value_mult(cur_lvl), "" if is_max else " → ×%.2f" % _config.get_snow_value_mult(nxt)]
		UpgradeConfig.BRANCH_UNLOAD_SPEED:
			return "Сдача: %d/с · Бонус +%d%%%s" % [
				int(round(_config.get_unload_rate(cur_lvl))),
				int(round((_config.get_unload_full_bonus(cur_lvl) - 1.0) * 100.0)),
				"" if is_max else " → %d/с" % int(round(_config.get_unload_rate(nxt))),
			]
		UpgradeConfig.BRANCH_STATION_RADIUS:
			var r_c: float = _config.station_base_unload_radius + _config.get_station_radius_bonus(cur_lvl)
			var r_n: float = _config.station_base_unload_radius + _config.get_station_radius_bonus(nxt)
			return "Радиус печек: %.1f м%s" % [r_c, "" if is_max else " → %.1f м" % r_n]
		UpgradeConfig.BRANCH_HELPER_HIRE:
			return "Автономные роботы на карте: %d/%d" % [cur_lvl, max_lvl]
		UpgradeConfig.BRANCH_HELPER_UPGRADE:
			return "Объём %d · Скор. %.1f м/с%s" % [
				int(round(_config.get_helper_backpack_capacity(cur_lvl))),
				_config.get_helper_move_speed(cur_lvl),
				"" if is_max else " → %d" % int(round(_config.get_helper_backpack_capacity(nxt))),
			]
	return ""


func _refresh_row(branch_id: StringName) -> void:
	if not _rows.has(branch_id):
		return
	var rd: Dictionary = _rows[branch_id]
	var name_lbl: Label = rd["name"] as Label
	var lvl_lbl: Label = rd["level"] as Label
	var stat_lbl: Label = rd["stat"] as Label
	var bar: ProgressBar = rd["bar"] as ProgressBar
	var btn: Button = rd["button"] as Button

	var default_lvl: int = 0 if (branch_id == UpgradeConfig.BRANCH_BLOWER or branch_id == UpgradeConfig.BRANCH_HELPER_HIRE) else 1
	var cur_lvl: int = int(_levels.get(branch_id, default_lvl))
	var max_lvl: int = maxi(_config.get_max_level(branch_id, _max_helpers), 1)
	var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
	var icon: String = String(BRANCH_ICONS.get(branch_id, "•"))
	var title: String = String(BRANCH_TITLES.get(branch_id, String(branch_id)))

	name_lbl.text = "%s %s" % [icon, title]
	lvl_lbl.text = "Не куплен" if (branch_id == UpgradeConfig.BRANCH_BLOWER and cur_lvl == 0) else "Ур. %d/%d" % [cur_lvl, max_lvl]
	stat_lbl.text = _format_branch_stat(branch_id, cur_lvl, max_lvl)
	bar.value = clampf(float(cur_lvl) / float(max_lvl) * 100.0, 0.0, 100.0)

	var helpers_hired: int = int(_levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0))
	if branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE and helpers_hired <= 0:
		btn.text = "Нужен робот"
		btn.disabled = true
		return

	if cost < 0 or cur_lvl >= max_lvl:
		btn.text = "МАКС"
		btn.disabled = true
		UiTheme.style_progress_bar(bar, UiTheme.COL_MINT, 3)
	else:
		var verb: String = "Открыть " if (branch_id == UpgradeConfig.BRANCH_BLOWER and cur_lvl == 0) else "● "
		btn.text = "%s%s" % [verb, NumberFormatter.format_compact(float(cost), 1)]
		btn.disabled = _coins < cost


func _on_buy_pressed(branch_id: StringName) -> void:
	if _config == null:
		return
	var default_lvl: int = 0 if (branch_id == UpgradeConfig.BRANCH_BLOWER or branch_id == UpgradeConfig.BRANCH_HELPER_HIRE) else 1
	var cur_lvl: int = int(_levels.get(branch_id, default_lvl))
	var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
	if cost < 0 or _coins < cost:
		return
	upgrade_purchased.emit(branch_id, cur_lvl + 1)
