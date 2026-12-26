class_name TestOpenWorldM2
extends RefCounted
## Headless unit tests for Milestone M2:
## - DistrictProgression (D0, D0b, D1, D2 unlock rules, auto-unlock D0b with D1, gates, boundary clamp, Save v2)
## - DistrictHazards (D2 Black Ice traction & salting, D0b/D1 Roof Avalanche snow drop into SparseSnowWorld)
## - FurnaceFastTravel (hub registry, unlocks, safe spawn teleport, serialization)
## - OpenWorldSectorBuilder (32x32 m MultiMesh blueprints & streaming lifecycle for D0b, D1, D2)
## - OpenWorldTools (Tiers 1..6 stats, Tier 4 dual-stage auger, Tier 5 salt spreader, Tier 6 thermal lance)
## - WorldMinimap (coordinate round-trip & tappable furnace hit-testing)


static func run_all(t: TestFramework, host: Node) -> void:
	_test_district_progression_and_gates(t)
	_test_district_hazards_ice_and_roofs(t)
	_test_furnace_fast_travel(t)
	_test_open_world_sector_builder(t, host)
	_test_open_world_tools_tiers_1_to_6(t)
	_test_world_minimap(t, host)


static func _test_district_progression_and_gates(t: TestFramework) -> void:
	var prog := DistrictProgression.new()
	t.assert_true(prog.is_district_unlocked(&"D0"), "M2: D0 unlocked by default")
	t.assert_false(prog.is_district_unlocked(&"D0b"), "M2: D0b locked at start")
	t.assert_false(prog.is_district_unlocked(&"D1"), "M2: D1 locked at start")
	t.assert_false(prog.is_district_unlocked(&"D2"), "M2: D2 locked at start")

	# D1 requires D0 >= 60% + 180 coins
	var early_d1: Dictionary = prog.can_unlock_district(&"D1", 500)
	t.assert_false(bool(early_d1["ok"]), "M2: D1 blocked when D0 clearance < 60%")
	t.assert_eq(String(early_d1["reason"]), "prereq_clear_insufficient", "M2: D1 block reason is prereq_clear_insufficient")

	prog.set_district_clear_ratio(&"D0", 0.62)
	var poor_d1: Dictionary = prog.can_unlock_district(&"D1", 100)
	t.assert_false(bool(poor_d1["ok"]), "M2: D1 blocked when coins < 180")
	t.assert_eq(String(poor_d1["reason"]), "insufficient_coins", "M2: D1 block reason is insufficient_coins")

	# Unlocking D1 also auto-unlocks D0b and opens gate_d0_d1 + gate_d0_d0b
	var res_d1: Dictionary = prog.unlock_district(&"D1", 250)
	t.assert_true(bool(res_d1["ok"]), "M2: D1 unlocks with D0>=60% and 250 coins")
	t.assert_eq(int(res_d1["remaining_coins"]), 70, "M2: D1 deducts exact 180 coins")
	t.assert_true(prog.is_district_unlocked(&"D1"), "M2: D1 marked unlocked")
	t.assert_true(prog.is_district_unlocked(&"D0b"), "M2: D0b auto-unlocked with D1 per Master Plan")
	t.assert_true(prog.is_gate_open(&"gate_d0_d1"), "M2: gate_d0_d1 opens")
	t.assert_true(prog.is_gate_open(&"gate_d0_d0b"), "M2: gate_d0_d0b opens")
	t.assert_false(prog.is_gate_open(&"gate_d1_d2"), "M2: gate_d1_d2 stays locked until D2 unlocks")

	# Accessible boundary clamp prevents walking into locked D2
	t.assert_true(prog.is_world_pos_accessible(Vector3(15.0, 0.0, 20.0)), "M2: D1 world position accessible")
	t.assert_false(prog.is_world_pos_accessible(Vector3(-25.0, 0.0, 20.0)), "M2: D2 world position blocked while locked")
	var clamped: Vector3 = prog.clamp_to_unlocked_bounds(Vector3(-8.0, 0.0, 20.0), Vector3(-12.0, 0.0, 22.0))
	t.assert_true(prog.is_world_pos_accessible(clamped), "M2: Clamped position stays in accessible district")
	t.assert_approx(clamped.z, 22.0, 0.01, "M2: Clamp preserves sliding along Z axis")

	# Unlock D2 (850 coins)
	var res_d2: Dictionary = prog.unlock_district(&"D2", 1000)
	t.assert_true(bool(res_d2["ok"]), "M2: D2 unlocks for 850 coins after D1")
	t.assert_true(prog.is_gate_open(&"gate_d1_d2"), "M2: gate_d1_d2 opens after D2 unlock")
	t.assert_true(prog.is_world_pos_accessible(Vector3(-25.0, 0.0, 20.0)), "M2: D2 now accessible")

	# Serialize / deserialize round-trip
	var snap: Dictionary = prog.serialize()
	var prog2 := DistrictProgression.new()
	prog2.deserialize(snap)
	t.assert_true(prog2.is_district_unlocked(&"D0b"), "M2: Deserialized D0b unlocked")
	t.assert_true(prog2.is_district_unlocked(&"D1"), "M2: Deserialized D1 unlocked")
	t.assert_true(prog2.is_district_unlocked(&"D2"), "M2: Deserialized D2 unlocked")
	t.assert_true(prog2.is_gate_open(&"gate_d1_d2"), "M2: Deserialized gate_d1_d2 open")


