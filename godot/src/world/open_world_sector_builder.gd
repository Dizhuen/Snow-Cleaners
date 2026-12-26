class_name OpenWorldSectorBuilder
extends Node3D
## Deterministic 32x32 m urban sector builder for the seamless 192x192 m winter city.
## Uses full 4-sided 3D city architecture models, batched MultiMeshInstance3D (cast_shadow = OFF),
## one consolidated Jolt StaticBody3D collider per sector, and automatic night-glow emissive shaders.

const EMISSIVE_SHADER_PATH: String = "res://src/environment/emissive_glow.gdshader"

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
	&"townhouse": "res://assets/models/townhouse_corner_shop/townhouse_corner_shop.glb",
	&"clocktower": "res://assets/models/clocktower_town_hall/clocktower_town_hall.glb",
	&"depot_garage": "res://assets/models/municipal_depot_garage/municipal_depot_garage.glb",
	&"arch_bridge": "res://assets/models/canal_arch_bridge/canal_arch_bridge.glb",
	&"observatory": "res://assets/models/observatory_dome/observatory_dome.glb",
	&"gazebo": "res://assets/models/park_gazebo/park_gazebo.glb",
}

## Fallback model keys if a brand-new GLB has not been imported yet
const FALLBACK_KEYS: Dictionary = {
	&"townhouse": &"cottage",
	&"clocktower": &"cottage",
	&"depot_garage": &"cottage",
	&"arch_bridge": &"stone_wall",
	&"observatory": &"cottage",
	&"gazebo": &"archway",
}

## Simple Jolt BoxShape3D extents (W, H, D) for solid urban collision
const COLLIDER_SIZES: Dictionary = {
	&"townhouse": Vector3(7.1, 5.2, 5.8),
	&"cottage": Vector3(8.4, 4.8, 3.2),
	&"clocktower": Vector3(10.0, 9.0, 8.2),
	&"depot_garage": Vector3(13.6, 5.4, 9.0),
	&"observatory": Vector3(8.0, 6.5, 8.0),
	&"gazebo": Vector3(4.2, 3.6, 4.2),
	&"parked_car": Vector3(1.65, 1.45, 2.75),
	&"pine_tree": Vector3(0.95, 3.4, 0.95),
	&"street_lamp": Vector3(0.35, 3.4, 0.35),
	&"stone_wall": Vector3(2.0, 1.1, 0.5),
}

var _active_sector_nodes: Dictionary = {} # Vector2i -> Node3D
var _mesh_cache: Dictionary = {}          # StringName -> Dictionary {"mesh": Mesh, "local_xform": Transform3D}
var _emissive_window_mat: ShaderMaterial = null
var _emissive_lamp_mat: ShaderMaterial = null
var _light_anchor_callback: Callable = Callable()
var _sector_unload_callback: Callable = Callable()


func set_light_anchor_callback(cb: Callable) -> void:
	_light_anchor_callback = cb


func set_sector_unload_callback(cb: Callable) -> void:
	_sector_unload_callback = cb


static func get_sector_blueprint(sector_coord: Vector2i) -> Dictionary:
	var min_x: float = float(sector_coord.x) * WorldStreamer.PROP_SECTOR_SIZE_M
	var min_z: float = float(sector_coord.y) * WorldStreamer.PROP_SECTOR_SIZE_M
	var sector_rect := Rect2(min_x, min_z, WorldStreamer.PROP_SECTOR_SIZE_M, WorldStreamer.PROP_SECTOR_SIZE_M)

	var props: Dictionary = {}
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

	var all_placements: Array[Dictionary] = _get_city_master_placements()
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


static func get_building_footprints() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for item in _get_city_master_placements():
		var mkey: StringName = item["model"] as StringName
		if mkey in [&"townhouse", &"cottage", &"clocktower", &"depot_garage", &"observatory", &"gazebo"]:
			var sz: Vector3 = COLLIDER_SIZES.get(mkey, Vector3(6.0, 4.0, 6.0)) as Vector3
			var sc: float = float(item["scale"])
			var pos: Vector3 = item["pos"] as Vector3
			var rot_deg: float = absf(fmod(float(item["rot_y"]), 180.0))
			var w: float = (sz.z if absf(rot_deg - 90.0) < 25.0 else sz.x) * sc
			var d: float = (sz.x if absf(rot_deg - 90.0) < 25.0 else sz.z) * sc
			rects.append(Rect2(pos.x - w * 0.5, pos.z - d * 0.5, w, d))
	return rects


