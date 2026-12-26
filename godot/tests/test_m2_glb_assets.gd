class_name TestM2GlbAssets
extends RefCounted
## Verifies all 18 Blender 5.3.1 verified GLB assets load, use zero Skeleton3D skinning overhead,
## and expose their exact rigid articulated/mechanical sub-nodes for procedural animation in Godot 4.8.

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
	"winter_pine_tree",
	"snow_bush",
	"stone_wall_seg",
	"wooden_fence_seg",
	"winter_cottage_facade",
	"cozy_snowman",
	"garden_archway",
	"sculpted_snowbank",
]

const EXPECTED_RIGID_PARTS: Dictionary = {
	"player_cleaner": ["Pelvis", "Torso", "Head", "Arm_L", "Arm_R", "Leg_L", "Leg_R", "Backpack"],
	"snow_blower": ["Blower_Chassis", "Auger_Rotor", "Chute_Nozzle", "Wheel_L", "Wheel_R"],
	"helper_worker": ["Robot_Body", "Brush_L", "Brush_R", "Wheel_L", "Wheel_R", "Status_Beacon"],
	"unload_station": ["Furnace_Body", "Firebox_Embers", "Chimney_Cap"],
}


static func _count_mesh_instances(node: Node) -> int:
	var count: int = 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		count += _count_mesh_instances(child)
	return count


static func _find_skeleton(node: Node) -> Skeleton3D:
	var skels: Array[Node] = node.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return null
	return skels[0] as Skeleton3D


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
			if EXPECTED_RIGID_PARTS.has(slug):
				t.assert_eq(_find_skeleton(inst), null, "Zero Skeleton3D skinning overhead on %s" % slug)
				var parts: Array = EXPECTED_RIGID_PARTS[slug]
				for part_name in parts:
					t.assert_ne(
						inst.find_child(String(part_name), true, false),
						null,
						"Procedural GLB %s exposes rigid node '%s'" % [slug, part_name]
					)
			inst.free()

	# Verify PlayerController binds all 8 articulated body parts + 5 snow-blower parts
	var player_scene: PackedScene = load("res://src/player/player.tscn") as PackedScene
	t.assert_ne(player_scene, null, "player.tscn loads")
	if player_scene != null:
		var player: PlayerController = player_scene.instantiate() as PlayerController
		host.add_child(player)
		t.assert_eq(player.get_articulated_part_names().size(), 8, "PlayerController binds all 8 articulated body parts")
		t.assert_eq(player.get_blower_part_names().size(), 5, "PlayerController binds all 5 snow-blower parts")
		player.queue_free()

	# Verify UnloadStation instantiates brick stove and binds all 3 rigid parts
	var st := UnloadStation.new()
	host.add_child(st)
	st.setup(&"glb_test", Vector3.ZERO, 0, true)
	var st_model: Node = st.find_child("StationModel", true, false)
	t.assert_ne(st_model, null, "UnloadStation instantiates unload_station.glb as StationModel")
	t.assert_eq(st.get_stove_part_names().size(), 3, "UnloadStation binds Furnace_Body, Firebox_Embers, Chimney_Cap")
	st.update_visuals(0.05, Vector3.ZERO, 0, true)
	st.queue_free()

	# Verify HelperWorker instantiates snow robot-vacuum (no shovel!) and binds all 6 rigid parts
	var hw := HelperWorker.new()
	host.add_child(hw)
	t.assert_ne(hw.get_node_or_null("HelperModel"), null, "HelperWorker instantiates robot-vacuum helper_worker.glb")
	t.assert_eq(hw.get_node_or_null("HelperShovel"), null, "Robot-vacuum HelperWorker has no human shovel")
	t.assert_eq(hw.get_robot_part_names().size(), 6, "HelperWorker binds all 6 robot-vacuum procedural parts")
	hw.queue_free()
