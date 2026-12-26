class_name TestHelperAndStations
extends RefCounted
## Unit tests for UnloadStation (medium-radius click unlock + zone-only unloading), HelperWorker FSM, and LastFiveHighlighter.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_unload_station_click_unlock_and_zone(t, host)
	_test_helper_worker_station_fsm(t, host)
	_test_last_five_highlighter(t, host)


static func _test_unload_station_click_unlock_and_zone(t: TestFramework, host: Node) -> void:
	var st := UnloadStation.new()
	host.add_child(st)
	st.setup(&"station_1", Vector3(4.0, 0.0, 0.0), 80, false, 2.6, 6.2, 28.0)

	t.assert_true(not st.is_unlocked, "Paid station starts locked")
	t.assert_true(not st.is_in_unload_zone(Vector3(4.0, 0.0, 0.0)), "Locked station does NOT allow unloading")

	# Out of medium interact radius (10m away) -> cannot click to unlock even with enough coins
	var far_pos := Vector3(-6.0, 0.0, 0.0)
	t.assert_true(not st.can_click_to_unlock(far_pos), "Cannot click station beyond medium interact radius")
	var far_res: Dictionary = st.try_unlock(far_pos, 200)
	t.assert_true(not bool(far_res["unlocked"]), "Unlock rejected when player is out of medium radius")

	# Inside medium interact radius (4m away) but insufficient coins -> rejected
	var mid_pos := Vector3(0.0, 0.0, 0.0)
	t.assert_true(st.can_click_to_unlock(mid_pos), "Station becomes clickable inside medium interact radius")
	var poor_res: Dictionary = st.try_unlock(mid_pos, 50)
	t.assert_true(not bool(poor_res["unlocked"]), "Unlock rejected when coins < cost")

	# Inside medium radius with enough coins -> unlocks!
	var ok_res: Dictionary = st.try_unlock(mid_pos, 100)
	t.assert_true(bool(ok_res["unlocked"]), "Station unlocks when clicked inside medium radius with enough coins")
	t.assert_true(st.is_unlocked, "Station state is now unlocked")

	# Zone-only unload check + radius upgrade
	t.assert_true(st.is_in_unload_zone(Vector3(5.5, 0.0, 0.0)), "Player at 1.5m is inside unlocked station zone")
	t.assert_true(not st.is_in_unload_zone(Vector3(7.2, 0.0, 0.0)), "Player at 3.2m is outside base 2.6m zone")
	st.set_radius_bonus(1.0)
	t.assert_true(st.is_in_unload_zone(Vector3(7.2, 0.0, 0.0)), "Upgraded station radius (+1.0m) covers 3.2m")

	st.queue_free()


static func _test_helper_worker_station_fsm(t: TestFramework, host: Node) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	var scfg: SnowConfig = load("res://src/snow/snow_config.tres") as SnowConfig

	var grid := SnowGridData.new()
	grid.setup(12, 12, scfg)
	var crust_idx: int = grid.get_cell_index(6, 6)
	grid.types[crust_idx] = SnowGridData.CELL_CRUST
	grid.heights[crust_idx] = 1.0
	var loose_idx: int = grid.get_cell_index(4, 6)
	for dz in range(2):
		for dx in range(2):
			var l_i: int = grid.get_cell_index(4 + dx, 6 + dz)
			grid.types[l_i] = SnowGridData.CELL_LOOSE
			grid.heights[l_i] = 1.0

	var st0 := UnloadStation.new()
	host.add_child(st0)
	st0.setup(&"st0", Vector3(-3.0, 0.0, 0.0), 0, true, 2.6, 6.2, 28.0)

	var st1 := UnloadStation.new()
	host.add_child(st1)
	st1.setup(&"st1", Vector3(3.0, 0.0, 0.0), 80, false, 2.6, 6.2, 28.0)

	var station_list: Array[UnloadStation] = [st0, st1]
	var delivered := {"amount": 0.0}

	var helper := HelperWorker.new()
	host.add_child(helper)
	helper.global_position = Vector3(2.5, 0.0, 0.0)
	helper.setup(grid, station_list, cfg, null, 1, null)
	helper.snow_delivered.connect(func(amt: float, _st: UnloadStation) -> void:
		delivered["amount"] = float(delivered["amount"]) + amt
	)

	# Helper must ignore locked st1 even though st1 is closer, and pick unlocked st0
	t.assert_eq(helper.find_nearest_unlocked_station(), st0, "Helper picks nearest UNLOCKED station")

	for _step in range(80):
		helper.step_simulation(0.1)

	t.assert_eq(grid.types[crust_idx], SnowGridData.CELL_CRUST, "Helper NEVER breaks dense crust")
	t.assert_eq(grid.types[loose_idx], SnowGridData.CELL_EMPTY, "Helper clears loose snow")
	t.assert_true(float(delivered["amount"]) > 0.8, "Helper delivers snow to unlocked station")

	helper.queue_free()
	st0.queue_free()
	st1.queue_free()


static func _test_last_five_highlighter(t: TestFramework, host: Node) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(10, 10, cfg)
	grid.populate_test_field(0.0)

	var hl := LastFiveHighlighter.new()
	host.add_child(hl)
	hl.setup(grid)
	t.assert_true(not hl.is_highlight_active(), "Highlighter inactive at 0% cleared")

	for i in range(96):
		grid.damage_cell(i % 10, i / 10, 5.0, true)
	hl.refresh()
	t.assert_true(hl.is_highlight_active(), "Highlighter activates at 96% cleared")
	t.assert_eq(hl.get_visible_marker_count(), 4, "Highlighter shows 4 golden markers for 4 remaining cells")

	hl.queue_free()
