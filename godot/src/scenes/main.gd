extends Node3D
## Complete playable 2.5D Open-World gameplay loop for Snow Cleaners (Godot 4.8 Mobile):
## - Full 224x224 m WinterWorld (.glb) with mobile culling, shadow budget, & Day/Dusk Lookdev
## - Lazy-streamed 896x896 (224x224 m) deformable SnowGridData + lean 5-tap terrain-following SnowBlanketRenderer
## - 10 unlockable UnloadStation stoves with 3D beacons + up to 6 autonomous HelperWorker robots
## - FreeOrbitCamera (360-deg free orbit, pitch tilt, pinch/wheel zoom) + exact building-only LOS fade
## - 10-branch open-world progression + Nordic Frosted-Glass HUD + Minimap + Zero-lag WAV/OGG Audio + SCV2 Auto-Save & Reset

const SNOW_CONFIG_RES: SnowConfig = preload("res://src/snow/snow_config.tres")
const BALANCE_CONFIG_RES: UpgradeConfig = preload("res://src/data/balance_default.tres")

# Full 224x224 m playable open world (896x896 cells @ 0.25 m = 14x14 lazy-streamed chunks)
const SNOW_GRID_CELLS: int = 896
const WORLD_CELL_SIZE: float = 0.25
const WORLD_GRID_CENTER := Vector2(0.0, -14.0)
const WORLD_MIN_XZ := Vector2(-106.0, -118.0)
const WORLD_MAX_XZ := Vector2(106.0, 90.0)
const SNOW_STREAM_ACTIVE_RADIUS: float = 34.0
const SNOW_STREAM_LOD_RADIUS: float = 18.0
const PLAYER_SPAWN_XZ := Vector2(0.25, 1.75)

const MAX_HELPERS: int = 6
const PRESTIGE_STEP: float = 1.25
const BUILDING_FADE_TRANSPARENCY: float = 0.74
const DISTRICT_COMPLETE_THRESHOLD: float = 0.95
const AUTOSAVE_INTERVAL_SEC: float = 20.0
const SAVE_SLOT_ID: String = "main_world"

@onready var lookdev: WinterLookdev = $WinterLookdev
@onready var winter_world: Node3D = $WinterWorld
@onready var player: PlayerController = $Player
@onready var hud: CanvasLayer = $GameHUD

var _snow_grid: SnowGridData = null
var _snow_renderer: SnowBlanketRenderer = null
var _particle_pool: SnowParticlePool = null
var _clump_pool: SnowClumpPool = null
var _trail_pool: SnowTrailPool = null
var _last_five: LastFiveHighlighter = null
var _sound_bank: GameSoundBank = null
var _atmosphere_fx: WinterAtmosphereFX = null
var _combo_pill: PanelContainer = null
var _combo_label: Label = null

var _stations: Array[UnloadStation] = []
var _helpers: Array[HelperWorker] = []

# Tall buildings only (never benches, lamps, cars, fences) for exact camera->player LOS fade
var _building_occluders: Array[Dictionary] = []
var _occluder_check_accum: float = 0.0

# Economy & progression state (1-based starter branches, 0-based unlockables)
var coins: int = 0
var prestige_multiplier: float = 1.0
var _levels: Dictionary = UpgradeConfig.get_default_levels()
var _completed_districts: Dictionary = {} # int district_id -> true
var _completed_shown: bool = false
var _unload_clump_cd: float = 0.0
var _hud_sync_accum: float = 0.0
var _stream_accum: float = 0.0
var _snow_sync_accum: float = 0.0
var _autosave_accum: float = 0.0
var _save_dirty: bool = false
var _last_backpack_warn_state: bool = false
var _last_upgrades_can_buy: int = -1 # -1 = uninitialized, 0 = false, 1 = true (prevents per-frame StyleBox rebuilds!)
var _displayed_district_id: int = 0
var _pending_district_id: int = 0
var _district_switch_timer: float = 0.0
var _full_backpack_toast_cd: float = 0.0

# HUD references
var _joystick: TouchJoystick = null
var _touch_controls: TouchControls = null
var _upgrade_panel: UpgradePanel = null
var _settings_modal: SettingsModal = null
var _onboarding: OnboardingHint = null
var _minimap: WorldMinimap = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
var _location_label: Label = null
var _progress_bar: ProgressBar = null
var _backpack_label: Label = null
var _backpack_bar: ProgressBar = null
var _stations_label: Label = null
var _coins_label: Label = null
var _upgrades_btn: Button = null
var _lookdev_btn: Button = null
var _settings_btn: Button = null
var _completion_overlay: PanelContainer = null
var _replay_btn: Button = null


func _ready() -> void:
	_setup_audio()
	_setup_snow_and_vfx()
	_optimize_world_and_mask_snow()
	_setup_stations()
	if _snow_grid != null:
		_snow_grid.rebuild_district_stats()
	_setup_player()
	_setup_atmosphere_fx()
	_setup_hud()
	if not _is_headless() and player != null and player.orbit_camera != null:
		player.orbit_camera.play_intro_swoop(1.65)
	if not _is_headless():
		if load_progress():
			_show_toast("Прогресс загружен!", UiTheme.COL_CYAN)
	_refresh_hud(true)


func _notification(what: int) -> void:
	if _is_headless():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_progress()


func _is_headless() -> bool:
	return DisplayServer.get_name().to_lower().contains("headless")


func _setup_atmosphere_fx() -> void:
	_atmosphere_fx = WinterAtmosphereFX.new()
	_atmosphere_fx.name = "WinterAtmosphereFX"
	add_child(_atmosphere_fx)
	_atmosphere_fx.setup(player, winter_world, _stations)
	if lookdev != null:
		var df: float = lookdev.get_blend_factor()
		_atmosphere_fx.set_dusk_factor(df)
		if _snow_renderer != null:
			_snow_renderer.set_dusk_factor(df)


func _setup_audio() -> void:
	_sound_bank = GameSoundBank.new()
	_sound_bank.name = "GameSoundBank"
	add_child(_sound_bank)


func _setup_snow_and_vfx() -> void:
	var world_snow_cfg: SnowConfig = SNOW_CONFIG_RES.duplicate() as SnowConfig
	if world_snow_cfg == null:
		world_snow_cfg = SnowConfig.new()
	world_snow_cfg.cell_size = WORLD_CELL_SIZE

	_snow_grid = SnowGridData.new()
	_snow_grid.setup(SNOW_GRID_CELLS, SNOW_GRID_CELLS, world_snow_cfg, WORLD_GRID_CENTER)
	_snow_grid.populate_test_field(0.18)

	var spawn_pos: Vector3 = player.global_position if player != null else Vector3(PLAYER_SPAWN_XZ.x, 0.0, PLAYER_SPAWN_XZ.y)
	_snow_grid.clear_spawn_area(spawn_pos, 2.2)
	_snow_grid.block_ellipse_xz(-38.0, -6.0, 12.4, 16.2)

	_snow_renderer = SnowBlanketRenderer.new()
	_snow_renderer.name = "SnowBlanketRenderer"
	add_child(_snow_renderer)
	_snow_renderer.build(
		_snow_grid,
		true,
		spawn_pos,
		SNOW_STREAM_ACTIVE_RADIUS,
		SNOW_STREAM_LOD_RADIUS,
		true
	)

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


