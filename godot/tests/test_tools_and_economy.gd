class_name TestToolsAndEconomy
extends RefCounted
## Unit tests for NumberFormatter, UpgradeConfig (OBB widths + slowdown), instant ToolController contact collection, and 1:1 PlayerController visual scaling.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_number_formatter(t)
	_test_upgrade_config_math(t)
	_test_tool_controller_mechanics(t, host)
	_test_player_tool_visual_scaling(t, host)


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

	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_BLOWER, 0), 650, "Snowblower Lvl 1 costs 650 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_SHOVEL, 1), 75, "Shovel Lvl 2 costs 75 coins")
	t.assert_eq(cfg.get_max_level(UpgradeConfig.BRANCH_SHOVEL), 3, "Shovel has 3 levels")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_SHOVEL, 3), -1, "Shovel capped at Lvl 3")
	t.assert_true(cfg.coins_per_loose_snow < 1.0, "Snow coin value is reduced for harder progression")
	t.assert_true(cfg.snow_backpack_yield_scale < 0.6, "Backpack snow yield per cell is reduced")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_HELPER_HIRE, 0, 1), 250, "First helper costs 250 coins")
	t.assert_eq(cfg.get_next_upgrade_cost(UpgradeConfig.BRANCH_HELPER_HIRE, 1, 1), -1, "Helper hire capped at max_helpers=1")
	t.assert_approx(cfg.get_backpack_capacity(1), 25.0, 0.01, "Backpack Lvl 1 capacity is 25")
	t.assert_true(cfg.get_shovel_width(2) > cfg.get_shovel_width(1), "Upgrading shovel widens blade OBB")
	t.assert_true(cfg.get_blower_width(2) > cfg.get_blower_width(1), "Upgrading snowblower widens auger OBB")
	t.assert_true(cfg.get_shovel_slowdown_scale(1, false) > 0.70 and cfg.get_shovel_slowdown_scale(1, false) < 1.0, "Shovel snow slowdown is gentle and unobtrusive")
	t.assert_true(cfg.get_blower_slowdown_scale(1, false) > cfg.get_shovel_slowdown_scale(1, false), "Snowblower has lighter loose-snow slowdown than shovel")
	t.assert_true(cfg.get_blower_slowdown_scale(1, true) < 0.85, "Snowblower feels tangible resistance on dense crust")


