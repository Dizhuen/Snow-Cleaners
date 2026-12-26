class_name TestM1VerticalSlice
extends RefCounted
## End-to-end headless playthrough test of Courtyard (heightmap blanket, clickable unload stations, zero trailer, 0% -> 100%).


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

	# 1. Initial state & zero-trailer invariant
	t.assert_eq(level.get_node_or_null("SnowTrailer"), null, "SnowTrailer is completely removed from courtyard_level")
	t.assert_eq(level.get_node_or_null("Manholes"), null, "Manholes are completely removed from courtyard_level")
	t.assert_ne(level.grid, null, "Courtyard initializes SnowGridData")
	t.assert_eq(level.grid.width, 160, "Courtyard heightmap width is 160 (20m at 0.125m)")
	t.assert_eq(level.grid.height, 128, "Courtyard heightmap height is 128 (16m at 0.125m)")
	t.assert_eq(level.stations.size(), 4, "Courtyard spawns 4 unload stations")
	t.assert_eq(level.get_unlocked_station_count(), 1, "Only base station 0 starts unlocked")
	t.assert_eq(level.mounds.size(), 6, "Courtyard spawns 6 bonus snow mounds")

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

	# 2. Zone-only unloading: outside station 0 zone -> NO coins earned
	level.player.global_position = Vector3(0.0, 0.0, 0.0)
	level.player.tool_controller.add_snow(25.0)
	level._physics_process(0.5)
	t.assert_eq(level.coins, 0, "Snow does NOT unload outside unlocked station zone")

	# Move into unlocked station 0 zone -> automatic unloading drains backpack & awards coins (+10% full bonus = 55)
	level.player.global_position = level.stations[0].global_position + Vector3(0.8, 0.0, 0.0)
	for _i in range(20):
		level._physics_process(0.1)
	t.assert_approx(level.player.tool_controller.backpack_snow, 0.0, 0.05, "Station 0 zone drains backpack cleanly")
	t.assert_eq(level.coins, 55, "Full Lvl 1 backpack (25) earns 55 coins (+10% bonus)")

	# 3. Medium-radius clickable station unlock
	level.add_coins(100) # now 155 coins
	var st1: UnloadStation = level.stations[1]
	# Too far from st1 -> unlock rejected
	level.player.global_position = st1.global_position + Vector3(9.0, 0.0, 0.0)
	t.assert_true(not level.try_unlock_station(st1), "Station 1 cannot be unlocked from beyond medium radius")

	# Move into medium radius of st1 -> unlock succeeds!
	level.player.global_position = st1.global_position + Vector3(3.5, 0.0, 0.0)
	t.assert_true(level.try_unlock_station(st1), "Station 1 unlocks when clicked inside medium radius")
	t.assert_eq(level.get_unlocked_station_count(), 2, "Unlocked station count rises to 2/4")
	t.assert_eq(level.coins, 90, "Unlocking Station 1 (65 coins) deducts exact cost")

	# 4. Upgrade station radius & buy Snowblower
	var base_r: float = level.stations[0].get_unload_radius()
	t.assert_true(level.purchase_upgrade(UpgradeConfig.BRANCH_STATION_RADIUS), "Can purchase station radius upgrade (75 coins)")
	t.assert_true(level.stations[0].get_unload_radius() > base_r + 0.5, "Station radius upgrade expands station zone")

	level.add_coins(200)
	t.assert_true(level.purchase_upgrade(UpgradeConfig.BRANCH_BLOWER), "Player can buy Snowblower at 120 coins")
	t.assert_true(level.player.tool_controller.is_blower_unlocked(), "Snowblower unlocked on ToolController")

	# 5. Clear entire grid -> 100% completion triggers cleanly
	for cz in range(level.grid.height):
		for cx in range(level.grid.width):
			var idx: int = level.grid.get_cell_index(cx, cz)
			if level.grid.types[idx] == SnowGridData.CELL_CRUST:
				level.grid.damage_cell(cx, cz, 5.0, true)
			if level.grid.types[idx] == SnowGridData.CELL_LOOSE:
				level.grid.damage_cell(cx, cz, 5.0, true)

	level._physics_process(0.1)
	t.assert_true(level.is_completed, "Courtyard marks completed at 100% clear")
	t.assert_true(bool(completed_state["fired"]), "location_completed signal fired")
	t.assert_approx(float(completed_state["mult"]), 1.25, 0.01, "Completion grants x1.25 multiplier")

	# 6. Clean replay reset
	level.restart_level()
	t.assert_true(not level.is_completed, "restart_level resets completion state")
	t.assert_eq(level.get_unlocked_station_count(), 1, "restart_level resets unlocked stations to 1")
	t.assert_eq(level.coins, 0, "restart_level resets coins")

	level.queue_free()