func _optimize_world_and_mask_snow() -> void:
	if winter_world == null:
		return
	_building_occluders.clear()
	var bld_groups: Dictionary = {}
	_process_world_node_recursive(winter_world, "", bld_groups)
	for g_key in bld_groups.keys():
		_building_occluders.append(bld_groups[g_key])
	if _snow_renderer != null:
		_snow_renderer.sync_dirty()


func _process_world_node_recursive(node: Node, active_building_key: String, bld_groups: Dictionary) -> void:
	var node_low: String = node.name.to_lower()
	var node_is_building: bool = (
		"townhouse" in node_low or "house" in node_low or "shop" in node_low
		or "townhall" in node_low or "clocktower" in node_low or "chalet" in node_low
		or "depot" in node_low or "saltdome" in node_low or "gondola" in node_low
		or "skilodge" in node_low or "observatory" in node_low or "lighthouse" in node_low
		or "ranger_cabin" in node_low
	)
	var cur_bld_key: String = active_building_key
	if cur_bld_key.is_empty() and node_is_building:
		cur_bld_key = str(node.get_instance_id())
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nlow: String = mi.name.to_lower()
		var is_ground: bool = (
			"terrain" in nlow or "road_" in nlow or "plaza_" in nlow
			or "apron_" in nlow or "pond" in nlow or "puddle" in nlow
			or "curb" in nlow or "hatch" in nlow
		)
		var is_small_prop: bool = (
			"icicle" in nlow or "mailbox" in nlow or "woodshed" in nlow
			or "bush" in nlow or "streetsign" in nlow or "bench" in nlow
			or "snowbank" in nlow or "garland" in nlow or "hatch" in nlow
		)
		var is_med_prop: bool = (
			"lamp" in nlow or "pole" in nlow or "wire" in nlow
			or "car_" in nlow or "stall" in nlow or "fence" in nlow
			or "stonewall" in nlow or "pylon" in nlow
		)
		var is_tree: bool = "pine" in nlow or "tree" in nlow
		var is_building: bool = (
			"townhouse" in nlow or "house" in nlow or "shop" in nlow
			or "townhall" in nlow or "clocktower" in nlow or "chalet" in nlow
			or "depot" in nlow or "saltdome" in nlow or "gondola" in nlow
			or "skilodge" in nlow or "observatory" in nlow or "lighthouse" in nlow
			or "ranger_cabin" in nlow
		)

		if is_ground:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif is_small_prop:
			mi.visibility_range_end = 36.0
			mi.visibility_range_end_margin = 4.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif is_med_prop:
			mi.visibility_range_end = 56.0
			mi.visibility_range_end_margin = 5.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif is_tree:
			mi.visibility_range_end = 78.0
			mi.visibility_range_end_margin = 6.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif is_building:
			mi.visibility_range_end = 130.0
			mi.visibility_range_end_margin = 8.0

		if _snow_grid != null and (is_building or "car_" in nlow or "stall" in nlow or "woodshed" in nlow):
			var local_aabb: AABB = mi.get_aabb()
			if local_aabb.size.x > 0.5 and local_aabb.size.z > 0.5:
				var world_aabb: AABB = mi.global_transform * local_aabb
				var pad: float = 0.35 if is_building else 0.18
				_snow_grid.block_aabb_xz(
					world_aabb.position.x + pad,
					world_aabb.end.x - pad,
					world_aabb.position.z + pad,
					world_aabb.end.z - pad
				)
		var belongs_to_building: bool = is_building or not cur_bld_key.is_empty()
		if belongs_to_building:
			var b_key: String = cur_bld_key if not cur_bld_key.is_empty() else str(mi.get_instance_id())
			var mi_aabb: AABB = mi.global_transform * mi.get_aabb()
			if not bld_groups.has(b_key):
				bld_groups[b_key] = {
					"aabb": mi_aabb.grow(0.25),
					"mesh": mi,
					"meshes": [mi],
					"fade": 0.0,
					"occluded": false,
					"fade_mats_per_mesh": {},
					"overrides_applied": false,
				}
			else:
				var grp: Dictionary = bld_groups[b_key] as Dictionary
				grp["aabb"] = (grp["aabb"] as AABB).merge(mi_aabb.grow(0.25))
				(grp["meshes"] as Array).append(mi)

	for child in node.get_children():
		_process_world_node_recursive(child, cur_bld_key, bld_groups)


func _update_building_occlusion(delta: float) -> void:
	if _building_occluders.is_empty() or player == null or player.camera_3d == null:
		return

	_occluder_check_accum += delta
	if _occluder_check_accum >= 0.06:
		_occluder_check_accum = 0.0
		var cam: Camera3D = player.camera_3d
		var cam_pos: Vector3 = cam.global_position
		var cam_right: Vector3 = cam.global_transform.basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized() if cam_right.length_squared() > 0.001 else Vector3.RIGHT
		var cam_fwd: Vector3 = -cam.global_transform.basis.z
		cam_fwd.y = 0.0
		cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.001 else Vector3.FORWARD

		var p_head: Vector3 = player.global_position + Vector3(0.0, 0.90, 0.0)
		var p_feet: Vector3 = player.global_position + Vector3(0.0, 0.20, 0.0)
		var p_left: Vector3 = player.global_position - cam_right * 1.8 + Vector3(0.0, 0.30, 0.0)
		var p_right: Vector3 = player.global_position + cam_right * 1.8 + Vector3(0.0, 0.30, 0.0)
		var p_back: Vector3 = player.global_position + cam_fwd * 1.8 + Vector3(0.0, 0.30, 0.0)

		for entry in _building_occluders:
			var aabb: AABB = entry["aabb"] as AABB
			var blocked: bool = (
				aabb.intersects_segment(cam_pos, p_head)
				or aabb.intersects_segment(cam_pos, p_feet)
				or aabb.intersects_segment(cam_pos, p_left)
				or aabb.intersects_segment(cam_pos, p_right)
				or aabb.intersects_segment(cam_pos, p_back)
			)
			entry["occluded"] = blocked

	var fade_step: float = minf(12.0 * delta, 1.0)
	for entry in _building_occluders:
		var cur_f: float = float(entry["fade"])
		var target_f: float = BUILDING_FADE_TRANSPARENCY if bool(entry["occluded"]) else 0.0
		if absf(cur_f - target_f) <= 0.005:
			continue
		cur_f = lerpf(cur_f, target_f, fade_step)
		if cur_f < 0.015 and target_f == 0.0:
			cur_f = 0.0
		entry["fade"] = cur_f
		_apply_building_fade(entry, cur_f)


