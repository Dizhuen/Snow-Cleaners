class_name TestHelperAndManhole
extends RefCounted
## Unit tests for SteamManhole (5.5m hint + melt), HelperWorker (loose-only FSM), and LastFiveHighlighter.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_steam_manhole(t, host)
	_test_helper_worker_fsm(t, host)
	_test_last_five_highlighter(t, host)


static func _test_steam_manhole(t: TestFramework, host: Node) -> void:
	var scfg: SnowConfig = load("res://src/snow/snow_config.tres") as SnowConfig
	var grid := SnowGridData.new()
	grid.setup(20, 20, scfg)
	grid.populate_test_field(0.25)

	var mh := SteamManhole.new()
	host.add_child(mh)
	var mh_pos: Vector3 = grid.cell_to_world(10, 10)
	mh.setup(mh_pos, 3.5, 5.5, 1.5)

	# Hint radius check (5.5 m)
	mh.update_hint(mh_pos + Vector3(8.0, 0.0, 0.0), 0.1)
	t.assert_true(not mh.is_hint_visible, "Manhole steam hint hidden beyond 5.5m")
	mh.update_hint(mh_pos + Vector3(4.0, 0.0, 0.0), 0.1)
	t.assert_true(mh.is_hint_visible, "Manhole steam hint visible within 5.5m")

	# Must not trigger while covered by snow
	var res_covered: Dictionary = mh.check_and_trigger(grid, null, 1.0)
	t.assert_true(not bool(res_covered["triggered"]), "Manhole does not trigger while center cell has snow")

	# Clear center cell over manhole -> triggers once and melts circle
	var center_idx: int = grid.get_cell_index(10, 10)
	grid.types[center_idx] = SnowGridData.CELL_EMPTY
	grid.heights[center_idx] = 0.0

	var res_open: Dictionary = mh.check_and_trigger(grid, null, 1.0)
	t.assert_true(bool(res_open["triggered"]), "Manhole triggers once center cell is uncovered")
	t.assert_true(int(res_open["melted_cells"]) > 20, "Manhole melts circle of surrounding snow cells")
	t.assert_true(int(res_open["coins"]) > 20, "Manhole awards 1.5 coins/snow payout")

	# Second check must not re-trigger
	var res_second: Dictionary = mh.check_and_trigger(grid, null, 1.0)
	t.assert_true(not bool(res_second["triggered"]), "Manhole only triggers once")

	mh.queue_free()


static func _test_helper_worker_fsm(t: TestFramework, host: Node) -> void:
	var cfg: UpgradeConfig = load("res://src/data/balance_default.tres") as UpgradeConfig
	var scfg: SnowConfig = load("res://src/snow/snow_config.tres") as SnowConfig

	var grid := SnowGridData.new()
	grid.setup(12, 12, scfg)
	# Only 1 crust cell and 1 loose cell
	var crust_idx: int = grid.get_cell_index(4, 4)
	grid.types[crust_idx] = SnowGridData.CELL_CRUST
	grid.heights[crust_idx] = 1.0
	var loose_idx: int = grid.get_cell_index(6, 6)
	grid.types[loose_idx] = SnowGridData.CELL_LOOSE
	grid.heights[loose_idx] = 1.0

	var tr_packed: PackedScene = load("res://src/entities/snow_trailer.tscn") as PackedScene
	var tr: SnowTrailer = tr_packed.instantiate() as SnowTrailer
	host.add_child(tr)
	tr.setup(cfg, Vector2(6.0, 6.0))
	tr.global_position = grid.cell_to_world(7, 6)

	var helper := HelperWorker.new()
	host.add_child(helper)
	helper.global_position = grid.cell_to_world(6, 6)
	helper.setup(grid, tr, cfg, null, 1)

	t.assert_eq(helper.get_state_name(), HelperWorker.STATE_SEEK, "Helper starts in SeekSnow state")

	# Step simulation: helper should find loose cell, clear it, deposit into trailer, and NEVER touch crust
	for _i in range(40):
		helper.step_simulation(0.1)

	t.assert_eq(grid.types[loose_idx], SnowGridData.CELL_EMPTY, "Helper clears loose snow cell")
	t.assert_eq(grid.types[crust_idx], SnowGridData.CELL_CRUST, "Helper NEVER damages dense crust (Risk R-03)")
	t.assert_true(tr.current_snow > 0.5, "Helper deposits collected loose snow into trailer")

	# Fill trailer to 100% -> helper must transition to WaitTrailer and stop
	grid.types[loose_idx] = SnowGridData.CELL_LOOSE
	grid.heights[loose_idx] = 1.0
	tr.add_snow(tr.get_capacity())
	helper.step_simulation(0.1)
	helper.step_simulation(0.1)
	t.assert_eq(helper.get_state_name(), HelperWorker.STATE_WAIT, "Helper enters WaitTrailer when trailer is full")

	# Unload trailer -> helper resumes SeekSnow
	tr.unload()
	helper.step_simulation(0.1)
	t.assert_eq(helper.get_state_name(), HelperWorker.STATE_SEEK, "Helper resumes SeekSnow after trailer unload")

	helper.queue_free()
	tr.queue_free()


static func _test_last_five_highlighter(t: TestFramework, host: Node) -> void:
	var scfg: SnowConfig = load("res://src/snow/snow_config.tres") as SnowConfig
	var grid := SnowGridData.new()
	grid.setup(10, 10, scfg)
	grid.populate_test_field(0.0)

	var hi := LastFiveHighlighter.new()
	host.add_child(hi)
	hi.setup(grid)

	t.assert_true(not hi.is_highlight_active(), "LastFiveHighlighter inactive at 0% cleared")

	# Clear 96 out of 100 cells (96% >= 95%)
	for i in range(96):
		var cx: int = i % 10
		var cz: int = i / 10
		grid.damage_cell(cx, cz, 2.0, true)

	hi.refresh()
	t.assert_true(hi.is_highlight_active(), "LastFiveHighlighter activates at >= 95% cleared")
	t.assert_eq(hi.get_visible_marker_count(), 4, "LastFiveHighlighter places 4 markers for 4 remaining cells")

	# Clear final 4 cells -> 100% -> markers hide
	for i in range(96, 100):
		var cx: int = i % 10
		var cz: int = i / 10
		grid.damage_cell(cx, cz, 2.0, true)

	hi.refresh()
	t.assert_true(not hi.is_highlight_active(), "LastFiveHighlighter deactivates at 100% cleared")
	t.assert_eq(hi.get_visible_marker_count(), 0, "LastFiveHighlighter hides all markers at 100%")

	hi.queue_free()
