class_name LevelController
extends Node3D
## Orchestrates a playable Snow Cleaners location: deformable heightmap snow blanket, clickable unload stations, and zero trailer.

signal location_completed(location_id: StringName, bonus_mult: float)
signal coins_changed(total_coins: int)
signal station_unlocked(station_id: StringName, cost: int)

@export var snow_config: SnowConfig = null
@export var upgrade_config: UpgradeConfig = null
@export var location_config: LocationConfig = null

var grid: SnowGridData = null
var coins: int = 0
var income_multiplier: float = 1.0
var speed_multiplier: float = 1.0
var is_completed: bool = false

var upgrade_levels: Dictionary = {}
var stations: Array[UnloadStation] = []
var mounds: Array[SnowMound] = []
var helpers: Array[HelperWorker] = []

var _coin_remainder: float = 0.0
var _unload_clump_cooldown: float = 0.0
var _snow_sync_timer: float = 0.0
var _last_five_timer: float = 0.0
var _chunk_stream_timer: float = 0.0
var _last_clear_ratio: float = -1.0
var _last_remaining_cells: int = -1
var _last_backpack_snow: float = -1.0
var _last_backpack_cap: float = -1.0
var _last_unlocked_stations: int = -1
var _last_tool_id: int = -1
var _last_blower_unlocked: bool = false
var _last_auto_select: bool = true

# Live Open-World Systems (M1-M4 integrated in playable build)
var warmth_stars: int = 0
var frost_crystals: int = 0
var world_atmosphere: WorldAtmosphere = null
var district_progression: DistrictProgression = null
var district_hazards: DistrictHazards = null
var furnace_fast_travel: FurnaceFastTravel = null
var helper_fleet: HelperFleetManager = null
var open_world_vehicles: OpenWorldVehicles = null
var world_streamer: WorldStreamer = null
var sector_builder: OpenWorldSectorBuilder = null
var world_minimap: WorldMinimap = null
var open_world_panel: OpenWorldPanel = null
var fleet_panel: FleetAssignmentPanel = null
var world_status_label: Label = null
var atmosphere_rig: AtmosphereRig3D = null
var district_gates: DistrictGateManager = null
var world_nav: WorldNavigation = null
var helper_fleet_director: HelperFleetDirector = null
var sparse_snow_world: SparseSnowWorld = null
var snow_chunk_pool: SnowChunkPool = null
var gate_prompt_btn: Button = null
var _near_locked_gate_district: StringName = &""
var _blizzard_drift_timer: float = 0.0
var _world_ui_timer: float = 0.0

@onready var snow_renderer: SnowBlanketRenderer = $SnowBlanketRenderer
@onready var clump_pool: SnowClumpPool = $SnowClumpPool
@onready var particle_pool: SnowParticlePool = $SnowParticlePool
@onready var last_five_highlighter: LastFiveHighlighter = $LastFiveHighlighter
@onready var player: PlayerController = $Player
@onready var stations_root: Node3D = $Stations
@onready var mounds_root: Node3D = $Mounds
@onready var helpers_root: Node3D = $Helpers
@onready var ambient_snowfall: CPUParticles3D = get_node_or_null("AmbientSnowfall") as CPUParticles3D
@onready var sun_light: DirectionalLight3D = get_node_or_null("SunLight") as DirectionalLight3D
@onready var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
@onready var hud_root: Control = get_node_or_null("GameHUD/RootControl") as Control
@onready var top_hbox: HBoxContainer = get_node_or_null("GameHUD/RootControl/TopBar/TopMargin/TopHBox") as HBoxContainer

@onready var virtual_joystick: TouchJoystick = $GameHUD/RootControl/VirtualJoystick
@onready var touch_controls: TouchControls = $GameHUD/RootControl/TouchControls
@onready var upgrade_panel: UpgradePanel = $GameHUD/RootControl/UpgradePanel
@onready var onboarding_hint: OnboardingHint = $GameHUD/RootControl/OnboardingHint
@onready var location_label: Label = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/LocationLabel
@onready var progress_bar: ProgressBar = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/ProgressBar
@onready var backpack_label: Label = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/BackpackLabel
@onready var stations_label: Label = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/StationsLabel
@onready var coins_label: Label = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/CoinsLabel
@onready var upgrades_button: Button = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/UpgradesButton
@onready var completion_overlay: PanelContainer = $GameHUD/RootControl/CompletionOverlay
@onready var completion_title: Label = $GameHUD/RootControl/CompletionOverlay/CompMargin/CompVBox/CompTitle
@onready var completion_details: Label = $GameHUD/RootControl/CompletionOverlay/CompMargin/CompVBox/CompDetails
@onready var replay_button: Button = $GameHUD/RootControl/CompletionOverlay/CompMargin/CompVBox/ReplayButton


func _ready() -> void:
	if snow_config == null:
		snow_config = load("res://src/snow/snow_config.tres") as SnowConfig
	if upgrade_config == null:
		upgrade_config = load("res://src/data/balance_default.tres") as UpgradeConfig
	if location_config == null:
		location_config = LocationConfig.new()

	_disable_static_prop_shadows()
	_connect_ui_signals()
	_setup_open_world_live_systems()
	restart_level()