func _apply_building_fade(entry: Dictionary, fade_amount: float) -> void:
	var meshes: Array = entry.get("meshes", []) as Array
	if meshes.is_empty():
		return
	if fade_amount <= 0.001:
		if bool(entry["overrides_applied"]):
			for m_v in meshes:
				var mi: MeshInstance3D = m_v as MeshInstance3D
				if mi != null and mi.mesh != null:
					for s in range(mi.mesh.get_surface_count()):
						mi.set_surface_override_material(s, null)
			entry["overrides_applied"] = false
		return

	var mats_map: Dictionary = entry["fade_mats_per_mesh"] as Dictionary
	var alpha_val: float = clampf(1.0 - fade_amount, 0.18, 1.0)
	var need_apply: bool = not bool(entry["overrides_applied"])

	for m_v in meshes:
		var mi: MeshInstance3D = m_v as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var mid: int = mi.get_instance_id()
		var surf_cnt: int = mi.mesh.get_surface_count()
		var fade_mats: Array = mats_map.get(mid, []) as Array
		if fade_mats.is_empty():
			for s in range(surf_cnt):
				var src: Material = mi.mesh.surface_get_material(s)
				var fm: StandardMaterial3D = null
				if src is StandardMaterial3D:
					fm = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				else:
					fm = StandardMaterial3D.new()
				fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				fm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				fm.cull_mode = BaseMaterial3D.CULL_BACK
				fm.set_meta("base_emission", fm.emission_energy_multiplier)
				fade_mats.append(fm)
			mats_map[mid] = fade_mats
		for s in range(mini(surf_cnt, fade_mats.size())):
			var fm: StandardMaterial3D = fade_mats[s] as StandardMaterial3D
			if fm != null:
				fm.albedo_color.a = alpha_val
				if fm.emission_enabled:
					fm.emission_energy_multiplier = float(fm.get_meta("base_emission", 1.0)) * alpha_val * alpha_val
				if need_apply:
					mi.set_surface_override_material(s, fm)
	entry["overrides_applied"] = true


func _setup_stations() -> void:
	var station_defs: Array[Dictionary] = [
		{"id": &"station_d0_hub", "xz": Vector2(-6.2, 2.2), "cost": 0, "unlocked": true, "rot_y": -25.0},
		{"id": &"station_d0b_alley", "xz": Vector2(30.0, 2.0), "cost": 150, "unlocked": false, "rot_y": 15.0},
		{"id": &"station_d1_bakery", "xz": Vector2(8.0, 16.5), "cost": 350, "unlocked": false, "rot_y": 0.0},
		{"id": &"station_d2_park", "xz": Vector2(-20.0, -12.0), "cost": 600, "unlocked": false, "rot_y": 45.0},
		{"id": &"station_d3_fair", "xz": Vector2(18.0, -32.0), "cost": 950, "unlocked": false, "rot_y": 180.0},
		{"id": &"station_d5_depot", "xz": Vector2(-18.0, 64.5), "cost": 1400, "unlocked": false, "rot_y": 0.0},
		{"id": &"station_d4_chalets", "xz": Vector2(66.0, -14.0), "cost": 2000, "unlocked": false, "rot_y": -90.0},
		{"id": &"station_d8_forest", "xz": Vector2(-76.0, -10.0), "cost": 2800, "unlocked": false, "rot_y": 75.0},
		{"id": &"station_d6_gondola", "xz": Vector2(62.0, -88.0), "cost": 3800, "unlocked": false, "rot_y": -145.0},
		{"id": &"station_d7_observatory", "xz": Vector2(-54.0, -86.0), "cost": 5000, "unlocked": false, "rot_y": 140.0},
	]
	for sd in station_defs:
		var xz: Vector2 = sd["xz"] as Vector2
		var pos := Vector3(xz.x, WorldTerrain.get_height(xz.x, xz.y), xz.y)
		var st := UnloadStation.new()
		st.name = String(sd["id"])
		add_child(st)
		st.setup(
			sd["id"],
			pos,
			int(sd["cost"]),
			bool(sd["unlocked"]),
			BALANCE_CONFIG_RES.station_base_unload_radius,
			BALANCE_CONFIG_RES.station_interact_radius,
			BALANCE_CONFIG_RES.station_unload_rate
		)
		st.rotation_degrees.y = float(sd["rot_y"])
		_snow_grid.clear_spawn_area(pos, 2.4)
		_stations.append(st)

	_snow_renderer.sync_dirty()


func _setup_player() -> void:
	if player == null:
		return
	player.follow_world_terrain = true
	player.set_world_bounds(WORLD_MIN_XZ, WORLD_MAX_XZ, 1.0)
	player.global_position = Vector3(
		PLAYER_SPAWN_XZ.x,
		WorldTerrain.get_height(PLAYER_SPAWN_XZ.x, PLAYER_SPAWN_XZ.y),
		PLAYER_SPAWN_XZ.y
	)
	_sync_player_move_speed()
	if player.tool_controller != null:
		player.tool_controller.setup(BALANCE_CONFIG_RES)
		player.tool_controller.active_tool_changed.connect(_on_active_tool_changed)
	if _snow_renderer != null:
		_snow_renderer.update_streaming_focus(player.global_position, SNOW_STREAM_ACTIVE_RADIUS, SNOW_STREAM_LOD_RADIUS)


