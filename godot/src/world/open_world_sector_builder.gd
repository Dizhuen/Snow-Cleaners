class_name OpenWorldSectorBuilder
extends Node3D
## Deterministic 32x32 m prop sector builder for Milestone M2 open-world districts (D0b, D1, D2).
## Uses batched MultiMeshInstance3D with cast_shadow = OFF to respect the GL Compatibility
## draw-call budget (<= 180 draw calls across the entire active viewport).

const MODEL_PATHS: Dictionary = {
	&"stone_wall": "res://assets/models/stone_wall_seg/stone_wall_seg.glb",
	&"wood_fence": "res://assets/models/wooden_fence_seg/wooden_fence_seg.glb",
	&"pine_tree": "res://assets/models/winter_pine_tree/winter_pine_tree.glb",
	&"snow_bush": "res://assets/models/snow_bush/snow_bush.glb",
	&"snowbank": "res://assets/models/sculpted_snowbank/sculpted_snowbank.glb",
	&"street_lamp": "res://assets/models/street_lamp/street_lamp.glb",
	&"park_bench": "res://assets/models/park_bench/park_bench.glb",
	&"planter": "res://assets/models/winter_planter/winter_planter.glb",
	&"snowman": "res://assets/models/cozy_snowman/cozy_snowman.glb",
	&"cottage": "res://assets/models/winter_cottage_facade/winter_cottage_facade.glb",
	&"porch": "res://assets/models/courtyard_porch/courtyard_porch.glb",
	&"archway": "res://assets/models/garden_archway/garden_archway.glb",
	&"parked_car": "res://assets/models/parked_car_lowpoly/parked_car_lowpoly.glb",
}

var _active_sector_nodes: Dictionary = {} # Vector2i -> Node3D
var _mesh_cache: Dictionary = {}          # StringName -> Dictionary {"mesh": Mesh, "local_xform": Transform3D}


## Returns pure-data blueprint of prop placements for a 32x32 m sector coordinate.
## Covers all sectors intersecting D0b (Lantern Alley), D1 (Old Cobblestone & Bakery Row),
## and D2 (Pine Park & Frozen Pond).
static func get_sector_blueprint(sector_coord: Vector2i) -> Dictionary:
	var min_x: float = float(sector_coord.x) * WorldStreamer.PROP_SECTOR_SIZE_M
	var min_z: float = float(sector_coord.y) * WorldStreamer.PROP_SECTOR_SIZE_M
	var sector_rect := Rect2(min_x, min_z, WorldStreamer.PROP_SECTOR_SIZE_M, WorldStreamer.PROP_SECTOR_SIZE_M)

	var props: Dictionary = {} # model_key (StringName) -> Array[Transform3D]
	var districts_covered: Array[StringName] = []

	for d_id in [&"D0b", &"D1", &"D2", &"D3", &"D4", &"D5", &"D6", &"D7", &"D8"]:
		var d_info: Dictionary = WorldDistricts.get_district_by_id(d_id)
		var d_rect: Rect2 = d_info["bounds"] as Rect2
		if sector_rect.intersects(d_rect):
			districts_covered.append(d_id)

	if districts_covered.is_empty():
		return {
			"sector": sector_coord,
			"districts": districts_covered,
			"props": props,
			"instance_count": 0,
		}

	var all_placements: Array[Dictionary] = _get_m2_master_placements()
	var total_instances: int = 0
	for item in all_placements:
		var pos: Vector3 = item["pos"] as Vector3
		if pos.x >= min_x and pos.x < min_x + WorldStreamer.PROP_SECTOR_SIZE_M and pos.z >= min_z and pos.z < min_z + WorldStreamer.PROP_SECTOR_SIZE_M:
			var mkey: StringName = item["model"] as StringName
			if not props.has(mkey):
				props[mkey] = []
			var arr: Array = props[mkey] as Array
			arr.append(_xform(pos, float(item["rot_y"]), float(item["scale"])))
			total_instances += 1

	return {
		"sector": sector_coord,
		"districts": districts_covered,
		"props": props,
		"instance_count": total_instances,
	}


