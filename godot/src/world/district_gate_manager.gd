class_name DistrictGateManager
extends Node3D
## Spawns physical winter roadblock gates with StaticBody3D colliders and world-space
## cost labels at every district border crossing. When a district is unlocked, all gates
## bordering that district smoothly lower their snowdrifts, lift/hide the barricade, and
## disable collision so the player physically walks or drives straight into the new district.

signal gate_unlock_requested(district_id: StringName)

const GATE_MODEL_PATH: String = "res://assets/models/district_roadblock_gate/district_roadblock_gate.glb"
const FALLBACK_FENCE_PATH: String = "res://assets/models/wooden_fence_seg/wooden_fence_seg.glb"
const FALLBACK_SNOWBANK_PATH: String = "res://assets/models/sculpted_snowbank/sculpted_snowbank.glb"

## 10 primary roadblock border crossings linking all 10 districts seamlessly
const GATE_SPECS: Array[Dictionary] = [
	{"id": &"gate_d0_d0b", "from": &"D0", "to": &"D0b", "pos": Vector3(10.0, 0.0, 0.0), "rot_y": 90.0, "width": 7.0},
	{"id": &"gate_d0_d1", "from": &"D0", "to": &"D1", "pos": Vector3(0.0, 0.0, 8.0), "rot_y": 0.0, "width": 8.0},
	{"id": &"gate_d0_d2", "from": &"D0", "to": &"D2", "pos": Vector3(-10.0, 0.0, 0.0), "rot_y": 90.0, "width": 6.0},
	{"id": &"gate_d0_d3", "from": &"D0", "to": &"D3", "pos": Vector3(0.0, 0.0, -8.0), "rot_y": 0.0, "width": 6.0},
	{"id": &"gate_d0b_d4", "from": &"D0b", "to": &"D4", "pos": Vector3(48.0, 0.0, 0.0), "rot_y": 90.0, "width": 7.0},
	{"id": &"gate_d1_d5", "from": &"D1", "to": &"D5", "pos": Vector3(0.0, 0.0, 44.0), "rot_y": 0.0, "width": 8.0},
	{"id": &"gate_d2_d8", "from": &"D2", "to": &"D8", "pos": Vector3(-64.0, 0.0, 0.0), "rot_y": 90.0, "width": 7.0},
	{"id": &"gate_d3_d6", "from": &"D3", "to": &"D6", "pos": Vector3(48.0, 0.0, -56.0), "rot_y": 0.0, "width": 7.0},
	{"id": &"gate_d3_d7", "from": &"D3", "to": &"D7", "pos": Vector3(-10.0, 0.0, -56.0), "rot_y": 0.0, "width": 6.0},
	{"id": &"gate_d4_d6", "from": &"D4", "to": &"D6", "pos": Vector3(72.0, 0.0, -56.0), "rot_y": 0.0, "width": 6.5},
]

var _progression: DistrictProgression = null
var _gates: Dictionary = {} # gate_id (StringName) -> Dictionary


func setup(progression: DistrictProgression) -> void:
	_progression = progression
	_build_all_gates()
	sync_with_progression()


func get_gate_count() -> int:
	return _gates.size()


func is_gate_open(gate_id: StringName) -> bool:
	if not _gates.has(gate_id):
		return false
	return bool((_gates[gate_id] as Dictionary).get("open", false))


func get_nearest_locked_gate(player_pos: Vector3, max_dist: float = 5.5) -> Dictionary:
	var best: Dictionary = {}
	var best_d_sq: float = max_dist * max_dist
	for gid in _gates.keys():
		var rec: Dictionary = _gates[gid] as Dictionary
		if bool(rec.get("open", false)):
			continue
		var gpos: Vector3 = rec["pos"] as Vector3
		var dx: float = player_pos.x - gpos.x
		var dz: float = player_pos.z - gpos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq <= best_d_sq:
			best_d_sq = d_sq
			best = rec
	return best


func sync_with_progression() -> void:
	if _progression == null:
		return
	for gid in _gates.keys():
		var rec: Dictionary = _gates[gid] as Dictionary
		var d_from: StringName = rec["from"] as StringName
		var d_to: StringName = rec["to"] as StringName
		var should_open: bool = _progression.is_district_unlocked(d_from) and _progression.is_district_unlocked(d_to)
		if should_open and not bool(rec["open"]):
			_open_gate(gid, false)