func _sync_player_move_speed() -> void:
	if player == null:
		return
	var spd_lv: int = int(_levels.get(UpgradeConfig.BRANCH_MOVE_SPEED, 1))
	player.move_speed = BALANCE_CONFIG_RES.get_player_move_speed(spd_lv) * minf(prestige_multiplier, 1.6)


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

	var top_row: HBoxContainer = root.get_node_or_null("TopRow") as HBoxContainer
	if top_row != null:
		var dist_pill: PanelContainer = top_row.get_node_or_null("DistrictPill") as PanelContainer
		if dist_pill != null:
			dist_pill.add_theme_stylebox_override("panel", UiTheme.make_glass_panel(14, UiTheme.COL_GLASS_BORDER, UiTheme.COL_GLASS_BG, 14.0, 7.0, 1))
			_location_label = dist_pill.get_node_or_null("DistrictVBox/LocationLabel") as Label
			_progress_bar = dist_pill.get_node_or_null("DistrictVBox/ProgressBar") as ProgressBar
			if _location_label != null:
				_location_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
			UiTheme.style_progress_bar(_progress_bar, UiTheme.COL_CYAN, 5)

		var bp_pill: PanelContainer = top_row.get_node_or_null("BackpackPill") as PanelContainer
		if bp_pill != null:
			bp_pill.add_theme_stylebox_override("panel", UiTheme.make_glass_panel(14, UiTheme.COL_GLASS_BORDER, UiTheme.COL_GLASS_BG, 12.0, 7.0, 1))
			_backpack_label = bp_pill.get_node_or_null("BackpackVBox/BackpackLabel") as Label
			_backpack_bar = bp_pill.get_node_or_null("BackpackVBox/BackpackBar") as ProgressBar
			if _backpack_label != null:
				_backpack_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)
			UiTheme.style_progress_bar(_backpack_bar, UiTheme.COL_MINT, 4)

		var st_pill: PanelContainer = top_row.get_node_or_null("StationsPill") as PanelContainer
		if st_pill != null:
			st_pill.add_theme_stylebox_override("panel", UiTheme.make_glass_panel(14, UiTheme.COL_GLASS_BORDER, UiTheme.COL_GLASS_BG, 12.0, 10.0, 1))
			_stations_label = st_pill.get_node_or_null("StationsLabel") as Label
			if _stations_label != null:
				_stations_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_PRIMARY)

		var coins_pill: PanelContainer = top_row.get_node_or_null("CoinsPill") as PanelContainer
		if coins_pill != null:
			coins_pill.add_theme_stylebox_override("panel", UiTheme.make_glass_panel(14, Color(0.98, 0.78, 0.28, 0.70), Color(0.14, 0.11, 0.04, 0.88), 14.0, 9.0, 2))
			_coins_label = coins_pill.get_node_or_null("CoinsLabel") as Label
			if _coins_label != null:
				_coins_label.add_theme_color_override("font_color", UiTheme.COL_GOLD)

		_upgrades_btn = top_row.get_node_or_null("UpgradesButton") as Button
		UiTheme.style_button(_upgrades_btn, "glass", 14, 16)

		_lookdev_btn = top_row.get_node_or_null("LookdevButton") as Button
		UiTheme.style_button(_lookdev_btn, "glass", 14, 15)
		if _lookdev_btn != null:
			_lookdev_btn.pressed.connect(_on_lookdev_btn_pressed)

		_settings_btn = top_row.get_node_or_null("SettingsButton") as Button
		UiTheme.style_button(_settings_btn, "glass", 14, 20)
		if _settings_btn != null:
			_settings_btn.pressed.connect(_on_settings_btn_pressed)

	_minimap = WorldMinimap.new()
	_minimap.name = "WorldMinimap"
	root.add_child(_minimap)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastBanner"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.offset_top = 82.0
	_toast_panel.offset_bottom = 130.0
	_toast_panel.add_theme_stylebox_override(
		"panel",
		UiTheme.make_glass_panel(16, Color(1.0, 0.82, 0.28, 0.85), Color(0.06, 0.11, 0.20, 0.92), 20.0, 10.0, 2)
	)
	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 18)
	_toast_label.add_theme_color_override("font_color", UiTheme.COL_GOLD)
	_toast_panel.add_child(_toast_label)
	root.add_child(_toast_panel)

	_settings_modal = SettingsModal.new()
	_settings_modal.name = "SettingsModal"
	_settings_modal.sound_toggled.connect(_on_sound_toggled)
	_settings_modal.haptics_toggled.connect(_on_haptics_toggled)
	_settings_modal.reset_progress_confirmed.connect(reset_progress)
	_settings_modal.closed.connect(_on_modal_closed)
	root.add_child(_settings_modal)

	if _completion_overlay != null:
		_completion_overlay.add_theme_stylebox_override(
			"panel",
			UiTheme.make_glass_panel(22, UiTheme.COL_GOLD, Color(0.06, 0.11, 0.20, 0.95), 24.0, 20.0, 2)
		)
		_replay_btn = _completion_overlay.get_node_or_null("CompMargin/CompVBox/ReplayButton") as Button
		if _replay_btn != null:
			UiTheme.style_button(_replay_btn, "gold", 14, 18)
			_replay_btn.pressed.connect(_on_replay_pressed)

	if _joystick != null and player != null:
		_joystick.direction_changed.connect(player.set_joystick_direction)
		_joystick.tap_interceptor = _try_pick_station

	if _touch_controls != null and player != null and player.tool_controller != null:
		_touch_controls.tool_switched.connect(_on_touch_tool_switched)
		_touch_controls.auto_work_toggled.connect(_on_auto_work_toggled)
		_sync_touch_tool_ui()

	if _upgrade_panel != null:
		_upgrade_panel.configure(BALANCE_CONFIG_RES, MAX_HELPERS)
		_upgrade_panel.upgrade_purchased.connect(_on_upgrade_purchased)
		_upgrade_panel.closed.connect(_on_modal_closed)
		_upgrade_panel.refresh(coins, _levels)

	if _upgrades_btn != null and _upgrade_panel != null:
		_upgrades_btn.pressed.connect(_on_upgrades_btn_pressed)

	_sync_lookdev_button_label()
	_apply_safe_area_margins()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_apply_safe_area_margins):
		get_viewport().size_changed.connect(_apply_safe_area_margins)


func _apply_safe_area_margins() -> void:
	if hud == null or _is_headless():
		return
	var root: Control = hud.get_node_or_null("RootControl") as Control
	if root == null:
		return
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
	if win_size.x <= 0 or win_size.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return
	var sx: float = vp_size.x / float(win_size.x)
	var sy: float = vp_size.y / float(win_size.y)
	var inset_left: float = maxf(float(safe.position.x) * sx, 0.0)
	var inset_top: float = maxf(float(safe.position.y) * sy, 0.0)
	var inset_right: float = maxf(float(win_size.x - safe.end.x) * sx, 0.0)
	var top_row: Control = root.get_node_or_null("TopRow") as Control
	if top_row != null:
		top_row.offset_left = 16.0 + inset_left
		top_row.offset_right = -(16.0 + inset_right)
		top_row.offset_top = 14.0 + inset_top
	if _toast_panel != null:
		_toast_panel.offset_top = 82.0 + inset_top
		_toast_panel.offset_bottom = 130.0 + inset_top


func _sync_onboarding_modal_visibility() -> void:
	if _onboarding == null:
		return
	var any_modal: bool = (
		(_upgrade_panel != null and _upgrade_panel.visible)
		or (_settings_modal != null and _settings_modal.visible)
		or (_completion_overlay != null and _completion_overlay.visible)
	)
	_onboarding.set_modal_suppressed(any_modal)


func _on_upgrades_btn_pressed() -> void:
	if _upgrade_panel == null:
		return
	var opening: bool = not _upgrade_panel.visible
	if opening:
		# Always sync live coins & levels right before opening!
		_upgrade_panel.refresh(coins, _levels)
	if _sound_bank != null:
		if opening:
			_sound_bank.play_ui_open()
		else:
			_sound_bank.play_ui_close()
	_upgrade_panel.toggle_panel()
	_sync_onboarding_modal_visibility()


func _on_lookdev_btn_pressed() -> void:
	if _sound_bank != null:
		_sound_bank.play_ui_click()
	toggle_day_dusk()


func _on_settings_btn_pressed() -> void:
	if _settings_modal == null:
		return
	if _sound_bank != null:
		_sound_bank.play_ui_open()
	var snd_on: bool = _sound_bank.sound_enabled if _sound_bank != null else true
	var hap_on: bool = _sound_bank.haptics_enabled if _sound_bank != null else true
	_settings_modal.open_modal(snd_on, hap_on)
	_sync_onboarding_modal_visibility()


func _on_modal_closed() -> void:
	if _sound_bank != null:
		_sound_bank.play_ui_close()
	_sync_onboarding_modal_visibility()


func _on_sound_toggled(enabled: bool) -> void:
	if _sound_bank != null:
		_sound_bank.set_sound_enabled(enabled)
		if enabled:
			_sound_bank.play_ui_click()


func _on_haptics_toggled(enabled: bool) -> void:
	if _sound_bank != null:
		_sound_bank.set_haptics_enabled(enabled)
		_sound_bank.play_ui_click()


func _on_auto_work_toggled(enabled: bool) -> void:
	if _sound_bank != null:
		_sound_bank.play_ui_click()
	if player != null and player.tool_controller != null:
		player.tool_controller.set_auto_work(enabled)


func _show_toast(msg: String, color: Color = UiTheme.COL_GOLD, duration: float = 3.2) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.add_theme_color_override("font_color", color)
	_toast_panel.visible = true
	_toast_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_toast_timer = duration