static func _get_city_master_placements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []

	# === D0b: Lantern Alley (X in [10, 48], Z in [-8, 8]) ===
	# Street-facing 4-sided townhouses with >= 1.8m setback from road (Z in [-3.5, 3.5])
	for x in [18.0, 28.0, 38.0]:
		out.append({"model": &"townhouse", "pos": Vector3(x, 0.0, -7.8), "rot_y": 0.0, "scale": 0.92})
		out.append({"model": &"townhouse", "pos": Vector3(x, 0.0, 7.8), "rot_y": 180.0, "scale": 0.92})
	for x in [14.0, 22.0, 30.0, 38.0, 44.0]:
		out.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, -4.4), "rot_y": 0.0, "scale": 1.0})
		out.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, 4.4), "rot_y": 180.0, "scale": 1.0})
	out.append({"model": &"planter", "pos": Vector3(24.0, 0.0, -4.8), "rot_y": 0.0, "scale": 0.95})
	out.append({"model": &"planter", "pos": Vector3(34.0, 0.0, 4.8), "rot_y": 0.0, "scale": 0.95})

	# === D1: Old Cobblestone & Bakery Row (X in [-10, 48], Z in [8, 44]) ===
	# Bakery shops facing Z=26 cross-street & X=0/24 connectors
	for x in [9.0, 17.5, 32.0, 40.5]:
		out.append({"model": &"townhouse", "pos": Vector3(x, 0.0, 17.5), "rot_y": 0.0, "scale": 0.96})
		out.append({"model": &"townhouse", "pos": Vector3(x, 0.0, 34.5), "rot_y": 180.0, "scale": 0.96})
	for x in [6.0, 18.0, 30.0, 42.0]:
		out.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, 22.2), "rot_y": 0.0, "scale": 1.0})
		out.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, 29.8), "rot_y": 180.0, "scale": 1.0})
	for x in [8.0, 20.0, 34.0]:
		out.append({"model": &"parked_car", "pos": Vector3(x, 0.0, 39.2), "rot_y": 90.0, "scale": 1.0})
	out.append({"model": &"park_bench", "pos": Vector3(13.5, 0.0, 22.0), "rot_y": 0.0, "scale": 1.0})
	out.append({"model": &"snowman", "pos": Vector3(28.5, 0.0, 21.8), "rot_y": -25.0, "scale": 1.05})

	# === D2: Pine Park & Frozen Canal/Pond (X in [-64, -10], Z in [-56, 44]) ===
	# 3 stone arch bridges spanning the Frozen Canal at X = -36
	out.append({"model": &"arch_bridge", "pos": Vector3(-36.0, 0.0, 0.0), "rot_y": 90.0, "scale": 1.15})
	out.append({"model": &"arch_bridge", "pos": Vector3(-36.0, 0.0, -56.0), "rot_y": 90.0, "scale": 1.15})
	out.append({"model": &"arch_bridge", "pos": Vector3(-36.0, 0.0, 26.0), "rot_y": 90.0, "scale": 0.95})
	# Park Gazebo overlooking pond from East Bank
	out.append({"model": &"gazebo", "pos": Vector3(-21.0, 0.0, -14.0), "rot_y": 18.0, "scale": 1.0})
	for p in [
		Vector3(-20.0, 0.0, -34.0), Vector3(-20.0, 0.0, 14.0), Vector3(-20.0, 0.0, 32.0),
		Vector3(-52.0, 0.0, -36.0), Vector3(-52.0, 0.0, -14.0), Vector3(-52.0, 0.0, 12.0),
		Vector3(-52.0, 0.0, 32.0), Vector3(-26.0, 0.0, -48.0), Vector3(-46.0, 0.0, -48.0),
		Vector3(-26.0, 0.0, 39.0), Vector3(-46.0, 0.0, 39.0),
	]:
		out.append({"model": &"pine_tree", "pos": p, "rot_y": fmod(absf(p.x * 13.0 + p.z * 7.0), 360.0), "scale": 1.18})
	for lp in [
		Vector3(-18.0, 0.0, -4.5), Vector3(-18.0, 0.0, 4.5),
		Vector3(-54.0, 0.0, -4.5), Vector3(-54.0, 0.0, 4.5),
		Vector3(-22.0, 0.0, -24.0), Vector3(-50.0, 0.0, 22.0),
	]:
		out.append({"model": &"street_lamp", "pos": lp, "rot_y": 0.0, "scale": 1.0})
	out.append({"model": &"park_bench", "pos": Vector3(-21.5, 0.0, 10.5), "rot_y": -90.0, "scale": 1.0})
	out.append({"model": &"snowman", "pos": Vector3(-22.5, 0.0, -20.0), "rot_y": 35.0, "scale": 1.1})

	# === D3: Market Square & Town Hall (X in [-10, 48], Z in [-56, -8]) ===
	# Grand Clocktower Town Hall commanding the north rim of Market Roundabout (18, -32)
	out.append({"model": &"clocktower", "pos": Vector3(18.0, 0.0, -49.0), "rot_y": 0.0, "scale": 1.0})
	# Surrounding civic townhouses framing Market Square
	for x in [6.0, 32.0, 40.5]:
		out.append({"model": &"townhouse", "pos": Vector3(x, 0.0, -14.5), "rot_y": 180.0, "scale": 0.95})
	out.append({"model": &"townhouse", "pos": Vector3(38.5, 0.0, -26.0), "rot_y": -90.0, "scale": 0.95})
	out.append({"model": &"townhouse", "pos": Vector3(38.5, 0.0, -38.5), "rot_y": -90.0, "scale": 0.95})
	# Roundabout centerpiece pine & radial warm streetlamps
	out.append({"model": &"pine_tree", "pos": Vector3(18.0, 0.0, -32.0), "rot_y": 0.0, "scale": 1.65})
	for i in range(6):
		var ang: float = float(i) * PI / 3.0
		out.append({"model": &"street_lamp", "pos": Vector3(18.0 + cos(ang) * 13.0, 0.0, -32.0 + sin(ang) * 13.0), "rot_y": rad_to_deg(ang), "scale": 1.0})
	out.append({"model": &"park_bench", "pos": Vector3(18.0, 0.0, -18.5), "rot_y": 180.0, "scale": 1.0})

	# === D4: Mountain Chalet Row (X in [48, 96], Z in [-56, 80]) ===
	for z in [-42.0, -20.0, 12.0, 32.0, 56.0]:
		out.append({"model": &"townhouse", "pos": Vector3(68.0, 0.0, z), "rot_y": -90.0, "scale": 1.04})
		out.append({"model": &"street_lamp", "pos": Vector3(53.5, 0.0, z), "rot_y": 90.0, "scale": 1.0})
		out.append({"model": &"pine_tree", "pos": Vector3(61.0, 0.0, z + 9.0), "rot_y": z * 3.0, "scale": 1.25})
		out.append({"model": &"pine_tree", "pos": Vector3(84.0, 0.0, z - 4.0), "rot_y": -z * 2.0, "scale": 1.35})

	# === D5: Municipal Depot & Fleet Yard (X in [-96, 48], Z in [44, 80]) ===
	# Row of real 3-bay Municipal Depot Garages along the south yard edge (Z = 71.5)
	for x in [-66.0, -34.0, -2.0, 28.0]:
		out.append({"model": &"depot_garage", "pos": Vector3(x, 0.0, 71.5), "rot_y": 180.0, "scale": 1.0})
		out.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, 51.5), "rot_y": 0.0, "scale": 1.05})
	for x in [-76.0, -48.0, -18.0, 12.0, 36.0]:
		out.append({"model": &"parked_car", "pos": Vector3(x, 0.0, 62.5), "rot_y": 0.0, "scale": 1.15})

	# === D6: Cable Car & Industrial Quarry (X in [10, 96], Z in [-112, -56]) ===
	out.append({"model": &"depot_garage", "pos": Vector3(72.0, 0.0, -98.0), "rot_y": 0.0, "scale": 1.05})
	for x in [24.0, 42.0, 60.0, 82.0]:
		out.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, -79.0), "rot_y": 0.0, "scale": 1.05})
		out.append({"model": &"pine_tree", "pos": Vector3(x + 4.0, 0.0, -68.0), "rot_y": x * 5.0, "scale": 1.28})
		out.append({"model": &"snowbank", "pos": Vector3(x, 0.0, -106.0), "rot_y": 0.0, "scale": 1.35})

	# === D7: Observatory Hill & Permafrost Ridge (X in [-96, 10], Z in [-112, -56]) ===
	out.append({"model": &"observatory", "pos": Vector3(-48.0, 0.0, -92.0), "rot_y": 0.0, "scale": 1.12})
	out.append({"model": &"observatory", "pos": Vector3(-80.0, 0.0, -96.0), "rot_y": 35.0, "scale": 0.72})
	for x in [-72.0, -52.0, -32.0, -16.0]:
		out.append({"model": &"street_lamp", "pos": Vector3(x, 0.0, -67.5), "rot_y": 0.0, "scale": 1.0})
		out.append({"model": &"pine_tree", "pos": Vector3(x - 4.0, 0.0, -105.0), "rot_y": x * 7.0, "scale": 1.30})

	# === D8: West Pine Forest (X in [-96, -64], Z in [-56, 44]) ===
	for z in [-44.0, -32.0, -12.0, 12.0, 34.0]:
		out.append({"model": &"pine_tree", "pos": Vector3(-74.0, 0.0, z), "rot_y": z * 6.0, "scale": 1.32})
		out.append({"model": &"pine_tree", "pos": Vector3(-88.0, 0.0, z + 5.0), "rot_y": -z * 4.0, "scale": 1.42})
	out.append({"model": &"gazebo", "pos": Vector3(-80.0, 0.0, -18.0), "rot_y": 45.0, "scale": 0.95})
	out.append({"model": &"street_lamp", "pos": Vector3(-76.0, 0.0, 0.0), "rot_y": 0.0, "scale": 1.0})
	out.append({"model": &"street_lamp", "pos": Vector3(-76.0, 0.0, -24.0), "rot_y": 0.0, "scale": 1.0})
	out.append({"model": &"street_lamp", "pos": Vector3(-76.0, 0.0, 24.0), "rot_y": 0.0, "scale": 1.0})

	return out


