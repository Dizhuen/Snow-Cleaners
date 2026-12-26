class_name TestOpenWorldCityV2
extends RefCounted
## Verification tests for the from-scratch Seamless City, Atmosphere Overhaul,
## Physical District Gates, and Physical 3D Helper Fleet.


static func run_all(t: TestFramework, _host: Node = null) -> void:
	t.begin_suite("Open World Seamless City V2 (Map, Weather, Physical Helpers)")

	# 1. WorldSurfaceMaps 512x512 urban network SDF & biome splat
	var splat: Image = WorldSurfaceMaps.generate_biome_splat_image(64)
	var sdf: Image = WorldSurfaceMaps.generate_road_curb_sdf_image(64)
	t.assert_eq(splat.get_width(), 64, "WorldSurfaceMaps splat generates cleanly")
	t.assert_eq(sdf.get_width(), 64, "WorldSurfaceMaps road SDF generates cleanly")
	t.assert_true(WorldSurfaceMaps._signed_dist_to_roads(0.0, 0.0) <= 0.0, "Central Main Avenue passes through D0 center")
	t.assert_true(WorldSurfaceMaps._signed_dist_to_roads(28.0, 0.0) <= 0.0, "D0b Lantern Alley is drivable road")
	t.assert_true(WorldSurfaceMaps._signed_dist_to_roads(18.0, -23.0) <= 0.0, "D3 Market Square roundabout ring is drivable")
	t.assert_true(WorldSurfaceMaps._is_on_bridge(-36.0, 0.0), "Center Canal Arch Bridge spans D2 Frozen Canal")

	# 2. Physical DistrictGateManager (10 border gates, open on unlock)
	var prog := DistrictProgression.new()
	var gates := DistrictGateManager.new()
	gates.setup(prog)
	t.assert_eq(gates.get_gate_count(), 10, "DistrictGateManager creates all 10 physical city border gates")
	t.assert_false(gates.is_gate_open(&"gate_d0_d0b"), "D0->D0b border gate starts physically locked")
	var near_locked: Dictionary = gates.get_nearest_locked_gate(Vector3(9.0, 0.0, 0.0), 5.0)
	t.assert_eq(near_locked.get("to", &""), &"D0b", "Walking up to D0 east exit detects locked D0b gate")
	prog.unlock_district(&"D0b", 10000, 10)
	gates.on_district_unlocked(&"D0b")
	t.assert_true(gates.is_gate_open(&"gate_d0_d0b"), "Unlocking D0b physically opens D0->D0b roadblock gate")
	gates.free()

	# 3. OpenWorldSectorBuilder zoned city blocks, new buildings & building footprints
	var footprints: Array[Rect2] = OpenWorldSectorBuilder.get_building_footprints()
	t.assert_true(footprints.size() >= 18, "City master plan includes >= 18 full-3D building footprints")
	var bp_d3: Dictionary = OpenWorldSectorBuilder.get_sector_blueprint(Vector2i(0, -2))
	var props_d3: Dictionary = bp_d3["props"] as Dictionary
	t.assert_true(props_d3.has(&"clocktower"), "D3 Market Square spawns Clocktower Town Hall landmark")

	# 4. WorldAtmosphere overhaul (night_factor, wind_vector, melt_multiplier) & AtmosphereRig3D light cap
	var atmo := WorldAtmosphere.new()
	atmo.set_tod_preset(WorldAtmosphere.TOD_NOON_CRISP)
	t.assert_true(atmo.get_night_factor() <= 0.05, "Noon night_factor is near 0")
	atmo.set_tod_preset(WorldAtmosphere.TOD_STARRY_NIGHT)
	t.assert_true(atmo.get_night_factor() >= 0.90, "Starry night night_factor >= 0.90 for warm windows & streetlamps")
	atmo.set_weather_phase(WorldAtmosphere.WEATHER_BLIZZARD)
	t.assert_true(atmo.get_wind_vector().length() >= 0.50, "Blizzard generates strong horizontal wind vector")
	atmo.set_weather_phase(WorldAtmosphere.WEATHER_SUNNY_THAW)
	t.assert_true(absf(atmo.get_melt_multiplier() - 1.25) < 0.01, "Sunny Thaw grants 1.25x melt multiplier")

	var rig := AtmosphereRig3D.new()
	rig._build_light_pool()
	for i in range(24):
		rig.register_light_anchor(Vector2i(0, 0), Vector3(float(i) * 1.5, 3.0, 0.0), &"lamp")
	rig._update_light_pool(Vector3.ZERO, 1.0)
	t.assert_eq(rig.get_active_light_count(), AtmosphereRig3D.MAX_ACTIVE_LIGHTS, "AtmosphereRig3D strictly caps OmniLight3D pool at 6")
	rig.free()

	# 5. Physical Blizzard snow regrowth respecting heated 4.5 m furnace radii
	var grid := SnowGridData.new()
	var cfg := SnowConfig.new()
	cfg.cell_size = 0.25
	grid.setup(40, 40, cfg)
	grid.populate_test_field(0.0)
	grid.clear_radius(Vector3.ZERO, 4.0, 2.0, true)
	var heated: Array[Vector3] = [Vector3.ZERO]
	var added_near_furnace: int = grid.add_snow_drift(Vector3.ZERO, 1.5, 0.20, heated, 4.5, 0.35)
	t.assert_eq(added_near_furnace, 0, "Blizzard adds 0 snow drift inside 4.5 m heated furnace radius")
	grid.clear_radius(Vector3(3.5, 0.0, 3.5), 1.5, 2.0, true)
	var added_cold: int = grid.add_snow_drift(Vector3(3.5, 0.0, 3.5), 1.2, 0.20, heated, 4.5, 0.35)
	t.assert_true(added_cold > 0, "Blizzard physically re-accumulates thin snow drift outside heated radius")

	# 6. Physical 3D Helper Fleet Director & smoothed A* navigation
	var nav := WorldNavigation.new()
	nav.rebuild_from_progression(prog, DistrictHazards.new())
	var smooth_path: PackedVector3Array = nav.find_path_smoothed(Vector3(0.0, 0.0, 0.0), Vector3(18.0, 0.0, 0.0))
	t.assert_true(smooth_path.size() >= 2, "WorldNavigation.find_path_smoothed routes seamlessly from D0 into D0b")

	var fleet := HelperFleetManager.new()
	fleet.hire_helper(&"plow_bot", &"D0", 100000)
	fleet.hire_helper(&"cargo_drone", &"D0b", 100000)
	var director := HelperFleetDirector.new()
	director.configure(fleet, grid, SparseSnowWorld.new(), nav, DistrictHazards.new(), FurnaceFastTravel.new(), prog)
	director.sync_now(Vector3.ZERO)
	t.assert_eq(director.get_active_actor_count(), 2, "HelperFleetDirector spawns physical 3D actors for helpers within 55m")
	director.sync_now(Vector3(-85.0, 0.0, -90.0))
	t.assert_eq(director.get_active_actor_count(), 0, "HelperFleetDirector despawns actors beyond 60m hysteresis back to statistical sim")
	director.free()