func _unhandled_input(event: InputEvent) -> void:
	if _settings_modal != null and _settings_modal.visible:
		return
	if player != null and player.orbit_camera != null:
		var joy_idx: int = _joystick.get_active_touch_index() if _joystick != null else -1
		var joy_rect: Rect2 = _joystick.get_global_rect() if _joystick != null else Rect2()
		player.orbit_camera.handle_input(event, _try_pick_station, joy_idx, joy_rect)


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
				coins = maxi(coins - int(res.get("cost", 0)), 0)
				_save_dirty = true
				if _sound_bank != null:
					_sound_bank.play_station_unlock()
				_show_toast("🔥 Печка разблокирована!", Color(1.0, 0.72, 0.30, 1.0))
				_refresh_hud(true)
				if not _is_headless():
					save_progress()
			return true
	return false


func _process(delta: float) -> void:
	if player == null or _snow_renderer == null:
		return
	# Run chunk texture uploads in _process (never _physics_process) at ~25 Hz with 2-chunk budget to prevent physics death-spiral!
	_snow_sync_accum += delta
	if _snow_sync_accum >= 0.04:
		_snow_sync_accum = 0.0
		_snow_renderer.sync_dirty(2, player.global_position)
	_stream_accum += delta
	if _stream_accum >= 0.25:
		_stream_accum = 0.0
		_snow_renderer.update_streaming_focus(player.global_position, SNOW_STREAM_ACTIVE_RADIUS, SNOW_STREAM_LOD_RADIUS)
	if _atmosphere_fx != null:
		if lookdev != null:
			var df: float = lookdev.get_blend_factor()
			_atmosphere_fx.set_dusk_factor(df)
			_snow_renderer.set_dusk_factor(df)
		_atmosphere_fx.tick(delta, player.velocity)
		if player.orbit_camera != null:
			var target_zoom_off: float = -float(_atmosphere_fx.combo_tier) * 0.45
			player.orbit_camera.set_combo_zoom(target_zoom_off)
		_update_combo_hud()


func _physics_process(delta: float) -> void:
	if player == null or _snow_grid == null:
		return

	var tc: ToolController = player.tool_controller
	var is_blowing_now: bool = false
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
		_full_backpack_toast_cd = maxf(_full_backpack_toast_cd - delta, 0.0)
		if bool(work.get("backpack_full", false)):
			var horiz_sq_bp: float = player.velocity.x * player.velocity.x + player.velocity.z * player.velocity.z
			if _full_backpack_toast_cd <= 0.0 and horiz_sq_bp > 0.35 and _snow_grid.sample_snow_height(player.global_position) > 0.03:
				_full_backpack_toast_cd = 5.5
				_show_toast("🎒 Рюкзак полон! Несите снег к печке", Color(1.0, 0.68, 0.28, 1.0), 2.4)
		if bool(work.get("did_work", false)):
			_save_dirty = true
			var is_blower: bool = (tc.active_tool == ToolController.ToolType.BLOWER)
			is_blowing_now = is_blower
			var broke_crust: bool = int(work.get("crust_broken", 0)) > 0
			if _atmosphere_fx != null:
				var cleared_amt: float = float(work.get("cleared", 0.4))
				var new_tier: int = _atmosphere_fx.register_snow_work(
					maxf(cleared_amt, 0.35),
					broke_crust,
					player.global_position,
					player.get_tool_forward_direction()
				)
				if broke_crust and player.orbit_camera != null:
					player.orbit_camera.add_shake(0.22)
				if new_tier > 0:
					if player.orbit_camera != null:
						player.orbit_camera.add_shake(0.28 + float(new_tier) * 0.12)
					if new_tier == 1:
						_show_toast("❄ СНЕЖНЫЙ ПОТОК x1.5!", Color(0.45, 0.92, 1.0, 1.0), 1.6)
					elif new_tier == 2:
						_show_toast("⚡ СНЕЖНЫЙ ВИХРЬ x2.0!", Color(1.0, 0.88, 0.32, 1.0), 1.8)
					elif new_tier >= 3:
						_show_toast("🔥 BLIZZARD FEVER x3.0!", Color(1.0, 0.56, 0.22, 1.0), 2.2)
			if _sound_bank != null:
				if not is_blower or broke_crust:
					_sound_bank.play_snow_scoop(broke_crust)
			if _onboarding != null and not _onboarding.is_completed():
				if broke_crust and _onboarding.current_step >= 3:
					_onboarding.advance_to(4)
				else:
					_onboarding.advance_to(1)
			if _trail_pool != null:
				var yaw: float = atan2(player.facing_direction.x, player.facing_direction.z)
				_trail_pool.try_stamp(player.global_position, yaw, is_blower)

	_update_building_occlusion(delta)

	var is_unloading_now: bool = _tick_stations(delta)

	if _sound_bank != null:
		var horiz_speed_sq: float = player.velocity.x * player.velocity.x + player.velocity.z * player.velocity.z
		var player_on_snow: bool = _snow_grid.sample_snow_height(player.global_position) > 0.03
		_sound_bank.tick(delta, horiz_speed_sq > 0.35, is_blowing_now, is_unloading_now, player_on_snow)

	if _last_five != null:
		_last_five.refresh()

	if _minimap != null:
		var bp_ratio: float = 0.0
		if tc != null and tc.get_backpack_capacity() > 0.01:
			bp_ratio = clampf(tc.backpack_snow / tc.get_backpack_capacity(), 0.0, 1.0)
		var cam_yaw: float = player.orbit_camera.get_yaw() if player.orbit_camera != null else 0.0
		_minimap.update_state(
			player.global_position,
			player.facing_direction,
			cam_yaw,
			_stations,
			_helpers,
			coins,
			bp_ratio,
			_completed_districts.size(),
			delta
		)

	if _toast_timer > 0.0 and _toast_panel != null:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
		elif _toast_timer < 0.5:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.5, 0.0, 1.0)

	# Throttled 6.6 Hz HUD refresh (NEVER per-frame!)
	_hud_sync_accum += delta
	if _hud_sync_accum >= 0.15:
		_hud_sync_accum = 0.0
		_check_district_completion()
		_refresh_hud(false)

	if not _is_headless():
		_autosave_accum += delta
		if _autosave_accum >= AUTOSAVE_INTERVAL_SEC:
			_autosave_accum = 0.0
			if _save_dirty:
				save_progress()


func _check_district_completion() -> void:
	if _snow_grid == null or player == null:
		return
	var d_id: int = WorldTerrain.get_district_id(player.global_position.x, player.global_position.z)
	if not _completed_districts.has(d_id):
		if _snow_grid.get_district_clear_ratio(d_id) >= DISTRICT_COMPLETE_THRESHOLD:
			_completed_districts[d_id] = true
			var val_mult: float = BALANCE_CONFIG_RES.get_snow_value_mult(int(_levels.get(UpgradeConfig.BRANCH_SNOW_VALUE, 1)))
			var reward: int = int(round(float(WorldTerrain.get_district_reward(d_id)) * prestige_multiplier * (0.5 + 0.5 * val_mult)))
			coins += reward
			_save_dirty = true
			if _sound_bank != null:
				_sound_bank.play_district_clear()
			var d_name: String = WorldTerrain.get_district_name_by_id(d_id)
			_show_toast("★ Район «%s» очищен! +%d монет" % [d_name, reward], UiTheme.COL_MINT, 4.0)
			_refresh_hud(true)
			if not _is_headless():
				save_progress()


