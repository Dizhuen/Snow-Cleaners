class_name LevelController
extends Node3D
## Orchestrates a playable Snow Cleaners location (Courtyard vertical slice in M1).

signal location_completed(location_id: StringName, bonus_mult: float)
signal coins_changed(total_coins: int)

@export var snow_config: SnowConfig = null
@export var upgrade_config: UpgradeConfig = null
@export var location_config: LocationConfig = null

var grid: SnowGridData = null
var coins: int = 0
var income_multiplier: float = 1.0
var speed_multiplier: float = 1.0
var is_completed: bool = false

var upgrade_levels: Dictionary = {}
var manholes: Array[SteamManhole] = []
var helpers: Array[HelperWorker] = []

var _last_clear_ratio: float = -1.0
var _last_remaining_cells: int = -1
var _last_can_hitch: bool = false
var _last_is_hitched: bool = false
var _last_trailer_snow: float = -1.0
var _last_backpack_snow: float = -1.0
var _last_tool_id: int = -1
var _last_blower_unlocked: bool = false
var _last_auto_select: bool = true

@onready var snow_renderer: SnowChunkRenderer = $SnowChunkRenderer
@onready var particle_pool: SnowParticlePool = $SnowParticlePool
@onready var last_five_highlighter: LastFiveHighlighter = $LastFiveHighlighter
@onready var player: PlayerController = $Player
@onready var trailer: SnowTrailer = $SnowTrailer
@onready var manholes_root: Node3D = $Manholes
@onready var helpers_root: Node3D = $Helpers

@onready var virtual_joystick: VirtualJoystick = $GameHUD/RootControl/VirtualJoystick
@onready var touch_controls: TouchControls = $GameHUD/RootControl/TouchControls
@onready var upgrade_panel: UpgradePanel = $GameHUD/RootControl/UpgradePanel
@onready var onboarding_hint: OnboardingHint = $GameHUD/RootControl/OnboardingHint
@onready var location_label: Label = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/LocationLabel
@onready var progress_bar: ProgressBar = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/ProgressBar
@onready var backpack_label: Label = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/BackpackLabel
@onready var trailer_label: Label = $GameHUD/RootControl/TopBar/TopMargin/TopHBox/TrailerLabel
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

	_connect_ui_signals()
	restart_level()


func restart_level() -> void:
	is_completed = false
	coins = 0
	income_multiplier = 1.0
	speed_multiplier = 1.0
	_reset_upgrade_levels()
	_clear_dynamic_entities()

	# Build snow grid and clear starting asphalt pad
	grid = SnowGridData.new()
	grid.setup(location_config.grid_width, location_config.grid_height, snow_config)
	grid.populate_test_field(location_config.crust_ratio)
	grid.clear_spawn_area(location_config.spawn_position, location_config.spawn_clear_radius)
	grid.clear_spawn_area(location_config.trailer_spawn_position, 2.0)

	if snow_renderer != null:
		snow_renderer.build(grid)
	if last_five_highlighter != null:
		last_five_highlighter.setup(grid)

	var half_ext: Vector2 = grid.get_world_half_extents()

	if player != null:
		player.global_position = location_config.spawn_position
		player.velocity = Vector3.ZERO
		player.set_arena_bounds(half_ext)
		if player.tool_controller != null:
			player.tool_controller.setup(upgrade_config)

	if trailer != null:
		trailer.global_position = location_config.trailer_spawn_position
		trailer.setup(upgrade_config, half_ext)

	_spawn_manholes()

	if upgrade_panel != null:
		upgrade_panel.configure(upgrade_config, location_config.max_helpers)
		upgrade_panel.close_panel()
	if completion_overlay != null:
		completion_overlay.visible = false
	if onboarding_hint != null:
		onboarding_hint.reset_onboarding()

	_invalidate_hud_cache()
	_sync_hud_if_dirty()


func _physics_process(delta: float) -> void:
	if is_completed or grid == null or player == null:
		return

	# 1. Player tool work
	var tc: ToolController = player.tool_controller
	if tc != null:
		tc.tick_work(delta, grid, particle_pool, player.global_position, player.facing_direction)
		if onboarding_hint != null and onboarding_hint.current_step == 0 and tc.backpack_snow >= tc.get_backpack_capacity() * 0.65:
			onboarding_hint.advance_to(1)

	# 2. Automatic backpack -> trailer transfer when near trailer
	if tc != null and trailer != null and tc.backpack_snow > 0.01 and trailer.has_space():
		if trailer.can_deposit(player.global_position):
			var moved: float = tc.deposit_to_trailer(trailer.get_free_space())
			if moved > 0.0:
				trailer.add_snow(moved)

	# 3. Steam manholes hint + trigger check
	for mh in manholes:
		if is_instance_valid(mh):
			mh.update_hint(player.global_position, delta)
			var trig: Dictionary = mh.check_and_trigger(grid, particle_pool, income_multiplier)
			if bool(trig["triggered"]):
				var earned: int = int(trig["coins"])
				if earned > 0:
					add_coins(earned)
				if onboarding_hint != null and onboarding_hint.current_step <= 2:
					onboarding_hint.advance_to(3)

	# 4. Sync dirty MultiMesh snow chunks & last-5% highlight markers
	if snow_renderer != null:
		var updated: int = snow_renderer.sync_dirty_chunks()
		if updated > 0 and last_five_highlighter != null:
			last_five_highlighter.refresh()

	# 5. Check 100% completion
	if grid.get_remaining_snow_cells() <= 0 and not is_completed:
		_complete_location()

	# 6. Event-driven / dirty-checked HUD sync
	_sync_hud_if_dirty()