func restart_level() -> void:
	is_completed = false
	coins = 0
	_coin_remainder = 0.0
	_unload_clump_cooldown = 0.0
	_snow_sync_timer = 0.0
	_last_five_timer = 0.0
	_chunk_stream_timer = 0.0
	income_multiplier = 1.0
	speed_multiplier = 1.0
	_reset_upgrade_levels()
	_clear_dynamic_entities()

	# Build smooth continuous snow heightmap and clear starting pad + starting station pad
	grid = SnowGridData.new()
	grid.setup(location_config.grid_width, location_config.grid_height, snow_config)
	grid.populate_test_field(location_config.crust_ratio)
	grid.clear_spawn_area(location_config.spawn_position, location_config.spawn_clear_radius)

	for i in range(location_config.prop_clear_positions.size()):
		var p_rad: float = location_config.prop_clear_radii[i] if i < location_config.prop_clear_radii.size() else 1.5
		grid.clear_spawn_area(location_config.prop_clear_positions[i], p_rad)

	_spawn_stations()
	if not stations.is_empty():
		grid.clear_spawn_area(stations[0].global_position, 2.1)

	_spawn_mounds()

	if snow_renderer != null:
		snow_renderer.build(grid)
	if last_five_highlighter != null:
		last_five_highlighter.setup(grid)

	var half_ext: Vector2 = grid.get_world_half_extents()
	if player != null:
		player.global_position = location_config.spawn_position
		player.velocity = Vector3.ZERO
		player.set_arena_bounds(half_ext)
		if player.has_method("reset_procedural_pose"):
			player.reset_procedural_pose()
		if snow_renderer != null:
			snow_renderer.update_streaming_focus(player.global_position)
		if player.tool_controller != null:
			player.tool_controller.setup(upgrade_config)

	if upgrade_panel != null:
		upgrade_panel.configure(upgrade_config, location_config.max_helpers)
		upgrade_panel.close_panel()
	if completion_overlay != null:
		completion_overlay.visible = false
	if onboarding_hint != null:
		onboarding_hint.reset_onboarding()

	_invalidate_hud_cache()
	_sync_hud_if_dirty()


func _unhandled_input(event: InputEvent) -> void:
	if is_completed or (upgrade_panel != null and upgrade_panel.visible):
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed and try_click_station_at_screen_pos(touch.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if try_click_station_at_screen_pos(mb.position):
				get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if is_completed or grid == null or player == null:
		return

	# 1. Player tool work (deformable snow blanket + flying 3D snow clumps into backpack)
	var tc: ToolController = player.tool_controller
	if tc != null:
		var work_res: Dictionary = tc.tick_work(
			delta,
			grid,
			particle_pool,
			player.global_position,
			player.get_tool_forward_direction(),
			false,
			clump_pool,
			player
		)
		var work_center: Vector3 = work_res["work_center"] as Vector3
		var move_scale: float = float(work_res.get("move_speed_scale", 1.0))

		# 1b. Harvest bonus dense snow mounds if within tool reach
		if tc.auto_work_enabled and not tc.is_backpack_full():
			var m_radius: float = tc.get_active_work_radius()
			var m_rate: float = tc.get_active_loose_rate()
			for mound in mounds:
				if is_instance_valid(mound) and not mound.is_cleared:
					var mres: Dictionary = mound.harvest(
						delta,
						work_center,
						m_radius,
						m_rate,
						tc.get_backpack_free_space(),
						clump_pool,
						particle_pool,
						player
					)
					var m_got: float = float(mres["collected"])
					if m_got > 0.0:
						tc.add_snow(m_got)
						move_scale = minf(move_scale, 0.84)
					var m_bonus: int = int(mres["bonus_coins"])
					if m_bonus > 0:
						add_coins(int(round(float(m_bonus) * income_multiplier)))

		player.set_snow_resistance_scale(move_scale)

		if onboarding_hint != null and onboarding_hint.current_step == 0 and tc.backpack_snow >= tc.get_backpack_capacity() * 0.60:
			onboarding_hint.advance_to(1)

	# 2. Strict zone-only unloading inside unlocked UnloadStations
	var active_station: UnloadStation = find_active_unload_station(player.global_position)
	var unloading_now: bool = false
	if active_station != null and tc != null and tc.backpack_snow > 0.01:
		unloading_now = true
		_process_station_unload(active_station, tc, delta)

	# 3. Update all station visuals (medium-radius click highlight, beacon pulse, unlock pop)
	for st in stations:
		if is_instance_valid(st):
			st.update_visuals(delta, player.global_position, coins, unloading_now and st == active_station)

	# 4. Open-world chunk streaming (~5 Hz), localized O(1) chunk upload (~30 Hz) & last-5% highlight (~3 Hz)
	_chunk_stream_timer = maxf(_chunk_stream_timer - delta, 0.0)
	if snow_renderer != null and _chunk_stream_timer <= 0.0:
		snow_renderer.update_streaming_focus(player.global_position)
		if ambient_snowfall != null:
			ambient_snowfall.global_position = Vector3(player.global_position.x, 9.0, player.global_position.z)
		_chunk_stream_timer = 0.20
	_snow_sync_timer = maxf(_snow_sync_timer - delta, 0.0)
	_last_five_timer = maxf(_last_five_timer - delta, 0.0)
	if snow_renderer != null and _snow_sync_timer <= 0.0:
		var updated: bool = snow_renderer.sync_dirty()
		if updated:
			_snow_sync_timer = 0.033
			if last_five_highlighter != null and _last_five_timer <= 0.0:
				last_five_highlighter.refresh()
				_last_five_timer = 0.35

	# 5. Check 100% completion
	if grid.get_remaining_snow_cells() <= 0 and not is_completed:
		_complete_location()

	# 5b. Live Open-World tick (Atmosphere, Minimap, Fleet SIM_MODE_STATISTICAL, Sectors)
	_tick_open_world_live(delta)

	# 6. Event-driven / dirty-checked HUD sync
	_sync_hud_if_dirty()


func find_active_unload_station(world_pos: Vector3) -> UnloadStation:
	for st in stations:
		if is_instance_valid(st) and st.is_in_unload_zone(world_pos):
			return st
	return null


func try_click_station_at_screen_pos(screen_pos: Vector2) -> bool:
	if is_completed or player == null or player.camera_3d == null:
		return false
	if upgrade_panel != null and upgrade_panel.visible:
		return false

	var cam: Camera3D = player.camera_3d

	# 1. Exact 3D physics raycast against station clickable collider (layer 8)
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space_state != null:
		var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
		var ray_dir: Vector3 = cam.project_ray_normal(screen_pos)
		var query := PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_origin + ray_dir * 64.0,
			UnloadStation.PICK_COLLISION_LAYER
		)
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			var collider: Object = hit.get("collider", null)
			if collider != null and collider.has_meta("unload_station"):
				var hit_station: UnloadStation = collider.get_meta("unload_station") as UnloadStation
				if hit_station != null and hit_station.can_click_to_unlock(player.global_position):
					try_unlock_station(hit_station)
					return true

	# 2. Mobile-friendly screen-space hit tolerance around station body & floating price label
	var best_station: UnloadStation = null
	var best_px_dist: float = 82.0
	for st in stations:
		if not is_instance_valid(st) or not st.can_click_to_unlock(player.global_position):
			continue
		var body_pos: Vector3 = st.global_position + Vector3(0.0, 1.2, 0.0)
		var label_pos: Vector3 = st.global_position + Vector3(0.0, 2.35, 0.0)
		if cam.is_position_behind(body_pos):
			continue
		var d_body: float = cam.unproject_position(body_pos).distance_to(screen_pos)
		var d_label: float = cam.unproject_position(label_pos).distance_to(screen_pos)
		var d_min: float = minf(d_body, d_label)
		if d_min < best_px_dist:
			best_px_dist = d_min
			best_station = st

	if best_station != null:
		try_unlock_station(best_station)
		return true

	return false