static func _test_district_hazards_ice_and_roofs(t: TestFramework) -> void:
	var hazards := DistrictHazards.new()
	var pond_pos := Vector3(-34.0, 0.0, 0.0) # inside ice_d2_pond_center
	var trac: Dictionary = hazards.sample_traction(pond_pos)
	t.assert_true(bool(trac["on_black_ice"]), "M2: D2 Frozen Pond registers black ice")
	t.assert_true(float(trac["friction_scale"]) < 0.3, "M2: Black ice lowers traction friction")
	t.assert_true(bool(trac["requires_salt"]), "M2: Black ice requires salt")

	# Neutralize black ice
	var neut: int = hazards.neutralize_black_ice(pond_pos, 2.0, 1.0)
	t.assert_eq(neut, 1, "M2: Neutralizing black ice updates 1 zone")
	var trac_after: Dictionary = hazards.sample_traction(pond_pos)
	t.assert_false(bool(trac_after["on_black_ice"]), "M2: Salted black ice no longer slippery")
	t.assert_approx(float(trac_after["friction_scale"]), 1.0, 0.01, "M2: Salted zone restores full traction")

	# Roof avalanche telegraph -> drop deposits snow into SparseSnowWorld
	var snow := SparseSnowWorld.new()
	var roof_center := Vector3(22.0, 0.0, -5.5) # roof_d0b_north_eave (initial timer=18.0, warn=2.5)
	# Clear the area first so we can prove the roof drop adds fresh snow cells
	snow.work_radius(roof_center, 3.0, true, 99999.0, Vector2.ZERO, 1.0)
	var ev_warn: Array[Dictionary] = hazards.tick_roof_avalanches(16.0, snow, Vector3.ZERO, 17.0)
	var saw_warn: bool = false
	for ev in ev_warn:
		if String(ev["type"]) == "warning" and ev["zone_id"] == &"roof_d0b_north_eave":
			saw_warn = true
	t.assert_true(saw_warn, "M2: Roof avalanche emits warning telegraph before drop")
	t.assert_true(hazards.get_active_warnings().size() >= 1, "M2: Active warning queryable for minimap/HUD")

	var ev_drop: Array[Dictionary] = hazards.tick_roof_avalanches(2.5, snow, roof_center, 19.5)
	var saw_drop: bool = false
	var drop_cells: int = 0
	var hit_player: bool = false
	for ev in ev_drop:
		if String(ev["type"]) == "drop" and ev["zone_id"] == &"roof_d0b_north_eave":
			saw_drop = true
			drop_cells = int(ev["cells_added"])
			hit_player = bool(ev["hit_player"])
	t.assert_true(saw_drop, "M2: Roof avalanche drops snow when timer expires")
	t.assert_true(drop_cells > 100, "M2: Roof avalanche deposits real snow cells into SparseSnowWorld")
	t.assert_true(hit_player, "M2: Roof avalanche detects player standing under eaves")