static func _test_tool_controller_mechanics(t: TestFramework, host: Node) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	var scfg: SnowConfig = load("res://src/snow/snow_config.tres") as SnowConfig

	var grid := SnowGridData.new()
	grid.setup(32, 32, scfg)
	var crust_idx: int = grid.get_cell_index(20, 20)
	grid.types[crust_idx] = SnowGridData.CELL_CRUST
	grid.heights[crust_idx] = 1.0
	# Strip of loose snow ahead of player to verify instant contact scoop & walking hysteresis
	for cz in range(4, 14):
		for cx in range(6, 12):
			var l_idx: int = grid.get_cell_index(cx, cz)
			grid.types[l_idx] = SnowGridData.CELL_LOOSE
			grid.heights[l_idx] = 1.0
	var behind_idx: int = grid.get_cell_index(8, 26)
	grid.types[behind_idx] = SnowGridData.CELL_LOOSE
	grid.heights[behind_idx] = 1.0

	var tc := ToolController.new()
	host.add_child(tc)
	tc.setup(cfg)

	t.assert_eq(tc.active_tool, ToolController.ToolType.SHOVEL, "Starts with Shovel active")
	t.assert_true(not tc.is_blower_unlocked(), "Snowblower locked initially")
	t.assert_true(not tc.set_manual_tool(ToolController.ToolType.BLOWER), "Cannot manually select locked Snowblower")

	# Shovel cannot break crust before Snowblower is unlocked
	var crust_pos: Vector3 = grid.cell_to_world(20, 20) - Vector3(0.0, 0.0, -0.68)
	tc.tick_work(0.10, grid, null, crust_pos, Vector3(0.0, 0.0, -1.0))
	t.assert_eq(grid.types[crust_idx], SnowGridData.CELL_CRUST, "Shovel does not break dense crust")

	# Unlock Snowblower and verify instant contact collection + gentle slowdown + hysteresis switch while moving forward
	tc.apply_upgrade(UpgradeConfig.BRANCH_BLOWER, 1)
	t.assert_true(tc.is_blower_unlocked(), "Snowblower unlocks at level 1")

	var pos_step1: Vector3 = grid.cell_to_world(8, 11) - Vector3(0.0, 0.0, -0.68)
	var r1: Dictionary = tc.tick_work(0.10, grid, null, pos_step1, Vector3(0.0, 0.0, -1.0))
	t.assert_true(float(r1["collected"]) > 0.6, "Single contact tick collects scaled snow into backpack")
	t.assert_true(float(r1["move_speed_scale"]) < 1.0 and float(r1["move_speed_scale"]) >= 0.70, "Contact with snow returns subtle slowdown scale")
	t.assert_eq(tc.active_tool, ToolController.ToolType.SHOVEL, "Hysteresis prevents instant switch before 0.25s")

	# Advance into next untouched cells of the strip -> hysteresis finishes and switches to Snowblower
	var pos_step2: Vector3 = grid.cell_to_world(8, 6) - Vector3(0.0, 0.0, -0.68)
	tc.tick_work(0.20, grid, null, pos_step2, Vector3(0.0, 0.0, -1.0))
	t.assert_eq(tc.active_tool, ToolController.ToolType.BLOWER, "Auto-select switches to Snowblower after hysteresis")
	t.assert_eq(grid.types[behind_idx], SnowGridData.CELL_LOOSE, "Snow behind player is untouched by forward blade OBB")

	# Snowblower meets resistance on dense crust before breaking through
	var rc1: Dictionary = tc.tick_work(0.10, grid, null, crust_pos, Vector3(0.0, 0.0, -1.0))
	t.assert_eq(grid.types[crust_idx], SnowGridData.CELL_CRUST, "Lvl 1 Snowblower does not shatter dense crust in a single 0.1s tick")
	t.assert_true(float(rc1["move_speed_scale"]) < 0.85, "Snowblower slows down noticeably while grinding dense crust")
	var broken_total: int = 0
	for _step in range(8):
		var r_step: Dictionary = tc.tick_work(0.10, grid, null, crust_pos, Vector3(0.0, 0.0, -1.0))
		broken_total += int(r_step["crust_broken"])
	t.assert_true(broken_total >= 1 and grid.types[crust_idx] != SnowGridData.CELL_CRUST, "Sustained Snowblower contact breaks dense crust into loose snow")

	# Clear asphalt returns 1.0 full movement speed
	var r_clear: Dictionary = tc.tick_work(0.05, grid, null, grid.cell_to_world(28, 28), Vector3(0.0, 0.0, -1.0))
	t.assert_approx(float(r_clear["move_speed_scale"]), 1.0, 0.001, "Clear asphalt restores 1.0 movement speed")

	# Backpack full bonus arming & extraction
	tc.add_snow(100.0)
	t.assert_true(tc.is_backpack_full(), "Backpack clamps to capacity and reports full")
	t.assert_true(tc.full_bonus_armed, "Full backpack arms +10% unload bonus")
	var extracted: float = tc.extract_snow(100.0)
	t.assert_approx(extracted, 25.0, 0.05, "extract_snow drains full Lvl 1 backpack (25)")
	t.assert_true(not tc.full_bonus_armed, "Full bonus resets once backpack is emptied")

	tc.queue_free()


static func _test_player_tool_visual_scaling(t: TestFramework, host: Node) -> void:
	var packed: PackedScene = load("res://src/player/player.tscn") as PackedScene
	t.assert_ne(packed, null, "player.tscn loads")
	if packed == null:
		return

	var player: PlayerController = packed.instantiate() as PlayerController
	host.add_child(player)
	var cfg: UpgradeConfig = player.tool_controller.config

	var expected_lvl1_sx: float = cfg.get_shovel_width(1) / PlayerController.BASE_SHOVEL_MESH_WIDTH
	t.assert_approx(player.shovel_blade_mesh.scale.x, expected_lvl1_sx, 0.01, "ShovelBlade Lvl 1 visual width matches OBB 1:1")

	player.tool_controller.apply_upgrade(UpgradeConfig.BRANCH_SHOVEL, 3)
	var expected_lvl3_sx: float = cfg.get_shovel_width(3) / PlayerController.BASE_SHOVEL_MESH_WIDTH
	t.assert_approx(player.shovel_blade_mesh.scale.x, expected_lvl3_sx, 0.01, "ShovelBlade Lvl 3 visual width scales 1:1 with upgrade")

	player.tool_controller.apply_upgrade(UpgradeConfig.BRANCH_BLOWER, 2)
	var expected_bl2_sx: float = cfg.get_blower_width(2) / PlayerController.BASE_BLOWER_MESH_WIDTH
	t.assert_approx(player.blower_body_mesh.scale.x, expected_bl2_sx, 0.01, "BlowerBody Lvl 2 visual width scales 1:1 with upgrade")

	player.set_snow_resistance_scale(0.84)
	player._physics_process(0.5)
	t.assert_true(player.get_snow_resistance_scale() < 0.90, "PlayerController smoothly applies subtle snow slowdown")

	player.queue_free()