static func _get_m2_master_placements() -> Array[Dictionary]:
	var list: Array[Dictionary] = []

	# === D0b: Фонарный переулок (X[10..48], Z[-8..8]) ===
	for x in [14.0, 22.0, 30.0, 38.0, 44.0]:
		list.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, -6.4), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"street_lamp", "pos": Vector3(x + 2.0, 0.0, 6.4), "rot_y": 180.0, "scale": 1.0})
	for x in [18.0, 32.0]:
		list.append({"model": &"cottage", "pos": Vector3(x, 0.0, -7.2), "rot_y": 0.0, "scale": 0.92})
		list.append({"model": &"cottage", "pos": Vector3(x + 6.0, 0.0, 7.2), "rot_y": 180.0, "scale": 0.92})
	for x in [16.0, 26.0, 36.0, 46.0]:
		list.append({"model": &"planter", "pos": Vector3(x, 0.0, -5.0), "rot_y": 15.0, "scale": 1.0})
		list.append({"model": &"snow_bush", "pos": Vector3(x, 0.0, 5.2), "rot_y": 95.0, "scale": 0.96})

	# === D1: Старая брусчатка и Пекарный ряд (X[-10..48], Z[8..44]) ===
	list.append({"model": &"archway", "pos": Vector3(-5.5, 0.0, 8.6), "rot_y": 0.0, "scale": 1.05})
	for x in [4.0, 18.0, 32.0, 44.0]:
		list.append({"model": &"cottage", "pos": Vector3(x, 0.0, 10.2), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"porch", "pos": Vector3(x, 0.0, 12.6), "rot_y": 0.0, "scale": 1.0})
	for x in [-4.0, 8.0, 20.0, 32.0, 44.0]:
		list.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, 18.0), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, 34.0), "rot_y": 180.0, "scale": 1.0})
	for x in [2.0, 16.0, 30.0]:
		list.append({"model": &"park_bench", "pos": Vector3(x, 0.0, 24.0), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"parked_car", "pos": Vector3(x + 6.0, 0.0, 38.5), "rot_y": 90.0, "scale": 1.0})
	for x in [-6.0, 6.0, 18.0, 30.0, 42.0]:
		list.append({"model": &"stone_wall", "pos": Vector3(x, 0.0, 43.2), "rot_y": 0.0, "scale": 1.0})
	list.append({"model": &"snowman", "pos": Vector3(24.0, 0.0, 28.0), "rot_y": -25.0, "scale": 1.05})

	# === D2: Сосновый парк и Замёрзший пруд (X[-64..-10], Z[-56..44]) ===
	# Perimeter pine grove encircling the frozen pond (X[-46..-22], Z[-22..18])
	for z in [-50.0, -36.0, -22.0, -8.0, 6.0, 20.0, 34.0]:
		list.append({"model": &"pine_tree", "pos": Vector3(-59.0, 0.0, z), "rot_y": fmod(abs(z) * 17.0, 360.0), "scale": 1.18})
		list.append({"model": &"pine_tree", "pos": Vector3(-14.5, 0.0, z), "rot_y": fmod(abs(z) * 29.0, 360.0), "scale": 1.12})
	for x in [-54.0, -42.0, -30.0, -18.0]:
		list.append({"model": &"pine_tree", "pos": Vector3(x, 0.0, -51.0), "rot_y": fmod(abs(x) * 23.0, 360.0), "scale": 1.22})
		list.append({"model": &"pine_tree", "pos": Vector3(x, 0.0, 39.0), "rot_y": fmod(abs(x) * 31.0, 360.0), "scale": 1.14})
	# Park benches, lamps & snowmen along the pond promenade
	for z in [-26.0, -8.0, 10.0, 24.0]:
		list.append({"model": &"street_lamp", "pos": Vector3(-19.5, 0.0, z), "rot_y": -90.0, "scale": 1.0})
		list.append({"model": &"park_bench", "pos": Vector3(-20.8, 0.0, z + 3.0), "rot_y": -90.0, "scale": 1.0})
		list.append({"model": &"snowbank", "pos": Vector3(-50.5, 0.0, z), "rot_y": 85.0, "scale": 1.08})
	list.append({"model": &"snowman", "pos": Vector3(-26.0, 0.0, 28.0), "rot_y": 35.0, "scale": 1.10})
	list.append({"model": &"snowman", "pos": Vector3(-42.0, 0.0, -32.0), "rot_y": 140.0, "scale": 1.05})
	list.append({"model": &"wood_fence", "pos": Vector3(-11.2, 0.0, 14.0), "rot_y": 90.0, "scale": 1.0})
	list.append({"model": &"wood_fence", "pos": Vector3(-11.2, 0.0, 28.0), "rot_y": 90.0, "scale": 1.0})

	# === D5: Муниципальное депо и автопарк (X[-96..48], Z[44..80]) ===
	for x in [-84.0, -60.0, -36.0, -12.0, 12.0, 36.0]:
		list.append({"model": &"cottage", "pos": Vector3(x, 0.0, 74.0), "rot_y": 180.0, "scale": 1.15})
		list.append({"model": &"street_lamp", "pos": Vector3(x + 4.0, 0.0, 56.0), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"parked_car", "pos": Vector3(x - 4.0, 0.0, 62.0), "rot_y": 0.0, "scale": 1.08})
	for x in [-90.0, -72.0, -54.0, -36.0, -18.0, 0.0, 18.0, 36.0]:
		list.append({"model": &"stone_wall", "pos": Vector3(x, 0.0, 78.8), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"snowbank", "pos": Vector3(x + 6.0, 0.0, 47.0), "rot_y": 180.0, "scale": 1.10})
	list.append({"model": &"archway", "pos": Vector3(12.0, 0.0, 45.2), "rot_y": 0.0, "scale": 1.15})

	# === D3: Ратушная площадь и Зимняя ярмарка (X[-10..48], Z[-56..-8]) ===
	for x in [0.0, 16.0, 32.0, 42.0]:
		list.append({"model": &"cottage", "pos": Vector3(x, 0.0, -50.0), "rot_y": 0.0, "scale": 1.12})
		list.append({"model": &"street_lamp", "pos": Vector3(x + 4.0, 0.0, -28.0), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"park_bench", "pos": Vector3(x - 3.0, 0.0, -34.0), "rot_y": 180.0, "scale": 1.0})
	list.append({"model": &"archway", "pos": Vector3(0.0, 0.0, -9.2), "rot_y": 0.0, "scale": 1.1})
	list.append({"model": &"snowman", "pos": Vector3(18.0, 0.0, -30.0), "rot_y": 25.0, "scale": 1.15})

	# === D4: Аллея горных шале (X[48..96], Z[-56..80]) ===
	for z in [-44.0, -16.0, 12.0, 40.0, 66.0]:
		list.append({"model": &"cottage", "pos": Vector3(88.0, 0.0, z), "rot_y": -90.0, "scale": 1.08})
		list.append({"model": &"street_lamp", "pos": Vector3(66.0, 0.0, z), "rot_y": 90.0, "scale": 1.0})
		list.append({"model": &"pine_tree", "pos": Vector3(54.0, 0.0, z + 6.0), "rot_y": 45.0, "scale": 1.2})

	# === D6: Площадь канатной дороги (X[10..96], Z[-112..-56]) ===
	for x in [20.0, 42.0, 64.0, 84.0]:
		list.append({"model": &"stone_wall", "pos": Vector3(x, 0.0, -108.0), "rot_y": 0.0, "scale": 1.05})
		list.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, -80.0), "rot_y": 0.0, "scale": 1.0})
		list.append({"model": &"snowbank", "pos": Vector3(x + 6.0, 0.0, -64.0), "rot_y": 15.0, "scale": 1.15})

	# === D7: Хребет обсерватории и Маяк (X[-96..10], Z[-112..-56]) ===
	for x in [-86.0, -60.0, -34.0, -8.0]:
		list.append({"model": &"pine_tree", "pos": Vector3(x, 0.0, -104.0), "rot_y": 60.0, "scale": 1.25})
		list.append({"model": &"snowbank", "pos": Vector3(x + 10.0, 0.0, -78.0), "rot_y": 110.0, "scale": 1.20})
		list.append({"model": &"street_lamp", "pos": Vector3(x + 4.0, 0.0, -66.0), "rot_y": 0.0, "scale": 1.0})

	# === D8: Западный сосновый бор (X[-96..-64], Z[-56..44]) ===
	for z in [-44.0, -24.0, -4.0, 16.0, 34.0]:
		list.append({"model": &"pine_tree", "pos": Vector3(-88.0, 0.0, z), "rot_y": 30.0, "scale": 1.26})
		list.append({"model": &"pine_tree", "pos": Vector3(-72.0, 0.0, z + 6.0), "rot_y": 145.0, "scale": 1.18})
		list.append({"model": &"snowbank", "pos": Vector3(-80.0, 0.0, z - 4.0), "rot_y": 80.0, "scale": 1.10})

	return list


