extends Node3D
## Complete playable 2.5D Open-World gameplay loop for Snow Cleaners (Godot 4.8 Mobile):
## - 224x224 m WinterWorld (.glb) with Day/Dusk Lookdev (F5 or HUD button)
## - Chunked deformable SnowGridData + high-quality anti-aliased SnowBlanketRenderer
## - Player snow-clearing (shovel & snow-blower), VFX pools (particles, clumps, trails)
## - 4 unlockable brick UnloadStation stoves (snow -> coins + full-pack bonus)
## - UpgradePanel (shovel, blower, backpack, station radius, autonomous HelperWorker robots)
## - VirtualJoystick & TouchControls for Android + WASD/Arrows for Desktop

const SNOW_CONFIG_RES: SnowConfig = preload("res://src/snow/snow_config.tres")
const BALANCE_CONFIG_RES: UpgradeConfig = preload("res://src/data/balance_default.tres")

# Active playable snow field (48x48 m = 384x384 cells = 36 chunks of 8x8 m streamed around player)
const SNOW_GRID_CELLS: int = 384
const MAX_HELPERS: int = 3
const PRESTIGE_STEP: float = 1.25

@onready var lookdev: WinterLookdev = $WinterLookdev
@onready var player: PlayerController = $Player
@onready var hud: CanvasLayer = $GameHUD

var _snow_grid: SnowGridData = null
var _snow_renderer: SnowBlanketRenderer = null
var _particle_pool: SnowParticlePool = null
var _clump_pool: SnowClumpPool = null
var _trail_pool: SnowTrailPool = null
var _last_five: LastFiveHighlighter = null

var _stations: Array[UnloadStation] = []
var _helpers: Array[HelperWorker] = []

# Economy & progression state
var coins: int = 0
var prestige_multiplier: float = 1.0
var _levels: Dictionary = {
	UpgradeConfig.BRANCH_SHOVEL: 0,
	UpgradeConfig.BRANCH_BLOWER: 0,
	UpgradeConfig.BRANCH_BACKPACK: 0,
	UpgradeConfig.BRANCH_STATION_RADIUS: 0,
	UpgradeConfig.BRANCH_HELPER_HIRE: 0,
	UpgradeConfig.BRANCH_HELPER_UPGRADE: 0,
}
var _completed_shown: bool = false
var _unload_clump_cd: float = 0.0
var _hud_sync_accum: float = 0.0
var _stream_accum: float = 0.0

# HUD references
var _joystick: TouchJoystick = null
var _touch_controls: TouchControls = null
var _upgrade_panel: UpgradePanel = null
var _onboarding: OnboardingHint = null
var _location_label: Label = null
var _progress_bar: ProgressBar = null
var _backpack_label: Label = null
var _stations_label: Label = null
var _coins_label: Label = null
var _upgrades_btn: Button = null
var _completion_overlay: PanelContainer = null
var _replay_btn: Button = null
var _lookdev_btn: Button = null


func _ready() -> void:
	_setup_snow_and_vfx()
	_setup_stations()
	_setup_player()
	_setup_hud()
	_refresh_hud(true)


func _setup_snow_and_vfx() -> void:
	_snow_grid = SnowGridData.new()
	_snow_grid.setup(SNOW_GRID_CELLS, SNOW_GRID_CELLS, SNOW_CONFIG_RES)
	_snow_grid.populate_test_field(0.18)

	# Keep D0 Townhouse footprints & player spawn clear of snow
	_snow_grid.clear_spawn_area(Vector3(0.25, 0.0, 1.75), 2.0)

	_snow_renderer = SnowBlanketRenderer.new()
	_snow_renderer.name = "SnowBlanketRenderer"
	add_child(_snow_renderer)
	_snow_renderer.build(_snow_grid)

	_particle_pool = SnowParticlePool.new()
	_particle_pool.name = "SnowParticlePool"
	add_child(_particle_pool)

	_clump_pool = SnowClumpPool.new()
	_clump_pool.name = "SnowClumpPool"
	add_child(_clump_pool)

	_trail_pool = SnowTrailPool.new()
	_trail_pool.name = "SnowTrailPool"
	add_child(_trail_pool)

	_last_five = LastFiveHighlighter.new()
	_last_five.name = "LastFiveHighlighter"
	add_child(_last_five)
	_last_five.setup(_snow_grid)


