class_name UpgradePanel
extends PanelContainer
## Compact HUD upgrade menu reachable anywhere on the map (station radius replaces trailer).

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
	&"station_radius": "Зона станций",
	&"helper_hire": "Робот-пылесос",
	&"helper_upgrade": "Навык помощника",
}

var _config: UpgradeConfig = null
var _max_helpers: int = 1
var _coins: int = 0
var _levels: Dictionary = {}
var _rows: Dictionary = {}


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
		var cur_lvl: int = int(levels.get(branch_id, 1))
		var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
		if cost >= 0 and coins >= cost:
			return true
	return false


func _build_ui() -> void:
	custom_minimum_size = Vector2(460.0, 0.0)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "Улучшения"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(96.0, 40.0)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	for branch_id in BRANCH_ORDER:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vbox.add_child(row)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 17)
		row.add_child(info)

		var buy_btn := Button.new()
		buy_btn.custom_minimum_size = Vector2(148.0, 44.0)
		buy_btn.add_theme_font_size_override("font_size", 16)
		buy_btn.pressed.connect(_on_buy_pressed.bind(branch_id))
		row.add_child(buy_btn)

		_rows[branch_id] = {
			"info": info,
			"button": buy_btn,
		}


func _refresh_row(branch_id: StringName) -> void:
	if not _rows.has(branch_id):
		return
	var row_dict: Dictionary = _rows[branch_id]
	var info: Label = row_dict["info"] as Label
	var btn: Button = row_dict["button"] as Button

	var cur_lvl: int = int(_levels.get(branch_id, 0))
	var max_lvl: int = _config.get_max_level(branch_id, _max_helpers)
	var cost: int = _config.get_next_upgrade_cost(branch_id, cur_lvl, _max_helpers)
	var title: String = String(BRANCH_TITLES.get(branch_id, String(branch_id)))

	if branch_id == UpgradeConfig.BRANCH_BLOWER and cur_lvl == 0:
		info.text = "%s (не куплен)" % title
	elif branch_id == UpgradeConfig.BRANCH_SHOVEL:
		info.text = "%s (%.2fм) · Ур. %d/%d" % [title, _config.get_shovel_width(cur_lvl), cur_lvl, max_lvl]
	elif branch_id == UpgradeConfig.BRANCH_BLOWER:
		info.text = "%s (%.2fм) · Ур. %d/%d" % [title, _config.get_blower_width(cur_lvl), cur_lvl, max_lvl]
	else:
		info.text = "%s · Ур. %d/%d" % [title, cur_lvl, max_lvl]

	var helpers_hired: int = int(_levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0))
	if branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE and helpers_hired <= 0:
		btn.text = "Наймите помощника"
		btn.disabled = true
		return

	if cost < 0 or cur_lvl >= max_lvl:
		btn.text = "МАКС"
		btn.disabled = true
	else:
		var verb: String = "Купить " if (branch_id == UpgradeConfig.BRANCH_BLOWER and cur_lvl == 0) else ""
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
