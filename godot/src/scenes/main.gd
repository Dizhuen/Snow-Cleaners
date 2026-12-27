extends Node3D
## Complete playable 2.5D Open-World gameplay loop for Snow Cleaners (Godot 4.8 Mobile):
## - Full 224x224 m WinterWorld (.glb) with mobile culling, shadow budget, & Day/Dusk Lookdev
## - Lazy-streamed 896x896 (224x224 m) deformable SnowGridData + lean 5-tap terrain-following SnowBlanketRenderer
## - 10 unlockable UnloadStation stoves across all districts D0-D9 + terrain-following HelperWorker robots
## - FreeOrbitCamera (360-deg free orbit, pitch tilt, pinch/wheel zoom) + exact building-only LOS fade
## - Per-district O(1) progression & coin rewards + 2D Tactical WorldMinimap/Compass + SCV2 Auto-Save/Resume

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

const MAX_HELPERS: int = 3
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

var _stations: Array[UnloadStation] = []
var _helpers: Array[HelperWorker] = []

# Tall buildings only (never benches, lamps, cars, fences) for exact camera->player LOS fade
var _building_occluders: Array[Dictionary] = []
var _occluder_check_accum: float = 0.0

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
var _completed_districts: Dictionary = {} # int district_id -> true
var _completed_shown: bool = false
var _unload_clump_cd: float = 0.0
var _hud_sync_accum: float = 0.0
var _stream_accum: float = 0.0
var _autosave_accum: float = 0.0
var _save_dirty: bool = false

# HUD references
var _joystick: TouchJoystick = null
var _touch_controls: TouchControls = null
var _upgrade_panel: UpgradePanel = null
var _onboarding: OnboardingHint = null
var _minimap: WorldMinimap = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: float = 0.0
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
	_optimize_world_and_mask_snow()
	_setup_stations()
	if _snow_grid != null:
		_snow_grid.rebuild_district_stats()
	_setup_player()
	_setup_hud()
	if not _is_headless():
		if load_progress():
			_show_toast("Прогресс загружен!", Color(0.55, 0.90, 1.0, 1.0))
	_refresh_hud(true)


func _notification(what: int) -> void:
	if _is_headless():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_progress()


func _is_headless() -> bool:
	return DisplayServer.get_name().to_lower().contains("headless")


func _setup_snow_and_vfx() -> void:
	var world_snow_cfg: SnowConfig = SNOW_CONFIG_RES.duplicate() as SnowConfig
	if world_snow_cfg == null:
		world_snow_cfg = SnowConfig.new()
	world_snow_cfg.cell_size = WORLD_CELL_SIZE

	_snow_grid = SnowGridData.new()
	_snow_grid.setup(SNOW_GRID_CELLS, SNOW_GRID_CELLS, world_snow_cfg, WORLD_GRID_CENTER)
	_snow_grid.populate_test_field(0.18)

	# Keep D0 player spawn clear of snow and D2 Frozen Pond clear ice
	var spawn_pos: Vector3 = player.global_position if player != null else Vector3(0.25, 0.0, 1.75)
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
	## Single startup pass over WinterWorld (100% native opaque StandardMaterial3D for full Early-Z FPS):
	## 1. Distance culling & strict shadow budget (only tall buildings cast directional shadows)
	## 2. Masks building/vehicle footprints out of SnowGridData
	## 3. Registers ONLY tall buildings in _building_occluders for exact camera->player LOS fade
	if winter_world == null:
		return
	_building_occluders.clear()
	_process_world_node_recursive(winter_world)
	if _snow_renderer != null:
		_snow_renderer.sync_dirty()


func _process_world_node_recursive(node: Node) -> void:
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

		# 1. Strict mobile culling & shadow budget (saves ~80% shadow pass draw calls!)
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

		# 2. Mask solid building & vehicle footprints out of SnowGridData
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
				# 3. Register ONLY tall buildings for exact camera-to-player line-of-sight transparency
				if is_building:
					_building_occluders.append({
						"aabb": world_aabb.grow(0.25),
						"mesh": mi,
						"fade": 0.0,
						"occluded": false,
						"fade_mats": [],
						"overrides_applied": false,
					})

	for child in node.get_children():
		_process_world_node_recursive(child)