func build_sector(sector_coord: Vector2i) -> Node3D:
	if _active_sector_nodes.has(sector_coord):
		return _active_sector_nodes[sector_coord] as Node3D

	var bp: Dictionary = get_sector_blueprint(sector_coord)
	var props: Dictionary = bp["props"] as Dictionary
	if props.is_empty():
		return null

	_ensure_emissive_materials()

	var sector_root := Node3D.new()
	sector_root.name = "Sector_%d_%d" % [sector_coord.x, sector_coord.y]
	add_child(sector_root)

	# One consolidated Jolt StaticBody3D per 32x32 m sector
	var sector_body := StaticBody3D.new()
	sector_body.name = "SectorColliders"
	sector_body.collision_layer = 1
	sector_body.collision_mask = 0
	var collider_count: int = 0

	for mkey in props.keys():
		var transforms: Array = props[mkey] as Array
		if transforms.is_empty():
			continue

		# Register dynamic night-light anchors for street lamps
		if mkey == &"street_lamp" and _light_anchor_callback.is_valid():
			for i in range(transforms.size()):
				var xf: Transform3D = transforms[i] as Transform3D
				_light_anchor_callback.call(sector_coord, xf.origin + Vector3(0.0, 3.2, 0.0), &"lamp")

		# Add simple box collider per solid building/prop
		if COLLIDER_SIZES.has(mkey):
			var base_sz: Vector3 = COLLIDER_SIZES[mkey] as Vector3
			for i in range(transforms.size()):
				var xf: Transform3D = transforms[i] as Transform3D
				var col := CollisionShape3D.new()
				var box := BoxShape3D.new()
				var sc: Vector3 = xf.basis.get_scale()
				box.size = Vector3(base_sz.x * sc.x, base_sz.y * sc.y, base_sz.z * sc.z)
				col.shape = box
				col.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0.0, box.size.y * 0.5, 0.0))
				sector_body.add_child(col)
				collider_count += 1

		var cached: Dictionary = _load_cached_mesh(mkey as StringName)
		if cached.is_empty():
			continue
		var mesh_res: Mesh = cached["mesh"] as Mesh
		var local_xform: Transform3D = cached["local_xform"] as Transform3D

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_res
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			var xf: Transform3D = transforms[i] as Transform3D
			mm.set_instance_transform(i, xf * local_xform)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Batch_%s" % String(mkey)
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sector_root.add_child(mmi)

	if collider_count > 0:
		sector_root.add_child(sector_body)
	else:
		sector_body.free()

	_active_sector_nodes[sector_coord] = sector_root
	return sector_root


