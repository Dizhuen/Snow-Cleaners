class_name TestSnowGrid
extends RefCounted
## Unit tests for deformable SnowGridData (160x128 heightmap, area normalization, OBB contact, berms), SnowBlanketRenderer, and pools.


static func run_all(t: TestFramework, host: Node) -> void:
	_test_grid_initialization_and_dirty_rect(t)
	_test_crust_and_shovel_vs_blower(t)
	_test_carve_creates_berm_and_clears_cleanly(t)
	_test_obb_blade_contact_and_area_normalization(t)
	_test_auto_finish_and_last_five_threshold(t)
	_test_blanket_renderer_and_dirty_sync(t, host)
	_test_clump_and_particle_pools(t, host)
	_test_partial_dirty_rect_budget_and_chunk_search(t, host)
	_test_extensible_snow_brushes_and_seamless_window(t, host)
	_test_toroidal_large_map_scrolling(t, host)


static func _test_grid_initialization_and_dirty_rect(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(160, 128, cfg)
	grid.populate_test_field(0.22)

	t.assert_eq(grid.get_total_snow_cells(), 20480, "160x128 heightmap grid initializes 20,480 cells")
	t.assert_eq(grid.get_remaining_snow_cells(), 20480, "Grid starts with 20,480 remaining cells")
	t.assert_approx(grid.get_world_size().x, 20.0, 0.001, "160 cells at 0.125m spans 20.0m width")
	t.assert_approx(grid.get_world_size().y, 16.0, 0.001, "128 cells at 0.125m spans 16.0m depth")
	t.assert_approx(grid.get_clear_ratio(), 0.0, 0.0001, "Initial clear ratio is 0.0")
	t.assert_true(grid.is_dirty(), "Populated grid starts dirty")
	t.assert_eq(grid.get_dirty_rect(), Rect2i(0, 0, 160, 128), "Initial dirty rect covers full 160x128 grid")


static func _test_crust_and_shovel_vs_blower(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(8, 8, cfg)
	grid.populate_test_field(0.0)

	var idx: int = grid.get_cell_index(4, 4)
	grid.types[idx] = SnowGridData.CELL_CRUST
	grid.heights[idx] = 1.0

	var shovel_res: Dictionary = grid.damage_cell(4, 4, 2.0, false)
	t.assert_eq(grid.types[idx], SnowGridData.CELL_CRUST, "Shovel cannot break dense crust")
	t.assert_approx(float(shovel_res["collected"]), 0.0, 0.0001, "Shovel collects 0 from crust")

	var blower_res: Dictionary = grid.damage_cell(4, 4, 1.0, true)
	t.assert_true(bool(blower_res["crust_broken"]), "Snowblower breaks dense crust")
	t.assert_eq(grid.types[idx], SnowGridData.CELL_LOOSE, "Broken crust converts to loose snow")
	t.assert_approx(grid.heights[idx], cfg.crust_to_loose_ratio, 0.001, "Broken crust yields 1.5x loose snow")


static func _test_carve_creates_berm_and_clears_cleanly(t: TestFramework) -> void:
	var cfg := SnowConfig.new()
	var grid := SnowGridData.new()
	grid.setup(48, 48, cfg)
	grid.populate_test_field(0.0)
	grid.clear_dirty()

	var center: Vector3 = grid.cell_to_world(24, 24)
	var res: Dictionary = grid.clear_radius(center, 1.0, 2.0, true)
	t.assert_true(float(res["collected"]) > 5.0, "Carving radius collects area-normalized loose snow")
	t.assert_true(grid.is_dirty(), "Carving marks dirty rect")

	var max_berm: float = 0.0
	for b in grid.berms:
		if b > max_berm:
			max_berm = b
	t.assert_true(max_berm > 0.01, "Carving pushes displaced snow into outer berm ring")

	# Carving over the berm clears it back to zero
	grid.clear_radius(center, 2.2, 5.0, true)
	var max_berm_after: float = 0.0
	for cz in range(18, 30):
		for cx in range(18, 30):
			var i: int = grid.get_cell_index(cx, cz)
			if grid.types[i] == SnowGridData.CELL_EMPTY:
				max_berm_after = maxf(max_berm_after, grid.berms[i])
	t.assert_approx(max_berm_after, 0.0, 0.001, "Cleared cells have zero lingering berm")


static func _test_obb_blade_contact_and_area_normalization(t: TestFramework) -> void:
	# 1. Verify area-normalized yield parity between 0.25m and 0.125m grids
	var cfg_fine := SnowConfig.new()
	cfg_fine.cell_size = 0.125
	var grid_fine := SnowGridData.new()
	grid_fine.setup(32, 32, cfg_fine)
	grid_fine.populate_test_field(0.0)
	for i in range(grid_fine.heights.size()):
		grid_fine.heights[i] = 1.0

	var cfg_coarse := SnowConfig.new()
	cfg_coarse.cell_size = 0.25
	var grid_coarse := SnowGridData.new()
	grid_coarse.setup(16, 16, cfg_coarse)
	grid_coarse.populate_test_field(0.0)
	for i in range(grid_coarse.heights.size()):
		grid_coarse.heights[i] = 1.0

	var obb_fine: Dictionary = grid_fine.work_obb_budgeted(Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 0.5, 0.25, 0.0, 100.0, true)
	var obb_coarse: Dictionary = grid_coarse.work_obb_budgeted(Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 0.5, 0.25, 0.0, 100.0, true)
	t.assert_approx(float(obb_fine["collected"]), float(obb_coarse["collected"]), 0.5, "OBB yield is area-normalized across 0.125m and 0.25m grids")

	# 2. Verify strict OBB contact: cells inside blade are cleared, cells behind or beside blade remain untouched
	var behind_cell: Vector2i = grid_fine.world_to_cell(Vector3(0.0, 0.0, 0.75))
	var side_cell: Vector2i = grid_fine.world_to_cell(Vector3(0.95, 0.0, 0.0))
	var center_cell: Vector2i = grid_fine.world_to_cell(Vector3.ZERO)
	t.assert_eq(grid_fine.types[grid_fine.get_cell_index(center_cell.x, center_cell.y)], SnowGridData.CELL_EMPTY, "Cell under shovel blade OBB is cleared")
	t.assert_eq(grid_fine.types[grid_fine.get_cell_index(behind_cell.x, behind_cell.y)], SnowGridData.CELL_LOOSE, "Cell behind blade OBB stays untouched")
	t.assert_eq(grid_fine.types[grid_fine.get_cell_index(side_cell.x, side_cell.y)], SnowGridData.CELL_LOOSE, "Cell outside blade width stays untouched")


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
	grid.setup(128, 96, cfg)
	grid.populate_test_field(0.25)

	var renderer := SnowBlanketRenderer.new()
	host.add_child(renderer)
	renderer.build(grid)

	t.assert_eq(renderer.get_texture_size(), Vector2i(128, 96), "SnowBlanketRenderer allocates matching heightmap texture")
	t.assert_true(not grid.is_dirty(), "build() clears dirty state")
	t.assert_true(not renderer.sync_dirty(), "No-op sync_dirty returns false when clean")

	t.assert_eq(renderer.get_chunk_count(), 4, "128x96 grid splits into 2x2 = 4 chunks (64x64)")
	t.assert_eq(renderer.get_visible_chunk_count(), 4, "All 4 snow-covered chunks start visible")

	grid.damage_cell(10, 10, 5.0, true)
	t.assert_true(renderer.sync_dirty(), "sync_dirty updates texture after cell modification")
	t.assert_eq(renderer.get_sync_count(), 2, "Sync count increments after dirty update")
	t.assert_eq(renderer.get_last_updated_chunk_count(), 1, "Interior edit updates only 1 chunk (O(1) open-world upload)")

	# Clearing an entire chunk automatically hides it (0 GPU cost)
	for cz in range(64, 96):
		for cx in range(64, 128):
			grid.damage_cell(cx, cz, 10.0, true)
			grid.damage_cell(cx, cz, 10.0, true)
	renderer.sync_dirty()
	t.assert_eq(renderer.get_visible_chunk_count(), 3, "Completely cleared chunk auto-hides for zero draw calls")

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


static func _test_partial_dirty_rect_budget_and_chunk_search(t: TestFramework, host: Node) -> void:
	var cfg := SnowConfig.new()
	cfg.cell_size = 0.25
	var grid := SnowGridData.new()
	grid.setup(128, 128, cfg)
	grid.populate_test_field(0.0)

	var renderer := SnowBlanketRenderer.new()
	host.add_child(renderer)
	renderer.build(grid)

	# Damage 1 cell in chunk (0,0) and 1 cell in chunk (1,1) -> tight dirty rects + budgeted sync_dirty(1)
	grid.damage_cell(10, 10, 5.0, true)
	grid.damage_cell(80, 80, 5.0, true)
	var r0: Rect2i = grid.get_dirty_chunk_rect(Vector2i(0, 0))
	t.assert_eq(r0.size, Vector2i(1, 1), "Single-cell edit tracks tight 1x1 dirty texel rect")

	var focus_near_00: Vector3 = grid.cell_to_world(10, 10)
	t.assert_true(renderer.sync_dirty(1, focus_near_00), "Budgeted sync_dirty(1) updates closest dirty chunk")
	t.assert_eq(renderer.get_last_updated_chunk_count(), 1, "Budgeted sync_dirty(1) caps upload to 1 chunk")
	t.assert_true(grid.is_dirty(), "Second dirty chunk remains queued for next frame")
	t.assert_true(renderer.sync_dirty(1, focus_near_00), "Second budgeted sync_dirty(1) drains remaining chunk")
	t.assert_true(not grid.is_dirty(), "Grid is clean after budgeted drain")

	# Chunk-indexed find_nearest_cell_of_type skips completely cleared chunk (0,0) and finds loose cell in neighbor
	for cz in range(64):
		for cx in range(64):
			grid.damage_cell(cx, cz, 5.0, true)
	t.assert_eq(grid.get_chunk_loose_count(Vector2i(0, 0)), 0, "Cleared chunk reports 0 loose cells")
	var found: Vector2i = grid.find_nearest_cell_of_type(grid.cell_to_world(5, 5), SnowGridData.CELL_LOOSE)
	t.assert_true(found.x >= 64 or found.y >= 64, "Chunk-indexed search finds loose snow outside cleared chunk")

	# Incremental export_chunk_deltas cache consistency
	var d1: Dictionary = grid.export_chunk_deltas()
	t.assert_eq(int(d1[Vector2i(0, 0)]["state"]), 1, "Cleared chunk exports state=1 via O(1) snow counter")
	var d2: Dictionary = grid.export_chunk_deltas()
	t.assert_eq(d2.size(), d1.size(), "Cached export_chunk_deltas preserves all modified chunks")

	renderer.queue_free()


static func _test_extensible_snow_brushes_and_seamless_window(t: TestFramework, host: Node) -> void:
	var cfg := SnowConfig.new()
	cfg.cell_size = 0.25
	var grid := SnowGridData.new()
	grid.setup(64, 64, cfg)
	grid.populate_test_field(0.0)

	var center: Vector3 = grid.cell_to_world(32, 32)
	# Test melt / salt brush writes channel-A modifier and melts snow
	var melt_res: Dictionary = grid.apply_brush({"mode": "melt", "pos": center, "radius": 1.0, "melt_amount": 0.4, "modifier_boost": 0.6})
	t.assert_true(int(melt_res["cells_affected"]) > 0, "Melt/salt brush affects snow cells")
	t.assert_true(grid.modifiers[grid.get_cell_index(32, 32)] > 0.1, "Melt/salt brush writes channel-A surface modifier")

	# Test add_snow brush deposits fresh snow into cleared area
	grid.clear_spawn_area(center, 1.0)
	var before_rem: int = grid.get_remaining_snow_cells()
	var add_res: Dictionary = grid.apply_brush({"mode": "add_snow", "pos": center, "radius": 0.8, "amount": 0.6, "as_crust": false})
	t.assert_true(int(add_res["cells_affected"]) > 0, "add_snow brush deposits snow cells")
	t.assert_true(grid.get_remaining_snow_cells() > before_rem, "add_snow increases remaining snow cell count")

	# Verify SnowBlanketRenderer mounts single seamless ActiveSnowSheet
	var renderer := SnowBlanketRenderer.new()
	host.add_child(renderer)
	renderer.build(grid)
	t.assert_ne(renderer.get_node_or_null("ActiveSnowSheet"), null, "SnowBlanketRenderer mounts single seamless ActiveSnowSheet")
	renderer.queue_free()


static func _test_toroidal_large_map_scrolling(t: TestFramework, host: Node) -> void:
	var cfg := SnowConfig.new()
	cfg.cell_size = 0.25
	var grid := SnowGridData.new()
	# Large 512x512 grid (128x128 m) exceeds the 256x256 active clipmap window
	grid.setup(512, 512, cfg)
	grid.populate_test_field(0.15)

	var renderer := SnowBlanketRenderer.new()
	host.add_child(renderer)
	renderer.build(grid, true, Vector3.ZERO)

	t.assert_eq(renderer.get_active_window_size(), Vector2i(256, 256), "Large map allocates constant 256x256 clipmap window")
	t.assert_ne(renderer.get_node_or_null("DistantSnowHorizon"), null, "Large map mounts DistantSnowHorizon for outer world")

	# Move 2.0m (+8 cells on X): toroidal ring-buffer updates ONLY 8x256x4 = 8,192 border sub-texels (32x less than 262,144)
	renderer.update_streaming_focus(Vector3(2.0, 0.0, 0.0))
	t.assert_eq(renderer.get_last_stream_texels_written(), 8192, "2m X-scroll writes only 8,192 toroidal border sub-texels")

	# Move another 2.0m on Z (+8 cells on Z): again only 8,192 border sub-texels
	renderer.update_streaming_focus(Vector3(2.0, 0.0, 2.0))
	t.assert_eq(renderer.get_last_stream_texels_written(), 8192, "2m Z-scroll writes only 8,192 toroidal border sub-texels")

	# Sub-snap jitter (< 2m) writes 0 texels
	renderer.update_streaming_focus(Vector3(2.5, 0.0, 2.4))
	t.assert_eq(renderer.get_last_stream_texels_written(), 0, "Sub-snap player movement writes 0 streaming texels")

	# Carving after toroidal wrap still syncs cleanly without errors
	grid.clear_radius(Vector3(2.5, 0.0, 2.4), 1.5, 3.0, true)
	t.assert_true(renderer.sync_dirty(4, Vector3(2.5, 0.0, 2.4)), "Carving after toroidal scroll syncs cleanly")
	t.assert_true(not grid.is_dirty(), "Grid dirty state clears cleanly after toroidal carve sync")

	renderer.queue_free()