func _update_building_occlusion(delta: float) -> void:
	## Exact line-of-sight fade for ONLY tall buildings standing between camera and player/nearby snow.
	## Uses real TRANSPARENCY_ALPHA material overrides (GL Compatibility ignores GeometryInstance3D.transparency)
	## and restores null overrides when unoccluded so non-blocking buildings stay 100% opaque Early-Z.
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
	var mi: MeshInstance3D = entry["mesh"] as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	var surf_cnt: int = mi.mesh.get_surface_count()
	if fade_amount <= 0.001:
		if bool(entry["overrides_applied"]):
			for s in range(surf_cnt):
				mi.set_surface_override_material(s, null)
			entry["overrides_applied"] = false
		return

	var fade_mats: Array = entry["fade_mats"] as Array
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
			fade_mats.append(fm)
		entry["fade_mats"] = fade_mats

	var alpha_val: float = clampf(1.0 - fade_amount, 0.18, 1.0)
	var need_apply: bool = not bool(entry["overrides_applied"])
	for s in range(mini(surf_cnt, fade_mats.size())):
		var fm: StandardMaterial3D = fade_mats[s] as StandardMaterial3D
		if fm != null:
			fm.albedo_color.a = alpha_val
			if need_apply:
				mi.set_surface_override_material(s, fm)
	entry["overrides_applied"] = true


func _setup_stations() -> void:
	# 10 unlockable UnloadStation stoves distributed across ALL districts (D0..D9)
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
	player.global_position.y = WorldTerrain.get_height(player.global_position.x, player.global_position.z)
	if player.tool_controller != null:
		player.tool_controller.setup(BALANCE_CONFIG_RES)
		player.tool_controller.backpack_changed.connect(_on_player_backpack_changed)
		player.tool_controller.active_tool_changed.connect(_on_active_tool_changed)
	if _snow_renderer != null:
		_snow_renderer.update_streaming_focus(player.global_position, SNOW_STREAM_ACTIVE_RADIUS, SNOW_STREAM_LOD_RADIUS)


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

	# Tactical 2D Minimap & Smart Compass (top-right, non-blocking)
	_minimap = WorldMinimap.new()
	_minimap.name = "WorldMinimap"
	root.add_child(_minimap)

	# Non-blocking top-center Toast Banner for district rewards & unlocks
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastBanner"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.offset_top = 84.0
	_toast_panel.offset_bottom = 132.0
	var toast_sb := StyleBoxFlat.new()
	toast_sb.bg_color = Color(0.08, 0.14, 0.24, 0.90)
	toast_sb.border_color = Color(1.0, 0.82, 0.28, 0.92)
	toast_sb.set_border_width_all(2)
	toast_sb.set_corner_radius_all(12)
	toast_sb.content_margin_left = 18.0
	toast_sb.content_margin_right = 18.0
	toast_sb.content_margin_top = 8.0
	toast_sb.content_margin_bottom = 8.0
	_toast_panel.add_theme_stylebox_override("panel", toast_sb)
	_toast_label = Label.new()
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 19)
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.62, 1.0))
	_toast_panel.add_child(_toast_label)
	root.add_child(_toast_panel)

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


func _show_toast(msg: String, color: Color = Color(1.0, 0.94, 0.62, 1.0), duration: float = 3.2) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.add_theme_color_override("font_color", color)
	_toast_panel.visible = true
	_toast_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_toast_timer = duration