func unload_sector(sector_coord: Vector2i) -> void:
	if not _active_sector_nodes.has(sector_coord):
		return
	var node: Node3D = _active_sector_nodes[sector_coord] as Node3D
	_active_sector_nodes.erase(sector_coord)
	if _sector_unload_callback.is_valid():
		_sector_unload_callback.call(sector_coord)
	if is_instance_valid(node):
		node.queue_free()


func sync_with_streamer(diff: Dictionary) -> int:
	var to_unload: Array = diff.get("sector_unload", diff.get("sectors_to_unload", [])) as Array
	for s in to_unload:
		unload_sector(s as Vector2i)
	var built: int = 0
	var max_per_frame: int = WorldStreamer.MAX_SECTOR_INSTANTIATIONS_PER_FRAME
	var to_load: Array = diff.get("sector_activate", diff.get("sectors_to_load", [])) as Array
	for s in to_load:
		if built >= max_per_frame:
			break
		if build_sector(s as Vector2i) != null:
			built += 1
	return built


func get_active_sector_count() -> int:
	return _active_sector_nodes.size()


func _ensure_emissive_materials() -> void:
	if _emissive_window_mat != null:
		return
	var sh: Shader = load(EMISSIVE_SHADER_PATH) as Shader
	if sh == null:
		return
	_emissive_window_mat = ShaderMaterial.new()
	_emissive_window_mat.shader = sh
	_emissive_window_mat.set_shader_parameter("glow_color", Color(1.0, 0.66, 0.24))
	_emissive_window_mat.set_shader_parameter("day_emission", 0.12)
	_emissive_window_mat.set_shader_parameter("night_emission", 2.5)

	_emissive_lamp_mat = ShaderMaterial.new()
	_emissive_lamp_mat.shader = sh
	_emissive_lamp_mat.set_shader_parameter("glow_color", Color(1.0, 0.84, 0.48))
	_emissive_lamp_mat.set_shader_parameter("day_emission", 0.18)
	_emissive_lamp_mat.set_shader_parameter("night_emission", 3.2)


