class_name TestOpenWorldM1Sparse
extends RefCounted
## Unit tests for Open-World Milestone M1 Part 2:
## - SparseSnowWorld (0-byte PRISTINE -> 16 KB MODIFIED -> CLEARED compaction, cross-chunk berms, heat melt, blizzard catch-up, SaveManager v2 roundtrip)
## - SnowChunkPool (64-slot pool cap, zero-allocation reuse, 4 GPU uploads/frame cap)
## - WorldSurfaceMaps + open_world_ground.gdshader compilation & material binding
## - SnowTrailPool ring buffer stamping & 6.0s lifetime fade-out


static func run_all(t: TestFramework, root: Node) -> void:
	_test_sparse_snow_lifecycle_and_save(t)
	_test_sparse_snow_heat_and_blizzard(t)
	_test_snow_chunk_pool_and_streamer(t, root)
	_test_open_world_ground_shader_and_maps(t)
	_test_snow_trail_pool(t, root)


static func _test_sparse_snow_lifecycle_and_save(t: TestFramework) -> void:
	var snow := SparseSnowWorld.new()
	var c0 := Vector2i(0, 0)
	t.assert_eq(snow.get_chunk_state(c0), SparseSnowWorld.STATE_PRISTINE, "M1: Unvisited chunk starts PRISTINE")
	t.assert_eq(snow.get_allocated_ram_bytes(), 0, "M1: PRISTINE world consumes 0 bytes RAM")

	# Clear a patch crossing chunk boundary (x = 8.0) with lateral berm push
	var res: Dictionary = snow.work_radius(Vector3(8.0, 0.0, 4.0), 0.75, true, 9999.0, Vector2(1.0, 0.0), 10.0)
	t.assert_true(float(res["collected"]) > 0.0, "M1: SparseSnowWorld.work_radius collects snow")
	t.assert_true(int(res["cells_cleared"]) > 10, "M1: SparseSnowWorld clears cells across boundary")
	t.assert_eq(snow.get_chunk_state(Vector2i(0, 0)), SparseSnowWorld.STATE_MODIFIED, "M1: Left boundary chunk becomes MODIFIED")
	t.assert_eq(snow.get_chunk_state(Vector2i(1, 0)), SparseSnowWorld.STATE_MODIFIED, "M1: Right boundary chunk becomes MODIFIED")
	t.assert_eq(snow.get_allocated_ram_bytes(), 2 * SparseSnowWorld.BYTES_PER_MODIFIED_CHUNK, "M1: 2 modified chunks allocate exactly 32 KB")

	# Clear an entire chunk (chunk (2, 0): X=[16..24], Z=[0..8]) -> must compact to STATE_CLEARED (0 RAM)
	snow.work_radius(Vector3(20.0, 0.0, 4.0), 6.0, true, 9999.0, Vector2.ZERO, 12.0)
	t.assert_eq(snow.get_chunk_state(Vector2i(2, 0)), SparseSnowWorld.STATE_CLEARED, "M1: Fully cleared chunk compacts to STATE_CLEARED and frees arrays")

	# Direct roundtrip through SaveManager v2 ZSTD
	var tmp_dir: String = "user://test_sparse_v2_%d" % Time.get_ticks_usec()
	SaveManager.set_base_dir(tmp_dir)
	var deltas: Dictionary = snow.export_deltas_for_save_v2()
	var err: Error = SaveManager.save_world_v2("sparse_slot", {"coins": 777}, deltas)
	t.assert_eq(err, OK, "M1: SparseSnowWorld deltas save cleanly via SaveManager v2")

	var loaded: Dictionary = SaveManager.load_world_v2("sparse_slot")
	var snow2 := SparseSnowWorld.new()
	snow2.import_deltas_from_save_v2(loaded.get("chunks", {}) as Dictionary, 15.0)
	t.assert_eq(snow2.get_chunk_state(Vector2i(0, 0)), SparseSnowWorld.STATE_MODIFIED, "M1: Restored MODIFIED chunk state matches")
	t.assert_eq(snow2.get_chunk_state(Vector2i(2, 0)), SparseSnowWorld.STATE_CLEARED, "M1: Restored CLEARED chunk state matches")
	t.assert_eq(snow2.get_chunk_state(Vector2i(9, 9)), SparseSnowWorld.STATE_PRISTINE, "M1: Untouched chunk stays PRISTINE")
	SaveManager.delete_world_save_v2("sparse_slot")


