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
				var surf_count: int = mi.mesh.get_surface_count()
				for s in range(surf_count):
					var orig: Material = mi.get_active_material(s)
					var std: StandardMaterial3D = orig as StandardMaterial3D
					if std == null:
						continue
					var smat := ShaderMaterial.new()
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
						smat.set_shader_parameter("emission_color", std.emission)
						smat.set_shader_parameter("emission_energy", std.emission_energy_multiplier)
					smat.set_shader_parameter("psx_texel_res", texel_res)
					smat.set_shader_parameter("psx_affine_blend", affine_blend)
					smat.set_shader_parameter("psx_vertex_snap", vertex_snap)
					mi.set_surface_override_material(s, smat)
		for child in cur.get_children():
			queue.append(child)