func try_unlock_station(station: UnloadStation) -> bool:
	if station == null or player == null:
		return false
	var res: Dictionary = station.try_unlock(player.global_position, coins)
	if not bool(res["unlocked"]):
		return false

	var cost: int = int(res["cost"])
	coins = maxi(coins - cost, 0)
	if grid != null:
		grid.clear_spawn_area(station.global_position, 1.65)
	if particle_pool != null:
		particle_pool.spawn_burst(station.global_position + Vector3(0.0, 0.8, 0.0), false, 10)
	if onboarding_hint != null and onboarding_hint.current_step <= 2:
		onboarding_hint.advance_to(3)

	coins_changed.emit(coins)
	station_unlocked.emit(station.station_id, cost)
	if EventBus != null:
		EventBus.coins_changed.emit(coins)

	_invalidate_hud_cache()
	_sync_hud_if_dirty()
	return true


func get_unlocked_station_count() -> int:
	var count: int = 0
	for st in stations:
		if is_instance_valid(st) and st.is_unlocked:
			count += 1
	return count


func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	coins_changed.emit(coins)
	if EventBus != null:
		EventBus.coins_changed.emit(coins)
	_refresh_coins_and_upgrades_ui()


func purchase_upgrade(branch_id: StringName) -> bool:
	if upgrade_config == null:
		return false
	var cur_lvl: int = int(upgrade_levels.get(branch_id, 0))
	if branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE and int(upgrade_levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0)) <= 0:
		return false
	var cost: int = upgrade_config.get_next_upgrade_cost(branch_id, cur_lvl, location_config.max_helpers)
	if cost < 0 or coins < cost:
		return false

	coins -= cost
	var new_lvl: int = cur_lvl + 1
	upgrade_levels[branch_id] = new_lvl

	match branch_id:
		UpgradeConfig.BRANCH_SHOVEL, UpgradeConfig.BRANCH_BLOWER, UpgradeConfig.BRANCH_BACKPACK:
			if player != null and player.tool_controller != null:
				player.tool_controller.apply_upgrade(branch_id, new_lvl)
		UpgradeConfig.BRANCH_STATION_RADIUS:
			var bonus_r: float = upgrade_config.get_station_radius_bonus(new_lvl)
			for st in stations:
				if is_instance_valid(st):
					st.set_radius_bonus(bonus_r)
		UpgradeConfig.BRANCH_HELPER_HIRE:
			_spawn_helper()
		UpgradeConfig.BRANCH_HELPER_UPGRADE:
			for h in helpers:
				if is_instance_valid(h):
					h.set_helper_level(new_lvl)

	coins_changed.emit(coins)
	if EventBus != null:
		EventBus.coins_changed.emit(coins)
		EventBus.upgrade_purchased.emit(branch_id, new_lvl)

	_invalidate_hud_cache()
	_refresh_coins_and_upgrades_ui()
	_sync_hud_if_dirty()
	return true


func _process_station_unload(station: UnloadStation, tc: ToolController, delta: float) -> void:
	var had_full_bonus: bool = tc.full_bonus_armed
	var extracted: float = tc.extract_snow(station.unload_rate * delta)
	if extracted <= 0.0001:
		return

	var bonus_mult: float = upgrade_config.unload_full_bonus if had_full_bonus else 1.0
	var exact_coins: float = extracted * upgrade_config.coins_per_loose_snow * bonus_mult * income_multiplier
	_coin_remainder += exact_coins
	var payout: int = int(floor(_coin_remainder + 0.0001))
	if payout > 0:
		_coin_remainder = maxf(_coin_remainder - float(payout), 0.0)
		add_coins(payout)
		if EventBus != null:
			EventBus.snow_unloaded.emit(extracted, payout, had_full_bonus)
		if onboarding_hint != null and onboarding_hint.current_step <= 1:
			onboarding_hint.advance_to(2)

	_unload_clump_cooldown = maxf(_unload_clump_cooldown - delta, 0.0)
	if clump_pool != null and _unload_clump_cooldown <= 0.0:
		clump_pool.spawn_unload_clump(player.get_backpack_world_position(), station.get_intake_world_position())
		_unload_clump_cooldown = 0.065