func _unhandled_input(event: InputEvent) -> void:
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
				_show_toast("Печка разблокирована!", Color(1.0, 0.72, 0.30, 1.0))
				_refresh_hud(true)
				if not _is_headless():
					save_progress()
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
			_save_dirty = true
			if _onboarding != null and not _onboarding.is_completed():
				_onboarding.advance_to(1)
			if _trail_pool != null:
				var yaw: float = atan2(player.facing_direction.x, player.facing_direction.z)
				var is_blower: bool = (tc.active_tool == ToolController.ToolType.BLOWER)
				_trail_pool.try_stamp(player.global_position, yaw, is_blower)

	# Smoothly fade ONLY tall buildings currently between camera and player/nearby snow
	_update_building_occlusion(delta)

	# Unload snow at any unlocked UnloadStation when standing in its zone
	_tick_stations(delta)

	# Sync modified snow chunks & lazy distance streaming
	if _snow_renderer != null:
		_snow_renderer.sync_dirty()
		_stream_accum += delta
		if _stream_accum >= 0.25:
			_stream_accum = 0.0
			_snow_renderer.update_streaming_focus(player.global_position, SNOW_STREAM_ACTIVE_RADIUS, SNOW_STREAM_LOD_RADIUS)

	if _last_five != null:
		_last_five.refresh()

	# Update tactical minimap & compass at 10 Hz internally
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

	# Fade out toast banner
	if _toast_timer > 0.0 and _toast_panel != null:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
		elif _toast_timer < 0.5:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.5, 0.0, 1.0)

	# Throttled HUD refresh & district completion check
	_hud_sync_accum += delta
	if _hud_sync_accum >= 0.15:
		_hud_sync_accum = 0.0
		_check_district_completion()
		_refresh_hud(false)

	# Periodic SCV2 auto-save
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
			var reward: int = int(round(float(WorldTerrain.get_district_reward(d_id)) * prestige_multiplier))
			coins += reward
			_save_dirty = true
			var d_name: String = WorldTerrain.get_district_name_by_id(d_id)
			_show_toast("Район «%s» очищен! +%d монет" % [d_name, reward], Color(0.52, 1.0, 0.62, 1.0), 4.0)
			_refresh_hud(true)
			if not _is_headless():
				save_progress()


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
				_save_dirty = true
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
	_apply_upgrade_level(branch_id, new_level, true)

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

	if branch_id == UpgradeConfig.BRANCH_STATION_RADIUS:
		var bonus: float = BALANCE_CONFIG_RES.get_station_radius_bonus(new_level)
		for st in _stations:
			st.set_radius_bonus(bonus)
	elif branch_id == UpgradeConfig.BRANCH_HELPER_HIRE and spawn_new_helper:
		_spawn_helper()
	elif branch_id == UpgradeConfig.BRANCH_HELPER_UPGRADE:
		var h_lv: int = new_level + 1
		for h in _helpers:
			h.set_helper_level(h_lv)


func _spawn_helper() -> void:
	if _helpers.size() >= MAX_HELPERS:
		return
	var helper := HelperWorker.new()
	helper.name = "HelperWorker_%d" % _helpers.size()
	add_child(helper)
	var anchor: Vector3 = player.global_position if player != null else Vector3(-3.8, 0.0, 2.8)
	var sx: float = anchor.x + (-1.8 + float(_helpers.size()) * 1.4)
	var sz: float = anchor.z + 1.6
	helper.global_position = Vector3(sx, WorldTerrain.get_height(sx, sz), sz)
	helper.follow_world_terrain = true
	helper.set_world_bounds(WORLD_MIN_XZ, WORLD_MAX_XZ, 1.0)
	var h_lv: int = int(_levels.get(UpgradeConfig.BRANCH_HELPER_UPGRADE, 0)) + 1
	helper.setup(_snow_grid, _stations, BALANCE_CONFIG_RES, _particle_pool, h_lv, _clump_pool)
	helper.speed_multiplier = prestige_multiplier
	helper.snow_delivered.connect(_on_helper_snow_delivered)
	_helpers.append(helper)


