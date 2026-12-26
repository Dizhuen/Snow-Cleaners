class_name FleetAssignmentPanel
extends PanelContainer
## Mobile-friendly UI panel for hiring helper bots (5 archetypes) and assigning them
## across unlocked open-world districts (M3).

signal helper_hired(type_id: StringName, district_id: StringName)
signal helper_reassigned(helper_uid: int, district_id: StringName)
signal closed()

var _fleet: HelperFleetManager = null
var _progression: DistrictProgression = null
var _coins: int = 0
var _header_label: Label = null
var _roster_vbox: VBoxContainer = null
var _hire_buttons: Dictionary = {} # StringName -> Button


func _ready() -> void:
	visible = false
	_build_ui()


func configure(fleet: HelperFleetManager, progression: DistrictProgression) -> void:
	_fleet = fleet
	_progression = progression
	refresh(_coins)


func open_panel(coins: int) -> void:
	_coins = coins
	visible = true
	refresh(coins)


func close_panel() -> void:
	visible = false
	closed.emit()


func refresh(coins: int) -> void:
	_coins = coins
	if _fleet == null or _header_label == null:
		return
	_header_label.text = "Флот помощников (%d/%d)" % [
		_fleet.get_total_count(),
		WorldDistricts.MAX_ACTIVE_HELPERS_WORLD,
	]
	var default_district: StringName = _progression.current_district_id if _progression != null else &"D0"
	for arch in HelperFleetManager.get_all_archetypes():
		var tid: StringName = arch["type_id"] as StringName
		if not _hire_buttons.has(tid):
			continue
		var btn: Button = _hire_buttons[tid] as Button
		var check: Dictionary = _fleet.can_hire(tid, default_district, _coins, _progression)
		btn.text = "%s (%s)" % [
			String(arch["name"]),
			NumberFormatter.format_compact(float(arch["hire_cost"]), 1),
		]
		btn.disabled = not bool(check["ok"])
	_rebuild_roster_rows()


func reassign_helper(helper_uid: int, target_district_id: StringName) -> bool:
	if _fleet == null:
		return false
	var res: Dictionary = _fleet.assign_helper_to_district(helper_uid, target_district_id, _progression)
	if bool(res["ok"]):
		helper_reassigned.emit(helper_uid, target_district_id)
		refresh(_coins)
		return true
	return false


func _build_ui() -> void:
	custom_minimum_size = Vector2(520.0, 0.0)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	_header_label = Label.new()
	_header_label.text = "Флот помощников (0/12)"
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_size_override("font_size", 21)
	header.add_child(_header_label)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(96.0, 40.0)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	var hire_grid := GridContainer.new()
	hire_grid.columns = 2
	hire_grid.add_theme_constant_override("h_separation", 8)
	hire_grid.add_theme_constant_override("v_separation", 8)
	root_vbox.add_child(hire_grid)

	for arch in HelperFleetManager.get_all_archetypes():
		var tid: StringName = arch["type_id"] as StringName
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(220.0, 42.0)
		btn.pressed.connect(_on_hire_pressed.bind(tid))
		hire_grid.add_child(btn)
		_hire_buttons[tid] = btn

	_roster_vbox = VBoxContainer.new()
	_roster_vbox.add_theme_constant_override("separation", 6)
	root_vbox.add_child(_roster_vbox)


func _rebuild_roster_rows() -> void:
	if _roster_vbox == null or _fleet == null:
		return
	for child in _roster_vbox.get_children():
		child.queue_free()

	var unlocked_ids: Array[StringName] = _progression.get_unlocked_district_ids() if _progression != null else [&"D0"]
	for h in _fleet.helpers:
		var uid: int = int(h["uid"])
		var tid: StringName = h["type_id"] as StringName
		var cur_d: StringName = h["district_id"] as StringName
		var arch: Dictionary = HelperFleetManager.get_archetype(tid)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_roster_vbox.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "#%d %s (Ур.%d) · %s" % [uid, String(arch.get("name", String(tid))), int(h["level"]), String(cur_d)]
		row.add_child(lbl)

		var cycle_btn := Button.new()
		cycle_btn.text = "Сменить район"
		cycle_btn.custom_minimum_size = Vector2(140.0, 36.0)
		var next_d: StringName = _get_next_unlocked_district(cur_d, unlocked_ids)
		cycle_btn.disabled = unlocked_ids.size() <= 1
		cycle_btn.pressed.connect(reassign_helper.bind(uid, next_d))
		row.add_child(cycle_btn)


func _get_next_unlocked_district(current_id: StringName, unlocked_ids: Array[StringName]) -> StringName:
	if unlocked_ids.is_empty():
		return current_id
	var idx: int = unlocked_ids.find(current_id)
	if idx < 0:
		return unlocked_ids[0]
	return unlocked_ids[(idx + 1) % unlocked_ids.size()]


func _on_hire_pressed(type_id: StringName) -> void:
	if _fleet == null:
		return
	var target_d: StringName = _progression.current_district_id if _progression != null else &"D0"
	var res: Dictionary = _fleet.hire_helper(type_id, target_d, _coins, _progression)
	if bool(res["ok"]):
		_coins = int(res["remaining_coins"])
		helper_hired.emit(type_id, target_d)
		refresh(_coins)
