class_name SnowBlanketRenderer
extends Node3D
## Open-world chunked deformable snow blanket renderer:
## - Splits any map size into 64x64-cell (8m x 8m) chunks with 1-texel border padding (66x66 = 17.4 KB/chunk)
## - O(1) localized GPU texture uploads (only modified chunks update)
## - Automatic zero-cost hiding of completely cleared chunks
## - Decoupled high-res per-pixel heightmap (0.125m/texel) + lean vertex mesh LOD (24x24 near, 10x10 far)

const SHADER_PATH: String = "res://src/snow/snow_blanket.gdshader"
const CHUNK_CELLS: int = SnowGridData.CHUNK_SIZE_CELLS
const MESH_SUBDIV_HI: int = 48
const MESH_SUBDIV_LOD: int = 20


class SnowChunk extends RefCounted:
	var coord: Vector2i = Vector2i.ZERO
	var start_x: int = 0
	var start_z: int = 0
	var cells_w: int = 0
	var cells_h: int = 0
	var tex_w: int = 0
	var tex_h: int = 0
	var world_center: Vector3 = Vector3.ZERO
	var is_full_chunk: bool = true
	var has_snow: bool = true
	var in_range: bool = true
	var using_lod: bool = false
	var mesh_instance: MeshInstance3D = null
	var image: Image = null
	var pixel_bytes: PackedByteArray = PackedByteArray()
	var texture: ImageTexture = null
	var material: ShaderMaterial = null


var _grid: SnowGridData = null
var _shader: Shader = null
var _chunks: Dictionary = {} # Vector2i -> SnowChunk
var _chunk_list: Array[SnowChunk] = []
var _shared_mesh_hi: PlaneMesh = null
var _shared_mesh_lod: PlaneMesh = null
var _highlight_active: bool = false
var _sync_count: int = 0
var _last_updated_chunks: int = 0


func build(grid_data: SnowGridData) -> void:
	_clear_chunks()
	_grid = grid_data
	if _grid == null:
		return

	_shader = load(SHADER_PATH) as Shader
	var cell_sz: float = _grid.config.cell_size
	var full_world_sz: float = float(CHUNK_CELLS) * cell_sz

	# Shared lean vertex meshes (per-pixel normals & bevels come from full 66x66 texture)
	_shared_mesh_hi = PlaneMesh.new()
	_shared_mesh_hi.size = Vector2(full_world_sz, full_world_sz)
	_shared_mesh_hi.subdivide_width = MESH_SUBDIV_HI
	_shared_mesh_hi.subdivide_depth = MESH_SUBDIV_HI

	_shared_mesh_lod = PlaneMesh.new()
	_shared_mesh_lod.size = Vector2(full_world_sz, full_world_sz)
	_shared_mesh_lod.subdivide_width = MESH_SUBDIV_LOD
	_shared_mesh_lod.subdivide_depth = MESH_SUBDIV_LOD

	var chunk_grid: Vector2i = _grid.get_chunk_grid_size()
	var origin: Vector2 = -_grid.get_world_size() * 0.5
	_highlight_active = _grid.is_last_five_active()

	for cz in range(chunk_grid.y):
		var start_z: int = cz * CHUNK_CELLS
		var cells_h: int = mini(CHUNK_CELLS, _grid.height - start_z)
		for cx in range(chunk_grid.x):
			var start_x: int = cx * CHUNK_CELLS
			var cells_w: int = mini(CHUNK_CELLS, _grid.width - start_x)
			var chunk := _create_chunk(Vector2i(cx, cz), start_x, start_z, cells_w, cells_h, cell_sz, origin)
			_write_chunk_texture(chunk)
			chunk.texture = ImageTexture.create_from_image(chunk.image)
			chunk.material.set_shader_parameter("snow_map", chunk.texture)
			_update_chunk_visibility(chunk)
			_chunks[chunk.coord] = chunk
			_chunk_list.append(chunk)

	_grid.clear_dirty()
	_sync_count = 1
	_last_updated_chunks = _chunk_list.size()