static func _xform(pos: Vector3, rot_y_deg: float, uniform_scale: float) -> Transform3D:
	var b := Basis(Vector3.UP, deg_to_rad(rot_y_deg)).scaled(Vector3.ONE * uniform_scale)
	return Transform3D(b, pos)


func activate_sector(sector_coord: Vector2i) -> bool:
	if _active_sector_nodes.has(sector_coord):
		return false
	var bp: Dictionary = get_sector_blueprint(sector_coord)
	var props: Dictionary = bp["props"] as Dictionary
	var sector_root := Node3D.new()
	sector_root.name = "Sector_%d_%d" % [sector_coord.x, sector_coord.y]
	add_child(sector_root)

	for mkey_var in props.keys():
		var mkey: StringName = mkey_var as StringName
		var xforms: Array = props[mkey] as Array
		if xforms.is_empty():
			continue
		_build_multimesh_batch(sector_root, mkey, xforms)

	_active_sector_nodes[sector_coord] = sector_root
	return true


func unload_sector(sector_coord: Vector2i) -> bool:
	if not _active_sector_nodes.has(sector_coord):
		return false
	var node: Node3D = _active_sector_nodes[sector_coord] as Node3D
	_active_sector_nodes.erase(sector_coord)
	if is_instance_valid(node):
		node.queue_free()
	return true


