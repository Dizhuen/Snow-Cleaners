extends Node
## Headless unit test runner scene script.
## Run: godot --headless --path godot res://tests/test_runner.tscn


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var ver: Dictionary = Engine.get_version_info()
	print("Running Snow Cleaners unit tests on Godot %d.%d-%s..." % [
		int(ver.get("major", 0)),
		int(ver.get("minor", 0)),
		String(ver.get("status", "unknown")),
	])

	var t := TestFramework.new()
	TestCoreSystems.run_all(t, self)
	TestSnowGrid.run_all(t, self)
	TestToolsAndEconomy.run_all(t, self)
	TestHelperAndStations.run_all(t, self)

	var main_packed: PackedScene = load("res://src/scenes/main.tscn")
	t.assert_ne(main_packed, null, "main.tscn loads as base scene")
	if main_packed != null:
		var inst: Node = main_packed.instantiate()
		add_child(inst)
		t.assert_ne(inst, null, "main.tscn instantiates cleanly")
		t.assert_true(inst.has_method("toggle_day_dusk"), "main.gd compiled and attached cleanly")
		var sgrid: SnowGridData = inst.get("_snow_grid") as SnowGridData
		var srend: SnowBlanketRenderer = inst.get("_snow_renderer") as SnowBlanketRenderer
		var sbank: GameSoundBank = inst.get("_sound_bank") as GameSoundBank
		t.assert_ne(sgrid, null, "main.gd initializes SnowGridData")
		t.assert_ne(srend, null, "main.gd initializes SnowBlanketRenderer")
		t.assert_ne(sbank, null, "main.gd initializes GameSoundBank")
		if sbank != null:
			t.assert_eq((sbank.get("_snow_steps") as Array).size(), 5, "GameSoundBank loads all 5 zero-decode snow step WAVs")
			t.assert_eq((sbank.get("_snow_scoops") as Array).size(), 3, "GameSoundBank loads all 3 zero-decode snow scoop WAVs")
			t.assert_ne(sbank.get("_wind_loop"), null, "GameSoundBank loads winter wind loop OGG")
			t.assert_ne(sbank.get("_hearth_loop"), null, "GameSoundBank loads warm stove hearth loop OGG")
			t.assert_ne(sbank.get("_blower_loop"), null, "GameSoundBank loads snowblower loop OGG")
		t.assert_ne(inst.get("_joystick"), null, "main.gd binds TouchJoystick")
		t.assert_ne(inst.get("_minimap"), null, "main.gd mounts WorldMinimap in HUD")
		t.assert_ne(inst.get("_settings_modal"), null, "main.gd mounts SettingsModal with Reset Progress")

		# Verify 7-branch open-world upgrades & live coin sync in UpgradePanel
		var levels_d: Dictionary = inst.get("_levels")
		t.assert_eq(levels_d.size(), 7, "Open-world progression has all 7 upgrade branches")
		t.assert_eq(int(levels_d[UpgradeConfig.BRANCH_SHOVEL]), 1, "Starter Shovel begins at Level 1 (not 0)")
		t.assert_eq(int(levels_d[UpgradeConfig.BRANCH_BACKPACK]), 1, "Starter Backpack begins at Level 1 (not 0)")
		var upanel: UpgradePanel = inst.get("_upgrade_panel") as UpgradePanel
		t.assert_ne(upanel, null, "UpgradePanel is mounted")
		if upanel != null:
			inst.set("coins", 234)
			inst.call("_on_upgrades_btn_pressed")
			t.assert_eq(int(upanel.get("_coins")), 234, "Opening UpgradePanel immediately syncs live coins")
			upanel.close_panel()
		var smodal: SettingsModal = inst.get("_settings_modal") as SettingsModal
		t.assert_ne(smodal, null, "main.tscn mounts SettingsModal")
		if smodal != null:
			smodal.open_modal(true, true, true, "День")
			t.assert_true(smodal.visible, "SettingsModal.open_modal() makes settings visible")
			smodal.close_modal()
			t.assert_true(not smodal.visible, "SettingsModal.close_modal() hides settings")
		var roverlay: ReportOverlay = inst.get("_report_overlay") as ReportOverlay
		t.assert_ne(roverlay, null, "main.tscn mounts ReportOverlay")
		t.assert_ne(inst.get("_report_btn"), null, "GameHUD mounts ReportButton")
		if roverlay != null:
			roverlay.open_overlay()
			t.assert_true(roverlay.visible, "ReportOverlay.open_overlay() makes report UI visible")
			var cat: Dictionary = roverlay.scan_active_scene(inst)
			t.assert_true((cat.get("objects", []) as Array).size() >= 4, "ReportOverlay scans active 3D scene objects")
			t.assert_true((cat.get("shaders", []) as Array).size() >= 4, "ReportOverlay scans active .gdshader materials")
			t.assert_true((cat.get("effects", []) as Array).size() >= 4, "ReportOverlay scans active VFX & world systems")
			t.assert_true((cat.get("ui", []) as Array).size() >= 5, "ReportOverlay scans active HUD elements")
			var sample_sh: Dictionary = (cat.get("shaders", []) as Array)[0] as Dictionary
			roverlay.add_requirement(sample_sh, "Визуал/Шейдер", "Высокий", "Уменьшить размер пикселей вдали")
			t.assert_eq(roverlay.get_requirements().size(), 1, "ReportOverlay stores added requirements")
			var md_out: String = roverlay.build_markdown_report()
			t.assert_true(md_out.contains("Уменьшить размер пикселей вдали"), "Markdown report contains requirement text")
			var exp_res: Dictionary = roverlay.export_report_to_file(ProjectSettings.globalize_path("user://test_reports"))
			t.assert_true(bool(exp_res.get("ok", false)), "ReportOverlay exports .md report file cleanly")
			var exp_path: String = String(exp_res.get("path", ""))
			t.assert_true(FileAccess.file_exists(exp_path), "Exported report .md file exists on disk")
			if FileAccess.file_exists(exp_path):
				DirAccess.remove_absolute(exp_path)
			roverlay.close_overlay()
			t.assert_true(not roverlay.visible, "ReportOverlay.close_overlay() hides report UI")

		if sgrid != null:
			t.assert_approx(sgrid.get_world_size().x, 224.0, 0.1, "Full open world snow grid spans 224m X")
			t.assert_approx(sgrid.get_world_size().y, 224.0, 0.1, "Full open world snow grid spans 224m Z")
			t.assert_true(sgrid.get_district_remaining(0) > 100, "District 0 has tracked snow cells")
			var rem0_before: int = sgrid.get_district_remaining(0)
			sgrid.clear_radius(Vector3(5.0, 0.0, 5.0), 1.6, 5.0, true)
			t.assert_true(sgrid.get_district_remaining(0) < rem0_before, "Clearing snow decrements district 0 counter in O(1)")
		if srend != null:
			t.assert_eq(srend.get_chunk_count(), 196, "224x224m world splits into 14x14 = 196 chunks")
			t.assert_true(srend.get_materialized_chunk_count() <= 45, "Lazy streaming builds only tight local chunks at startup")
		var stations_arr: Array = inst.get("_stations")
		t.assert_eq(stations_arr.size(), 10, "All 10 districts have an UnloadStation stove")
		t.assert_approx(WorldTerrain.get_height(45.0, -70.0), 0.0, 0.0001, "Flat map returns 0.0 elevation everywhere")
		var ld: WinterLookdev = inst.get("lookdev") as WinterLookdev
		t.assert_ne(ld, null, "WinterLookdev day/night controller is mounted")
		if ld != null:
			var t0: float = ld.time_of_day
			ld._process(10.0)
			t.assert_true(ld.time_of_day > t0, "Day/night cycle advances time_of_day smoothly")

		var p_node: PlayerController = inst.get("player") as PlayerController
		t.assert_ne(p_node, null, "main.tscn has PlayerController")
		if p_node != null:
			t.assert_ne(p_node.orbit_camera, null, "Player initializes FreeOrbitCamera")
			var start_x: float = p_node.global_position.x
			p_node.set_joystick_direction(Vector2(1.0, 0.0))
			p_node._physics_process(0.1)
			t.assert_true(p_node.global_position.x > start_x, "Player moves when TouchJoystick emits direction")
			var start_dist: float = p_node.orbit_camera.get_distance()
			p_node.orbit_camera.add_orbit(0.8, -10.0)
			p_node.orbit_camera.add_zoom(-6.0)
			p_node._physics_process(0.25)
			t.assert_true(absf(p_node.orbit_camera.get_yaw()) > 0.1, "FreeOrbitCamera orbits yaw smoothly")
			t.assert_true(p_node.orbit_camera.get_distance() < start_dist - 0.5, "FreeOrbitCamera zooms smoothly")
			p_node.orbit_camera.add_orbit(0.0, -45.0)
			p_node._physics_process(0.5)
			t.assert_true(p_node.orbit_camera.get_pitch_deg() < 0.0, "FreeOrbitCamera can tilt below horizon to look up at sky")
			t.assert_true(p_node.camera_rig.global_position.y >= 0.34, "FreeOrbitCamera never clips below ground when looking up")
			p_node.set_joystick_direction(Vector2.ZERO)
			var yaw_before: float = float(p_node.orbit_camera.get("_target_yaw"))
			var joy_rect := Rect2(0.0, 100.0, 500.0, 620.0)
			var t_down := InputEventScreenTouch.new()
			t_down.index = 0
			t_down.pressed = true
			t_down.position = Vector2(180.0, 420.0)
			p_node.orbit_camera.handle_input(t_down, Callable(), 0, joy_rect)
			var t_drag := InputEventScreenDrag.new()
			t_drag.index = 0
			t_drag.position = Vector2(280.0, 420.0)
			t_drag.relative = Vector2(100.0, 0.0)
			p_node.orbit_camera.handle_input(t_drag, Callable(), 0, joy_rect)
			p_node._physics_process(0.1)
			t.assert_approx(float(p_node.orbit_camera.get("_target_yaw")), yaw_before, 0.0001, "Joystick touch drag never triggers camera orbit")
		if SaveManager != null and sgrid != null:
			SaveManager.set_base_dir("user://saves_main_test_tmp")
			inst.set("coins", 777)
			if stations_arr.size() > 1:
				(stations_arr[1] as UnloadStation).force_unlock(777)
			var save_err: Error = inst.call("save_progress", "test_slot")
			t.assert_eq(save_err, OK, "main.gd save_progress writes SCV2 world save cleanly")
			inst.set("coins", 0)
			sgrid.populate_test_field(0.18)
			var loaded_ok: bool = inst.call("load_progress", "test_slot")
			t.assert_true(loaded_ok, "main.gd load_progress restores SCV2 world save cleanly")
			t.assert_eq(int(inst.get("coins")), 777, "load_progress restores saved coins")
			t.assert_true(sgrid.get_remaining_snow_cells() < sgrid.get_total_snow_cells(), "load_progress restores cleared snow chunk deltas")

			inst.call("reset_progress", "test_slot")
			t.assert_eq(int(inst.get("coins")), 0, "reset_progress zeroes coins")
			t.assert_false(SaveManager.has_world_save_v2("test_slot"), "reset_progress deletes SCV2 save file")
			if stations_arr.size() > 1:
				t.assert_false((stations_arr[1] as UnloadStation).is_unlocked, "reset_progress re-locks purchased stations")
			SaveManager.set_base_dir("user://saves")
		inst.queue_free()

	for f in t.failures:
		printerr(f)

	print("Unit tests finished: %d passed, %d failed." % [t.passed, t.failed])
	get_tree().quit(0 if t.failed == 0 else 1)