func sync_dirty() -> bool:
	if _grid == null or _chunk_list.is_empty():
		return false

	var should_highlight: bool = _grid.is_last_five_active()
	if should_highlight != _highlight_active:
		_highlight_active = should_highlight
		var hl_val: float = 1.0 if _highlight_active else 0.0
		for chunk in _chunk_list:
			if chunk.material != null:
				chunk.material.set_shader_parameter("highlight_active", hl_val)

	if not _grid.is_dirty():
		_last_updated_chunks = 0
		return false

	var dirty_coords: Array[Vector2i] = _grid.get_dirty_chunks()
	var updated_count: int = 0
	for coord in dirty_coords:
		var chunk: SnowChunk = _chunks.get(coord, null) as SnowChunk
		if chunk == null:
			continue
		_write_chunk_texture(chunk)
		chunk.texture.update(chunk.image)
		_update_chunk_visibility(chunk)
		updated_count += 1

	_grid.clear_dirty()
	_last_updated_chunks = updated_count
	if updated_count > 0:
		_sync_count += 1
		return true
	return false


func update_streaming_focus(focus_pos: Vector3, active_radius: float = 26.0, lod_radius: float = 15.0) -> void:
	## Open-world distance culling & mesh LOD switching around the active camera/player position.
	if _chunk_list.is_empty():
		return
	var active_sq: float = active_radius * active_radius
	var lod_sq: float = lod_radius * lod_radius
	for chunk in _chunk_list:
		var dx: float = chunk.world_center.x - focus_pos.x
		var dz: float = chunk.world_center.z - focus_pos.z
		var dsq: float = dx * dx + dz * dz
		chunk.in_range = dsq <= active_sq
		if chunk.is_full_chunk and chunk.mesh_instance != null:
			var want_lod: bool = dsq > lod_sq
			if want_lod != chunk.using_lod:
				chunk.using_lod = want_lod
				chunk.mesh_instance.mesh = _shared_mesh_lod if want_lod else _shared_mesh_hi
		_update_chunk_visibility(chunk)


func get_sync_count() -> int:
	return _sync_count


func get_texture_size() -> Vector2i:
	if _grid == null:
		return Vector2i.ZERO
	return Vector2i(_grid.width, _grid.height)


func get_chunk_count() -> int:
	return _chunk_list.size()


func get_visible_chunk_count() -> int:
	var cnt: int = 0
	for chunk in _chunk_list:
		if chunk.mesh_instance != null and chunk.mesh_instance.visible:
			cnt += 1
	return cnt


func get_last_updated_chunk_count() -> int:
	return _last_updated_chunks