func _complete_location() -> void:
	is_completed = true
	if virtual_joystick != null:
		virtual_joystick.reset_joystick()
	if player != null:
		player.set_joystick_direction(Vector2.ZERO)
		player.velocity = Vector3.ZERO
	if last_five_highlighter != null:
		last_five_highlighter.refresh()

	var bonus: float = location_config.completion_multiplier
	income_multiplier *= bonus
	speed_multiplier *= bonus
	if player != null and player.tool_controller != null:
		player.tool_controller.speed_multiplier = speed_multiplier
	for h in helpers:
		if is_instance_valid(h):
			h.speed_multiplier = speed_multiplier

	if completion_title != null:
		completion_title.text = "%s очищен на 100%%!" % location_config.display_name
	if completion_details != null:
		completion_details.text = "Постоянный бонус: ×%.2f к доходу и скорости\nМонеты: %s" % [
			bonus,
			NumberFormatter.format_compact(float(coins), 1),
		]
	if completion_overlay != null:
		completion_overlay.visible = true

	location_completed.emit(location_config.location_id, bonus)
	if EventBus != null:
		EventBus.location_completed.emit(location_config.location_id, bonus)


func _spawn_stations() -> void:
	if stations_root == null:
		return
	var bonus_r: float = upgrade_config.get_station_radius_bonus(int(upgrade_levels.get(UpgradeConfig.BRANCH_STATION_RADIUS, 1)))
	for i in range(location_config.station_positions.size()):
		var st := UnloadStation.new()
		st.name = "UnloadStation_%d" % i
		stations_root.add_child(st)
		var cost: int = location_config.station_costs[i] if i < location_config.station_costs.size() else (i * 100)
		var start_unlocked: bool = (i == 0 or cost <= 0)
		st.setup(
			StringName("station_%d" % i),
			location_config.station_positions[i],
			cost,
			start_unlocked,
			upgrade_config.station_base_unload_radius,
			upgrade_config.station_interact_radius,
			upgrade_config.station_unload_rate
		)
		st.set_radius_bonus(bonus_r)
		stations.append(st)


func _spawn_mounds() -> void:
	if mounds_root == null:
		return
	for i in range(location_config.mound_positions.size()):
		var mound := SnowMound.new()
		mound.name = "SnowMound_%d" % i
		mounds_root.add_child(mound)
		var s_amt: float = location_config.mound_snow_amounts[i] if i < location_config.mound_snow_amounts.size() else 9.0
		var b_coins: int = location_config.mound_bonus_coins[i] if i < location_config.mound_bonus_coins.size() else 15
		mound.setup(location_config.mound_positions[i], s_amt, b_coins)
		mounds.append(mound)


func _spawn_helper() -> void:
	if helpers_root == null or stations.is_empty():
		return
	var h := HelperWorker.new()
	h.name = "Helper_%d" % helpers.size()
	helpers_root.add_child(h)
	h.global_position = stations[0].global_position + Vector3(1.4, 0.0, 0.4 * float(helpers.size()))
	var h_lvl: int = int(upgrade_levels.get(UpgradeConfig.BRANCH_HELPER_UPGRADE, 1))
	h.setup(grid, stations, upgrade_config, particle_pool, h_lvl, clump_pool)
	h.speed_multiplier = speed_multiplier
	h.snow_delivered.connect(_on_helper_snow_delivered)
	helpers.append(h)


func _on_helper_snow_delivered(amount: float, _station: UnloadStation) -> void:
	if amount <= 0.0 or upgrade_config == null:
		return
	_coin_remainder += amount * upgrade_config.coins_per_loose_snow * income_multiplier
	var payout: int = int(floor(_coin_remainder + 0.0001))
	if payout > 0:
		_coin_remainder = maxf(_coin_remainder - float(payout), 0.0)
		add_coins(payout)


func _clear_dynamic_entities() -> void:
	for st in stations:
		if is_instance_valid(st):
			st.queue_free()
	stations.clear()
	for m in mounds:
		if is_instance_valid(m):
			m.queue_free()
	mounds.clear()
	for h in helpers:
		if is_instance_valid(h):
			h.queue_free()
	helpers.clear()


func _reset_upgrade_levels() -> void:
	upgrade_levels = {
		UpgradeConfig.BRANCH_SHOVEL: 1,
		UpgradeConfig.BRANCH_BLOWER: 0,
		UpgradeConfig.BRANCH_BACKPACK: 1,
		UpgradeConfig.BRANCH_STATION_RADIUS: 1,
		UpgradeConfig.BRANCH_HELPER_HIRE: 0,
		UpgradeConfig.BRANCH_HELPER_UPGRADE: 1,
	}


func _connect_ui_signals() -> void:
	if virtual_joystick != null and player != null:
		virtual_joystick.direction_changed.connect(player.set_joystick_direction)
		virtual_joystick.tap_interceptor = try_click_station_at_screen_pos
	if touch_controls != null:
		touch_controls.tool_switched.connect(_on_tool_switched)
		touch_controls.auto_work_toggled.connect(_on_auto_work_toggled)
	if upgrades_button != null and upgrade_panel != null:
		upgrades_button.pressed.connect(_on_upgrades_button_pressed)
	if upgrade_panel != null:
		upgrade_panel.upgrade_purchased.connect(_on_upgrade_panel_purchased)
	if replay_button != null:
		replay_button.pressed.connect(restart_level)


func _on_tool_switched(tool_id: int) -> void:
	if player != null and player.tool_controller != null:
		player.tool_controller.set_manual_tool(tool_id)
	_sync_hud_if_dirty()