func on_district_unlocked(district_id: StringName) -> void:
	if _progression == null:
		return
	for gid in _gates.keys():
		var rec: Dictionary = _gates[gid] as Dictionary
		var d_from: StringName = rec["from"] as StringName
		var d_to: StringName = rec["to"] as StringName
		if (d_from == district_id or d_to == district_id) and _progression.is_district_unlocked(d_from) and _progression.is_district_unlocked(d_to):
			if not bool(rec["open"]):
				_open_gate(gid, true)


func _build_all_gates() -> void:
	for child in get_children():
		child.queue_free()
	_gates.clear()

	var gate_scene: PackedScene = load(GATE_MODEL_PATH) as PackedScene
	var fence_scene: PackedScene = load(FALLBACK_FENCE_PATH) as PackedScene
	var bank_scene: PackedScene = load(FALLBACK_SNOWBANK_PATH) as PackedScene

	for spec in GATE_SPECS:
		var gid: StringName = spec["id"] as StringName
		var gpos: Vector3 = spec["pos"] as Vector3
		var rot_y: float = float(spec["rot_y"])
		var width_m: float = float(spec["width"])
		var d_to: StringName = spec["to"] as StringName

		var root := Node3D.new()
		root.name = String(gid)
		root.position = gpos
		root.rotation_degrees = Vector3(0.0, rot_y, 0.0)
		add_child(root)

		var visual_root := Node3D.new()
		visual_root.name = "Visual"
		root.add_child(visual_root)

		if gate_scene != null:
			var inst: Node = gate_scene.instantiate()
			if inst is Node3D:
				var scale_x: float = clampf(width_m / 6.4, 0.85, 1.35)
				(inst as Node3D).scale = Vector3(scale_x, 1.0, 1.0)
				visual_root.add_child(inst)
		else:
			if fence_scene != null:
				for fx in [-2.0, 0.0, 2.0]:
					var f_inst: Node = fence_scene.instantiate()
					if f_inst is Node3D:
						(f_inst as Node3D).position = Vector3(fx, 0.0, 0.0)
						visual_root.add_child(f_inst)
			if bank_scene != null:
				var b_inst: Node = bank_scene.instantiate()
				if b_inst is Node3D:
					(b_inst as Node3D).scale = Vector3(width_m / 5.7, 0.85, 0.75)
					visual_root.add_child(b_inst)

		var body := StaticBody3D.new()
		body.name = "GateBody"
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(width_m, 2.4, 1.2)
		col.shape = box
		col.position = Vector3(0.0, 1.2, 0.0)
		body.add_child(col)
		root.add_child(body)

		var d_info: Dictionary = WorldDistricts.get_district_by_id(d_to)
		var d_name: String = str(d_info.get("name", String(d_to)))
		var cost: int = int(d_info.get("unlock_cost", 0))
		var lbl := Label3D.new()
		lbl.name = "SignLabel"
		lbl.text = "%s
%d монет" % [d_name, cost]
		lbl.position = Vector3(0.0, 3.1, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 42
		lbl.outline_size = 10
		lbl.modulate = Color(1.0, 0.92, 0.72, 1.0)
		root.add_child(lbl)

		_gates[gid] = {
			"id": gid,
			"from": spec["from"],
			"to": d_to,
			"pos": gpos,
			"root": root,
			"visual": visual_root,
			"collider": col,
			"label": lbl,
			"open": false,
		}


func _open_gate(gate_id: StringName, animate: bool) -> void:
	var rec: Dictionary = _gates[gate_id] as Dictionary
	rec["open"] = true
	var col: CollisionShape3D = rec["collider"] as CollisionShape3D
	if col != null:
		col.set_deferred("disabled", true)
	var lbl: Label3D = rec["label"] as Label3D
	if lbl != null:
		lbl.visible = false
	var vis: Node3D = rec["visual"] as Node3D
	if vis != null:
		if animate and is_inside_tree():
			var tw: Tween = create_tween()
			tw.tween_property(vis, "position:y", -2.4, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			tw.tween_callback(func() -> void:
				if is_instance_valid(vis):
					vis.visible = false
			)
		else:
			vis.visible = false
