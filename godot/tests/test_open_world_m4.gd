class_name TestOpenWorldM4
extends RefCounted
## Headless unit tests for Milestone M4 + Live Playable Open-World Integration:
## - WorldAtmosphere (14-min weather cycle, 12-min 4-preset Filmic day-night cycle, scene apply)
## - Full 10-district town coverage (D3, D4, D6, D7, D8 sectors + all 37 furnaces matching WorldDistricts)
## - Vehicles Tiers 10..12 (Tracked Snowcat, Rotary Snowblower, Solar Thermo-Harvester)
## - D7 Permafrost & Frost Crystals harvesting
## - Live courtyard_level.tscn integration (WorldMinimap, OpenWorldPanel, FleetAssignmentPanel, WorldAtmosphere)


static func run_all(t: TestFramework, host: Node) -> void:
	_test_world_atmosphere_cycles(t, host)
	_test_full_town_10_districts_and_37_furnaces(t)
	_test_vehicles_tiers_10_to_12_and_permafrost(t)
	_test_open_world_panel_ui(t, host)
	_test_live_courtyard_open_world_wiring(t, host)


static func _test_world_atmosphere_cycles(t: TestFramework, host: Node) -> void:
	var atmo := WorldAtmosphere.new()
	t.assert_eq(WorldAtmosphere.get_weather_phases().size(), 4, "M4: 4 weather phases registered")
	t.assert_eq(WorldAtmosphere.get_day_night_presets().size(), 4, "M4: 4 Filmic day-night presets registered")

	atmo.weather_time_sec = 520.0 # inside blizzard (480..660)
	var tick_res: Dictionary = atmo.tick(1.0)
	var w: Dictionary = tick_res["weather"] as Dictionary
	t.assert_eq(w["id"], WorldAtmosphere.WEATHER_BLIZZARD, "M4: Weather phase at 520 s is blizzard")
	t.assert_approx(float(w["intensity"]), 1.0, 0.01, "M4: Blizzard intensity equals 1.0")

	var next_w: Dictionary = atmo.cycle_weather_next()
	t.assert_eq(next_w["id"], WorldAtmosphere.WEATHER_SUNNY_THAW, "M4: Cycling weather advances to sunny_thaw")

	# Apply to real DirectionalLight3D + WorldEnvironment + CPUParticles3D
	var light := DirectionalLight3D.new()
	var wenv := WorldEnvironment.new()
	wenv.environment = Environment.new()
	var snow_p := CPUParticles3D.new()
	host.add_child(light)
	host.add_child(wenv)
	host.add_child(snow_p)
	atmo.apply_to_scene(light, wenv, snow_p)
	t.assert_true(light.light_energy > 0.1, "M4: Atmosphere applies non-zero sun energy")
	light.queue_free()
	wenv.queue_free()
	snow_p.queue_free()


static func _test_full_town_10_districts_and_37_furnaces(t: TestFramework) -> void:
	# Every single district in WorldDistricts must match its exact furnace_count in FurnaceFastTravel
	var total_furnaces: int = 0
	for d in WorldDistricts.get_all_districts():
		var did: StringName = d["id"] as StringName
		var expected_cnt: int = int(d["furnace_count"])
		var actual: Array[Dictionary] = FurnaceFastTravel.get_furnaces_in_district(did)
		t.assert_eq(actual.size(), expected_cnt, "M4: District %s has exact furnace_count (%d)" % [String(did), expected_cnt])
		total_furnaces += actual.size()
	t.assert_eq(total_furnaces, 37, "M4: Total open-world furnaces equals 37 across all 10 districts")

	# Verify new M4 districts D3, D4, D6, D7, D8 have non-empty sector blueprints
	var d3_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(0, -1))
	var d4_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(2, 0))
	var d6_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(1, -3))
	var d7_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(-2, -3))
	var d8_bp: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(-3, -1))
	t.assert_true(int(d3_bp["instance_count"]) > 0, "M4: D3 Town Hall sector has props")
	t.assert_true(int(d4_bp["instance_count"]) > 0, "M4: D4 Alpine Chalet sector has props")
	t.assert_true(int(d6_bp["instance_count"]) > 0, "M4: D6 Gondola Plaza sector has props")
	t.assert_true(int(d7_bp["instance_count"]) > 0, "M4: D7 Observatory Ridge sector has props")
	t.assert_true(int(d8_bp["instance_count"]) > 0, "M4: D8 Western Pine Forest sector has props")


static func _test_vehicles_tiers_10_to_12_and_permafrost(t: TestFramework) -> void:
	t.assert_eq(OpenWorldVehicles.get_all_vehicle_specs().size(), 6, "M4: Vehicles Tiers 7..12 (6 vehicles) registered")
	var veh := OpenWorldVehicles.new()
	var ok_t12: Dictionary = veh.unlock_vehicle(&"solar_thermo_harvester", 650000, 20)
	t.assert_true(bool(ok_t12["ok"]), "M4: Tier 12 Solar Thermo-Harvester unlocks for 600k + 18★")
	t.assert_true(veh.mount_vehicle(&"solar_thermo_harvester"), "M4: Mount Tier 12 succeeds")

	var snow := SparseSnowWorld.new()
	var hazards := DistrictHazards.new()
	var d7_ridge_pos := Vector3(-42.0, 0.0, -84.0) # D7 permafrost zone
	var res: Dictionary = veh.apply_vehicle_work(snow, hazards, d7_ridge_pos, Vector3.FORWARD, 0.5, 1000.0, 1.0)
	t.assert_true(int(res["frost_crystals_earned"]) > 0, "M4: Tier 12 harvests Frost Crystals from D7 permafrost")
	t.assert_true(int(res["cells_cleared"]) > 300, "M4: Tier 12 clears massive snow swath")


static func _test_open_world_panel_ui(t: TestFramework, host: Node) -> void:
	var prog := DistrictProgression.new()
	var ft := FurnaceFastTravel.new()
	var atmo := WorldAtmosphere.new()
	var veh := OpenWorldVehicles.new()
	var panel := OpenWorldPanel.new()
	host.add_child(panel)
	panel.configure(prog, ft, atmo, veh)
	panel.open_panel(500, 2, 1)
	t.assert_true(panel.visible, "M4: OpenWorldPanel opens cleanly")
	panel.close_panel()
	t.assert_false(panel.visible, "M4: OpenWorldPanel closes cleanly")
	panel.queue_free()


static func _test_live_courtyard_open_world_wiring(t: TestFramework, host: Node) -> void:
	var packed: PackedScene = load("res://src/scenes/courtyard_level.tscn") as PackedScene
	t.assert_ne(packed, null, "M4: courtyard_level.tscn loads cleanly")
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	host.add_child(inst)
	var lc: LevelController = inst as LevelController
	t.assert_ne(lc, null, "M4: LevelController attached to courtyard_level")
	t.assert_ne(lc.world_atmosphere, null, "M4: Live WorldAtmosphere wired in courtyard_level")
	t.assert_ne(lc.district_progression, null, "M4: Live DistrictProgression wired in courtyard_level")
	t.assert_ne(lc.world_minimap, null, "M4: Live WorldMinimap visible in GameHUD")
	t.assert_ne(lc.open_world_panel, null, "M4: Live OpenWorldPanel wired in GameHUD")
	t.assert_ne(lc.fleet_panel, null, "M4: Live FleetAssignmentPanel wired in GameHUD")
	inst.queue_free()
