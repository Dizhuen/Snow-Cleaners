class_name TestM1VerticalSlice
extends RefCounted
## End-to-end headless playthrough test of Courtyard (0% -> 100% completion + clean replay reset).


static func run_all(t: TestFramework, host: Node) -> void:
	var packed: PackedScene = load("res://src/scenes/courtyard_level.tscn") as PackedScene
	t.assert_ne(packed, null, "courtyard_level.tscn loads as PackedScene")
	if packed == null:
		return

	var level: LevelController = packed.instantiate() as LevelController
	t.assert_ne(level, null, "courtyard_level.tscn root is LevelController")
	if level == null:
		return

	host.add_child(level)

	# 1. Initial state verification
	t.assert_ne(level.grid, null, "Courtyard initializes SnowGridData")
	t.assert_eq(level.grid.width, 40, "Courtyard grid width is 40 (20m)")
	t.assert_eq(level.grid.height, 32, "Courtyard grid height is 32 (16m)")
	t.assert_true(level.grid.get_total_snow_cells() >= 700, "Courtyard has >= 700 snow cells after spawn clear")
	t.assert_eq(level.manholes.size(), 1, "Courtyard spawns 1 steam manhole")

	var spawn_cell: Vector2i = level.grid.world_to_cell(level.player.global_position)
	var spawn_idx: int = level.grid.get_cell_index(spawn_cell.x, spawn_cell.y)
	t.assert_eq(level.grid.types[spawn_idx], SnowGridData.CELL_EMPTY, "Player spawns on clear asphalt pad")

	# Track location_completed signal
	var completed_state: Dictionary = {"fired": false, "id": &"", "mult": 0.0}
	level.location_completed.connect(func(loc_id: StringName, mult: float) -> void:
		completed_state["fired"] = true
		completed_state["id"] = loc_id
		completed_state["mult"] = mult
	)

	# 2. Fill trailer, unload (+10% full bonus -> 132 coins), buy Snowblower (120 coins)
	level.trailer.add_snow(level.trailer.get_capacity())
	var earned: int = level.unload_trailer()
	t.assert_eq(earned, 132, "Full base trailer unload earns 132 coins")
	t.assert_true(level.purchase_upgrade(UpgradeConfig.BRANCH_BLOWER), "Player can buy Snowblower at 120 coins")
	t.assert_true(level.player.tool_controller.is_blower_unlocked(), "Snowblower unlocked on ToolController")
	t.assert_eq(level.coins, 12, "Remaining coins after 120 Snowblower purchase is 12")

	# 3. Uncover manhole center cell via damage_cell (keeps remaining_snow_cells accurate) and step physics
	var mh: SteamManhole = level.manholes[0]
	var mh_cell: Vector2i = level.grid.world_to_cell(mh.global_position)
	level.grid.damage_cell(mh_cell.x, mh_cell.y, 5.0, true)
	level.grid.damage_cell(mh_cell.x, mh_cell.y, 5.0, true)
	var coins_before_mh: int = level.coins
	level._physics_process(0.016)
	t.assert_true(mh.is_triggered, "Courtyard manhole triggers during level physics step")
	t.assert_true(level.coins > coins_before_mh, "Courtyard manhole awards coins directly")

	# 4. Hire 1 helper (250 coins) and verify cap at max_helpers = 1
	level.add_coins(300)
	t.assert_true(level.purchase_upgrade(UpgradeConfig.BRANCH_HELPER_HIRE), "Player can hire first helper")
	t.assert_eq(level.helpers.size(), 1, "Courtyard spawns 1 HelperWorker")
	t.assert_true(not level.purchase_upgrade(UpgradeConfig.BRANCH_HELPER_HIRE), "Cannot exceed max_helpers=1 on Courtyard M1")

	# 5. Clear down to >= 95% -> LastFiveHighlighter activates
	var total_cells: int = level.grid.get_total_snow_cells()
	var target_leave: int = maxi(int(floor(float(total_cells) * 0.03)), 2)
	for cz in range(level.grid.height):
		for cx in range(level.grid.width):
			if level.grid.get_remaining_snow_cells() <= target_leave:
				break
			var idx: int = level.grid.get_cell_index(cx, cz)
			if level.grid.types[idx] == SnowGridData.CELL_CRUST:
				level.grid.damage_cell(cx, cz, 5.0, true)
			if level.grid.types[idx] == SnowGridData.CELL_LOOSE:
				level.grid.damage_cell(cx, cz, 5.0, true)

	level._physics_process(0.016)
	t.assert_true(level.last_five_highlighter.is_highlight_active(), "Last-5% highlight activates in Courtyard at >= 95%")
	t.assert_true(not level.is_completed, "Location not completed before 100%")

	# 6. Clear remaining cells to 100% -> location_completed fires with x1.25 bonus
	for cz in range(level.grid.height):
		for cx in range(level.grid.width):
			var idx: int = level.grid.get_cell_index(cx, cz)
			if level.grid.types[idx] == SnowGridData.CELL_CRUST:
				level.grid.damage_cell(cx, cz, 5.0, true)
			if level.grid.types[idx] == SnowGridData.CELL_LOOSE:
				level.grid.damage_cell(cx, cz, 5.0, true)

	level._physics_process(0.016)
	t.assert_true(level.is_completed, "Courtyard reaches 100% completion")
	t.assert_true(bool(completed_state["fired"]), "location_completed signal emitted")
	t.assert_eq(completed_state["id"], &"courtyard", "location_completed reports courtyard id")
	t.assert_approx(float(completed_state["mult"]), 1.25, 0.001, "Courtyard awards x1.25 completion multiplier")
	t.assert_true(level.completion_overlay.visible, "Completion overlay shown at 100%")

	# 7. Clean replay reset verification
	level.restart_level()
	t.assert_true(not level.is_completed, "restart_level resets completion state")
	t.assert_eq(level.coins, 0, "restart_level resets coins")
	t.assert_eq(level.helpers.size(), 0, "restart_level clears hired helpers")
	t.assert_true(level.grid.get_remaining_snow_cells() >= 700, "restart_level repopulates Courtyard snow")
	t.assert_true(not level.completion_overlay.visible, "restart_level hides completion overlay")

	level.queue_free()
