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

	# Verify main scene loads, initializes gameplay systems, and moves player via TouchJoystick
	var main_packed: PackedScene = load("res://src/scenes/main.tscn")
	t.assert_ne(main_packed, null, "main.tscn loads as base scene")
	if main_packed != null:
		var inst: Node = main_packed.instantiate()
		add_child(inst)
		t.assert_ne(inst, null, "main.tscn instantiates cleanly")
		t.assert_true(inst.has_method("toggle_day_dusk"), "main.gd compiled and attached cleanly")
		t.assert_ne(inst.get("_snow_grid"), null, "main.gd initializes SnowGridData")
		t.assert_ne(inst.get("_snow_renderer"), null, "main.gd initializes SnowBlanketRenderer")
		t.assert_ne(inst.get("_joystick"), null, "main.gd binds TouchJoystick")
		var p_node: PlayerController = inst.get("player") as PlayerController
		t.assert_ne(p_node, null, "main.tscn has PlayerController")
		if p_node != null:
			var start_x: float = p_node.global_position.x
			p_node.set_joystick_direction(Vector2(1.0, 0.0))
			p_node._physics_process(0.1)
			t.assert_true(p_node.global_position.x > start_x, "Player moves when TouchJoystick emits direction")
			p_node.set_joystick_direction(Vector2.ZERO)
		inst.queue_free()

	for f in t.failures:
		printerr(f)

	print("Unit tests finished: %d passed, %d failed." % [t.passed, t.failed])
	get_tree().quit(0 if t.failed == 0 else 1)
