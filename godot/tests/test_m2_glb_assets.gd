class_name TestM2GlbAssets
extends RefCounted
## Verifies all 10 Blender 5.3.1 verified GLB assets load, instantiate, and integrate cleanly in Godot 4.8.

const EXPECTED_MODELS: PackedStringArray = [
	"snow_shovel",
	"snow_blower",
	"unload_station",
	"player_cleaner",
	"helper_worker",
	"park_bench",
	"street_lamp",
	"parked_car_lowpoly",
	"winter_planter",
	"courtyard_porch",
]


static func _count_mesh_instances(node: Node) -> int:
	var count: int = 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		count += _count_mesh_instances(child)
	return count


static func run_all(t: TestFramework, host: Node) -> void:
	for slug in EXPECTED_MODELS:
		var path: String = "res://assets/models/%s/%s.glb" % [slug, slug]
		t.assert_true(ResourceLoader.exists(path), "GLB exists: %s" % slug)
		var scene: PackedScene = load(path) as PackedScene
		t.assert_ne(scene, null, "GLB loads as PackedScene: %s" % slug)
		if scene != null:
			var inst: Node = scene.instantiate()
			t.assert_true(inst is Node3D, "GLB root is Node3D: %s" % slug)
			var mesh_count: int = _count_mesh_instances(inst)
			t.assert_true(mesh_count > 0, "GLB contains MeshInstance3D nodes (%d): %s" % [mesh_count, slug])
			inst.free()

	# Verify UnloadStation instantiates StationModel from GLB
	var st := UnloadStation.new()
	host.add_child(st)
	st.setup(&"glb_test", Vector3.ZERO, 0, true)
	var st_model: Node = st.find_child("StationModel", true, false)
	t.assert_ne(st_model, null, "UnloadStation instantiates unload_station.glb as StationModel")
	st.queue_free()

	# Verify HelperWorker instantiates HelperModel and HelperShovel from GLB
	var hw := HelperWorker.new()
	host.add_child(hw)
	t.assert_ne(hw.get_node_or_null("HelperModel"), null, "HelperWorker instantiates helper_worker.glb")
	t.assert_ne(hw.get_node_or_null("HelperShovel"), null, "HelperWorker instantiates snow_shovel.glb")
	hw.queue_free()