func get_active_sector_count() -> int:
	return _active_sector_nodes.size()


func sync_with_streamer(stream_diff: Dictionary) -> int:
	var unload_list: Array = stream_diff.get("sector_unload", []) as Array
	for s_var in unload_list:
		unload_sector(s_var as Vector2i)

	var activated: int = 0
	var activate_list: Array = stream_diff.get("sector_activate", []) as Array
	for s_var in activate_list:
		if activated >= WorldStreamer.MAX_SECTOR_INSTANTIATIONS_PER_FRAME:
			break
		if activate_sector(s_var as Vector2i):
			activated += 1
	return activated


func _build_multimesh_batch(parent: Node3D, model_key: StringName, xforms: Array) -> void:
	var cached: Dictionary = _load_cached_mesh(model_key)
	if cached.is_empty():
		return
	var mesh_res: Mesh = cached["mesh"] as Mesh
	var local_xform: Transform3D = cached["local_xform"] as Transform3D

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_res
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, (xforms[i] as Transform3D) * local_xform)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Batch_%s" % String(model_key)
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


func _load_cached_mesh(model_key: StringName) -> Dictionary:
	if _mesh_cache.has(model_key):
		return _mesh_cache[model_key] as Dictionary
	var glb_path: String = String(MODEL_PATHS.get(model_key, ""))
	if glb_path.is_empty() or not ResourceLoader.exists(glb_path):
		return {}
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		return {}
	var inst: Node = packed.instantiate()
	var mi: MeshInstance3D = _find_first_mesh_instance(inst)
	if mi == null or mi.mesh == null:
		inst.free()
		return {}
	var entry: Dictionary = {
		"mesh": mi.mesh,
		"local_xform": _compute_relative_transform(inst, mi),
	}
	inst.free()
	_mesh_cache[model_key] = entry
	return entry


static func _find_first_mesh_instance(root: Node) -> MeshInstance3D:
	if root is MeshInstance3D:
		return root as MeshInstance3D
	for child in root.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


static func _compute_relative_transform(root: Node, target: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