func _setup_stations() -> void:
	var station_defs: Array[Dictionary] = [
		{"id": &"station_d0_hub", "pos": Vector3(-6.2, 0.0, 2.2), "cost": 0, "unlocked": true, "rot_y": -25.0},
		{"id": &"station_d0b_alley", "pos": Vector3(17.5, 0.0, 2.0), "cost": 150, "unlocked": false, "rot_y": 15.0},
		{"id": &"station_d1_bakery", "pos": Vector3(-2.0, 0.0, 17.0), "cost": 400, "unlocked": false, "rot_y": 0.0},
		{"id": &"station_d3_fair", "pos": Vector3(17.5, 0.0, -19.0), "cost": 850, "unlocked": false, "rot_y": 180.0},
	]
	for sd in station_defs:
		var st := UnloadStation.new()
		st.name = String(sd["id"])
		add_child(st)
		st.setup(
			sd["id"],
			sd["pos"],
			int(sd["cost"]),
			bool(sd["unlocked"]),
			BALANCE_CONFIG_RES.station_base_unload_radius,
			BALANCE_CONFIG_RES.station_interact_radius,
			BALANCE_CONFIG_RES.station_unload_rate
		)
		st.rotation_degrees.y = float(sd["rot_y"])
		_snow_grid.clear_spawn_area(sd["pos"], 2.2)
		_stations.append(st)

	_snow_renderer.sync_dirty()


func _setup_player() -> void:
	if player == null:
		return
	# Allow walking across the full 224x224 m open world
	player.set_world_bounds(Vector2(-104.0, -118.0), Vector2(104.0, 88.0), 1.0)
	if player.tool_controller != null:
		player.tool_controller.setup(BALANCE_CONFIG_RES)
		player.tool_controller.backpack_changed.connect(_on_player_backpack_changed)
		player.tool_controller.active_tool_changed.connect(_on_active_tool_changed)
	if _snow_renderer != null:
		_snow_renderer.update_streaming_focus(player.global_position, 28.0, 15.0)


func _setup_hud() -> void:
	if hud == null:
		return
	var root: Control = hud.get_node_or_null("RootControl") as Control
	if root == null:
		return

	_joystick = root.get_node_or_null("VirtualJoystick") as TouchJoystick
	_touch_controls = root.get_node_or_null("TouchControls") as TouchControls
	_upgrade_panel = root.get_node_or_null("UpgradePanel") as UpgradePanel
	_onboarding = root.get_node_or_null("OnboardingHint") as OnboardingHint
	_completion_overlay = root.get_node_or_null("CompletionOverlay") as PanelContainer

	var top_hbox: HBoxContainer = root.get_node_or_null("TopBar/TopMargin/TopHBox") as HBoxContainer
	if top_hbox != null:
		_location_label = top_hbox.get_node_or_null("LocationLabel") as Label
		_progress_bar = top_hbox.get_node_or_null("ProgressBar") as ProgressBar
		_backpack_label = top_hbox.get_node_or_null("BackpackLabel") as Label
		_stations_label = top_hbox.get_node_or_null("StationsLabel") as Label
		_coins_label = top_hbox.get_node_or_null("CoinsLabel") as Label
		_upgrades_btn = top_hbox.get_node_or_null("UpgradesButton") as Button

		# Add compact Day/Dusk toggle button for touch devices
		_lookdev_btn = Button.new()
		_lookdev_btn.name = "LookdevButton"
		_lookdev_btn.custom_minimum_size = Vector2(96, 44)
		_lookdev_btn.add_theme_font_size_override("font_size", 16)
		_lookdev_btn.text = "Сумерки"
		_lookdev_btn.pressed.connect(toggle_day_dusk)
		top_hbox.add_child(_lookdev_btn)

	if _joystick != null and player != null:
		_joystick.direction_changed.connect(player.set_joystick_direction)
		_joystick.tap_interceptor = _try_pick_station

	if _touch_controls != null and player != null and player.tool_controller != null:
		_touch_controls.tool_switched.connect(_on_touch_tool_switched)
		_touch_controls.auto_work_toggled.connect(player.tool_controller.set_auto_work)
		_sync_touch_tool_ui()

	if _upgrade_panel != null:
		_upgrade_panel.configure(BALANCE_CONFIG_RES, MAX_HELPERS)
		_upgrade_panel.upgrade_purchased.connect(_on_upgrade_purchased)
		_upgrade_panel.refresh(coins, _levels)

	if _upgrades_btn != null and _upgrade_panel != null:
		_upgrades_btn.pressed.connect(_upgrade_panel.toggle_panel)

	if _completion_overlay != null:
		_replay_btn = _completion_overlay.get_node_or_null("CompMargin/CompVBox/ReplayButton") as Button
		if _replay_btn != null:
			_replay_btn.pressed.connect(_on_replay_pressed)


func _unhandled_input(event: InputEvent) -> void:
	# Tap/click locked UnloadStation stove within interact range to unlock
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_try_pick_station(event.position)
	elif event is InputEventScreenTouch and event.pressed:
		_try_pick_station(event.position)


