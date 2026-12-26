class_name TestToolsAndEconomy
extends RefCounted
## Unit tests for NumberFormatter, UpgradeConfig (no trailer, station radius), and ToolController.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_number_formatter(t)
	_test_upgrade_config_math(t)
	_test_tool_controller_mechanics(t, host)


static func _test_number_formatter(t: TestFramework) -> void:
	t.assert_eq(NumberFormatter.format_compact(0.0), "0", "NumberFormatter formats 0")
	t.assert_eq(NumberFormatter.format_compact(999.0), "999", "NumberFormatter formats < 1000")
	t.assert_eq(NumberFormatter.format_compact(1260.0, 1), "1.3K", "NumberFormatter formats thousands")
	t.assert_eq(NumberFormatter.format_compact(2500000.0, 2), "2.50M", "NumberFormatter formats millions")


static func _test_upgrade_config_math(t: TestFramework) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	t.assert_ne(cfg, null, "balance_default.tres loads as UpgradeConfig")
	if cfg == null:
		return

	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_BLOWER, 0), 120, "Snowblower Lvl 1 costs 120 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_SHOVEL, 1), 40, "Shovel Lvl 2 costs 40 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_STATION_RADIUS, 1), 75, "Station radius Lvl 2 costs 75 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_HELPER_HIRE, 0, 1), 250, "First helper costs 250 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_HELPER_HIRE, 1, 1), -1, "Helper hire capped at max_helpers=1")
	t.assert_approx(cfg.get_backpack_capacity(1), 25.0, 0.01, "Backpack Lvl 1 capacity is 25")
	t.assert_approx(cfg.get_station_radius_bonus(1), 0.0, 0.01, "Station radius bonus Lvl 1 is 0.0m")
	t.assert_true(cfg.get_station_radius_bonus(2) > 0.5, "Station radius bonus Lvl 2 expands zone")


static func _test_tool_controller_mechanics(t: TestFramework, host: Node) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	var scfg: SnowConfig = load("res://src/snow/snow_config.tres") as SnowConfig

	var grid := SnowGridData.new()
	grid.setup(16, 16, scfg)
	var crust_idx: int = grid.get_cell_index(8, 8)
	grid.types[crust_idx] = SnowGridData.CELL_CRUST
	grid.heights[crust_idx] = 1.0
	var loose_idx: int = grid.get_cell_index(2, 2)
	grid.types[loose_idx] = SnowGridData.CELL_LOOSE
	grid.heights[loose_idx] = 1.0

	var tc := ToolController.new()
	host.add_child(tc)
	tc.setup(cfg)

	t.assert_eq(tc.active_tool, ToolController.ToolType.SHOVEL, "Starts with Shovel active")
	t.assert_true(not tc.is_blower_unlocked(), "Snowblower locked initially")
	t.assert_true(not tc.set_manual_tool(ToolController.ToolType.BLOWER), "Cannot manually select locked Snowblower")

	# Unlock Snowblower and verify hysteresis switch on loose snow
	tc.apply_upgrade(UpgradeConfig.BRANCH_BLOWER, 1)
	t.assert_true(tc.is_blower_unlocked(), "Snowblower unlocks at level 1")

	var loose_pos: Vector3 = grid.cell_to_world(2, 2)
	tc.tick_work(0.10, grid, null, loose_pos - Vector3(0.0, 0.0, -0.72), Vector3(0.0, 0.0, -1.0))
	t.assert_eq(tc.active_tool, ToolController.ToolType.SHOVEL, "Hysteresis prevents instant switch before 0.25s")
	tc.tick_work(0.20, grid, null, loose_pos - Vector3(0.0, 0.0, -0.72), Vector3(0.0, 0.0, -1.0))
	t.assert_eq(tc.active_tool, ToolController.ToolType.BLOWER, "Auto-select switches to Snowblower after hysteresis")

	# Backpack full bonus arming & extraction
	tc.add_snow(100.0)
	t.assert_true(tc.is_backpack_full(), "Backpack clamps to capacity and reports full")
	t.assert_true(tc.full_bonus_armed, "Full backpack arms +10% unload bonus")
	var extracted: float = tc.extract_snow(100.0)
	t.assert_approx(extracted, 25.0, 0.05, "extract_snow drains full Lvl 1 backpack (25)")
	t.assert_true(not tc.full_bonus_armed, "Full bonus resets once backpack is emptied")

	tc.queue_free()
