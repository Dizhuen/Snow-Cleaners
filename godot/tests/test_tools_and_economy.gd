class_name TestToolsAndEconomy
extends RefCounted
## Unit tests for NumberFormatter, UpgradeConfig, ToolController (hysteresis/backpack/crust), and SnowTrailer.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_number_formatter(t)
	_test_upgrade_config_math(t)
	_test_tool_controller_mechanics(t, host)
	_test_trailer_unload_and_hitch(t, host)


static func _test_number_formatter(t: TestFramework) -> void:
	t.assert_eq(NumberFormatter.format_compact(0.0), "0", "NumberFormatter formats 0")
	t.assert_eq(NumberFormatter.format_compact(999.0), "999", "NumberFormatter formats < 1000")
	t.assert_eq(NumberFormatter.format_compact(1250.0, 1), "1.3K", "NumberFormatter formats thousands")
	t.assert_eq(NumberFormatter.format_compact(2500000.0, 2), "2.50M", "NumberFormatter formats millions")


static func _test_upgrade_config_math(t: TestFramework) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	t.assert_ne(cfg, null, "balance_default.tres loads as UpgradeConfig")
	if cfg == null:
		return

	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_BLOWER, 0), 120, "Snowblower Lvl 1 costs 120 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_SHOVEL, 1), 40, "Shovel Lvl 2 costs 40 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_HELPER_HIRE, 0, 1), 250, "First helper costs 250 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_HELPER_HIRE, 1, 1), -1, "Helper hire capped at max_helpers=1")
	t.assert_approx(cfg.get_backpack_capacity(1), 15.0, 0.01, "Backpack Lvl 1 capacity is 15")
	t.assert_approx(cfg.get_trailer_capacity(1), 60.0, 0.01, "Trailer Lvl 1 capacity is 60")

	# Verify 1 full base trailer pays >= 120 coins (covers Snowblower unlock)
	var full_payout: int = int(round(cfg.get_trailer_capacity(1) * cfg.coins_per_loose_snow * cfg.unload_full_bonus))
	t.assert_eq(full_payout, 132, "Full Lvl 1 trailer payout is 132 coins (+10% bonus)")


static func _test_tool_controller_mechanics(t: TestFramework, host: Node) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	var scfg: SnowConfig = load("res://src/snow/snow_config.tres") as SnowConfig

	var grid := SnowGridData.new()
	grid.setup(8, 8, scfg)
	# Place 1 crust cell at (4, 4) and 1 loose cell at (2, 2)
	var crust_idx: int = grid.get_cell_index(4, 4)
	grid.types[crust_idx] = SnowGridData.CELL_CRUST
	grid.heights[crust_idx] = 1.0
	var loose_idx: int = grid.get_cell_index(2, 2)
	grid.types[loose_idx] = SnowGridData.CELL_LOOSE
	grid.heights[loose_idx] = 1.0

	var tc := ToolController.new()
	host.add_child(tc)
	tc.setup(cfg)

	# 1. Unlock blower and verify manual blower CANNOT break crust
	tc.apply_upgrade(UpgradeConfig.BRANCH_BLOWER, 1)
	t.assert_true(tc.is_blower_unlocked(), "Blower unlocks at level 1")
	tc.set_manual_tool(ToolController.ToolType.BLOWER)
	var crust_pos: Vector3 = grid.cell_to_world(4, 4) - Vector3(0.0, 0.0, -0.7)
	tc.tick_work(1.0, grid, null, crust_pos, Vector3(0.0, 0.0, -1.0))
	t.assert_eq(grid.types[crust_idx], SnowGridData.CELL_CRUST, "Snowblower never damages dense crust")

	# 2. Auto-select hysteresis: switch back to auto, stand near crust -> switches to SHOVEL after >= 0.25s
	tc.enable_auto_tool_select()
	tc.tick_work(0.10, grid, null, crust_pos, Vector3(0.0, 0.0, -1.0))
	t.assert_eq(tc.active_tool, ToolController.ToolType.BLOWER, "Hysteresis prevents instant switch at 0.10s")
	tc.tick_work(0.20, grid, null, crust_pos, Vector3(0.0, 0.0, -1.0))
	t.assert_eq(tc.active_tool, ToolController.ToolType.SHOVEL, "Auto-select switches to Shovel over crust after 0.25s")

	# 3. Shovel breaks crust into loose snow x1.5 even when backpack is full
	tc.backpack_snow = tc.get_backpack_capacity()
	tc.tick_work(1.0, grid, null, crust_pos, Vector3(0.0, 0.0, -1.0))
	t.assert_eq(grid.types[crust_idx], SnowGridData.CELL_LOOSE, "Shovel shatters crust into loose snow")
	t.assert_approx(grid.heights[crust_idx], 1.5, 0.01, "Shattered crust yields 1.5x loose snow")

	# 4. Loose snow is NOT destroyed when backpack is full
	var loose_pos: Vector3 = grid.cell_to_world(2, 2) - Vector3(0.0, 0.0, -0.7)
	tc.tick_work(0.5, grid, null, loose_pos, Vector3(0.0, 0.0, -1.0))
	t.assert_approx(grid.heights[loose_idx], 1.0, 0.01, "Full backpack preserves loose snow on ground")

	# 5. Deposit to trailer frees space and collects loose snow
	var deposited: float = tc.deposit_to_trailer(10.0)
	t.assert_approx(deposited, 10.0, 0.01, "Deposit transfers requested snow out of backpack")
	t.assert_approx(tc.backpack_snow, 5.0, 0.01, "Backpack retains remaining snow after partial deposit")

	tc.queue_free()


static func _test_trailer_unload_and_hitch(t: TestFramework, host: Node) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	var trailer_packed: PackedScene = load("res://src/entities/snow_trailer.tscn") as PackedScene
	t.assert_ne(trailer_packed, null, "snow_trailer.tscn loads as PackedScene")
	if trailer_packed == null:
		return

	var tr: SnowTrailer = trailer_packed.instantiate() as SnowTrailer
	host.add_child(tr)
	tr.setup(cfg, Vector2(10.0, 8.0))

	# Partial unload (30 snow -> 60 coins, no +10% bonus)
	var added: float = tr.add_snow(30.0)
	t.assert_approx(added, 30.0, 0.01, "Trailer accepts 30 snow")
	var partial_coins: int = tr.unload()
	t.assert_eq(partial_coins, 60, "Partial trailer unload pays 2 coins/snow without bonus")
	t.assert_approx(tr.current_snow, 0.0, 0.01, "Trailer empties after unload")

	# Full unload (60 snow -> 132 coins with +10% bonus)
	tr.add_snow(100.0)
	t.assert_true(tr.is_full(), "Trailer caps at 60 capacity and reports full")
	var full_coins: int = tr.unload()
	t.assert_eq(full_coins, 132, "Full trailer unload applies +10% bonus (132 coins)")

	# Auto-detach safety (Risk R-02)
	var pl_packed: PackedScene = load("res://src/player/player.tscn") as PackedScene
	var pl: PlayerController = pl_packed.instantiate() as PlayerController
	host.add_child(pl)
	pl.global_position = Vector3(1.0, 0.0, 0.0)
	tr.global_position = Vector3.ZERO
	t.assert_true(tr.toggle_hitch(pl), "Trailer hitches when player within 2.5m")
	pl.global_position = Vector3(6.0, 0.0, 0.0)
	tr._physics_process(0.016)
	t.assert_true(not tr.is_hitched, "Trailer auto-detaches when distance exceeds 4.0m (Risk R-02)")

	pl.queue_free()
	tr.queue_free()