func _try_pick_station(screen_pos: Vector2) -> bool:
	if player == null or player.camera_3d == null:
		return false
	var cam: Camera3D = player.camera_3d
	var from: Vector3 = cam.project_ray_origin(screen_pos)
	var to: Vector3 = from + cam.project_ray_normal(screen_pos) * 90.0
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, UnloadStation.PICK_COLLISION_LAYER)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider", null)
	if collider != null and collider.has_meta("unload_station"):
		var st: UnloadStation = collider.get_meta("unload_station") as UnloadStation
		if st != null and not st.is_unlocked:
			var res: Dictionary = st.try_unlock(player.global_position, coins)
			if bool(res.get("unlocked", false)):
				coins = maxi(coins - int(res.get("cost_spent", 0)), 0)
				_refresh_hud(true)
			return true
	return false


func _physics_process(delta: float) -> void:
	if player == null or _snow_grid == null:
		return

	var tc: ToolController = player.tool_controller
	if tc != null:
		var work: Dictionary = tc.tick_work(
			delta,
			_snow_grid,
			_particle_pool,
			player.global_position,
			player.get_tool_forward_direction(),
			false,
			_clump_pool,
			player
		)
		player.set_snow_resistance_scale(float(work.get("move_speed_scale", 1.0)))
		if bool(work.get("did_work", false)):
			if _onboarding != null and not _onboarding.is_completed():
				_onboarding.advance_to(1)
			if _trail_pool != null:
				var yaw: float = atan2(player.facing_direction.x, player.facing_direction.z)
				var is_blower: bool = (tc.active_tool == ToolController.ToolType.BLOWER)
				_trail_pool.try_stamp(player.global_position, yaw, is_blower)

	# Unload snow at any unlocked UnloadStation when standing in its zone
	_tick_stations(delta)

	# Sync modified snow chunks & distance streaming
	if _snow_renderer != null:
		_snow_renderer.sync_dirty()
		_stream_accum += delta
		if _stream_accum >= 0.25:
			_stream_accum = 0.0
			_snow_renderer.update_streaming_focus(player.global_position, 28.0, 15.0)

	if _last_five != null:
		_last_five.refresh()

	# Throttled HUD refresh
	_hud_sync_accum += delta
	if _hud_sync_accum >= 0.15:
		_hud_sync_accum = 0.0
		_refresh_hud(false)


func _tick_stations(delta: float) -> void:
	if player == null or player.tool_controller == null:
		return
	var tc: ToolController = player.tool_controller
	_unload_clump_cd = maxf(_unload_clump_cd - delta, 0.0)

	for st in _stations:
		var unloading_now: bool = false
		if st.is_unlocked and st.is_in_unload_zone(player.global_position) and tc.backpack_snow > 0.01:
			unloading_now = true
			var was_full: bool = tc.is_backpack_full()
			var extracted: float = tc.extract_snow(st.unload_rate * delta)
			if extracted > 0.0:
				var mult: float = BALANCE_CONFIG_RES.coins_per_loose_snow * prestige_multiplier
				if was_full:
					mult *= BALANCE_CONFIG_RES.unload_full_bonus
				coins += maxi(int(round(extracted * mult)), 1)
				if _onboarding != null and not _onboarding.is_completed():
					_onboarding.advance_to(2)
				if _clump_pool != null and _unload_clump_cd <= 0.0:
					_unload_clump_cd = 0.09
					_clump_pool.spawn_unload_clump(
						player.get_backpack_world_position(),
						st.get_intake_world_position()
					)
		st.update_visuals(delta, player.global_position, coins, unloading_now)


func _on_upgrade_purchased(branch_id: StringName, new_level: int) -> void:
	var cur_lv: int = int(_levels.get(branch_id, 0))
	var cost: int = BALANCE_CONFIG_RES.get_next_upgrade_cost(branch_id, cur_lv, MAX_HELPERS)
	if cost < 0 or coins < cost:
		return
	coins -= cost
	_levels[branch_id] = new_level

	if player != null and player.tool_controller != null:
		player.tool_controller.apply_upgrade(branch_id, new_level)

	if branch_id == UpgradeConfig.BRANCH_STATION_RADIUS:
		var bonus: float = BALANCE_CONFIG_RES.get_station_radius_bonus(new_level)
		for st in _stations:
			st.set_radius_bonus(bonus)
	elif branch_id == UpgradeConfig.BRANCH_HELPER_HIRE:
		_spawn_helper()
	elif branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE:
		var h_lv: int = new_level + 1
		for h in _helpers:
			h.set_helper_level(h_lv)

	if _onboarding != null and not _onboarding.is_completed():
		_onboarding.advance_to(3)
	_sync_touch_tool_ui()
	_refresh_hud(true)


