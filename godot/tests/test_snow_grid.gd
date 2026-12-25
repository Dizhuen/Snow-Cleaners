class_name TestSnowGrid
extends RefCounted
## Unit tests for M0 SnowGridData, SnowChunkRenderer, SnowParticlePool, and m0_snow_spike.tscn.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_grid_initialization_3000_cells(t)
	_test_crust_and_shovel_vs_blower(t)
	_test_auto_finish_and_last_five_threshold(t)
	_test_chunk_renderer_and_dirty_sync(t, host)
	_test_particle_pool_lifecycle(t, host)
	_test_m0_spike_scene_loads(t, host)


static func _test_grid_initialization_3000_cells(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(60, 50, cfg)
	grid.populate_test_field(0.35)

	t.assert_eq(grid.get_total_snow_cells(), 3000, "M0 grid initializes 3,000 snow cells")
	t.assert_eq(grid.get_remaining_snow_cells(), 3000, "M0 grid starts with 3,000 remaining cells")
	t.assert_eq(grid.get_chunk_count(), 16, "60x50 grid with 16x16 chunks uses 16 chunks (<= 20)")
	t.assert_almost_eq(grid.get_clear_ratio(), 0.0, 0.0001, "Initial clear ratio is 0.0")


static func _test_crust_and_shovel_vs_blower(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(4, 4, cfg)
	grid.populate_test_field(0.0)

	# Force cell (1, 1) to be dense crust
	var idx: int = grid.get_cell_index(1, 1)
	grid.types[idx] = SnowGridData.CELL_CRUST
	grid.heights[idx] = 1.0

	# Snowblower (is_shovel = false) must NOT damage dense crust
	var blower_res: Dictionary = grid.damage_cell(1, 1, 2.0, false)
	t.assert_eq(grid.types[idx], SnowGridData.CELL_CRUST, "Snowblower cannot break dense crust")
	t.assert_almost_eq(float(blower_res["collected"]), 0.0, 0.0001, "Snowblower collects 0 from crust")

	# Shovel (is_shovel = true) breaks crust into loose snow with x1.5 height
	var shovel_res: Dictionary = grid.damage_cell(1, 1, 1.0, true)
	t.assert_true(bool(shovel_res["crust_broken"]), "Shovel breaks dense crust")
	t.assert_eq(grid.types[idx], SnowGridData.CELL_LOOSE, "Broken crust becomes loose snow")
	t.assert_almost_eq(grid.heights[idx], cfg.crust_to_loose_ratio, 0.0001, "Broken crust yields x1.5 loose snow")

	# Snowblower can now collect the converted loose snow
	var collect_res: Dictionary = grid.damage_cell(1, 1, 2.0, false)
	t.assert_true(bool(collect_res["cell_cleared"]), "Snowblower clears converted loose snow")
	t.assert_almost_eq(float(collect_res["collected"]), 1.5, 0.0001, "Collected full 1.5 loose snow units")


static func _test_auto_finish_and_last_five_threshold(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(10, 2, cfg) # 20 cells
	grid.populate_test_field(0.0)

	# Auto-finish snaps remaining < 0.15 to 0.0
	var idx: int = grid.get_cell_index(0, 0)
	grid.heights[idx] = 1.0
	var res: Dictionary = grid.damage_cell(0, 0, 0.90, false)
	t.assert_true(bool(res["cell_cleared"]), "Auto-finish clears cell when remaining < 0.15")
	t.assert_almost_eq(grid.heights[idx], 0.0, 0.0001, "Cleared cell height is 0.0")

	# Clear 18 more cells -> 19/20 = 95% -> last-5% highlight activates
	for i in range(1, 19):
		grid.damage_cell(i % 10, i / 10, 2.0, false)
	t.assert_almost_eq(grid.get_clear_ratio(), 0.95, 0.0001, "Clear ratio reaches 0.95 at 19/20 cells")
	t.assert_true(grid.is_last_five_active(), "Last-5% highlight activates at 95% cleared")

	# Clear final cell -> 100% cleared, highlight turns off
	grid.damage_cell(9, 1, 2.0, false)
	t.assert_almost_eq(grid.get_clear_ratio(), 1.0, 0.0001, "Clear ratio reaches 1.0 at 20/20 cells")
	t.assert_false(grid.is_last_five_active(), "Last-5% highlight turns off at 100% cleared")


static func _test_chunk_renderer_and_dirty_sync(t: TestFramework, host: Node) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(60, 50, cfg)
	grid.populate_test_field(0.35)

	var renderer := SnowChunkRenderer.new()
	host.add_child(renderer)
	renderer.build(grid)

	t.assert_eq(renderer.get_chunk_node_count(), 16, "SnowChunkRenderer spawns 16 MultiMeshInstance3D chunks")
	t.assert_eq(renderer.get_total_visible_instances(), 3000, "All 3,000 snow instances initially visible")
	t.assert_eq(renderer.sync_dirty_chunks(), 0, "Zero dirty chunks after initial build")

	# Clear one loose cell and confirm only 1 chunk rebuilds
	var target_idx: int = grid.get_cell_index(0, 0)
	grid.types[target_idx] = SnowGridData.CELL_LOOSE
	grid.heights[target_idx] = 1.0
	grid.damage_cell(0, 0, 2.0, false)

	var updated: int = renderer.sync_dirty_chunks()
	t.assert_eq(updated, 1, "Clearing 1 cell marks and rebuilds exactly 1 chunk")
	t.assert_eq(renderer.get_total_visible_instances(), 2999, "Visible instance count drops to 2,999")

	renderer.queue_free()


static func _test_particle_pool_lifecycle(t: TestFramework, host: Node) -> void:
	var pool := SnowParticlePool.new()
	pool.pool_size = 16
	pool.lifetime_sec = 0.2
	host.add_child(pool)

	t.assert_eq(pool.get_available_particle_count(), 16, "SnowParticlePool pre-warms 16 puffs")
	pool.spawn_burst(Vector3.ZERO, true, 5)
	t.assert_eq(pool.get_active_particle_count(), 5, "Spawning burst activates 5 pooled puffs")
	t.assert_eq(pool.get_available_particle_count(), 11, "Available puffs drop to 11")

	# Advance simulation past lifetime to verify zero-leak release
	pool._physics_process(0.3)
	t.assert_eq(pool.get_active_particle_count(), 0, "Expired puffs release back to ObjectPool")
	t.assert_eq(pool.get_available_particle_count(), 16, "All 16 puffs available again with zero leaks")

	pool.queue_free()


static func _test_m0_spike_scene_loads(t: TestFramework, host: Node) -> void:
	var packed: PackedScene = load("res://src/scenes/m0_snow_spike.tscn")
	t.assert_ne(packed, null, "m0_snow_spike.tscn loads cleanly")
	if packed != null:
		var inst: Node = packed.instantiate()
		host.add_child(inst)
		t.assert_ne(inst, null, "m0_snow_spike.tscn instantiates cleanly")
		inst.queue_free()