func _load_cached_mesh(model_key: StringName) -> Dictionary:
	if _mesh_cache.has(model_key):
		return _mesh_cache[model_key] as Dictionary
	var glb_path: String = str(MODEL_PATHS.get(model_key, ""))
	var packed: PackedScene = null
	if not glb_path.is_empty() and ResourceLoader.exists(glb_path):
		packed = load(glb_path) as PackedScene
	if packed == null and FALLBACK_KEYS.has(model_key):
		var fb_key: StringName = FALLBACK_KEYS[model_key] as StringName
		var fb_path: String = str(MODEL_PATHS.get(fb_key, ""))
		if not fb_path.is_empty() and ResourceLoader.exists(fb_path):
			packed = load(fb_path) as PackedScene
	if packed == null:
		_mesh_cache[model_key] = {}
		return {}
	var inst: Node = packed.instantiate()
	var mesh_node: MeshInstance3D = _find_first_mesh_instance(inst)
	if mesh_node == null or mesh_node.mesh == null:
		inst.free()
		_mesh_cache[model_key] = {}
		return {}

	var mesh_copy: Mesh = mesh_node.mesh.duplicate() as Mesh
	_bind_night_emissive_surfaces(mesh_copy)
	var local_xform: Transform3D = _compute_relative_transform(inst, mesh_node)
	inst.free()
	var result := {
		"mesh": mesh_copy,
		"local_xform": local_xform,
	}
	_mesh_cache[model_key] = result
	return result


func _bind_night_emissive_surfaces(mesh: Mesh) -> void:
	if mesh == null or _emissive_window_mat == null:
		return
	for surf_idx in range(mesh.get_surface_count()):
		var mat: Material = mesh.surface_get_material(surf_idx)
		if mat == null:
			continue
		var mname: String = mat.resource_name.to_lower()
		if "window" in mname or "windowglow" in mname:
			mesh.surface_set_material(surf_idx, _emissive_window_mat)
		elif "lamp" in mname or "warmglow" in mname or "clock" in mname or "beacon" in mname:
			mesh.surface_set_material(surf_idx, _emissive_lamp_mat)


static func _xform(pos: Vector3, rot_y_deg: float, uniform_scale: float) -> Transform3D:
	var b := Basis(Vector3.UP, deg_to_rad(rot_y_deg)).scaled(Vector3.ONE * uniform_scale)
	return Transform3D(b, pos)


static func _find_first_mesh_instance(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur as MeshInstance3D
		for child in cur.get_children():
			stack.append(child)
	return null


static func _compute_relative_transform(root: Node, target: Node3D) -> Transform3D:
	var acc := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root:
		if cur is Node3D:
			acc = (cur as Node3D).transform * acc
		cur = cur.get_parent()
	return acc