static func _test_sparse_snow_heat_and_blizzard(t: TestFramework) -> void:
	var snow := SparseSnowWorld.new()
	var melted: int = snow.apply_heat_source(Vector3(4.0, 0.0, 4.0), 1.0, 2.0, 1.0, 20.0)
	t.assert_true(melted > 0, "M1: Heat source melts snow cells in active chunk")

	# Clear chunk (3, 0), then trigger lazy blizzard catch-up 60s later
	snow.work_radius(Vector3(28.0, 0.0, 4.0), 6.0, true, 9999.0, Vector2.ZERO, 20.0)
	t.assert_eq(snow.get_chunk_state(Vector2i(3, 0)), SparseSnowWorld.STATE_CLEARED, "M1: Target chunk cleared before blizzard")
	var regrown: int = snow.apply_lazy_blizzard_regrowth(Vector2i(3, 0), 80.0, 0.02, 1.0, 80)
	t.assert_eq(regrown, SparseSnowWorld.CELLS_PER_CHUNK, "M1: Lazy blizzard catch-up regrows snow on cleared chunk")
	t.assert_eq(snow.get_chunk_state(Vector2i(3, 0)), SparseSnowWorld.STATE_MODIFIED, "M1: Regrown chunk transitions back to STATE_MODIFIED")


static func _test_snow_chunk_pool_and_streamer(t: TestFramework, root: Node) -> void:
	var pool := SnowChunkPool.new()
	root.add_child(pool)
	pool.initialize_pool()
	t.assert_eq(pool.get_free_slot_count(), SnowChunkPool.POOL_CAPACITY, "M1: SnowChunkPool pre-allocates 64 free slots")

	var streamer := WorldStreamer.new()
	var snow := SparseSnowWorld.new()
	var diff: Dictionary = streamer.update_focus(Vector3.ZERO, Vector3.ZERO)
	pool.apply_streamer_diff(streamer, diff, snow)
	t.assert_true(pool.get_active_slot_count() > 20, "M1: SnowChunkPool acquires slots from WorldStreamer diff")
	t.assert_eq(
		pool.get_active_slot_count() + pool.get_free_slot_count(),
		SnowChunkPool.POOL_CAPACITY,
		"M1: SnowChunkPool slot conservation invariant holds (active + free == 64)"
	)

	var uploaded: int = pool.flush_gpu_uploads(snow, 0.0)
	t.assert_eq(uploaded, SnowChunkPool.MAX_UPLOADS_PER_FRAME, "M1: SnowChunkPool caps GPU uploads at 4 per frame")
	pool.queue_free()


static func _test_open_world_ground_shader_and_maps(t: TestFramework) -> void:
	var mat: ShaderMaterial = WorldSurfaceMaps.build_ground_material(64)
	t.assert_ne(mat, null, "M1: WorldSurfaceMaps builds ground ShaderMaterial")
	t.assert_ne(mat.shader, null, "M1: open_world_ground.gdshader loads cleanly")
	var splat: Variant = mat.get_shader_parameter("biome_splat_tex")
	var sdf: Variant = mat.get_shader_parameter("road_curb_sdf_tex")
	var detail: Variant = mat.get_shader_parameter("surface_detail_atlas")
	t.assert_true(splat is ImageTexture, "M1: biome_splat_tex bound as ImageTexture")
	t.assert_true(sdf is ImageTexture, "M1: road_curb_sdf_tex bound as ImageTexture")
	t.assert_true(detail is ImageTexture, "M1: surface_detail_atlas bound as ImageTexture")


static func _test_snow_trail_pool(t: TestFramework, root: Node) -> void:
	var trails := SnowTrailPool.new()
	root.add_child(trails)
	trails.initialize_pool()
	t.assert_eq(trails.get_active_trail_count(), 0, "M1: SnowTrailPool starts with 0 active trails")
	t.assert_true(trails.try_stamp(Vector3(0.0, 0.0, 0.0), 0.0, false), "M1: First footprint stamp succeeds")
	t.assert_true(not trails.try_stamp(Vector3(0.1, 0.0, 0.0), 0.0, false), "M1: Spacing gate rejects stamp closer than 0.35 m")
	t.assert_true(trails.try_stamp(Vector3(0.5, 0.0, 0.0), 0.5, true), "M1: Vehicle track stamp succeeds past spacing")
	t.assert_eq(trails.get_active_trail_count(), 2, "M1: SnowTrailPool tracks 2 active stamps")
	trails.step_trails(SnowTrailPool.TRAIL_LIFETIME_SEC + 0.1)
	t.assert_eq(trails.get_active_trail_count(), 0, "M1: SnowTrailPool expires stamps after 6.0 s")
	trails.queue_free()