func _tick_stations(delta: float) -> bool:
	if player == null or player.tool_controller == null:
		return false
	var tc: ToolController = player.tool_controller
	_unload_clump_cd = maxf(_unload_clump_cd - delta, 0.0)
	var any_unloading: bool = false

	var unload_lv: int = int(_levels.get(UpgradeConfig.BRANCH_UNLOAD_SPEED, 1))
	var val_lv: int = int(_levels.get(UpgradeConfig.BRANCH_SNOW_VALUE, 1))
	var active_unload_rate: float = BALANCE_CONFIG_RES.get_unload_rate(unload_lv)
	var full_bonus: float = BALANCE_CONFIG_RES.get_unload_full_bonus(unload_lv)
	var val_mult: float = BALANCE_CONFIG_RES.get_snow_value_mult(val_lv)

	for st in _stations:
		var unloading_now: bool = false
		if st.is_unlocked and st.is_in_unload_zone(player.global_position) and tc.backpack_snow > 0.01:
			unloading_now = true
			any_unloading = true
			var was_full: bool = tc.is_backpack_full() or tc.full_bonus_armed
			var extracted: float = tc.extract_snow(active_unload_rate * delta)
			if extracted > 0.0:
				var combo_m: float = _atmosphere_fx.combo_multiplier if _atmosphere_fx != null else 1.0
				var mult: float = BALANCE_CONFIG_RES.coins_per_loose_snow * val_mult * prestige_multiplier * combo_m
				if was_full:
					mult *= full_bonus
				coins += maxi(int(round(extracted * mult)), 1)
				_save_dirty = true
				if _sound_bank != null:
					_sound_bank.play_coin_clink()
				if _onboarding != null and not _onboarding.is_completed():
					_onboarding.advance_to(2)
				if _clump_pool != null and _unload_clump_cd <= 0.0:
					_unload_clump_cd = 0.09
					_clump_pool.spawn_unload_clump(
						player.get_backpack_world_position(),
						st.get_intake_world_position()
					)
					if _atmosphere_fx != null:
						_atmosphere_fx.spawn_spark_burst(st.get_intake_world_position() + Vector3(0.0, 0.4, 0.0), 5, true)
		st.update_visuals(delta, player.global_position, coins, unloading_now)
	return any_unloading


func _on_upgrade_purchased(branch_id: StringName, new_level: int) -> void:
	var default_lvl: int = 0 if (branch_id == UpgradeConfig.BRANCH_BLOWER or branch_id == UpgradeConfig.BRANCH_HELPER_HIRE) else 1
	var cur_lv: int = int(_levels.get(branch_id, default_lvl))
	var cost: int = BALANCE_CONFIG_RES.get_next_upgrade_cost(branch_id, cur_lv, MAX_HELPERS)
	if cost < 0 or coins < cost:
		return
	coins -= cost
	_levels[branch_id] = new_level
	_apply_upgrade_level(branch_id, new_level, true)

	if _sound_bank != null:
		_sound_bank.play_upgrade_buy()
	if _onboarding != null and not _onboarding.is_completed():
		_onboarding.advance_to(3)
	_save_dirty = true
	_sync_touch_tool_ui()
	_refresh_hud(true)
	if not _is_headless():
		save_progress()


func _apply_upgrade_level(branch_id: StringName, new_level: int, spawn_new_helper: bool) -> void:
	if player != null and player.tool_controller != null:
		player.tool_controller.apply_upgrade(branch_id, new_level)

	if branch_id == UpgradeConfig.BRANCH_MOVE_SPEED:
		_sync_player_move_speed()
	elif branch_id == UpgradeConfig.BRANCH_STATION_RADIUS:
		var bonus: float = BALANCE_CONFIG_RES.get_station_radius_bonus(new_level)
		for st in _stations:
			st.set_radius_bonus(bonus)
	elif branch_id == UpgradeConfig.BRANCH_HELPER_HIRE and spawn_new_helper:
		_spawn_helper()
	elif branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE:
		for h in _helpers:
			h.set_helper_level(new_level)


func _spawn_helper() -> void:
	if _helpers.size() >= MAX_HELPERS:
		return
	var helper := HelperWorker.new()
	helper.name = "HelperWorker_%d" % _helpers.size()
	add_child(helper)
	var anchor: Vector3 = player.global_position if player != null else Vector3(-3.8, 0.0, 2.8)
	var angle: float = float(_helpers.size()) * 1.15
	var sx: float = clampf(anchor.x + cos(angle) * 2.2, WORLD_MIN_XZ.x + 2.0, WORLD_MAX_XZ.x - 2.0)
	var sz: float = clampf(anchor.z + sin(angle) * 2.2, WORLD_MIN_XZ.y + 2.0, WORLD_MAX_XZ.y - 2.0)
	helper.global_position = Vector3(sx, WorldTerrain.get_height(sx, sz), sz)
	helper.rotation.y = angle
	helper.follow_world_terrain = true
	helper.set_world_bounds(WORLD_MIN_XZ, WORLD_MAX_XZ, 1.0)
	var h_lv: int = maxi(int(_levels.get(UpgradeConfig.BRANCH_HELPER_UPGRADE, 1)), 1)
	helper.setup(_snow_grid, _stations, BALANCE_CONFIG_RES, _particle_pool, h_lv, _clump_pool)
	helper.peer_helpers = _helpers
	helper.speed_multiplier = prestige_multiplier
	helper.snow_delivered.connect(_on_helper_snow_delivered)
	_helpers.append(helper)


func _on_helper_snow_delivered(amount: float, _station: UnloadStation) -> void:
	if amount <= 0.0:
		return
	var val_mult: float = BALANCE_CONFIG_RES.get_snow_value_mult(int(_levels.get(UpgradeConfig.BRANCH_SNOW_VALUE, 1)))
	coins += maxi(int(round(amount * BALANCE_CONFIG_RES.coins_per_loose_snow * val_mult * prestige_multiplier)), 1)
	_save_dirty = true
	_refresh_hud(false)


func _on_touch_tool_switched(tool_id: int) -> void:
	if _sound_bank != null:
		_sound_bank.play_ui_click()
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


