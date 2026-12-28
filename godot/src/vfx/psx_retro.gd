class_name PsxRetro
extends RefCounted
## Applies adaptive per-object PlayStation 1 (PSX) ShaderMaterials to imported GLB hierarchies
## while preserving albedo textures, colors, alpha scissor, roughness, metallic, and emission.

const PSX_LIT_SHADER: Shader = preload("res://src/vfx/psx_lit.gdshader")


static func apply_to_node(
	root: Node,
	texel_res: float = 192.0,
	affine_blend: float = 0.28,
	vertex_snap: Vector2 = Vector2(320.0, 180.0),
	skip_names: PackedStringArray = PackedStringArray()
) -> void:
	if root == null or PSX_LIT_SHADER == null:
		return
	var cache: Dictionary = {}
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var cur: Node = queue.pop_front()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var skip: bool = false
			for sn in skip_names:
				if mi.name == sn:
					skip = true
					break
			if not skip and mi.mesh != null:
				_convert_mesh_surfaces(mi, texel_res, affine_blend, vertex_snap, cache)
		for child in cur.get_children():
			queue.append(child)


static func apply_world_psx(world_root: Node) -> void:
	if world_root == null or PSX_LIT_SHADER == null:
		return
	var cache: Dictionary = {}
	var queue: Array[Node] = [world_root]
	while not queue.is_empty():
		var cur: Node = queue.pop_front()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var nl: String = mi.name.to_lower()
			if "colonly" in nl or mi.mesh == null:
				continue
			if "horizon" in nl or "wire" in nl or "garland" in nl:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var texel_res: float = 72.0
			var affine: float = 0.34
			var snap := Vector2(220.0, 124.0)
			if "pine" in nl or "birch" in nl or "bush" in nl or "rock" in nl or "snowbank" in nl:
				texel_res = 58.0
				affine = 0.28
			elif "townhouse" in nl or "bakery" in nl or "turret" in nl or "chalet" in nl or "garage" in nl or "lighthouse" in nl or "lodge" in nl or "row" in nl or "hall" in nl or "observatory" in nl or "terracotta" in nl or "slate" in nl or "stall" in nl:
				texel_res = 96.0
				affine = 0.34
				snap = Vector2(240.0, 135.0)
			elif "horizon" in nl:
				texel_res = 48.0
				affine = 0.18
			_convert_mesh_surfaces(mi, texel_res, affine, snap, cache)
		for child in cur.get_children():
			queue.append(child)


static func _convert_mesh_surfaces(
	mi: MeshInstance3D,
	texel_res: float,
	affine_blend: float,
	vertex_snap: Vector2,
	cache: Dictionary
) -> void:
	var surf_count: int = mi.mesh.get_surface_count()
	for s in range(surf_count):
		var orig: Material = mi.get_active_material(s)
		var std: StandardMaterial3D = orig as StandardMaterial3D
		if std == null:
			continue
		var key: String = "%d_%.0f_%.2f_%.0f" % [std.get_rid().get_id(), texel_res, affine_blend, vertex_snap.x]
		var smat: ShaderMaterial = cache.get(key, null) as ShaderMaterial
		if smat == null:
			smat = ShaderMaterial.new()
			smat.shader = PSX_LIT_SHADER
			smat.set_shader_parameter("albedo_color", std.albedo_color)
			if std.albedo_texture != null:
				smat.set_shader_parameter("albedo_tex", std.albedo_texture)
				smat.set_shader_parameter("use_albedo_tex", true)
			var is_alpha: bool = (
				std.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				or std.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			)
			smat.set_shader_parameter("use_alpha_scissor", is_alpha)
			smat.set_shader_parameter("roughness_val", std.roughness)
			smat.set_shader_parameter("metallic_val", std.metallic)
			if std.emission_enabled:
				if std.emission_texture != null:
					smat.set_shader_parameter("emission_tex", std.emission_texture)
					smat.set_shader_parameter("use_emission_tex", true)
					smat.set_shader_parameter("emission_color", std.emission)
					smat.set_shader_parameter("emission_energy", minf(std.emission_energy_multiplier, 1.35))
				elif std.emission.get_luminance() > 0.02:
					smat.set_shader_parameter("emission_color", std.emission)
					smat.set_shader_parameter("emission_energy", minf(std.emission_energy_multiplier, 1.2))
			smat.set_shader_parameter("psx_texel_res", texel_res)
			smat.set_shader_parameter("psx_affine_blend", affine_blend)
			smat.set_shader_parameter("psx_vertex_snap", vertex_snap)
			cache[key] = smat
		mi.set_surface_override_material(s, smat)