func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	coins_changed.emit(coins)
	if EventBus != null:
		EventBus.coins_changed.emit(coins)
	_refresh_coins_and_upgrades_ui()


func unload_trailer() -> int:
	if trailer == null:
		return 0
	var earned: int = trailer.unload()
	if earned > 0:
		add_coins(earned)
		if onboarding_hint != null and onboarding_hint.current_step <= 1:
			onboarding_hint.advance_to(2)
	_sync_hud_if_dirty()
	return earned


func toggle_trailer_hitch() -> bool:
	if trailer == null or player == null:
		return false
	var hitched: bool = trailer.toggle_hitch(player)
	if hitched and onboarding_hint != null and onboarding_hint.current_step <= 3:
		onboarding_hint.advance_to(4)
	_sync_hud_if_dirty()
	return hitched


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
		UpgradeConfig.BRANCH_TRAILER:
			if trailer != null:
				trailer.set_level(new_lvl)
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
	if trailer != null:
		trailer.income_multiplier = income_multiplier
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


func _spawn_manholes() -> void:
	if manholes_root == null:
		return
	for i in range(location_config.manhole_positions.size()):
		var mh := SteamManhole.new()
		mh.name = "SteamManhole_%d" % i
		manholes_root.add_child(mh)
		mh.setup(
			location_config.manhole_positions[i],
			location_config.manhole_melt_radius,
			upgrade_config.manhole_hint_radius,
			upgrade_config.manhole_coins_per_snow
		)
		manholes.append(mh)


func _spawn_helper() -> void:
	if helpers_root == null or trailer == null:
		return
	var h := HelperWorker.new()
	h.name = "Helper_%d" % helpers.size()
	helpers_root.add_child(h)
	h.global_position = trailer.global_position + Vector3(1.2, 0.0, 0.4 * float(helpers.size()))
	var h_lvl: int = int(upgrade_levels.get(UpgradeConfig.BRANCH_HELPER_UPGRADE, 1))
	h.setup(grid, trailer, upgrade_config, particle_pool, h_lvl)
	h.speed_multiplier = speed_multiplier
	helpers.append(h)


func _clear_dynamic_entities() -> void:
	for mh in manholes:
		if is_instance_valid(mh):
			mh.queue_free()
	manholes.clear()
	for h in helpers:
		if is_instance_valid(h):
			h.queue_free()
	helpers.clear()


func _reset_upgrade_levels() -> void:
	upgrade_levels = {
		UpgradeConfig.BRANCH_SHOVEL: 1,
		UpgradeConfig.BRANCH_BLOWER: 0,
		UpgradeConfig.BRANCH_BACKPACK: 1,
		UpgradeConfig.BRANCH_TRAILER: 1,
		UpgradeConfig.BRANCH_HELPER_HIRE: 0,
		UpgradeConfig.BRANCH_HELPER_UPGRADE: 1,
	}


func _connect_ui_signals() -> void:
	if virtual_joystick != null and player != null:
		virtual_joystick.direction_changed.connect(player.set_joystick_direction)
	if touch_controls != null:
		touch_controls.tool_switched.connect(_on_tool_switched)
		touch_controls.auto_work_toggled.connect(_on_auto_work_toggled)
		touch_controls.hitch_pressed.connect(func() -> void: toggle_trailer_hitch())
		touch_controls.unload_pressed.connect(func() -> void: unload_trailer())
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
	_last_can_hitch = false
	_last_is_hitched = false
	_last_trailer_snow = -1.0
	_last_backpack_snow = -1.0
	_last_tool_id = -1
	_last_blower_unlocked = false
	_last_auto_select = true
	_refresh_coins_and_upgrades_ui()


func _refresh_coins_and_upgrades_ui() -> void:
	if coins_label != null:
		coins_label.text = "Монеты: %s" % NumberFormatter.format_compact(float(coins), 1)
	if upgrade_panel != null:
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
		if not is_equal_approx(tc.backpack_snow, _last_backpack_snow):
			_last_backpack_snow = tc.backpack_snow
			if backpack_label != null:
				backpack_label.text = "Рюкзак: %d/%d" % [int(round(tc.backpack_snow)), int(round(tc.get_backpack_capacity()))]
		if tc.active_tool != _last_tool_id or tc.is_blower_unlocked() != _last_blower_unlocked or tc.auto_tool_select != _last_auto_select:
			_last_tool_id = tc.active_tool
			_last_blower_unlocked = tc.is_blower_unlocked()
			_last_auto_select = tc.auto_tool_select
			if touch_controls != null:
				touch_controls.update_tool_state(tc.active_tool, tc.is_blower_unlocked(), tc.auto_tool_select)

	if trailer != null and player != null:
		var can_h: bool = trailer.can_hitch(player)
		if can_h != _last_can_hitch or trailer.is_hitched != _last_is_hitched:
			_last_can_hitch = can_h
			_last_is_hitched = trailer.is_hitched
			if touch_controls != null:
				touch_controls.update_hitch_state(trailer.is_hitched, can_h)
		if not is_equal_approx(trailer.current_snow, _last_trailer_snow):
			_last_trailer_snow = trailer.current_snow
			if trailer_label != null:
				trailer_label.text = "Прицеп: %d/%d" % [int(round(trailer.current_snow)), int(round(trailer.get_capacity()))]
			if touch_controls != null:
				touch_controls.update_unload_state(trailer.current_snow, trailer.get_capacity(), trailer.preview_unload_coins())
