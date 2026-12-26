class_name WorldSurfaceMaps
extends RefCounted
## Procedurally generates the single-pass 512x512 Open-World Ground textures for
## res://src/environment/open_world_ground.gdshader:
##   1. biome_splat_tex (RGBA8): R=asphalt roads, G=cobblestone/plaza, B=frozen canal/pond, A=park/snow apron
##   2. road_curb_sdf_tex (RG8): R=signed distance to road/sidewalk curb (0.5=edge), G=canal/pond shore SDF
##   3. surface_detail_atlas (RGBA8, 128x128): repeating grain/cobble/ice/sparkle detail

const DEFAULT_MAP_RES: int = 512
const DETAIL_ATLAS_RES: int = 128
const SHADER_PATH: String = "res://src/environment/open_world_ground.gdshader"

const POND_CENTER: Vector2 = Vector2(-36.0, -6.0)
const POND_RADII: Vector2 = Vector2(12.0, 22.0)
const ROUNDABOUT_CENTER: Vector2 = Vector2(18.0, -32.0)


static func generate_biome_splat_image(resolution: int = DEFAULT_MAP_RES) -> Image:
	var res: int = maxi(resolution, 32)
	var img := Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
	for py in range(res):
		var wz: float = WorldDistricts.WORLD_MIN_Z + ((float(py) + 0.5) / float(res)) * WorldDistricts.WORLD_DEPTH_M
		for px in range(res):
			var wx: float = WorldDistricts.WORLD_MIN_X + ((float(px) + 0.5) / float(res)) * WorldDistricts.WORLD_WIDTH_M
			img.set_pixel(px, py, _sample_biome_weights(wx, wz))
	return img


static func generate_road_curb_sdf_image(resolution: int = DEFAULT_MAP_RES) -> Image:
	var res: int = maxi(resolution, 32)
	var img := Image.create_empty(res, res, false, Image.FORMAT_RG8)
	for py in range(res):
		var wz: float = WorldDistricts.WORLD_MIN_Z + ((float(py) + 0.5) / float(res)) * WorldDistricts.WORLD_DEPTH_M
		for px in range(res):
			var wx: float = WorldDistricts.WORLD_MIN_X + ((float(px) + 0.5) / float(res)) * WorldDistricts.WORLD_WIDTH_M
			var road_d: float = _signed_dist_to_roads(wx, wz)
			var shore_d: float = _signed_dist_to_water(wx, wz)
			var r_val: float = clampf(0.5 + road_d / 6.0, 0.0, 1.0)
			var g_val: float = clampf(0.5 + shore_d / 6.0, 0.0, 1.0)
			img.set_pixel(px, py, Color(r_val, g_val, 0.0, 1.0))
	return img


static func generate_surface_detail_atlas(resolution: int = DETAIL_ATLAS_RES) -> Image:
	var res: int = maxi(resolution, 32)
	var img := Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
	for py in range(res):
		for px in range(res):
			var h1: float = _hash2d(px, py)
			var h2: float = _hash2d(px + 137, py + 291)
			var cell_x: int = px % 16
			var cell_y: int = py % 16
			var row_offset: int = 8 if ((py / 16) % 2 == 1) else 0
			var cx: int = (px + row_offset) % 16
			var is_mortar: bool = (cx <= 1 or cell_y <= 1)
			var cobble_v: float = 0.25 if is_mortar else (0.72 + 0.24 * _hash2d(px / 16, py / 16))
			var diag1: int = abs((px + py) % 32 - 16)
			var diag2: int = abs((px * 2 - py + 128) % 48 - 24)
			var ice_crack: float = 1.0 if (diag1 == 0 or diag2 == 0) else (0.18 * h2)
			var sparkle: float = 0.92 if h2 > 0.96 else (0.45 + 0.25 * h1)
			img.set_pixel(px, py, Color(0.35 + 0.55 * h1, cobble_v, ice_crack, sparkle))
	return img