func _refresh_hud(refresh_upgrades: bool) -> void:
	if _snow_grid != null:
		var raw_d_id: int = WorldTerrain.get_district_id(player.global_position.x, player.global_position.z) if player != null else 0
		if refresh_upgrades:
			_displayed_district_id = raw_d_id
			_pending_district_id = raw_d_id
			_district_switch_timer = 0.0
		elif raw_d_id != _displayed_district_id:
			if raw_d_id != _pending_district_id:
				_pending_district_id = raw_d_id
				_district_switch_timer = 0.0
			else:
				_district_switch_timer += 0.15
				if _district_switch_timer >= 0.65:
					_displayed_district_id = raw_d_id
					_district_switch_timer = 0.0
		else:
			_pending_district_id = _displayed_district_id
			_district_switch_timer = 0.0
		var d_id: int = _displayed_district_id
		var d_name: String = WorldTerrain.get_district_name_by_id(d_id)
		var d_pct: float = clampf(_snow_grid.get_district_clear_ratio(d_id) * 100.0, 0.0, 100.0)
		var total_pct: float = clampf(_snow_grid.get_clear_ratio() * 100.0, 0.0, 100.0)
		if _location_label != null:
			var done_mark: String = " ✓" if _completed_districts.has(d_id) else ""
			_location_label.text = "%s%s · %d%%" % [d_name, done_mark, int(round(d_pct))]
		if _progress_bar != null:
			_progress_bar.value = d_pct
		if (total_pct >= 99.0 or _completed_districts.size() >= WorldTerrain.DISTRICT_COUNT) and not _completed_shown and _completion_overlay != null:
			_completed_shown = true
			_completion_overlay.visible = true

	if player != null and player.tool_controller != null:
		var tc: ToolController = player.tool_controller
		var cap: float = maxf(tc.get_backpack_capacity(), 1.0)
		var bp_pct: float = clampf(tc.backpack_snow / cap * 100.0, 0.0, 100.0)
		if _backpack_label != null:
			_backpack_label.text = "🎒 %d/%d" % [int(round(tc.backpack_snow)), int(round(cap))]
		if _backpack_bar != null:
			_backpack_bar.value = bp_pct
			var is_warn: bool = bp_pct >= 85.0
			if is_warn != _last_backpack_warn_state:
				_last_backpack_warn_state = is_warn
				UiTheme.style_progress_bar(_backpack_bar, Color(1.0, 0.54, 0.20, 1.0) if is_warn else UiTheme.COL_MINT, 4)

	if _stations_label != null:
		var unlocked_cnt: int = 0
		for st in _stations:
			if st.is_unlocked:
				unlocked_cnt += 1
		_stations_label.text = "🔥 %d/%d" % [unlocked_cnt, _stations.size()]

	if _coins_label != null:
		_coins_label.text = "● %s" % NumberFormatter.format_compact(float(coins), 1)

	# Cache state so UiTheme.style_button() is ONLY called when affordability flips (0 allocations steady-state!)
	if _upgrades_btn != null and _upgrade_panel != null:
		var can_buy_int: int = 1 if _upgrade_panel.has_affordable_upgrade(coins, _levels) else 0
		if can_buy_int != _last_upgrades_can_buy:
			_last_upgrades_can_buy = can_buy_int
			_upgrades_btn.text = "★ Апгрейды" if can_buy_int == 1 else "Апгрейды"
			UiTheme.style_button(_upgrades_btn, "gold" if can_buy_int == 1 else "glass", 14, 16)

	# Always keep open UpgradePanel 100% live-synced with current coins!
	if _upgrade_panel != null and (refresh_upgrades or _upgrade_panel.visible):
		_upgrade_panel.refresh(coins, _levels)


func save_progress(slot: String = SAVE_SLOT_ID) -> Error:
	if SaveManager == null or _snow_grid == null:
		return ERR_UNAVAILABLE
	var unlocked_ids: Array[String] = []
	for st in _stations:
		if st.is_unlocked:
			unlocked_ids.append(String(st.station_id))
	var completed_arr: Array[int] = []
	for d_key in _completed_districts.keys():
		completed_arr.append(int(d_key))
	var levels_str: Dictionary = {}
	for k in _levels.keys():
		levels_str[String(k)] = int(_levels[k])
	var manifest: Dictionary = {
		"coins": coins,
		"prestige_multiplier": prestige_multiplier,
		"levels": levels_str,
		"unlocked_stations": unlocked_ids,
		"completed_districts": completed_arr,
		"player_pos": [player.global_position.x, player.global_position.z] if player != null else [PLAYER_SPAWN_XZ.x, PLAYER_SPAWN_XZ.y],
		"backpack_snow": player.tool_controller.backpack_snow if (player != null and player.tool_controller != null) else 0.0,
		"dusk_mode": lookdev != null and lookdev.current_preset == WinterLookdev.LightingPreset.DUSK,
		"sound_enabled": _sound_bank.sound_enabled if _sound_bank != null else true,
		"haptics_enabled": _sound_bank.haptics_enabled if _sound_bank != null else true,
	}
	var deltas: Dictionary = _snow_grid.export_chunk_deltas()
	var err: Error = SaveManager.save_world_v2(slot, manifest, deltas)
	if err == OK:
		_save_dirty = false
	return err


func load_progress(slot: String = SAVE_SLOT_ID) -> bool:
	if SaveManager == null or _snow_grid == null:
		return false
	if not SaveManager.has_world_save_v2(slot):
		return false
	var data: Dictionary = SaveManager.load_world_v2(slot)
	if data.is_empty():
		return false
	var manifest_v: Variant = data.get("manifest", {})
	if typeof(manifest_v) != TYPE_DICTIONARY:
		return false
	var manifest: Dictionary = manifest_v as Dictionary

	coins = maxi(int(manifest.get("coins", 0)), 0)
	prestige_multiplier = maxf(float(manifest.get("prestige_multiplier", 1.0)), 1.0)

	if _sound_bank != null:
		_sound_bank.set_sound_enabled(bool(manifest.get("sound_enabled", true)))
		_sound_bank.set_haptics_enabled(bool(manifest.get("haptics_enabled", true)))

	var defaults: Dictionary = UpgradeConfig.get_default_levels()
	var levels_v: Variant = manifest.get("levels", {})
	if typeof(levels_v) == TYPE_DICTIONARY:
		var levels_dict: Dictionary = levels_v as Dictionary
		for branch_id in defaults.keys():
			var min_lv: int = int(defaults[branch_id])
			var lv: int = maxi(int(levels_dict.get(String(branch_id), min_lv)), min_lv)
			_levels[branch_id] = lv
			_apply_upgrade_level(branch_id, lv, false)

	var unlocked_v: Variant = manifest.get("unlocked_stations", [])
	if typeof(unlocked_v) == TYPE_ARRAY:
		var unlocked_set: Dictionary = {}
		for sid in (unlocked_v as Array):
			unlocked_set[String(sid)] = true
		for st in _stations:
			if unlocked_set.has(String(st.station_id)) and not st.is_unlocked:
				st.force_unlock(coins)

	_completed_districts.clear()
	var comp_v: Variant = manifest.get("completed_districts", [])
	if typeof(comp_v) == TYPE_ARRAY:
		for d_id in (comp_v as Array):
			_completed_districts[int(d_id)] = true

	var pos_v: Variant = manifest.get("player_pos", [])
	if player != null and typeof(pos_v) == TYPE_ARRAY and (pos_v as Array).size() >= 2:
		var px: float = clampf(float((pos_v as Array)[0]), WORLD_MIN_XZ.x, WORLD_MAX_XZ.x)
		var pz: float = clampf(float((pos_v as Array)[1]), WORLD_MIN_XZ.y, WORLD_MAX_XZ.y)
		player.global_position = Vector3(px, WorldTerrain.get_height(px, pz), pz)
	_sync_player_move_speed()
	if player != null and player.tool_controller != null:
		var bp: float = clampf(float(manifest.get("backpack_snow", 0.0)), 0.0, player.tool_controller.get_backpack_capacity())
		player.tool_controller.backpack_snow = bp

	var helper_target: int = mini(int(_levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0)), MAX_HELPERS)
	while _helpers.size() < helper_target:
		_spawn_helper()

	if bool(manifest.get("dusk_mode", false)):
		set_lighting_preset(WinterLookdev.LightingPreset.DUSK)

	var chunks_v: Variant = data.get("chunks", {})
	if typeof(chunks_v) == TYPE_DICTIONARY:
		_snow_grid.apply_chunk_deltas(chunks_v as Dictionary)
	if _snow_renderer != null:
		_snow_renderer.sync_dirty()
		if player != null:
			_snow_renderer.update_streaming_focus(player.global_position, SNOW_STREAM_ACTIVE_RADIUS, SNOW_STREAM_LOD_RADIUS)

	_last_upgrades_can_buy = -1
	_sync_touch_tool_ui()
	_refresh_hud(true)
	_save_dirty = false
	return true


