class_name TestSnowGrid
extends RefCounted
## Unit tests for deformable SnowGridData (heightmap + berms), SnowBlanketRenderer, SnowClumpPool, SnowParticlePool, SnowMound.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_grid_initialization_and_dirty_rect(t)
	_test_crust_and_shovel_vs_blower(t)
	_test_carve_creates_berm_and_clears_cleanly(t)
	_test_auto_finish_and_last_five_threshold(t)
	_test_blanket_renderer_and_dirty_sync(t, host)
	_test_clump_and_particle_pools(t, host)
	_test_snow_mound_harvest(t, host)
	_test_m0_spike_scene_loads(t, host)


static func _test_grid_initialization_and_dirty_rect(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(80, 64, cfg)
	grid.populate_test_field(0.22)

	t.assert_eq(grid.get_total_snow_cells(), 5120, "80x64 heightmap grid initializes 5,120 cells")
	t.assert_eq(grid.get_remaining_snow_cells(), 5120, "Grid starts with 5,120 remaining cells")
	t.assert_approx(grid.get_clear_ratio(), 0.0, 0.0001, "Initial clear ratio is 0.0")
	t.assert_true(grid.is_dirty(), "Populated grid starts dirty")
	t.assert_eq(grid.get_dirty_rect(), Rect2i(0, 0, 80, 64), "Initial dirty rect covers full grid")


static func _test_crust_and_shovel_vs_blower(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(8, 8, cfg)
	grid.populate_test_field(0.0)

	var idx: int = grid.get_cell_index(4, 4)
	grid.types[idx] = SnowGridData.CELL_CRUST
	grid.heights[idx] = 1.0

	var blower_res: Dictionary = grid.damage_cell(4, 4, 2.0, false)
	t.assert_eq(grid.types[idx], SnowGridData.CELL_CRUST, "Snowblower cannot break dense crust")
	t.assert_approx(float(blower_res["collected"]), 0.0, 0.0001, "Snowblower collects 0 from crust")

	var shovel_res: Dictionary = grid.damage_cell(4, 4, 1.0, true)
	t.assert_true(bool(shovel_res["crust_broken"]), "Shovel breaks dense crust")
	t.assert_eq(grid.types[idx], SnowGridData.CELL_LOOSE, "Broken crust converts to loose snow")
	t.assert_approx(grid.heights[idx], cfg.crust_to_loose_ratio, 0.001, "Broken crust yields 1.5x loose snow")


static func _test_carve_creates_berm_and_clears_cleanly(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(24, 24, cfg)
	grid.populate_test_field(0.0)
	grid.clear_dirty()

	var center: Vector3 = grid.cell_to_world(12, 12)
	var res: Dictionary = grid.clear_radius(center, 1.0, 2.0, true)
	t.assert_true(float(res["collected"]) > 5.0, "Carving radius collects loose snow")
	t.assert_true(grid.is_dirty(), "Carving marks dirty rect")

	var max_berm: float = 0.0
	for b in grid.berms:
		if b > max_berm:
			max_berm = b
	t.assert_true(max_berm > 0.01, "Carving pushes displaced snow into outer berm ring")

	# Carving over the berm clears it back to zero
	grid.clear_radius(center, 2.2, 5.0, true)
	var max_berm_after: float = 0.0
	for cz in range(8, 17):
		for cx in range(8, 17):
			var i: int = grid.get_cell_index(cx, cz)
			if grid.types[i] == SnowGridData.CELL_EMPTY:
				max_berm_after = maxf(max_berm_after, grid.berms[i])
	t.assert_approx(max_berm_after, 0.0, 0.001, "Cleared cells have zero lingering berm")


static func _test_auto_finish_and_last_five_threshold(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(10, 10, cfg)
	grid.populate_test_field(0.0)

	# Clear 95 cells -> 95% cleared triggers last-5% highlight
	for i in range(95):
		var cx: int = i % 10
		var cz: int = i / 10
		grid.damage_cell(cx, cz, 5.0, true)

	t.assert_eq(grid.get_remaining_snow_cells(), 5, "5 cells remain out of 100")
	t.assert_true(grid.is_last_five_active(), "Last-5% highlight activates at >= 95% clear")

	# Auto-finish threshold test on remaining cell
	var idx: int = grid.get_cell_index(5, 9)
	grid.heights[idx] = 0.5
	var r: Dictionary = grid.damage_cell(5, 9, 0.42, true)
	t.assert_true(bool(r["cell_cleared"]), "Cell below auto_finish_threshold auto-clears")


static func _test_blanket_renderer_and_dirty_sync(t: TestFramework, host: Node) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(32, 24, cfg)
	grid.populate_test_field(0.25)

	var renderer := SnowBlanketRenderer.new()
	host.add_child(renderer)
	renderer.build(grid)

	t.assert_eq(renderer.get_texture_size(), Vector2i(32, 24), "SnowBlanketRenderer allocates matching heightmap texture")
	t.assert_true(not grid.is_dirty(), "build() clears dirty state")
	t.assert_true(not renderer.sync_dirty(), "No-op sync_dirty returns false when clean")

	grid.damage_cell(10, 10, 5.0, true)
	t.assert_true(renderer.sync_dirty(), "sync_dirty updates texture after cell modification")
	t.assert_eq(renderer.get_sync_count(), 2, "Sync count increments after dirty update")

	renderer.queue_free()


static func _test_clump_and_particle_pools(t: TestFramework, host: Node) -> void:
	var clump_pool := SnowClumpPool.new()
	host.add_child(clump_pool)
	clump_pool.spawn_unload_clump(Vector3.ZERO, Vector3(2.0, 1.5, 0.0))
	t.assert_eq(clump_pool.get_active_clump_count(), 1, "SnowClumpPool spawns flying 3D snow clump")
	clump_pool._process(1.0)
	t.assert_eq(clump_pool.get_active_clump_count(), 0, "Expired snow clump recycles cleanly")
	clump_pool.queue_free()

	var pool := SnowParticlePool.new()
	pool.pool_size = 16
	host.add_child(pool)
	pool.spawn_burst(Vector3.ZERO, false, 4)
	t.assert_eq(pool.get_active_particle_count(), 4, "SnowParticlePool spawns 4 sphere puffs")
	pool._physics_process(1.0)
	t.assert_eq(pool.get_active_particle_count(), 0, "Expired sphere puffs return to pool")
	pool.queue_free()


static func _test_snow_mound_harvest(t: TestFramework, host: Node) -> void:
	var mound := SnowMound.new()
	host.add_child(mound)
	mound.setup(Vector3(2.0, 0.0, 2.0), 4.0, 15)

	var r1: Dictionary = mound.harvest(0.5, Vector3(2.5, 0.0, 2.0), 1.2, 10.0, 20.0, null, null, null)
	t.assert_true(float(r1["collected"]) > 3.5, "SnowMound yields snow when harvested in reach")
	t.assert_true(bool(r1["just_cleared"]), "SnowMound clears cleanly when depleted")
	t.assert_eq(int(r1["bonus_coins"]), 15, "Cleared SnowMound awards bonus coins")
	mound.queue_free()


static func _test_m0_spike_scene_loads(t: TestFramework, host: Node) -> void:
	var packed: PackedScene = load("res://src/scenes/m0_snow_spike.tscn") as PackedScene
	t.assert_ne(packed, null, "m0_snow_spike.tscn loads")
	if packed != null:
		var inst: Node = packed.instantiate()
		host.add_child(inst)
		t.assert_ne(inst.get_node_or_null("SnowBlanketRenderer"), null, "Benchmark scene uses SnowBlanketRenderer")
		inst.queue_free()