func _create_chunk(
	coord: Vector2i,
	start_x: int,
	start_z: int,
	cells_w: int,
	cells_h: int,
	cell_sz: float,
	origin: Vector2
) -> SnowChunk:
	var chunk := SnowChunk.new()
	chunk.coord = coord
	chunk.start_x = start_x
	chunk.start_z = start_z
	chunk.cells_w = cells_w
	chunk.cells_h = cells_h
	# +2 texels (1-texel border padding on each side) for seamless chunk boundaries
	chunk.tex_w = cells_w + 2
	chunk.tex_h = cells_h + 2
	chunk.is_full_chunk = (cells_w == CHUNK_CELLS and cells_h == CHUNK_CELLS)

	chunk.pixel_bytes = PackedByteArray()
	chunk.pixel_bytes.resize(chunk.tex_w * chunk.tex_h * 4)
	chunk.image = Image.create(chunk.tex_w, chunk.tex_h, false, Image.FORMAT_RGBA8)

	var world_w: float = float(cells_w) * cell_sz
	var world_h: float = float(cells_h) * cell_sz
	chunk.world_center = Vector3(
		origin.x + (float(start_x) + float(cells_w) * 0.5) * cell_sz,
		0.015,
		origin.y + (float(start_z) + float(cells_h) * 0.5) * cell_sz
	)

	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("texel_size", Vector2(1.0 / float(chunk.tex_w), 1.0 / float(chunk.tex_h)))
	mat.set_shader_parameter("chunk_world_size", Vector2(world_w, world_h))
	mat.set_shader_parameter("uv_remap", Vector4(
		float(cells_w) / float(chunk.tex_w),
		float(cells_h) / float(chunk.tex_h),
		1.0 / float(chunk.tex_w),
		1.0 / float(chunk.tex_h)
	))
	mat.set_shader_parameter("max_snow_height", _grid.config.max_height)
	mat.set_shader_parameter("berm_height", _grid.config.berm_max_height)
	mat.set_shader_parameter("highlight_active", 1.0 if _highlight_active else 0.0)
	mat.set_shader_parameter("loose_color", _grid.config.loose_color)
	mat.set_shader_parameter("shadow_color", _grid.config.shadow_color)
	mat.set_shader_parameter("crust_color", _grid.config.crust_color)
	mat.set_shader_parameter("highlight_color", _grid.config.highlight_color)
	chunk.material = mat

	var mesh_res: PlaneMesh = _shared_mesh_hi
	if not chunk.is_full_chunk:
		mesh_res = PlaneMesh.new()
		mesh_res.size = Vector2(world_w, world_h)
		mesh_res.subdivide_width = clampi(int(round(float(cells_w) * float(MESH_SUBDIV_HI) / float(CHUNK_CELLS))), 6, MESH_SUBDIV_HI)
		mesh_res.subdivide_depth = clampi(int(round(float(cells_h) * float(MESH_SUBDIV_HI) / float(CHUNK_CELLS))), 6, MESH_SUBDIV_HI)

	var mi := MeshInstance3D.new()
	mi.name = "SnowChunk_%d_%d" % [coord.x, coord.y]
	mi.mesh = mesh_res
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = chunk.world_center
	add_child(mi)
	chunk.mesh_instance = mi
	return chunk


func _write_chunk_texture(chunk: SnowChunk) -> void:
	var gw: int = _grid.width
	var gh: int = _grid.height
	var types: PackedByteArray = _grid.types
	var heights: PackedFloat32Array = _grid.heights
	var berms: PackedFloat32Array = _grid.berms
	var bytes: PackedByteArray = chunk.pixel_bytes
	var tw: int = chunk.tex_w
	var th: int = chunk.tex_h
	var sx: int = chunk.start_x
	var sz: int = chunk.start_z
	var any_snow: bool = false

	for tz in range(th):
		var gz: int = clampi(sz + tz - 1, 0, gh - 1)
		var g_row: int = gz * gw
		var t_row: int = tz * tw
		for tx in range(tw):
			var gx: int = clampi(sx + tx - 1, 0, gw - 1)
			var g_idx: int = g_row + gx
			var ctype: int = types[g_idx]
			var cell_h: float = heights[g_idx]
			var r_byte: int = 0
			var g_byte: int = 0
			if ctype == SnowGridData.CELL_LOOSE:
				r_byte = int(clampf(cell_h * 170.0, 0.0, 255.0))
			elif ctype == SnowGridData.CELL_CRUST:
				g_byte = int(clampf(cell_h * 255.0, 0.0, 255.0))
			var b_byte: int = int(clampf(berms[g_idx] * 255.0, 0.0, 255.0))
			if (r_byte > 0 or g_byte > 0 or b_byte > 0) and tx >= 1 and tx <= chunk.cells_w and tz >= 1 and tz <= chunk.cells_h:
				any_snow = true
			var p_off: int = (t_row + tx) * 4
			bytes[p_off] = r_byte
			bytes[p_off + 1] = g_byte
			bytes[p_off + 2] = b_byte
			bytes[p_off + 3] = 255

	chunk.has_snow = any_snow
	chunk.image.set_data(tw, th, false, Image.FORMAT_RGBA8, bytes)


func _update_chunk_visibility(chunk: SnowChunk) -> void:
	if chunk.mesh_instance != null:
		chunk.mesh_instance.visible = chunk.has_snow and chunk.in_range


func _clear_chunks() -> void:
	for chunk in _chunk_list:
		if chunk.mesh_instance != null and is_instance_valid(chunk.mesh_instance):
			chunk.mesh_instance.queue_free()
	_chunks.clear()
	_chunk_list.clear()
	_shared_mesh_hi = null
	_shared_mesh_lod = null