static func _test_furnace_fast_travel(t: TestFramework) -> void:
	var prog := DistrictProgression.new()
	var ft := FurnaceFastTravel.new()
	t.assert_true(ft.is_furnace_unlocked(&"furnace_d0_hub"), "M2: D0 hub furnace unlocked by default")
	t.assert_false(ft.is_furnace_unlocked(&"furnace_d1_bakery"), "M2: D1 bakery furnace locked by default")

	var blocked_ft: Dictionary = ft.execute_fast_travel(&"furnace_d1_bakery", prog)
	t.assert_false(bool(blocked_ft["ok"]), "M2: Cannot fast-travel to locked furnace")

	# Unlock D1 and bakery furnace
	prog.set_district_clear_ratio(&"D0", 0.65)
	prog.unlock_district(&"D1", 300)
	t.assert_true(ft.unlock_furnace(&"furnace_d1_bakery"), "M2: Bakery furnace unlocks cleanly")
	var tp: Dictionary = ft.execute_fast_travel(&"furnace_d1_bakery", prog)
	t.assert_true(bool(tp["ok"]), "M2: Fast-travel succeeds to unlocked furnace in unlocked district")
	t.assert_eq(tp["district_id"], &"D1", "M2: Fast-travel updates active district to D1")
	t.assert_eq(prog.current_district_id, &"D1", "M2: Progression current_district_id updated on fast-travel")

	# Serialization round-trip
	var saved: Array[String] = ft.serialize()
	var ft2 := FurnaceFastTravel.new()
	ft2.deserialize(saved)
	t.assert_true(ft2.is_furnace_unlocked(&"furnace_d1_bakery"), "M2: Deserialized bakery furnace remains unlocked")


static func _test_open_world_sector_builder(t: TestFramework, host: Node) -> void:
	# Verify sector blueprints covering D0b (sector (0,-1)/(1,0)), D1 (sector (0,0)/(1,0)/(0,1)), D2 (sector (-2,-1)/(-1,0))
	var d1_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(0, 0))
	t.assert_true(int(d1_bp["instance_count"]) > 0, "M2: Sector (0,0) blueprint contains D0b/D1 props")

	var d2_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(-1, 0))
	t.assert_true(int(d2_bp["instance_count"]) > 0, "M2: Sector (-1,0) blueprint contains D2 park props")

	# Verify every model path in OpenWorldSectorBuilder.MODEL_PATHS exists on disk
	for mkey in OpenWorldSectorBuilder.MODEL_PATHS.keys():
		var path: String = String(OpenWorldSectorBuilder.MODEL_PATHS[mkey])
		t.assert_true(ResourceLoader.exists(path), "M2: Sector model exists: %s" % path)

	# Streaming activation & unload lifecycle
	var builder := OpenWorldSectorBuilder.new()
	host.add_child(builder)
	var streamer := WorldStreamer.new()
	var diff: Dictionary = streamer.update_focus(Vector3(18.0, 0.0, 22.0))
	var activated: int = builder.sync_with_streamer(diff)
	t.assert_eq(activated, 1, "M2: SectorBuilder respects MAX_SECTOR_INSTANTIATIONS_PER_FRAME = 1")
	t.assert_eq(builder.get_active_sector_count(), 1, "M2: Active sector count equals 1")
	builder.unload_sector((diff["sector_activate"] as Array)[0] as Vector2i)
	t.assert_eq(builder.get_active_sector_count(), 0, "M2: Unloading sector frees node cleanly")
	builder.queue_free()