func _on_helper_snow_delivered(amount: float, _station: UnloadStation) -> void:
	if amount <= 0.0:
		return
	coins += maxi(int(round(amount * BALANCE_CONFIG_RES.coins_per_loose_snow * prestige_multiplier)), 1)
	_save_dirty = true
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
		var d_id: int = WorldTerrain.get_district_id(player.global_position.x, player.global_position.z) if player != null else 0
		var d_name: String = WorldTerrain.get_district_name_by_id(d_id)
		var d_pct: float = clampf(_snow_grid.get_district_clear_ratio(d_id) * 100.0, 0.0, 100.0)
		var total_pct: float = clampf(_snow_grid.get_clear_ratio() * 100.0, 0.0, 100.0)
		if _location_label != null:
			var done_mark: String = " ✓" if _completed_districts.has(d_id) else ""
			_location_label.text = "%s%s: %d%%" % [d_name, done_mark, int(round(d_pct))]
		if _progress_bar != null:
			_progress_bar.value = d_pct
		if (total_pct >= 99.0 or _completed_districts.size() >= WorldTerrain.DISTRICT_COUNT) and not _completed_shown and _completion_overlay != null:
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
		"player_pos": [player.global_position.x, player.global_position.z] if player != null else [0.25, 1.75],
		"backpack_snow": player.tool_controller.backpack_snow if (player != null and player.tool_controller != null) else 0.0,
		"dusk_mode": lookdev != null and lookdev.current_preset == WinterLookdev.LightingPreset.DUSK,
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

	# Restore upgrade levels & re-apply stats
	var levels_v: Variant = manifest.get("levels", {})
	if typeof(levels_v) == TYPE_DICTIONARY:
		var levels_dict: Dictionary = levels_v as Dictionary
		for branch_id in _levels.keys():
			var lv: int = maxi(int(levels_dict.get(String(branch_id), 0)), 0)
			_levels[branch_id] = lv
			if lv > 0:
				_apply_upgrade_level(branch_id, lv, false)

	# Restore unlocked stations
	var unlocked_v: Variant = manifest.get("unlocked_stations", [])
	if typeof(unlocked_v) == TYPE_ARRAY:
		var unlocked_set: Dictionary = {}
		for sid in (unlocked_v as Array):
			unlocked_set[String(sid)] = true
		for st in _stations:
			if unlocked_set.has(String(st.station_id)) and not st.is_unlocked:
				st.force_unlock(coins)

	# Restore completed districts
	_completed_districts.clear()
	var comp_v: Variant = manifest.get("completed_districts", [])
	if typeof(comp_v) == TYPE_ARRAY:
		for d_id in (comp_v as Array):
			_completed_districts[int(d_id)] = true

	# Restore player position & backpack snow
	var pos_v: Variant = manifest.get("player_pos", [])
	if player != null and typeof(pos_v) == TYPE_ARRAY and (pos_v as Array).size() >= 2:
		var px: float = clampf(float((pos_v as Array)[0]), WORLD_MIN_XZ.x, WORLD_MAX_XZ.x)
		var pz: float = clampf(float((pos_v as Array)[1]), WORLD_MIN_XZ.y, WORLD_MAX_XZ.y)
		player.global_position = Vector3(px, WorldTerrain.get_height(px, pz), pz)
		player.move_speed = 5.4 * minf(prestige_multiplier, 1.8)
	if player != null and player.tool_controller != null:
		var bp: float = clampf(float(manifest.get("backpack_snow", 0.0)), 0.0, player.tool_controller.get_backpack_capacity())
		player.tool_controller.backpack_snow = bp

	# Spawn hired helpers
	var helper_target: int = mini(int(_levels.get(UpgradeConfig.BRANCH_HELPER_HIRE, 0)), MAX_HELPERS)
	while _helpers.size() < helper_target:
		_spawn_helper()

	# Restore Day/Dusk lighting preset
	if bool(manifest.get("dusk_mode", false)):
		set_lighting_preset(WinterLookdev.LightingPreset.DUSK)

	# Restore snow chunk deltas
	var chunks_v: Variant = data.get("chunks", {})
	if typeof(chunks_v) == TYPE_DICTIONARY:
		_snow_grid.apply_chunk_deltas(chunks_v as Dictionary)
	if _snow_renderer != null:
		_snow_renderer.sync_dirty()
		if player != null:
			_snow_renderer.update_streaming_focus(player.global_position, SNOW_STREAM_ACTIVE_RADIUS, SNOW_STREAM_LOD_RADIUS)

	_sync_touch_tool_ui()
	_refresh_hud(true)
	_save_dirty = false
	return true


func _on_replay_pressed() -> void:
	prestige_multiplier *= PRESTIGE_STEP
	_completed_shown = false
	_completed_districts.clear()
	if _completion_overlay != null:
		_completion_overlay.visible = false
	if player != null:
		player.move_speed = 5.4 * minf(prestige_multiplier, 1.8)
	for h in _helpers:
		h.speed_multiplier = prestige_multiplier
	if _snow_grid != null:
		_snow_grid.populate_test_field(0.20)
		var spawn_pos: Vector3 = player.global_position if player != null else Vector3(0.25, 0.0, 1.75)
		_snow_grid.clear_spawn_area(spawn_pos, 2.2)
		_snow_grid.block_ellipse_xz(-38.0, -6.0, 12.4, 16.2)
		_optimize_world_and_mask_snow()
		for st in _stations:
			_snow_grid.clear_spawn_area(st.global_position, 2.4)
		_snow_grid.rebuild_district_stats()
		if _snow_renderer != null:
			_snow_renderer.sync_dirty()
	_save_dirty = true
	_refresh_hud(true)
	if not _is_headless():
		save_progress()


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
		_save_dirty = true
