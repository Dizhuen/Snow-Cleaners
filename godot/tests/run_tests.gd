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
	TestM1VerticalSlice.run_all(t, self)
	TestM2GlbAssets.run_all(t, self)
	TestOpenWorldM0M1.run_all(t, self)
	TestOpenWorldM1Sparse.run_all(t, self)
	TestOpenWorldM2.run_all(t, self)
	TestOpenWorldM3.run_all(t, self)
	TestOpenWorldM4.run_all(t, self)
	TestOpenWorldCityV2.run_all(t, self)

	# Verify main scene loads and instantiates cleanly
	var main_packed: PackedScene = load("res://src/scenes/courtyard_level.tscn")
	t.assert_ne(main_packed, null, "courtyard_level.tscn loads as main scene")
	if main_packed != null:
		var inst: Node = main_packed.instantiate()
		add_child(inst)
		t.assert_ne(inst, null, "courtyard_level.tscn instantiates cleanly")
		inst.queue_free()

	for f in t.failures:
		printerr(f)

	print("Unit tests finished: %d passed, %d failed." % [t.passed, t.failed])
	get_tree().quit(0 if t.failed == 0 else 1)
