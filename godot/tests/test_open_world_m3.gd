class_name TestOpenWorldM3
extends RefCounted
## Headless unit tests for Milestone M3:
## - WorldNavigation (192x192 AStarGrid2D routing around obstacles & locked districts, black-ice weight)
## - HelperFleetManager (5 archetypes, 12-bot world cap, 3-visible per district cap, 1Hz SIM_MODE_STATISTICAL)
## - HelperWorkerLOD (HIGH/LOW/CULLED distance & visible-cap switching)
## - OpenWorldVehicles (Tiers 7..9 unlock with coins+stars, mount/dismount, wide snow clearing & black-ice salting)
## - FleetAssignmentPanel (UI hire & district reassignment)
## - District D5 (Municipal Depot) prop sectors & 4 furnaces


static func run_all(t: TestFramework, host: Node) -> void:
	_test_world_navigation_astar(t)
	_test_helper_fleet_and_statistical_sim(t)
	_test_helper_worker_lod(t, host)
	_test_open_world_vehicles_tiers_7_to_9(t)
	_test_fleet_assignment_panel(t, host)
	_test_d5_municipal_depot_sectors_and_furnaces(t)


static func _test_world_navigation_astar(t: TestFramework) -> void:
	var nav := WorldNavigation.new()
	var prog := DistrictProgression.new()
	prog.set_district_clear_ratio(&"D0", 0.70)
	prog.unlock_district(&"D1", 300)
	nav.sync_locked_districts(prog)

	# Path inside unlocked D0 -> D1 succeeds
	var path_ok: PackedVector3Array = nav.find_path(Vector3(0.0, 0.0, 0.0), Vector3(12.0, 0.0, 20.0))
	t.assert_true(path_ok.size() >= 10, "M3: AStarGrid2D finds path from D0 into unlocked D1")

	# Path into locked D5 is blocked
	var path_locked: PackedVector3Array = nav.find_path(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 60.0))
	t.assert_eq(path_locked.size(), 0, "M3: AStarGrid2D blocks routing into locked D5")

	# Obstacle avoidance inside D0
	nav.mark_rect_solid(Rect2(-2.0, -1.0, 4.0, 2.0), true)
	t.assert_true(nav.is_world_pos_solid(Vector3(0.0, 0.0, 0.0)), "M3: Obstacle footprint marked solid")
	var detour: PackedVector3Array = nav.find_path(Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, 4.0))
	t.assert_true(detour.size() > 8, "M3: AStarGrid2D routes around solid obstacle")

	# Black ice traversal weighting
	var hazards := DistrictHazards.new()
	prog.unlock_district(&"D2", 1000)
	nav.sync_locked_districts(prog)
	nav.sync_black_ice_weights(hazards)
	var ice_cell: Vector2i = WorldNavigation.world_to_nav_cell(Vector3(-34.0, 0.0, 0.0))
	t.assert_approx(nav.astar.get_point_weight_scale(ice_cell), WorldNavigation.BLACK_ICE_WEIGHT, 0.05, "M3: Unsalted black ice has elevated A* weight")


