class_name TestM2GlbAssets
extends RefCounted
## Verifies all 10 Blender 5.3.1 verified GLB assets load, instantiate, and integrate cleanly with AnimationPlayer clips in Godot 4.8.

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

const EXPECTED_RIGGED_CLIPS: Dictionary = {
	"player_cleaner": ["Idle", "Walk", "PushShovel", "PushBlower"],
	"helper_worker": ["Idle", "Walk", "Work"],
	"snow_blower": ["Idle", "Run"],
	"unload_station": ["Idle", "Active"],
}


static func _count_mesh_instances(node: Node) -> int:
	var count: int = 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		count += _count_mesh_instances(child)
	return count


static func _find_animation_player(node: Node) -> AnimationPlayer:
	var players: Array[Node] = node.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return null
	return players[0] as AnimationPlayer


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
			if EXPECTED_RIGGED_CLIPS.has(slug):
				var skel: Skeleton3D = _find_skeleton(inst)
				t.assert_ne(skel, null, "Rigged GLB contains Skeleton3D: %s" % slug)
				var ap: AnimationPlayer = _find_animation_player(inst)
				t.assert_ne(ap, null, "Rigged GLB contains AnimationPlayer: %s" % slug)
				if ap != null:
					var clips: Array = EXPECTED_RIGGED_CLIPS[slug]
					for clip_name in clips:
						t.assert_true(
							ap.has_animation(StringName(clip_name)),
							"Rigged GLB %s has animation clip '%s'" % [slug, clip_name]
						)
			inst.free()

	# Verify PlayerController wires CleanerModel and BlowerBody AnimationPlayers with LOOP_LINEAR
	var player_scene: PackedScene = load("res://src/player/player.tscn") as PackedScene
	t.assert_ne(player_scene, null, "player.tscn loads")
	if player_scene != null:
		var player: PlayerController = player_scene.instantiate() as PlayerController
		host.add_child(player)
		var c_ap: AnimationPlayer = player.get_cleaner_animation_player()
		var b_ap: AnimationPlayer = player.get_blower_animation_player()
		t.assert_ne(c_ap, null, "PlayerController wires CleanerModel AnimationPlayer")
		t.assert_ne(b_ap, null, "PlayerController wires BlowerBody AnimationPlayer")
		if c_ap != null and c_ap.has_animation(&"Idle"):
			t.assert_eq(
				c_ap.get_animation(&"Idle").loop_mode,
				Animation.LOOP_LINEAR,
				"PlayerController sets LOOP_LINEAR on CleanerModel Idle clip"
			)
		if b_ap != null and b_ap.has_animation(&"Run"):
			t.assert_eq(
				b_ap.get_animation(&"Run").loop_mode,
				Animation.LOOP_LINEAR,
				"PlayerController sets LOOP_LINEAR on BlowerBody Run clip"
			)
		player.queue_free()

	# Verify UnloadStation instantiates StationModel and wires AnimationPlayer
	var st := UnloadStation.new()
	host.add_child(st)
	st.setup(&"glb_test", Vector3.ZERO, 0, true)
	var st_model: Node = st.find_child("StationModel", true, false)
	t.assert_ne(st_model, null, "UnloadStation instantiates unload_station.glb as StationModel")
	var st_ap: AnimationPlayer = st.get_animation_player()
	t.assert_ne(st_ap, null, "UnloadStation wires StationModel AnimationPlayer")
	if st_ap != null and st_ap.has_animation(&"Active"):
		t.assert_eq(
			st_ap.get_animation(&"Active").loop_mode,
			Animation.LOOP_LINEAR,
			"UnloadStation sets LOOP_LINEAR on Active clip"
		)
	st.queue_free()

	# Verify HelperWorker instantiates HelperModel, HelperShovel, and wires AnimationPlayer
	var hw := HelperWorker.new()
	host.add_child(hw)
	t.assert_ne(hw.get_node_or_null("HelperModel"), null, "HelperWorker instantiates helper_worker.glb")
	t.assert_ne(hw.get_node_or_null("HelperShovel"), null, "HelperWorker instantiates snow_shovel.glb")
	var hw_ap: AnimationPlayer = hw.get_animation_player()
	t.assert_ne(hw_ap, null, "HelperWorker wires HelperModel AnimationPlayer")
	if hw_ap != null and hw_ap.has_animation(&"Work"):
		t.assert_eq(
			hw_ap.get_animation(&"Work").loop_mode,
			Animation.LOOP_LINEAR,
			"HelperWorker sets LOOP_LINEAR on Work clip"
		)
	hw.queue_free()
