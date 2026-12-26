class_name SnowBlanketRenderer
extends Node3D
## Single-draw-call deformable heightmap snow blanket renderer backed by PackedByteArray + RGBA8 ImageTexture (GL Compatibility safe).

const SHADER_PATH: String = "res://src/snow/snow_blanket.gdshader"

var _grid: SnowGridData = null
var _mesh_instance: MeshInstance3D = null
var _image: Image = null
var _pixel_bytes: PackedByteArray = PackedByteArray()
var _texture: ImageTexture = null
var _shader_mat: ShaderMaterial = null
var _highlight_active: bool = false
var _sync_count: int = 0


func build(grid_data: SnowGridData) -> void:
	_clear_mesh()
	_grid = grid_data
	if _grid == null:
		return

	var w: int = _grid.width
	var h: int = _grid.height
	var world_sz: Vector2 = _grid.get_world_size()

	_pixel_bytes = PackedByteArray()
	_pixel_bytes.resize(w * h * 4)
	_image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	_write_rect_to_image(Rect2i(0, 0, w, h))
	_texture = ImageTexture.create_from_image(_image)

	var plane := PlaneMesh.new()
	plane.size = world_sz
	plane.subdivide_width = clampi(w / 2, 1, 80)
	plane.subdivide_depth = clampi(h / 2, 1, 64)

	var shader: Shader = load(SHADER_PATH) as Shader
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = shader
	_shader_mat.set_shader_parameter("snow_map", _texture)
	_shader_mat.set_shader_parameter("texel_size", Vector2(1.0 / float(w), 1.0 / float(h)))
	_shader_mat.set_shader_parameter("world_size", world_sz)
	_shader_mat.set_shader_parameter("max_snow_height", _grid.config.max_height)
	_shader_mat.set_shader_parameter("berm_height", _grid.config.berm_max_height)
	_shader_mat.set_shader_parameter("highlight_active", 0.0)
	_shader_mat.set_shader_parameter("loose_color", _grid.config.loose_color)
	_shader_mat.set_shader_parameter("shadow_color", _grid.config.shadow_color)
	_shader_mat.set_shader_parameter("crust_color", _grid.config.crust_color)
	_shader_mat.set_shader_parameter("highlight_color", _grid.config.highlight_color)

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "SnowBlanketMesh"
	_mesh_instance.mesh = plane
	_mesh_instance.material_override = _shader_mat
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.position = Vector3(0.0, 0.015, 0.0)
	add_child(_mesh_instance)

	_grid.clear_dirty()
	_highlight_active = _grid.is_last_five_active()
	_shader_mat.set_shader_parameter("highlight_active", 1.0 if _highlight_active else 0.0)
	_sync_count = 1


func sync_dirty() -> bool:
	if _grid == null or _image == null or _texture == null or _shader_mat == null:
		return false

	var should_highlight: bool = _grid.is_last_five_active()
	if should_highlight != _highlight_active:
		_highlight_active = should_highlight
		_shader_mat.set_shader_parameter("highlight_active", 1.0 if _highlight_active else 0.0)

	if not _grid.is_dirty():
		return false

	var dirty_rect: Rect2i = _grid.get_dirty_rect()
	_write_rect_to_image(dirty_rect)
	_texture.update(_image)
	_grid.clear_dirty()
	_sync_count += 1
	return true


func get_sync_count() -> int:
	return _sync_count


func get_texture_size() -> Vector2i:
	if _image == null:
		return Vector2i.ZERO
	return Vector2i(_image.get_width(), _image.get_height())


func _write_rect_to_image(rect: Rect2i) -> void:
	var w: int = _grid.width
	var h_max: int = _grid.height
	var min_x: int = clampi(rect.position.x, 0, w - 1)
	var min_z: int = clampi(rect.position.y, 0, h_max - 1)
	var max_x: int = clampi(rect.position.x + rect.size.x - 1, 0, w - 1)
	var max_z: int = clampi(rect.position.y + rect.size.y - 1, 0, h_max - 1)

	var types: PackedByteArray = _grid.types
	var heights: PackedFloat32Array = _grid.heights
	var berms: PackedFloat32Array = _grid.berms

	for cz in range(min_z, max_z + 1):
		var row_off: int = cz * w
		for cx in range(min_x, max_x + 1):
			var idx: int = row_off + cx
			var ctype: int = types[idx]
			var cell_h: float = heights[idx]
			var r_byte: int = 0
			var g_byte: int = 0
			if ctype == SnowGridData.CELL_LOOSE:
				r_byte = int(clampf(cell_h * 170.0, 0.0, 255.0))
			elif ctype == SnowGridData.CELL_CRUST:
				g_byte = int(clampf(cell_h * 255.0, 0.0, 255.0))
			var b_byte: int = int(clampf(berms[idx] * 255.0, 0.0, 255.0))
			var p_off: int = idx * 4
			_pixel_bytes[p_off] = r_byte
			_pixel_bytes[p_off + 1] = g_byte
			_pixel_bytes[p_off + 2] = b_byte
			_pixel_bytes[p_off + 3] = 255

	_image.set_data(w, h_max, false, Image.FORMAT_RGBA8, _pixel_bytes)


func _clear_mesh() -> void:
	if is_instance_valid(_mesh_instance):
		_mesh_instance.queue_free()
	_mesh_instance = null
	_image = null
	_pixel_bytes = PackedByteArray()
	_texture = null
	_shader_mat = null