static func _test_helper_fleet_and_statistical_sim(t: TestFramework) -> void:
	t.assert_eq(HelperFleetManager.get_all_archetypes().size(), 5, "M3: All 5 helper archetypes registered")
	var prog := DistrictProgression.new()
	prog.set_district_clear_ratio(&"D0", 0.70)
	prog.unlock_district(&"D1", 300)

	var fleet := HelperFleetManager.new()
	var coins: int = 100000
	# Hire 4 helpers in D0 (should cap visible at 3) and 1 cargo drone + 1 auger in D1
	for _i in range(4):
		var hr: Dictionary = fleet.hire_helper(HelperFleetManager.TYPE_VACUUM, &"D0", coins, prog)
		t.assert_true(bool(hr["ok"]), "M3: Hired vacuum bot in D0")
		coins = int(hr["remaining_coins"])
	t.assert_eq(fleet.get_helpers_in_district(&"D0").size(), 4, "M3: 4 helpers assigned to D0")
	t.assert_eq(fleet.get_visible_helpers_in_district(&"D0").size(), 3, "M3: Visible helpers in D0 capped at 3")

	var hr_auger: Dictionary = fleet.hire_helper(HelperFleetManager.TYPE_AUGER, &"D1", coins, prog)
	coins = int(hr_auger["remaining_coins"])
	var hr_drone: Dictionary = fleet.hire_helper(HelperFleetManager.TYPE_CARGO_DRONE, &"D1", coins, prog)
	coins = int(hr_drone["remaining_coins"])
	t.assert_true(bool(hr_auger["ok"]) and bool(hr_drone["ok"]), "M3: Hired Auger Bot & Cargo Drone in D1")

	# Tick fleet while player is in D0 -> D1 helpers + 4th D0 helper run in SIM_MODE_STATISTICAL (1 Hz)
	var sim_res: Dictionary = fleet.tick_fleet(2.0, &"D0", prog)
	t.assert_eq(int(sim_res["stat_ticks"]), 2, "M3: 2.0 s elapsed runs exactly 2 statistical ticks at 1 Hz")
	t.assert_true(float(sim_res["snow_cleared"]) > 40.0, "M3: Off-screen statistical bots clear snow")
	t.assert_true(int(sim_res["coins_earned"]) > 80, "M3: Off-screen statistical bots earn coins")
	t.assert_true(prog.get_district_clear_ratio(&"D1") > 0.0, "M3: Statistical bots advance D1 clearance ratio")

	# Verify global 12-helper cap
	while fleet.get_total_count() < WorldDistricts.MAX_ACTIVE_HELPERS_WORLD:
		var r: Dictionary = fleet.hire_helper(HelperFleetManager.TYPE_PLOW, &"D1", coins, prog)
		t.assert_true(bool(r["ok"]), "M3: Hire within global 12-bot cap")
		coins = int(r["remaining_coins"])
	var over_cap: Dictionary = fleet.hire_helper(HelperFleetManager.TYPE_VACUUM, &"D0", coins, prog)
	t.assert_false(bool(over_cap["ok"]), "M3: 13th helper blocked by global 12-bot cap")
	t.assert_eq(String(over_cap["reason"]), "fleet_cap_reached", "M3: Cap reason is fleet_cap_reached")

	# Serialize / deserialize round-trip
	var snap: Dictionary = fleet.serialize()
	var fleet2 := HelperFleetManager.new()
	fleet2.deserialize(snap)
	t.assert_eq(fleet2.get_total_count(), 12, "M3: Fleet serialization preserves all 12 helpers")


static func _test_helper_worker_lod(t: TestFramework, host: Node) -> void:
	var lod := HelperWorkerLOD.new()
	host.add_child(lod)
	var dummy_hi := Node3D.new()
	lod.setup(HelperFleetManager.TYPE_THERMAL_SALT, dummy_hi)
	lod.global_position = Vector3(10.0, 0.0, 0.0)

	t.assert_eq(lod.update_lod(Vector3(0.0, 0.0, 0.0), true), HelperWorkerLOD.LOD_HIGH, "M3: Dist 10 m -> LOD_HIGH")
	t.assert_true(lod.visible and dummy_hi.visible, "M3: High detail node visible at 10 m")
	t.assert_eq(lod.update_lod(Vector3(-20.0, 0.0, 0.0), true), HelperWorkerLOD.LOD_LOW, "M3: Dist 30 m -> LOD_LOW")
	t.assert_true(lod.visible and not dummy_hi.visible, "M3: Low proxy visible at 30 m")
	t.assert_eq(lod.update_lod(Vector3(-40.0, 0.0, 0.0), true), HelperWorkerLOD.LOD_CULLED, "M3: Dist 50 m -> LOD_CULLED")
	t.assert_false(lod.visible, "M3: Culled helper hidden at 50 m")
	t.assert_eq(lod.update_lod(Vector3(10.0, 0.0, 0.0), false), HelperWorkerLOD.LOD_CULLED, "M3: Exceeding visible cap forces LOD_CULLED")
	lod.queue_free()