static func build_ground_material(resolution: int = DEFAULT_MAP_RES) -> ShaderMaterial:
	var shader: Shader = load(SHADER_PATH) as Shader
	var mat := ShaderMaterial.new()
	if shader != null:
		mat.shader = shader
	var splat_tex := ImageTexture.create_from_image(generate_biome_splat_image(resolution))
	var sdf_tex := ImageTexture.create_from_image(generate_road_curb_sdf_image(resolution))
	var detail_tex := ImageTexture.create_from_image(generate_surface_detail_atlas(DETAIL_ATLAS_RES))
	mat.set_shader_parameter("biome_splat_tex", splat_tex)
	mat.set_shader_parameter("road_curb_sdf_tex", sdf_tex)
	mat.set_shader_parameter("surface_detail_atlas", detail_tex)
	mat.set_shader_parameter("world_min_xz", Vector2(WorldDistricts.WORLD_MIN_X, WorldDistricts.WORLD_MIN_Z))
	mat.set_shader_parameter("world_size_xz", Vector2(WorldDistricts.WORLD_WIDTH_M, WorldDistricts.WORLD_DEPTH_M))
	return mat


static func _is_on_bridge(wx: float, wz: float) -> bool:
	if absf(wx - (-36.0)) <= 7.0:
		if absf(wz - 0.0) <= 4.0 or absf(wz - (-56.0)) <= 4.0 or absf(wz - 26.0) <= 2.8:
			return true
	return false


static func _sample_biome_weights(wx: float, wz: float) -> Color:
	var on_bridge: bool = _is_on_bridge(wx, wz)
	var water_d: float = _signed_dist_to_water(wx, wz)
	if water_d < 0.0 and not on_bridge:
		return Color(0.0, 0.05, 0.92, 0.03)

	if on_bridge:
		return Color(0.15, 0.80, 0.0, 0.05)

	# Market Square inner civic plaza (D3 roundabout island)
	var rb_dist: float = Vector2(wx - ROUNDABOUT_CENTER.x, wz - ROUNDABOUT_CENTER.y).length()
	if rb_dist <= 6.2:
		return Color(0.05, 0.88, 0.0, 0.07)

	# D0 Courtyard apron & D0b Lantern Alley & D1 Bakery Row cobblestone
	var road_d: float = _signed_dist_to_roads(wx, wz)
	if road_d <= 0.0:
		# Cobblestone alleys & historic town streets
		if (wx >= 10.0 and wx <= 48.0 and absf(wz) <= 4.2) or (wx >= -10.0 and wx <= 48.0 and absf(wz - 26.0) <= 3.2):
			return Color(0.12, 0.84, 0.0, 0.04)
		# Main asphalt roads, depot apron, roundabout ring
		return Color(0.88, 0.08, 0.0, 0.04)

	# District-specific ground aprons outside roadbeds
	var d_id: StringName = WorldDistricts.get_district_at(Vector3(wx, 0.0, wz)).get("id", &"D0") as StringName
	match d_id:
		&"D0":
			return Color(0.10, 0.72, 0.0, 0.18)
		&"D0b", &"D1", &"D3":
			return Color(0.12, 0.62, 0.0, 0.26)
		&"D5":
			# Municipal Depot concrete apron
			if wx >= -88.0 and wx <= 40.0 and wz >= 48.0 and wz <= 74.0:
				return Color(0.72, 0.18, 0.0, 0.10)
			return Color(0.45, 0.20, 0.0, 0.35)
		&"D6":
			return Color(0.32, 0.28, 0.0, 0.40)
		&"D2", &"D4", &"D7", &"D8":
			return Color(0.0, 0.08, 0.0, 0.92)
		_:
			return Color(0.0, 0.10, 0.0, 0.90)


static func _sd_box(p: Vector2, center: Vector2, half_ext: Vector2) -> float:
	var q: Vector2 = Vector2(absf(p.x - center.x), absf(p.y - center.y)) - half_ext
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