func _on_auto_work_toggled(enabled: bool) -> void:
	if player != null and player.tool_controller != null:
		player.tool_controller.set_auto_work(enabled)


func _on_upgrades_button_pressed() -> void:
	if upgrade_panel != null:
		upgrade_panel.refresh(coins, upgrade_levels)
		upgrade_panel.toggle_panel()


func _on_upgrade_panel_purchased(branch_id: StringName, _new_level: int) -> void:
	purchase_upgrade(branch_id)


func _invalidate_hud_cache() -> void:
	_last_clear_ratio = -1.0
	_last_remaining_cells = -1
	_last_backpack_snow = -1.0
	_last_backpack_cap = -1.0
	_last_unlocked_stations = -1
	_last_tool_id = -1
	_last_blower_unlocked = false
	_last_auto_select = true
	_refresh_coins_and_upgrades_ui()


func _refresh_coins_and_upgrades_ui() -> void:
	if coins_label != null:
		coins_label.text = "Монеты: %s" % NumberFormatter.format_compact(float(coins), 1)
	if upgrade_panel != null:
		if upgrade_panel.visible:
			upgrade_panel.refresh(coins, upgrade_levels)
		if upgrades_button != null:
			var can_buy: bool = upgrade_panel.has_affordable_upgrade(coins, upgrade_levels)
			upgrades_button.modulate = Color(1.0, 0.92, 0.45, 1.0) if can_buy else Color.WHITE


func _sync_hud_if_dirty() -> void:
	if grid != null:
		var ratio: float = grid.get_clear_ratio()
		var rem: int = grid.get_remaining_snow_cells()
		if not is_equal_approx(ratio, _last_clear_ratio) or rem != _last_remaining_cells:
			_last_clear_ratio = ratio
			_last_remaining_cells = rem
			var pct: float = ratio * 100.0
			if location_label != null:
				var hi_tag: String = " ★" if grid.is_last_five_active() else ""
				location_label.text = "%s: %d%%%s" % [location_config.display_name, int(floor(pct)), hi_tag]
			if progress_bar != null:
				progress_bar.value = pct
			if EventBus != null:
				EventBus.clear_ratio_changed.emit(ratio, rem)

	if player != null and player.tool_controller != null:
		var tc: ToolController = player.tool_controller
		var cap: float = tc.get_backpack_capacity()
		if not is_equal_approx(tc.backpack_snow, _last_backpack_snow) or not is_equal_approx(cap, _last_backpack_cap):
			_last_backpack_snow = tc.backpack_snow
			_last_backpack_cap = cap
			if backpack_label != null:
				backpack_label.text = "Рюкзак: %d/%d" % [int(round(tc.backpack_snow)), int(round(cap))]
		if tc.active_tool != _last_tool_id or tc.is_blower_unlocked() != _last_blower_unlocked or tc.auto_tool_select != _last_auto_select:
			_last_tool_id = tc.active_tool
			_last_blower_unlocked = tc.is_blower_unlocked()
			_last_auto_select = tc.auto_tool_select
			if touch_controls != null:
				touch_controls.update_tool_state(tc.active_tool, tc.is_blower_unlocked(), tc.auto_tool_select)

	var unlocked_cnt: int = get_unlocked_station_count()
	if unlocked_cnt != _last_unlocked_stations:
		_last_unlocked_stations = unlocked_cnt
		if stations_label != null:
			stations_label.text = "Станции: %d/%d" % [unlocked_cnt, stations.size()]