static func _test_open_world_vehicles_tiers_7_to_9(t: TestFramework) -> void:
	t.assert_true(OpenWorldVehicles.get_all_vehicle_specs().size() >= 3, "M3: Tiers 7..9+ vehicle specs registered")
	var veh := OpenWorldVehicles.new()

	# Tier 7 requires 24,000 coins + 1 star
	var no_stars: Dictionary = veh.unlock_vehicle(&"mini_atv_plow", 30000, 0)
	t.assert_false(bool(no_stars["ok"]), "M3: Tier 7 ATV blocked without Warmth Star")
	t.assert_eq(String(no_stars["reason"]), "insufficient_stars", "M3: Tier 7 block reason is insufficient_stars")

	var ok_t7: Dictionary = veh.unlock_vehicle(&"mini_atv_plow", 30000, 2)
	t.assert_true(bool(ok_t7["ok"]), "M3: Tier 7 ATV unlocks with 30,000 coins + 2 stars")
	t.assert_true(veh.mount_vehicle(&"mini_atv_plow"), "M3: Mount Tier 7 ATV succeeds")
	t.assert_approx(veh.get_active_move_speed(), 8.2, 0.01, "M3: Mounted ATV increases move speed to 8.2 m/s")
	t.assert_approx(veh.get_active_backpack_bonus(), 120.0, 0.01, "M3: Mounted ATV adds +120 backpack bonus")

	# Tier 9 Salt Spreader Truck clears huge swath & neutralizes D2 black ice
	var ok_t9: Dictionary = veh.unlock_vehicle(&"salt_spreader_truck", 90000, 5)
	t.assert_true(bool(ok_t9["ok"]), "M3: Tier 9 Salt Truck unlocks for 85,000 coins + 5 stars")
	veh.mount_vehicle(&"salt_spreader_truck")
	var snow := SparseSnowWorld.new()
	var hazards := DistrictHazards.new()
	var pond_pos := Vector3(-34.0, 0.0, 0.0)
	var vres: Dictionary = veh.apply_vehicle_work(snow, hazards, pond_pos, Vector3.FORWARD, 0.5, 500.0, 1.0)
	t.assert_true(int(vres["cells_cleared"]) > 200, "M3: Tier 9 Salt Truck clears wide swath of snow")
	t.assert_eq(int(vres["ice_neutralized"]), 1, "M3: Tier 9 Salt Truck neutralizes black ice")
	t.assert_eq(veh.dismount_vehicle(), &"salt_spreader_truck", "M3: Dismount returns previous vehicle ID")


static func _test_fleet_assignment_panel(t: TestFramework, host: Node) -> void:
	var prog := DistrictProgression.new()
	prog.set_district_clear_ratio(&"D0", 0.70)
	prog.unlock_district(&"D1", 300)
	var fleet := HelperFleetManager.new()
	var hr: Dictionary = fleet.hire_helper(HelperFleetManager.TYPE_VACUUM, &"D0", 1000, prog)
	var uid: int = int(hr["uid"])

	var panel := FleetAssignmentPanel.new()
	host.add_child(panel)
	panel.configure(fleet, prog)
	panel.open_panel(5000)
	t.assert_true(panel.reassign_helper(uid, &"D1"), "M3: FleetAssignmentPanel reassigns helper from D0 to D1")
	t.assert_eq(fleet.get_helpers_in_district(&"D1").size(), 1, "M3: Helper now resides in D1")
	panel.queue_free()


static func _test_d5_municipal_depot_sectors_and_furnaces(t: TestFramework) -> void:
	# D5 bounds: X[-96..48], Z[44..80] -> intersects sectors (-3,1)..(1,2)
	var d5_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(0, 1))
	t.assert_true((d5_bp["districts"] as Array).has(&"D5"), "M3: Sector (0,1) covers District D5 Municipal Depot")
	t.assert_true(int(d5_bp["instance_count"]) > 0, "M3: Sector (0,1) contains D5 depot props")

	var d5_furnaces: Array[Dictionary] = FurnaceFastTravel.get_furnaces_in_district(&"D5")
	t.assert_eq(d5_furnaces.size(), 4, "M3: District D5 registers all 4 depot furnaces matching WorldDistricts")