func _spawn_helper() -> void:
	if _helpers.size() >= MAX_HELPERS:
		return
	var helper := HelperWorker.new()
	helper.name = "HelperWorker_%d" % _helpers.size()
	add_child(helper)
	var offset_x: float = -3.8 + float(_helpers.size()) * 1.4
	helper.global_position = Vector3(offset_x, 0.0, 2.8)
	var h_lv: int = int(_levels.get(UpgradeConfig.BRANCH_HELPER_UPGRADE, 0)) + 1
	helper.setup(_snow_grid, _stations, BALANCE_CONFIG_RES, _particle_pool, h_lv, _clump_pool)
	helper.speed_multiplier = prestige_multiplier
	helper.snow_delivered.connect(_on_helper_snow_delivered)
	_helpers.append(helper)


func _on_helper_snow_delivered(amount: float, _station: UnloadStation) -> void:
	if amount <= 0.0:
		return
	coins += maxi(int(round(amount * BALANCE_CONFIG_RES.coins_per_loose_snow * prestige_multiplier)), 1)
	_refresh_hud(true)


func _on_touch_tool_switched(tool_id: int) -> void:
	if player == null or player.tool_controller == null:
		return
	if tool_id < 0:
		player.tool_controller.enable_auto_tool_select()
	else:
		player.tool_controller.set_manual_tool(tool_id)
	_sync_touch_tool_ui()


func _on_active_tool_changed(_tool_id: int) -> void:
	_sync_touch_tool_ui()


func _sync_touch_tool_ui() -> void:
	if _touch_controls == null or player == null or player.tool_controller == null:
		return
	var tc: ToolController = player.tool_controller
	_touch_controls.update_tool_state(tc.active_tool, tc.is_blower_unlocked(), tc.auto_tool_select)


func _on_player_backpack_changed(_cur: float, _max_cap: float) -> void:
	_refresh_hud(false)


func _refresh_hud(refresh_upgrades: bool) -> void:
	if _snow_grid != null:
		var pct: float = clampf(_snow_grid.get_clear_ratio() * 100.0, 0.0, 100.0)
		if _location_label != null:
			_location_label.text = "Двор: %d%%" % int(round(pct))
		if _progress_bar != null:
			_progress_bar.value = pct
		if pct >= 99.5 and not _completed_shown and _completion_overlay != null:
			_completed_shown = true
			_completion_overlay.visible = true

	if player != null and player.tool_controller != null and _backpack_label != null:
		var tc: ToolController = player.tool_controller
		_backpack_label.text = "Рюкзак: %d/%d" % [
			int(round(tc.backpack_snow)),
			int(round(tc.get_backpack_capacity())),
		]

	if _stations_label != null:
		var unlocked_cnt: int = 0
		for st in _stations:
			if st.is_unlocked:
				unlocked_cnt += 1
		_stations_label.text = "Станции: %d/%d" % [unlocked_cnt, _stations.size()]

	if _coins_label != null:
		_coins_label.text = "Монеты: %d" % coins

	if refresh_upgrades and _upgrade_panel != null:
		_upgrade_panel.refresh(coins, _levels)


func _on_replay_pressed() -> void:
	prestige_multiplier *= PRESTIGE_STEP
	_completed_shown = false
	if _completion_overlay != null:
		_completion_overlay.visible = false
	if player != null:
		player.move_speed = 5.4 * minf(prestige_multiplier, 1.8)
	for h in _helpers:
		h.speed_multiplier = prestige_multiplier
	if _snow_grid != null:
		_snow_grid.populate_test_field(0.20)
		_snow_grid.clear_spawn_area(Vector3(0.25, 0.0, 1.75), 2.0)
		for st in _stations:
			_snow_grid.clear_spawn_area(st.global_position, 2.2)
		if _snow_renderer != null:
			_snow_renderer.sync_dirty()
	_refresh_hud(true)


func set_lighting_preset(preset: WinterLookdev.LightingPreset) -> void:
	if lookdev != null:
		lookdev.apply_preset(preset)
		if _lookdev_btn != null:
			_lookdev_btn.text = "День" if preset == WinterLookdev.LightingPreset.DUSK else "Сумерки"


func toggle_day_dusk() -> void:
	if lookdev != null:
		lookdev.toggle_day_dusk()
		if _lookdev_btn != null:
			_lookdev_btn.text = "День" if lookdev.current_preset == WinterLookdev.LightingPreset.DUSK else "Сумерки"