func _disable_static_prop_shadows() -> void:
	var props_root: Node = get_node_or_null("CourtyardProps")
	if props_root == null:
		return
	var stack: Array[Node] = [props_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for child in cur.get_children():
			stack.append(child)


func _setup_open_world_live_systems() -> void:
	world_atmosphere = WorldAtmosphere.new()
	district_progression = DistrictProgression.new()
	district_hazards = DistrictHazards.new()
	furnace_fast_travel = FurnaceFastTravel.new()
	helper_fleet = HelperFleetManager.new()
	open_world_vehicles = OpenWorldVehicles.new()
	world_streamer = WorldStreamer.new()
	world_nav = WorldNavigation.new()
	world_nav.rebuild_from_progression(district_progression, district_hazards)

	# 1. Apply 512x512 urban road/sidewalk/canal/roundabout ground material across full 192x192 m city
	var ground_mesh: MeshInstance3D = get_node_or_null("GroundBody/CourtyardGround") as MeshInstance3D
	if ground_mesh != null:
		ground_mesh.material_override = WorldSurfaceMaps.build_ground_material(WorldSurfaceMaps.DEFAULT_MAP_RES)

	# 2. Attach ProceduralSkyMaterial to WorldEnvironment for real dawn/noon/dusk/night sky gradient
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		if env.sky == null:
			var sky := Sky.new()
			sky.sky_material = ProceduralSkyMaterial.new()
			env.sky = sky
		env.background_mode = Environment.BG_SKY

	# 3. Seamless 192x192 m SparseSnowWorld + 64-slot SnowChunkPool for outer city districts
	sparse_snow_world = SparseSnowWorld.new()
	snow_chunk_pool = SnowChunkPool.new()
	snow_chunk_pool.name = "OpenWorldSnowChunks"
	add_child(snow_chunk_pool)
	snow_chunk_pool.initialize_pool()

	# 4. Camera-anchored multi-layer weather rig + capped 6-OmniLight3D night pool
	if ambient_snowfall != null:
		ambient_snowfall.emitting = false
		ambient_snowfall.visible = false
	atmosphere_rig = AtmosphereRig3D.new()
	atmosphere_rig.name = "AtmosphereRig3D"
	add_child(atmosphere_rig)
	for f in FurnaceFastTravel.get_all_furnaces():
		atmosphere_rig.register_light_anchor(Vector2i(99, 99), (f["world_pos"] as Vector3) + Vector3(0.0, 2.2, 0.0), &"furnace")
	for lp in [Vector3(-10.25, 3.2, -8.1), Vector3(10.25, 3.2, -8.1), Vector3(-9.2, 3.2, 8.55), Vector3(10.25, 3.2, 8.1)]:
		atmosphere_rig.register_light_anchor(Vector2i(0, 0), lp, &"lamp")

	# 5. Zoned city architecture sector builder (streams unconditionally from Frame 0!)
	sector_builder = OpenWorldSectorBuilder.new()
	sector_builder.name = "OpenWorldSectors"
	sector_builder.set_light_anchor_callback(func(sec: Vector2i, pos: Vector3, kind: StringName) -> void:
		if atmosphere_rig != null:
			atmosphere_rig.register_light_anchor(sec, pos, kind)
	)
	sector_builder.set_sector_unload_callback(func(sec: Vector2i) -> void:
		if atmosphere_rig != null:
			atmosphere_rig.unregister_sector_anchors(sec)
	)
	add_child(sector_builder)

	# 6. Physical unlockable district roadblock gates (walk/drive through on unlock — no forced teleports!)
	district_gates = DistrictGateManager.new()
	district_gates.name = "DistrictGates"
	add_child(district_gates)
	district_gates.setup(district_progression)

	# 7. Physical 3D Helper Fleet Director (live visible bots <= 55m, 1 Hz statistical beyond 60m)
	helper_fleet_director = HelperFleetDirector.new()
	helper_fleet_director.name = "HelperFleetDirector"
	add_child(helper_fleet_director)
	helper_fleet_director.configure(
		helper_fleet,
		grid,
		sparse_snow_world,
		world_nav,
		district_hazards,
		furnace_fast_travel,
		district_progression
	)
	helper_fleet_director.helper_coins_deposited.connect(func(amount: int, _pos: Vector3) -> void:
		add_coins(amount)
	)

	# Allow full asymmetric 192x192 m city bounds right from start; physical DistrictGates bound locked districts
	if player != null:
		player.set_world_bounds(
			Vector2(WorldDistricts.WORLD_MIN_X, WorldDistricts.WORLD_MIN_Z),
			Vector2(WorldDistricts.WORLD_MAX_X, WorldDistricts.WORLD_MAX_Z)
		)

	if hud_root != null:
		# Interactive 192x192 m Minimap pinned top-right below TopBar
		world_minimap = WorldMinimap.new()
		world_minimap.name = "WorldMinimap"
		world_minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		world_minimap.offset_left = -180.0
		world_minimap.offset_top = 84.0
		world_minimap.offset_right = -16.0
		world_minimap.offset_bottom = 248.0
		world_minimap.custom_minimum_size = Vector2(164.0, 164.0)
		hud_root.add_child(world_minimap)
		world_minimap.configure(district_progression, furnace_fast_travel, district_hazards)
		world_minimap.fast_travel_requested.connect(_on_fast_travel_requested)

		# Live weather / time-of-day / currencies status badge right below minimap
		var status_panel := PanelContainer.new()
		status_panel.name = "WorldStatusBadge"
		status_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		status_panel.offset_left = -280.0
		status_panel.offset_top = 254.0
		status_panel.offset_right = -16.0
		status_panel.offset_bottom = 290.0
		hud_root.add_child(status_panel)
		world_status_label = Label.new()
		world_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		world_status_label.add_theme_font_size_override("font_size", 13)
		world_status_label.text = "D0 · Штиль · Морозное утро · ★0 💎0"
		status_panel.add_child(world_status_label)

		# Diegetic proximity gate-unlock button (appears when walking up to a locked roadblock gate)
		gate_prompt_btn = Button.new()
		gate_prompt_btn.name = "GateUnlockPrompt"
		gate_prompt_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		gate_prompt_btn.offset_left = -190.0
		gate_prompt_btn.offset_top = -124.0
		gate_prompt_btn.offset_right = 190.0
		gate_prompt_btn.offset_bottom = -74.0
		gate_prompt_btn.add_theme_font_size_override("font_size", 16)
		gate_prompt_btn.visible = false
		gate_prompt_btn.pressed.connect(func() -> void:
			if _near_locked_gate_district != &"":
				_on_district_unlock_requested(_near_locked_gate_district)
		)
		hud_root.add_child(gate_prompt_btn)

		# Open-World Overlay Panel
		open_world_panel = OpenWorldPanel.new()
		open_world_panel.name = "OpenWorldPanel"
		open_world_panel.set_anchors_preset(Control.PRESET_CENTER)
		open_world_panel.offset_left = -310.0
		open_world_panel.offset_top = -220.0
		open_world_panel.offset_right = 310.0
		open_world_panel.offset_bottom = 220.0
		hud_root.add_child(open_world_panel)
		open_world_panel.configure(district_progression, furnace_fast_travel, world_atmosphere, open_world_vehicles)
		open_world_panel.district_unlock_requested.connect(_on_district_unlock_requested)
		open_world_panel.fast_travel_requested.connect(_on_fast_travel_requested)
		open_world_panel.weather_cycle_requested.connect(_on_weather_cycle_requested)
		open_world_panel.tod_cycle_requested.connect(_on_tod_cycle_requested)
		open_world_panel.vehicle_action_requested.connect(_on_vehicle_action_requested)

		# Fleet Assignment Overlay Panel
		fleet_panel = FleetAssignmentPanel.new()
		fleet_panel.name = "FleetAssignmentPanel"
		fleet_panel.set_anchors_preset(Control.PRESET_CENTER)
		fleet_panel.offset_left = -260.0
		fleet_panel.offset_top = -200.0
		fleet_panel.offset_right = 260.0
		fleet_panel.offset_bottom = 200.0
		hud_root.add_child(fleet_panel)
		fleet_panel.configure(helper_fleet, district_progression)
		fleet_panel.helper_hired.connect(_on_fleet_helper_hired)

	if top_hbox != null:
		var world_btn := Button.new()
		world_btn.name = "OpenWorldButton"
		world_btn.text = "Мир"
		world_btn.custom_minimum_size = Vector2(78.0, 44.0)
		world_btn.add_theme_font_size_override("font_size", 17)
		world_btn.pressed.connect(_on_open_world_button_pressed)
		top_hbox.add_child(world_btn)

		var fleet_btn := Button.new()
		fleet_btn.name = "FleetButton"
		fleet_btn.text = "Флот"
		fleet_btn.custom_minimum_size = Vector2(78.0, 44.0)
		fleet_btn.add_theme_font_size_override("font_size", 17)
		fleet_btn.pressed.connect(_on_fleet_button_pressed)
		top_hbox.add_child(fleet_btn)

	# Initial frame-0 streaming so the full city streetscape is visible immediately through D0 exits
	if player != null and world_streamer != null and sector_builder != null:
		var init_diff: Dictionary = world_streamer.update_focus(player.global_position, Vector3.ZERO)
		sector_builder.sync_with_streamer(init_diff)
		if snow_chunk_pool != null and sparse_snow_world != null:
			snow_chunk_pool.apply_streamer_diff(world_streamer, init_diff, sparse_snow_world)
			snow_chunk_pool.flush_gpu_uploads(sparse_snow_world)

	if world_atmosphere != null:
		var init_atmo: Dictionary = world_atmosphere.tick(0.0)
		world_atmosphere.apply_to_scene(sun_light, world_env, null)
		if atmosphere_rig != null and player != null:
			atmosphere_rig.update_rig(0.0, player.global_position, init_atmo)


func _tick_open_world_live(delta: float) -> void:
	var atmo_state: Dictionary = {}
	var melt_mult: float = 1.0
	if world_atmosphere != null:
		atmo_state = world_atmosphere.tick(delta)
		melt_mult = float(atmo_state.get("melt_multiplier", 1.0))
		world_atmosphere.apply_to_scene(sun_light, world_env, null)
		if atmosphere_rig != null and player != null:
			atmosphere_rig.update_rig(delta, player.global_position, atmo_state)
		if player != null:
			player.set_wind_velocity(atmo_state.get("wind_vector", Vector3.ZERO) as Vector3)

		# Physical Blizzard snow drift re-accumulation at 2 Hz (respecting 4.5 m furnace heat radii)
		var regrowth: float = float((atmo_state.get("weather", {}) as Dictionary).get("snow_regrowth_rate", 0.0))
		if regrowth > 0.001 and player != null:
			_blizzard_drift_timer += delta
			if _blizzard_drift_timer >= 0.50:
				_blizzard_drift_timer = 0.0
				var heated: Array[Vector3] = []
				if furnace_fast_travel != null:
					for f in furnace_fast_travel.get_unlocked_furnaces():
						heated.append(f["world_pos"] as Vector3)
				var drift_pos := player.global_position + Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))
				if grid != null and absf(drift_pos.x) <= 9.5 and absf(drift_pos.z) <= 7.5:
					grid.add_snow_drift(drift_pos, 1.35, regrowth * 1.4, heated, 4.5, 0.35)
				elif sparse_snow_world != null:
					sparse_snow_world.add_snow_drift(drift_pos, 1.4, regrowth * 1.4, heated, 4.5, 0.35)

	# Stream city sectors & outer open-world snow chunks unconditionally around the player
	if district_progression != null and grid != null:
		district_progression.set_district_clear_ratio(&"D0", grid.get_clear_ratio())
		if player != null:
			district_progression.update_player_district(player.global_position)
			if world_streamer != null:
				var diff: Dictionary = world_streamer.update_focus(player.global_position, player.velocity)
				if sector_builder != null:
					sector_builder.sync_with_streamer(diff)
				if snow_chunk_pool != null and sparse_snow_world != null:
					snow_chunk_pool.apply_streamer_diff(world_streamer, diff, sparse_snow_world)
					snow_chunk_pool.flush_gpu_uploads(sparse_snow_world)
					# Clear outer city snow seamlessly when player walks/drives outside D0!
					if district_progression.current_district_id != &"D0" and player.velocity.length_squared() > 0.04:
						var outer_res: Dictionary = sparse_snow_world.work_radius(
							player.global_position + player.get_tool_forward_direction() * 0.75,
							1.05,
							delta * 2.4 * melt_mult,
							true
						)
						var outer_vol: float = float(outer_res.get("cleared_volume", 0.0))
						if outer_vol > 0.001:
							var cur_cr: float = district_progression.get_district_clear_ratio(district_progression.current_district_id)
							district_progression.set_district_clear_ratio(district_progression.current_district_id, clampf(cur_cr + outer_vol * 0.002, 0.0, 1.0))
							snow_chunk_pool.flush_gpu_uploads(sparse_snow_world)

	# Step live physical 3D helper bots (<= 55m) and statistical off-screen fleet (> 60m)
	var physical_uids: Dictionary = {}
	if helper_fleet_director != null and player != null:
		helper_fleet_director.tick(delta, player.global_position, melt_mult)
		physical_uids = helper_fleet_director.get_physical_active_uids()

	if helper_fleet != null and district_progression != null:
		var sim_res: Dictionary = helper_fleet.tick_fleet(
			delta,
			district_progression.current_district_id,
			district_progression,
			physical_uids
		)
		var earned: int = int(sim_res["coins_earned"])
		if earned > 0:
			add_coins(earned)

	_world_ui_timer = maxf(_world_ui_timer - delta, 0.0)
	if _world_ui_timer <= 0.0:
		_world_ui_timer = 0.25
		if world_minimap != null and player != null:
			world_minimap.update_player_marker(player.global_position, player.get_tool_forward_direction())
		_update_gate_proximity_prompt()
		_refresh_world_status_badge()