func reset_progress(slot: String = SAVE_SLOT_ID) -> void:
	if SaveManager != null:
		SaveManager.delete_world_save_v2(slot)

	coins = 0
	prestige_multiplier = 1.0
	_completed_shown = false
	_completed_districts.clear()
	_save_dirty = false
	_last_upgrades_can_buy = -1
	_levels = UpgradeConfig.get_default_levels()

	for h in _helpers:
		if is_instance_valid(h):
			h.queue_free()
	_helpers.clear()

	for i in range(_stations.size()):
		var st: UnloadStation = _stations[i]
		if is_instance_valid(st):
			st.setup(
				st.station_id,
				st.global_position,
				st.unlock_cost,
				i == 0,
				BALANCE_CONFIG_RES.station_base_unload_radius,
				BALANCE_CONFIG_RES.station_interact_radius,
				BALANCE_CONFIG_RES.station_unload_rate
			)

	if player != null:
		player.global_position = Vector3(
			PLAYER_SPAWN_XZ.x,
			WorldTerrain.get_height(PLAYER_SPAWN_XZ.x, PLAYER_SPAWN_XZ.y),
			PLAYER_SPAWN_XZ.y
		)
		_sync_player_move_speed()
		if player.tool_controller != null:
			player.tool_controller.setup(BALANCE_CONFIG_RES)

	if _snow_grid != null:
		_snow_grid.populate_test_field(0.18)
		var spawn_pos := Vector3(PLAYER_SPAWN_XZ.x, 0.0, PLAYER_SPAWN_XZ.y)
		_snow_grid.clear_spawn_area(spawn_pos, 2.2)
		_snow_grid.block_ellipse_xz(-38.0, -6.0, 12.4, 16.2)
		_optimize_world_and_mask_snow()
		for st in _stations:
			_snow_grid.clear_spawn_area(st.global_position, 2.4)
		_snow_grid.rebuild_district_stats()
		if _snow_renderer != null:
			_snow_renderer.sync_dirty()
			if player != null:
				_snow_renderer.update_streaming_focus(player.global_position, SNOW_STREAM_ACTIVE_RADIUS, SNOW_STREAM_LOD_RADIUS)

	if _onboarding != null:
		_onboarding.reset_onboarding()
	if _completion_overlay != null:
		_completion_overlay.visible = false
	if _upgrade_panel != null:
		_upgrade_panel.visible = false
	set_lighting_preset(WinterLookdev.LightingPreset.DAY)

	if _sound_bank != null:
		_sound_bank.play_ui_click()
	_sync_touch_tool_ui()
	_refresh_hud(true)
	_show_toast("Прогресс сброшен", UiTheme.COL_DANGER, 3.0)


func _on_replay_pressed() -> void:
	prestige_multiplier *= PRESTIGE_STEP
	_completed_shown = false
	_completed_districts.clear()
	if _completion_overlay != null:
		_completion_overlay.visible = false
	_sync_player_move_speed()
	for h in _helpers:
		h.speed_multiplier = prestige_multiplier
	if _snow_grid != null:
		_snow_grid.populate_test_field(0.20)
		var spawn_pos: Vector3 = player.global_position if player != null else Vector3(PLAYER_SPAWN_XZ.x, 0.0, PLAYER_SPAWN_XZ.y)
		_snow_grid.clear_spawn_area(spawn_pos, 2.2)
		_snow_grid.block_ellipse_xz(-38.0, -6.0, 12.4, 16.2)
		_optimize_world_and_mask_snow()
		for st in _stations:
			_snow_grid.clear_spawn_area(st.global_position, 2.4)
		_snow_grid.rebuild_district_stats()
		if _snow_renderer != null:
			_snow_renderer.sync_dirty()
	_save_dirty = true
	if _sound_bank != null:
		_sound_bank.play_district_clear()
	_refresh_hud(true)
	if not _is_headless():
		save_progress()


func _sync_lookdev_button_label() -> void:
	if _lookdev_btn == null or lookdev == null:
		return
	_lookdev_btn.text = "☾ Сумерки" if lookdev.current_preset == WinterLookdev.LightingPreset.DUSK else "☀ День"


func set_lighting_preset(preset: WinterLookdev.LightingPreset) -> void:
	if lookdev != null:
		lookdev.apply_preset(preset, true)
		_sync_lookdev_button_label()


func toggle_day_dusk() -> void:
	if lookdev != null:
		lookdev.toggle_day_dusk()
		_sync_lookdev_button_label()
		_save_dirty = true


func _update_combo_hud() -> void:
	if _atmosphere_fx == null or hud == null:
		return
	if _combo_pill == null:
		_combo_pill = PanelContainer.new()
		_combo_pill.name = "ComboFeverPill"
		_combo_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_combo_pill.anchor_left = 0.5
		_combo_pill.anchor_right = 0.5
		_combo_pill.anchor_top = 0.0
		_combo_pill.anchor_bottom = 0.0
		_combo_pill.offset_left = -115.0
		_combo_pill.offset_right = 115.0
		_combo_pill.offset_top = 106.0
		_combo_pill.offset_bottom = 142.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.14, 0.24, 0.86)
		sb.border_color = Color(0.45, 0.92, 1.0, 0.95)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(18)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		_combo_pill.add_theme_stylebox_override("panel", sb)
		_combo_label = Label.new()
		_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_combo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_combo_label.add_theme_font_size_override("font_size", 17)
		_combo_pill.add_child(_combo_label)
		hud.add_child(_combo_pill)
		_combo_pill.visible = false

	var tier: int = _atmosphere_fx.combo_tier
	if tier <= 0 or _atmosphere_fx.combo_timer <= 0.01:
		_combo_pill.visible = false
		return
	_combo_pill.visible = true
	var sb_cur: StyleBoxFlat = _combo_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if tier == 1:
		_combo_label.text = "❄ ПОТОК x1.5"
		_combo_label.modulate = Color(0.55, 0.95, 1.0)
		if sb_cur != null:
			sb_cur.border_color = Color(0.45, 0.92, 1.0, 0.95)
	elif tier == 2:
		_combo_label.text = "⚡ ВИХРЬ x2.0"
		_combo_label.modulate = Color(1.0, 0.90, 0.35)
		if sb_cur != null:
			sb_cur.border_color = Color(1.0, 0.84, 0.25, 0.98)
	else:
		_combo_label.text = "🔥 FEVER x3.0!"
		_combo_label.modulate = Color(1.0, 0.62, 0.24)
		if sb_cur != null:
			sb_cur.border_color = Color(1.0, 0.50, 0.18, 1.0)