static func _signed_dist_to_roads(wx: float, wz: float) -> float:
	var p := Vector2(wx, wz)
	var d: float = 999.0
	# 1. Central N-S Main Avenue (X=0, width 8.0m -> half 4.0)
	d = minf(d, _sd_box(p, Vector2(0.0, -20.0), Vector2(4.0, 84.0)))
	# 2. Grand E-W Boulevard & D0b Lantern Alley (Z=0, width 7.0m -> half 3.5)
	d = minf(d, _sd_box(p, Vector2(0.0, 0.0), Vector2(88.0, 3.5)))
	# 3. South Depot Parkway (Z=44, width 8.0m -> half 4.0)
	d = minf(d, _sd_box(p, Vector2(-2.0, 44.0), Vector2(86.0, 4.0)))
	# 4. North Fairway Road (Z=-56, width 7.0m -> half 3.5)
	d = minf(d, _sd_box(p, Vector2(0.0, -56.0), Vector2(88.0, 3.5)))
	# 5. East Chalet Spine (X=48, width 6.5m -> half 3.25)
	d = minf(d, _sd_box(p, Vector2(48.0, -20.0), Vector2(3.25, 84.0)))
	# 6. D1 Bakery Row Cross-Street (Z=26) & N-S connector (X=24)
	d = minf(d, _sd_box(p, Vector2(19.0, 26.0), Vector2(29.0, 2.8)))
	d = minf(d, _sd_box(p, Vector2(24.0, 26.0), Vector2(2.8, 18.0)))
	# 7. D3 Market Square Roundabout ring (center (18,-32), R in [6.0, 12.0]) + spokes
	var rb_r: float = (p - ROUNDABOUT_CENTER).length()
	var rb_ring: float = absf(rb_r - 9.0) - 3.0
	d = minf(d, rb_ring)
	d = minf(d, _sd_box(p, Vector2(18.0, -32.0), Vector2(30.0, 3.0)))
	d = minf(d, _sd_box(p, Vector2(18.0, -32.0), Vector2(3.0, 24.0)))
	# 8. D2 Pine Park Loop footpaths (width 3.5m -> half 1.75)
	d = minf(d, _sd_box(p, Vector2(-56.0, -4.0), Vector2(1.75, 40.0)))
	d = minf(d, _sd_box(p, Vector2(-16.0, -4.0), Vector2(1.75, 40.0)))
	d = minf(d, _sd_box(p, Vector2(-36.0, -44.0), Vector2(20.0, 1.75)))
	d = minf(d, _sd_box(p, Vector2(-36.0, 36.0), Vector2(20.0, 1.75)))
	# 9. D8 West Pine Forest trails (Z=-24, +24)
	d = minf(d, _sd_box(p, Vector2(-78.0, -24.0), Vector2(16.0, 2.0)))
	d = minf(d, _sd_box(p, Vector2(-78.0, 24.0), Vector2(16.0, 2.0)))
	# 10. D6 Industrial Quarry & Cable-Car Road (Z=-84, X=72)
	d = minf(d, _sd_box(p, Vector2(49.0, -84.0), Vector2(39.0, 3.0)))
	d = minf(d, _sd_box(p, Vector2(72.0, -70.0), Vector2(3.0, 16.0)))
	# 11. D7 Observatory Hill Approach Road
	d = minf(d, _sd_box(p, Vector2(-42.0, -72.0), Vector2(32.0, 2.8)))
	d = minf(d, _sd_box(p, Vector2(-48.0, -88.0), Vector2(14.0, 10.0)))
	# 12. D5 Municipal Depot Yard apron
	d = minf(d, _sd_box(p, Vector2(-24.0, 58.0), Vector2(64.0, 10.0)))
	return d


static func _signed_dist_to_water(wx: float, wz: float) -> float:
	# Main elliptical pond in D2 + North/South canal arms
	var nx: float = (wx - POND_CENTER.x) / POND_RADII.x
	var nz: float = (wz - POND_CENTER.y) / POND_RADII.y
	var ellipse_d: float = (sqrt(nx * nx + nz * nz) - 1.0) * minf(POND_RADII.x, POND_RADII.y)
	var canal_d: float = _sd_box(Vector2(wx, wz), Vector2(-36.0, -6.0), Vector2(4.0, 50.0))
	return minf(ellipse_d, canal_d)


static func _hash2d(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) ^ (x * 1274126177)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFF) / 65535.0