func _update_gate_proximity_prompt() -> void:
	if gate_prompt_btn == null or district_gates == null or player == null:
		return
	var near: Dictionary = district_gates.get_nearest_locked_gate(player.global_position, 5.5)
	if near.is_empty():
		gate_prompt_btn.visible = false
		_near_locked_gate_district = &""
		return
	var target_d: StringName = near["to"] as StringName
	_near_locked_gate_district = target_d
	var d_info: Dictionary = WorldDistricts.get_district_by_id(target_d)
	var d_name: String = str(d_info.get("name", String(target_d)))
	var cost: int = int(d_info.get("unlock_cost", 0))
	gate_prompt_btn.text = "Открыть проезд: %s (%d монет)" % [d_name, cost]
	gate_prompt_btn.visible = true


func _refresh_world_status_badge() -> void:
	if world_status_label == null or world_atmosphere == null or district_progression == null:
		return
	var w_name: String = String(world_atmosphere.get_current_weather().get("name", "Штиль"))
	var t_name: String = String(world_atmosphere.get_current_tod_blended().get("name", "Утро"))
	world_status_label.text = "%s · %s · %s · ★%d 💎%d" % [
		String(district_progression.current_district_id),
		w_name,
		t_name,
		warmth_stars,
		frost_crystals,
	]


