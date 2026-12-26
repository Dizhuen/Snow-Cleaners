class_name WorldSurfaceMaps
extends RefCounted
## Generates world-space biome_splat_tex, road_curb_sdf_tex, and surface_detail_atlas
## directly from WorldDistricts for open_world_ground.gdshader without external texture bloat.

const DEFAULT_MAP_RES: int = 256
const DETAIL_ATLAS_RES: int = 128


static func build_ground_material(map_res: int = DEFAULT_MAP_RES) -> ShaderMaterial:
	var shader: Shader = load("res://src/environment/open_world_ground.gdshader") as Shader
	var mat := ShaderMaterial.new()
	if shader != null:
		mat.shader = shader
	mat.set_shader_parameter("world_min_xz", Vector2(WorldDistricts.WORLD_MIN_X, WorldDistricts.WORLD_MIN_Z))
	mat.set_shader_parameter("world_size_xz", Vector2(WorldDistricts.WORLD_WIDTH_M, WorldDistricts.WORLD_DEPTH_M))
	mat.set_shader_parameter("biome_splat_tex", create_biome_splat_texture(map_res))
	mat.set_shader_parameter("road_curb_sdf_tex", create_road_curb_sdf_texture(map_res))
	mat.set_shader_parameter("surface_detail_atlas", create_detail_atlas_texture(DETAIL_ATLAS_RES))
	return mat


static func create_biome_splat_texture(res: int = DEFAULT_MAP_RES) -> ImageTexture:
	var img := Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
	var pond_center := Vector2(-36.0, -6.0)
	var pond_radii := Vector2(18.0, 26.0)

	for py in range(res):
		var vz: float = WorldDistricts.WORLD_MIN_Z + (float(py) + 0.5) / float(res) * WorldDistricts.WORLD_DEPTH_M
		for px in range(res):
			var vx: float = WorldDistricts.WORLD_MIN_X + (float(px) + 0.5) / float(res) * WorldDistricts.WORLD_WIDTH_M
			var d: Dictionary = WorldDistricts.get_district_at(Vector3(vx, 0.0, vz))
			var did: StringName = d.get("id", &"")

			# R = asphalt, G = cobble/plaza, B = frozen pond ice, A = park/apron
			var r: float = 0.0
			var g: float = 0.0
			var b: float = 0.0
			var a: float = 1.0

			if did == &"D0" or did == &"D5":
				r = 1.0
				a = 0.0
			elif did == &"D0b" or did == &"D1" or did == &"D3":
				g = 1.0
				a = 0.0
			elif did == &"D2":
				var norm_p := Vector2((vx - pond_center.x) / pond_radii.x, (vz - pond_center.y) / pond_radii.y)
				if norm_p.length_squared() <= 1.0:
					b = 1.0
					a = 0.0
				else:
					a = 1.0
			elif did == &"D4" or did == &"D6":
				r = 0.55
				g = 0.45
				a = 0.0
			elif did == &"D7" or did == &"D8":
				a = 1.0

			img.set_pixel(px, py, Color(r, g, b, a))
	return ImageTexture.create_from_image(img)


static func create_road_curb_sdf_texture(res: int = DEFAULT_MAP_RES) -> ImageTexture:
	var img := Image.create_empty(res, res, false, Image.FORMAT_RG8)
	var pond_center := Vector2(-36.0, -6.0)
	var pond_radii := Vector2(18.0, 26.0)

	for py in range(res):
		var vz: float = WorldDistricts.WORLD_MIN_Z + (float(py) + 0.5) / float(res) * WorldDistricts.WORLD_DEPTH_M
		for px in range(res):
			var vx: float = WorldDistricts.WORLD_MIN_X + (float(px) + 0.5) / float(res) * WorldDistricts.WORLD_WIDTH_M
			# Signed distance to major N-S (X=0) and E-W (Z=0, Z=44, Z=-56) avenues
			var d_road_x: float = absf(vx) - 4.0
			var d_road_z: float = minf(absf(vz), minf(absf(vz - 44.0), absf(vz + 56.0))) - 4.0
			var road_sdf: float = clampf(0.5 + minf(d_road_x, d_road_z) * 0.04, 0.0, 1.0)

			var norm_p := Vector2((vx - pond_center.x) / pond_radii.x, (vz - pond_center.y) / pond_radii.y)
			var shore_sdf: float = clampf(0.5 + (norm_p.length() - 1.0) * 0.5, 0.0, 1.0)
			img.set_pixel(px, py, Color(road_sdf, shore_sdf, 0.0, 1.0))
	return ImageTexture.create_from_image(img)


static func create_detail_atlas_texture(res: int = DETAIL_ATLAS_RES) -> ImageTexture:
	var img := Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
	for py in range(res):
		for px in range(res):
			var h1: float = float(((px * 374761393 + py * 668265263) ^ (px * py)) & 255) / 255.0
			var row: int = int(floor(float(py) / 16.0))
			var col_off: int = (row & 1) * 8
			var mortar_x: bool = ((px + col_off) % 16) == 0
			var mortar_y: bool = (py % 16) == 0
			var cobble: float = 0.25 if (mortar_x or mortar_y) else (0.78 + h1 * 0.22)
			var ice_crack: float = 1.0 if ((px * 3 + py * 5) % 47 == 0) else (0.15 + h1 * 0.15)
			img.set_pixel(px, py, Color(h1, cobble, ice_crack, h1))
	return ImageTexture.create_from_image(img)
