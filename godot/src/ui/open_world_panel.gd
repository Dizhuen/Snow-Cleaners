class_name OpenWorldPanel
extends PanelContainer
## Interactive Open-World HUD panel (M4) allowing the player directly inside the build to:
## - View all 10 districts (D0..D8), clearance progress, and unlock new districts
## - Fast-travel to any unlocked furnace
## - Preview/cycle weather & day-night Filmic lighting presets
## - Unlock & mount Vehicles (Tiers 7..12)

signal district_unlock_requested(district_id: StringName)
signal fast_travel_requested(furnace_id: StringName)
signal weather_cycle_requested()
signal tod_cycle_requested()
signal vehicle_action_requested(vehicle_id: StringName)
signal closed()

var _progression: DistrictProgression = null
var _fast_travel: FurnaceFastTravel = null
var _atmosphere: WorldAtmosphere = null
var _vehicles: OpenWorldVehicles = null

var _coins: int = 0
var _stars: int = 0
var _crystals: int = 0

var _status_label: Label = null
var _districts_vbox: VBoxContainer = null
var _vehicles_vbox: VBoxContainer = null


func _ready() -> void:
	visible = false
	_build_ui()


func configure(
	progression: DistrictProgression,
	fast_travel: FurnaceFastTravel,
	atmosphere: WorldAtmosphere,
	vehicles: OpenWorldVehicles
) -> void:
	_progression = progression
	_fast_travel = fast_travel
	_atmosphere = atmosphere
	_vehicles = vehicles
	refresh(_coins, _stars, _crystals)


func open_panel(coins: int, stars: int, crystals: int) -> void:
	visible = true
	refresh(coins, stars, crystals)


func close_panel() -> void:
	visible = false
	closed.emit()


func toggle_panel(coins: int, stars: int, crystals: int) -> void:
	if visible:
		close_panel()
	else:
		open_panel(coins, stars, crystals)


func refresh(coins: int, stars: int, crystals: int) -> void:
	_coins = coins
	_stars = stars
	_crystals = crystals
	if _status_label == null:
		return

	var w_name: String = "Штиль"
	var t_name: String = "Морозное утро"
	if _atmosphere != null:
		w_name = String(_atmosphere.get_current_weather().get("name", "Штиль"))
		t_name = String(_atmosphere.get_current_tod_blended().get("name", "Морозное утро"))
	var cur_d: String = String(_progression.current_district_id) if _progression != null else "D0"
	_status_label.text = "Район: %s  |  %s · %s  |  ★%d  💎%d" % [cur_d, w_name, t_name, _stars, _crystals]

	_rebuild_districts()
	_rebuild_vehicles()


func _build_ui() -> void:
	custom_minimum_size = Vector2(620.0, 440.0)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)

	var title := Label.new()
	title.text = "Открытый мир (192×192 м)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 21)
	header.add_child(title)

	var weather_btn := Button.new()
	weather_btn.text = "Погода"
	weather_btn.custom_minimum_size = Vector2(92.0, 36.0)
	weather_btn.pressed.connect(func() -> void: weather_cycle_requested.emit())
	header.add_child(weather_btn)

	var tod_btn := Button.new()
	tod_btn.text = "Сутки"
	tod_btn.custom_minimum_size = Vector2(84.0, 36.0)
	tod_btn.pressed.connect(func() -> void: tod_cycle_requested.emit())
	header.add_child(tod_btn)

	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.custom_minimum_size = Vector2(92.0, 36.0)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 15)
	root.add_child(_status_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, 310.0)
	root.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	var dist_hdr := Label.new()
	dist_hdr.text = "Районы и ворота (10 зон)"
	dist_hdr.add_theme_font_size_override("font_size", 17)
	body.add_child(dist_hdr)

	_districts_vbox = VBoxContainer.new()
	_districts_vbox.add_theme_constant_override("separation", 5)
	body.add_child(_districts_vbox)

	var veh_hdr := Label.new()
	veh_hdr.text = "Тяжёлая техника (Тиры 7–12)"
	veh_hdr.add_theme_font_size_override("font_size", 17)
	body.add_child(veh_hdr)

	_vehicles_vbox = VBoxContainer.new()
	_vehicles_vbox.add_theme_constant_override("separation", 5)
	body.add_child(_vehicles_vbox)


func _rebuild_districts() -> void:
	if _districts_vbox == null or _progression == null:
		return
	for c in _districts_vbox.get_children():
		c.queue_free()

	for d in WorldDistricts.get_all_districts():
		var did: StringName = d["id"] as StringName
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_districts_vbox.add_child(row)

		var ratio_pct: int = int(floor(_progression.get_district_clear_ratio(did) * 100.0))
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s · %s (%d%%)" % [String(did), String(d["name"]), ratio_pct]
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(156.0, 34.0)
		if _progression.is_district_unlocked(did):
			var furnaces: Array[Dictionary] = FurnaceFastTravel.get_furnaces_in_district(did)
			var target_fid: StringName = furnaces[0]["id"] as StringName if not furnaces.is_empty() else &""
			var can_tp: bool = _fast_travel != null and target_fid != &"" and _fast_travel.is_furnace_unlocked(target_fid)
			btn.text = "Телепорт" if can_tp else "Открыт"
			btn.disabled = not can_tp
			if can_tp:
				btn.pressed.connect(func() -> void: fast_travel_requested.emit(target_fid))
		else:
			var check: Dictionary = _progression.can_unlock_district(did, _coins, _stars)
			var cost_c: int = int(check["cost_coins"])
			var cost_s: int = int(check["cost_stars"])
			var star_txt: String = " +%d★" % cost_s if cost_s > 0 else ""
			btn.text = "Открыть %s%s" % [NumberFormatter.format_compact(float(cost_c), 1), star_txt]
			btn.disabled = not bool(check["ok"])
			btn.pressed.connect(func() -> void: district_unlock_requested.emit(did))
		row.add_child(btn)


func _rebuild_vehicles() -> void:
	if _vehicles_vbox == null or _vehicles == null:
		return
	for c in _vehicles_vbox.get_children():
		c.queue_free()

	for v in OpenWorldVehicles.get_all_vehicle_specs():
		var vid: StringName = v["id"] as StringName
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_vehicles_vbox.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "T%d · %s (%.1fм)" % [int(v["tier"]), String(v["name"]), float(v["work_radius"])]
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(156.0, 34.0)
		if _vehicles.is_vehicle_unlocked(vid):
			var is_mounted: bool = _vehicles.mounted_vehicle_id == vid
			btn.text = "Спешиться" if is_mounted else "Сесть"
		else:
			var req_c: int = int(v["unlock_coins"])
			var req_s: int = int(v["unlock_stars"])
			btn.text = "%s +%d★" % [NumberFormatter.format_compact(float(req_c), 1), req_s]
			btn.disabled = (_coins < req_c or _stars < req_s)
		btn.pressed.connect(func() -> void: vehicle_action_requested.emit(vid))
		row.add_child(btn)