func _on_open_world_button_pressed() -> void:
	if fleet_panel != null and fleet_panel.visible:
		fleet_panel.close_panel()
	if upgrade_panel != null and upgrade_panel.visible:
		upgrade_panel.close_panel()
	if open_world_panel != null:
		open_world_panel.toggle_panel(coins, warmth_stars, frost_crystals)


func _on_fleet_button_pressed() -> void:
	if open_world_panel != null and open_world_panel.visible:
		open_world_panel.close_panel()
	if upgrade_panel != null and upgrade_panel.visible:
		upgrade_panel.close_panel()
	if fleet_panel != null:
		if fleet_panel.visible:
			fleet_panel.close_panel()
		else:
			fleet_panel.open_panel(coins)


func _on_district_unlock_requested(district_id: StringName) -> void:
	if district_progression == null:
		return
	var res: Dictionary = district_progression.unlock_district(district_id, coins, warmth_stars)
	if bool(res["ok"]):
		coins = int(res["remaining_coins"])
		warmth_stars = int(res["remaining_stars"]) + 1 # Award 1 Warmth Star per newly unlocked district
		if furnace_fast_travel != null:
			var f_list: Array[Dictionary] = FurnaceFastTravel.get_furnaces_in_district(district_id)
			if not f_list.is_empty():
				furnace_fast_travel.unlock_furnace(f_list[0]["id"] as StringName)
		if player != null:
			player.set_arena_bounds(Vector2(95.0, 110.0))
		_refresh_coins_and_upgrades_ui()
		if open_world_panel != null:
			open_world_panel.refresh(coins, warmth_stars, frost_crystals)
		if world_minimap != null:
			world_minimap.queue_redraw()


func _on_fast_travel_requested(furnace_id: StringName) -> void:
	if furnace_fast_travel == null or player == null:
		return
	var res: Dictionary = furnace_fast_travel.execute_fast_travel(furnace_id, district_progression)
	if bool(res["ok"]):
		player.global_position = res["spawn_pos"] as Vector3
		player.velocity = Vector3.ZERO
		if open_world_panel != null and open_world_panel.visible:
			open_world_panel.close_panel()
		if world_minimap != null:
			world_minimap.update_player_marker(player.global_position, player.get_tool_forward_direction())
		_refresh_world_status_badge()


func _on_weather_cycle_requested() -> void:
	if world_atmosphere != null:
		world_atmosphere.cycle_weather_next()
		world_atmosphere.apply_to_scene(sun_light, world_env, ambient_snowfall)
		_refresh_world_status_badge()
		if open_world_panel != null:
			open_world_panel.refresh(coins, warmth_stars, frost_crystals)


func _on_tod_cycle_requested() -> void:
	if world_atmosphere != null:
		world_atmosphere.cycle_tod_next()
		world_atmosphere.apply_to_scene(sun_light, world_env, ambient_snowfall)
		_refresh_world_status_badge()
		if open_world_panel != null:
			open_world_panel.refresh(coins, warmth_stars, frost_crystals)


func _on_vehicle_action_requested(vehicle_id: StringName) -> void:
	if open_world_vehicles == null:
		return
	if open_world_vehicles.is_vehicle_unlocked(vehicle_id):
		if open_world_vehicles.mounted_vehicle_id == vehicle_id:
			open_world_vehicles.dismount_vehicle()
		else:
			open_world_vehicles.mount_vehicle(vehicle_id)
	else:
		var res: Dictionary = open_world_vehicles.unlock_vehicle(vehicle_id, coins, warmth_stars)
		if bool(res["ok"]):
			coins = int(res["remaining_coins"])
			warmth_stars = int(res["remaining_stars"])
			open_world_vehicles.mount_vehicle(vehicle_id)
	_refresh_coins_and_upgrades_ui()
	if open_world_panel != null:
		open_world_panel.refresh(coins, warmth_stars, frost_crystals)


func _on_fleet_helper_hired(_type_id: StringName, _district_id: StringName) -> void:
	if fleet_panel != null:
		coins = fleet_panel._coins
		_refresh_coins_and_upgrades_ui()
