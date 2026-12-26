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

	# Verify full 224x224 m main scene: lazy chunk streaming, 10 district stations, camera rotation, & x-ray occluders
	var main_packed: PackedScene = load("res://src/scenes/main.tscn")
	t.assert_ne(main_packed, null, "main.tscn loads as base scene")
	if main_packed != null:
		var inst: Node = main_packed.instantiate()
		add_child(inst)
		t.assert_ne(inst, null, "main.tscn instantiates cleanly")
		t.assert_true(inst.has_method("toggle_day_dusk"), "main.gd compiled and attached cleanly")
		var sgrid: SnowGridData = inst.get("_snow_grid") as SnowGridData
		var srend: SnowBlanketRenderer = inst.get("_snow_renderer") as SnowBlanketRenderer
		t.assert_ne(sgrid, null, "main.gd initializes SnowGridData")
		t.assert_ne(srend, null, "main.gd initializes SnowBlanketRenderer")
		t.assert_ne(inst.get("_joystick"), null, "main.gd binds TouchJoystick")
		if sgrid != null:
			t.assert_approx(sgrid.get_world_size().x, 224.0, 0.1, "Full open world snow grid spans 224m X")
			t.assert_approx(sgrid.get_world_size().y, 224.0, 0.1, "Full open world snow grid spans 224m Z")
		if srend != null:
			t.assert_eq(srend.get_chunk_count(), 196, "224x224m world splits into 14x14 = 196 chunks")
			t.assert_true(srend.get_materialized_chunk_count() < 60, "Lazy streaming builds only nearby chunks at startup")
		var stations_arr: Array = inst.get("_stations")
		t.assert_eq(stations_arr.size(), 10, "All 10 districts have an UnloadStation stove")
		var occluders_arr: Array = inst.get("_occluder_materials")
		t.assert_true(occluders_arr.size() > 0, "WinterWorld occluder materials upgraded to see-through cutout shader")

		var p_node: PlayerController = inst.get("player") as PlayerController
		t.assert_ne(p_node, null, "main.tscn has PlayerController")
		if p_node != null:
			var start_x: float = p_node.global_position.x
			p_node.set_joystick_direction(Vector2(1.0, 0.0))
			p_node._physics_process(0.1)
			t.assert_true(p_node.global_position.x > start_x, "Player moves when TouchJoystick emits direction")
			p_node.snap_camera_yaw(PI * 0.5)
			p_node._physics_process(0.25)
			t.assert_true(absf(p_node.get_camera_yaw()) > 0.1, "Camera yaw rotates smoothly")
			p_node.set_joystick_direction(Vector2.ZERO)
		inst.queue_free()

	for f in t.failures:
		printerr(f)

	print("Unit tests finished: %d passed, %d failed." % [t.passed, t.failed])
	get_tree().quit(0 if t.failed == 0 else 1)