static func _test_open_world_tools_tiers_1_to_6(t: TestFramework) -> void:
	var tools := OpenWorldTools.new()
	t.assert_eq(OpenWorldTools.get_all_tool_specs().size(), 6, "M2: Tiers 1..6 tool specs registered")
	t.assert_true(tools.is_tier_unlocked(OpenWorldTools.TIER_SHOVEL), "M2: Tier 1 Shovel unlocked at start")
	t.assert_false(tools.is_tier_unlocked(OpenWorldTools.TIER_WIDE_SCRAPER), "M2: Tier 2 Wide Scraper locked at start")

	# Unlock Tier 2 (480), Tier 4 (3200), Tier 5 (5800), Tier 6 (12500)
	t.assert_true(bool(tools.unlock_tier(OpenWorldTools.TIER_WIDE_SCRAPER, 500)["ok"]), "M2: Tier 2 unlocks for 480")
	t.assert_true(bool(tools.unlock_tier(OpenWorldTools.TIER_TWO_STAGE_AUGER, 3500)["ok"]), "M2: Tier 4 unlocks for 3200")
	t.assert_true(bool(tools.unlock_tier(OpenWorldTools.TIER_SALT_SPREADER, 6000)["ok"]), "M2: Tier 5 unlocks for 5800")
	t.assert_true(bool(tools.unlock_tier(OpenWorldTools.TIER_THERMAL_LANCE, 13000)["ok"]), "M2: Tier 6 unlocks for 12500")

	var snow := SparseSnowWorld.new()
	var hazards := DistrictHazards.new()

	# Tier 4 Two-Stage Auger breaks crust and clears loose snow simultaneously
	tools.equip_tier(OpenWorldTools.TIER_TWO_STAGE_AUGER)
	var r4: Dictionary = tools.apply_tool_work(snow, hazards, Vector3(4.0, 0.0, 4.0), Vector3.FORWARD, 0.1, 100.0, 1.0)
	t.assert_true(int(r4["cells_cleared"]) > 50, "M2: Tier 4 Auger clears large swath of snow")

	# Tier 6 Thermal Lance neutralizes black ice & melts snow with reduced backpack fill ratio
	tools.equip_tier(OpenWorldTools.TIER_THERMAL_LANCE)
	var pond_pos := Vector3(-34.0, 0.0, 0.0)
	var r6: Dictionary = tools.apply_tool_work(snow, hazards, pond_pos, Vector3.FORWARD, 0.5, 100.0, 2.0)
	t.assert_eq(int(r6["ice_neutralized"]), 1, "M2: Tier 6 Thermal Lance neutralizes D2 black ice")
	t.assert_false(bool(hazards.sample_traction(pond_pos)["on_black_ice"]), "M2: Black ice neutralized after Thermal Lance")


static func _test_world_minimap(t: TestFramework, host: Node) -> void:
	var prog := DistrictProgression.new()
	var ft := FurnaceFastTravel.new()
	var hazards := DistrictHazards.new()
	var minimap := WorldMinimap.new()
	minimap.custom_minimum_size = Vector2(192.0, 192.0)
	minimap.size = Vector2(192.0, 192.0)
	host.add_child(minimap)
	minimap.configure(prog, ft, hazards)

	# Coordinate round-trip
	var sample_world := Vector3(18.0, 0.0, 22.0)
	var mp: Vector2 = minimap.world_to_minimap(sample_world)
	var back: Vector3 = minimap.minimap_to_world(mp)
	t.assert_approx(back.x, sample_world.x, 0.05, "M2: Minimap X projection round-trip accurate")
	t.assert_approx(back.z, sample_world.z, 0.05, "M2: Minimap Z projection round-trip accurate")

	# Tapping unlocked D0 hub furnace resolves its ID
	var hub_pos: Vector3 = FurnaceFastTravel.get_furnace_by_id(&"furnace_d0_hub")["world_pos"] as Vector3
	var hub_px: Vector2 = minimap.world_to_minimap(hub_pos)
	t.assert_eq(minimap.handle_tap(hub_px), &"furnace_d0_hub", "M2: Minimap tap hits unlocked furnace for fast-travel")
	minimap.queue_free()
