class_name SnowBlanketRenderer
extends Node3D
## Primitive zero-shader snow renderer (pure StandardMaterial3D + 2-triangle PlaneMesh):
## - NO custom shaders, NO detail textures, NO procedural noise, NO vertex displacement.
## - 3-tier power-of-two nested clipmap:
##     LocalSnowSheet:     64x64 cells (16x16 m) @ 4x4 = 256x256 POT (16 texels/m, native C++ bicubic sub-rect upscale)
##     ActiveSnowSheet:    256x256 cells (64x64 m) @ 1x1 = 256x256 POT (4 texels/m)
##     DistantSnowHorizon: full map @ 224x224 (1 texel/m, throttled updates)
## - Constant 3 draw calls / 6 triangles total, zero Android Z-fighting.
## - O(1) toroidal ring-buffer border-strip scrolling with phase-offset snaps (< 2 ms desktop).

const ACTIVE_WINDOW_CELLS: int = 256
const WINDOW_SNAP_CELLS: int = 8
const TEXELS_PER_CELL: int = 1
const LOCAL_WINDOW_CELLS: int = 64
const LOCAL_SNAP_CELLS: int = 4
const LOCAL_SNAP_PHASE: int = 2
const LOCAL_TEXELS_PER_CELL: int = 4
const MACRO_TEX_SIZE: int = 224
const MACRO_FLUSH_INTERVAL: int = 12
const ACTIVE_FLUSH_INTERVAL: int = 6

# Vertical layering with clean separation to guarantee zero Z-fighting on 16-bit mobile depth buffers
const Y_DISTANT_SHEET: float = 0.000
const Y_ACTIVE_SHEET: float = 0.006
const Y_LOCAL_SHEET: float = 0.012

# Primitive flat snow palette (sRGB bytes)
const COL_GROUND := Color8(56, 69, 90, 255)
const COL_LOOSE := Color8(232, 240, 250, 255)
const COL_CRUST := Color8(146, 206, 236, 255)
const COL_BERM := Color8(245, 249, 255, 255)
const COL_HIGHLIGHT := Color(1.0, 0.88, 0.42, 1.0)

var _grid: SnowGridData = null

# Mid-range toroidal clipmap (64x64 m @ 256x256 POT)
var _win_w: int = 0
var _win_h: int = 0
var _win_origin_x: int = 0
var _win_origin_z: int = 0
var _win_world_origin: Vector2 = Vector2.ZERO
var _win_world_size: Vector2 = Vector2.ZERO
var _win_center_xz: Vector2 = Vector2.ZERO
var _covers_full_grid: bool = false

var _active_mesh: MeshInstance3D = null
var _active_material: StandardMaterial3D = null
var _active_image: Image = null
var _active_texture: ImageTexture = null
var _active_bytes: PackedByteArray = PackedByteArray()
var _active_gpu_dirty: bool = false
var _active_sync_ticks: int = 0

# Local High-Res toroidal clipmap around player (16x16 m @ 256x256 POT = 16 texels/m, C++ bicubic)
var _loc_w: int = 0
var _loc_h: int = 0
var _loc_origin_x: int = 0
var _loc_origin_z: int = 0
var _loc_world_origin: Vector2 = Vector2.ZERO
var _loc_world_size: Vector2 = Vector2.ZERO
var _loc_center_xz: Vector2 = Vector2.ZERO
var _local_covers_full_grid: bool = false

var _local_mesh: MeshInstance3D = null
var _local_material: StandardMaterial3D = null
var _local_image: Image = null
var _local_texture: ImageTexture = null
var _local_scratch: PackedByteArray = PackedByteArray()

# Distant macro horizon (full map @ 224x224, throttled)
var _distant_mesh: MeshInstance3D = null
var _distant_material: StandardMaterial3D = null
var _macro_image: Image = null
var _macro_texture: ImageTexture = null
var _macro_bytes: PackedByteArray = PackedByteArray()
var _macro_dirty: bool = false
var _pending_macro_chunks: Dictionary = {}
var _macro_sync_ticks: int = 0

var _highlight_active: bool = false
var _dusk_factor: float = 0.0
var _sync_count: int = 0
var _last_updated_chunks: int = 0
var _last_stream_texels_written: int = 0


func build(
	grid_data: SnowGridData,
	_lazy_streaming: bool = false,
	initial_focus: Vector3 = Vector3.ZERO,
	_active_radius: float = 52.0,
	_lod_radius: float = 26.0,
	_use_terrain_height: bool = false
) -> void:
	_clear_all()
	_grid = grid_data
	if _grid == null:
		return

	var cell_sz: float = maxf(_grid.config.cell_size, 0.01)

	# 1. Mid-range ActiveSnowSheet (256x256 POT)
	_win_w = mini(_grid.width, ACTIVE_WINDOW_CELLS)
	_win_h = mini(_grid.height, ACTIVE_WINDOW_CELLS)
	_covers_full_grid = (_win_w == _grid.width and _win_h == _grid.height)
	_win_world_size = Vector2(float(_win_w) * cell_sz, float(_win_h) * cell_sz)

	var desired_origin: Vector2i = _compute_snapped_window_origin(initial_focus)
	_win_origin_x = desired_origin.x
	_win_origin_z = desired_origin.y
	_update_window_world_bounds()

	var tex_w: int = _win_w * TEXELS_PER_CELL
	var tex_h: int = _win_h * TEXELS_PER_CELL
	_active_bytes = PackedByteArray()
	_active_bytes.resize(tex_w * tex_h * 4)
	_active_image = Image.create(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	_write_full_window_texture()
	_active_texture = ImageTexture.create_from_image(_active_image)

	_highlight_active = _grid.is_last_five_active()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _active_texture
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.roughness = 0.90
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.albedo_color = _compute_tint_color()
	mat.render_priority = 1
	_apply_toroidal_uv_offset(mat)
	_active_material = mat

	var plane := PlaneMesh.new()
	if not _covers_full_grid and _win_w > 2 and _win_h > 2:
		plane.size = Vector2(float(_win_w - 2) * cell_sz, float(_win_h - 2) * cell_sz)
	else:
		plane.size = _win_world_size
	plane.subdivide_width = 0
	plane.subdivide_depth = 0

	_active_mesh = MeshInstance3D.new()
	_active_mesh.name = "ActiveSnowSheet"
	_active_mesh.mesh = plane
	_active_mesh.material_override = _active_material
	_active_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_active_mesh.position = Vector3(_win_center_xz.x, Y_ACTIVE_SHEET, _win_center_xz.y)
	add_child(_active_mesh)

	# 2. Local High-Res SnowSheet around player (16x16 m @ 256x256 POT, native C++ bicubic)
	_build_local_hires_sheet(initial_focus, cell_sz)

	# 3. Distant macro horizon
	if not _covers_full_grid:
		_build_distant_horizon()

	_grid.clear_dirty()
	_sync_count = 1
	_last_updated_chunks = 1


func _build_local_hires_sheet(initial_focus: Vector3, cell_sz: float) -> void:
	_loc_w = mini(_grid.width, LOCAL_WINDOW_CELLS)
	_loc_h = mini(_grid.height, LOCAL_WINDOW_CELLS)
	_local_covers_full_grid = (_loc_w == _grid.width and _loc_h == _grid.height)
	_loc_world_size = Vector2(float(_loc_w) * cell_sz, float(_loc_h) * cell_sz)

	var desired_loc: Vector2i = _compute_snapped_local_origin(initial_focus)
	_loc_origin_x = desired_loc.x
	_loc_origin_z = desired_loc.y
	_update_local_world_bounds()

	var ltex_w: int = _loc_w * LOCAL_TEXELS_PER_CELL
	var ltex_h: int = _loc_h * LOCAL_TEXELS_PER_CELL
	_local_image = Image.create(ltex_w, ltex_h, false, Image.FORMAT_RGBA8)
	_write_full_local_texture()
	_local_texture = ImageTexture.create_from_image(_local_image)

	var lmat := StandardMaterial3D.new()
	lmat.albedo_texture = _local_texture
	lmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	lmat.roughness = 0.90
	lmat.metallic = 0.0
	lmat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	lmat.albedo_color = _compute_tint_color()
	lmat.render_priority = 2
	_apply_local_toroidal_uv_offset(lmat)
	_local_material = lmat

	var lplane := PlaneMesh.new()
	if not _local_covers_full_grid and _loc_w > 2 and _loc_h > 2:
		lplane.size = Vector2(float(_loc_w - 2) * cell_sz, float(_loc_h - 2) * cell_sz)
	else:
		lplane.size = _loc_world_size
	lplane.subdivide_width = 0
	lplane.subdivide_depth = 0

	_local_mesh = MeshInstance3D.new()
	_local_mesh.name = "LocalSnowSheet"
	_local_mesh.mesh = lplane
	_local_mesh.material_override = _local_material
	_local_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_local_mesh.position = Vector3(_loc_center_xz.x, Y_LOCAL_SHEET, _loc_center_xz.y)
	add_child(_local_mesh)


func sync_dirty(max_chunks: int = -1, focus_pos: Vector3 = Vector3.ZERO) -> bool:
	if _grid == null or _active_texture == null:
		return false

	var should_highlight: bool = _grid.is_last_five_active()
	if should_highlight != _highlight_active:
		_highlight_active = should_highlight
		_refresh_material_tint()

	if not _grid.is_dirty():
		_last_updated_chunks = 0
		if _active_gpu_dirty:
			_active_sync_ticks += 1
			if _active_sync_ticks >= ACTIVE_FLUSH_INTERVAL:
				_flush_active_gpu()
		if not _pending_macro_chunks.is_empty():
			_macro_sync_ticks += 1
			if _macro_sync_ticks >= MACRO_FLUSH_INTERVAL:
				_flush_pending_macro_chunks(1)
		return false

	var dirty_coords: Array[Vector2i] = _grid.get_dirty_chunks()
	if dirty_coords.is_empty():
		_grid.clear_dirty()
		_last_updated_chunks = 0
		return false

	if max_chunks > 0 and dirty_coords.size() > max_chunks:
		var cell_sz: float = maxf(_grid.config.cell_size, 0.01)
		var orig: Vector2 = _grid.get_origin_offset()
		var ch_sz: float = float(SnowGridData.CHUNK_SIZE_CELLS) * cell_sz
		dirty_coords.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var acx: float = orig.x + (float(a.x) + 0.5) * ch_sz - focus_pos.x
			var acz: float = orig.y + (float(a.y) + 0.5) * ch_sz - focus_pos.z
			var bcx: float = orig.x + (float(b.x) + 0.5) * ch_sz - focus_pos.x
			var bcz: float = orig.y + (float(b.y) + 0.5) * ch_sz - focus_pos.z
			return (acx * acx + acz * acz) < (bcx * bcx + bcz * bcz)
		)

	var budget: int = dirty_coords.size() if max_chunks <= 0 else mini(max_chunks, dirty_coords.size())
	var window_touched: bool = false
	var window_outside_local: bool = false
	var local_touched: bool = false
	var updated_count: int = 0

	for i in range(budget):
		var coord: Vector2i = dirty_coords[i]
		var start_x: int = coord.x * SnowGridData.CHUNK_SIZE_CELLS
		var start_z: int = coord.y * SnowGridData.CHUNK_SIZE_CELLS
		var cw: int = mini(SnowGridData.CHUNK_SIZE_CELLS, _grid.width - start_x)
		var ch: int = mini(SnowGridData.CHUNK_SIZE_CELLS, _grid.height - start_z)

		var drect: Rect2i = _grid.get_dirty_chunk_rect(coord)
		var gx0: int = start_x
		var gz0: int = start_z
		var gx1: int = start_x + cw - 1
		var gz1: int = start_z + ch - 1
		if drect.size.x > 0 and drect.size.y > 0:
			gx0 = clampi(start_x + drect.position.x - 1, 0, _grid.width - 1)
			gz0 = clampi(start_z + drect.position.y - 1, 0, _grid.height - 1)
			gx1 = clampi(start_x + drect.position.x + drect.size.x - 2, gx0, _grid.width - 1)
			gz1 = clampi(start_z + drect.position.y + drect.size.y - 2, gz0, _grid.height - 1)

		if _write_toroidal_rect(gx0, gz0, gx1, gz1) > 0:
			window_touched = true
			if _local_texture == null or gx0 < _loc_origin_x + 1 or gz0 < _loc_origin_z + 1 or gx1 > _loc_origin_x + _loc_w - 2 or gz1 > _loc_origin_z + _loc_h - 2:
				window_outside_local = true
		if _local_texture != null:
			var lx0: int = maxi(gx0 - 2, 0)
			var lz0: int = maxi(gz0 - 2, 0)
			var lx1: int = mini(gx1 + 2, _grid.width - 1)
			var lz1: int = mini(gz1 + 2, _grid.height - 1)
			if _write_local_toroidal_rect(lx0, lz0, lx1, lz1) > 0:
				local_touched = true
		if not _covers_full_grid:
			_pending_macro_chunks[coord] = true
		if max_chunks > 0:
			_grid.clear_dirty_chunk(coord)
		updated_count += 1

	if max_chunks <= 0:
		_grid.clear_dirty()
		if not _pending_macro_chunks.is_empty():
			_flush_pending_macro_chunks(-1)
	elif not _pending_macro_chunks.is_empty():
		_macro_sync_ticks += 1
		if _macro_sync_ticks >= MACRO_FLUSH_INTERVAL:
			_flush_pending_macro_chunks(1)

	if window_touched:
		_active_gpu_dirty = true
		if max_chunks <= 0 or window_outside_local:
			_flush_active_gpu()
		else:
			_active_sync_ticks += 1
			if _active_sync_ticks >= ACTIVE_FLUSH_INTERVAL:
				_flush_active_gpu()

	if local_touched and _local_texture != null and _local_image != null:
		_local_texture.update(_local_image)

	_last_updated_chunks = updated_count
	if updated_count > 0:
		_sync_count += 1
		return true
	return false


func _flush_active_gpu() -> void:
	_active_gpu_dirty = false
	_active_sync_ticks = 0
	if _active_image != null and _active_texture != null:
		_active_image.set_data(_win_w * TEXELS_PER_CELL, _win_h * TEXELS_PER_CELL, false, Image.FORMAT_RGBA8, _active_bytes)
		_active_texture.update(_active_image)


func _flush_pending_macro_chunks(max_count: int) -> void:
	_macro_sync_ticks = 0
	if _grid == null or _macro_texture == null or _macro_image == null or _pending_macro_chunks.is_empty():
		_pending_macro_chunks.clear()
		return
	var keys: Array = _pending_macro_chunks.keys()
	var n: int = keys.size() if max_count <= 0 else mini(max_count, keys.size())
	for i in range(n):
		var coord: Vector2i = keys[i]
		_pending_macro_chunks.erase(coord)
		var start_x: int = coord.x * SnowGridData.CHUNK_SIZE_CELLS
		var start_z: int = coord.y * SnowGridData.CHUNK_SIZE_CELLS
		var cw: int = mini(SnowGridData.CHUNK_SIZE_CELLS, _grid.width - start_x)
		var ch: int = mini(SnowGridData.CHUNK_SIZE_CELLS, _grid.height - start_z)
		_update_macro_region(start_x, start_z, cw, ch)
	if _macro_dirty:
		_macro_image.set_data(MACRO_TEX_SIZE, MACRO_TEX_SIZE, false, Image.FORMAT_RGB8, _macro_bytes)
		_macro_texture.update(_macro_image)
		_macro_dirty = false


func update_streaming_focus(focus_pos: Vector3, _active_radius: float = 48.0, _lod_radius: float = 24.0) -> void:
	if _grid == null:
		return

	# 1. Scroll local high-res sheet around player (phase-offset from ActiveSnowSheet)
	if not _local_covers_full_grid and _local_mesh != null:
		_update_local_streaming_focus(focus_pos)

	# 2. Scroll mid-range active window
	if _covers_full_grid or _active_mesh == null:
		return
	var desired: Vector2i = _compute_snapped_window_origin(focus_pos)
	if desired.x == _win_origin_x and desired.y == _win_origin_z:
		_last_stream_texels_written = 0
		return

	var old_ox: int = _win_origin_x
	var old_oz: int = _win_origin_z
	var new_ox: int = desired.x
	var new_oz: int = desired.y
	var dx: int = new_ox - old_ox
	var dz: int = new_oz - old_oz

	_win_origin_x = new_ox
	_win_origin_z = new_oz
	_update_window_world_bounds()

	var written: int = 0
	if absi(dx) >= _win_w or absi(dz) >= _win_h:
		written = _write_toroidal_rect(new_ox, new_oz, new_ox + _win_w - 1, new_oz + _win_h - 1)
	else:
		if dx > 0:
			written += _write_toroidal_rect(old_ox + _win_w, new_oz, new_ox + _win_w - 1, new_oz + _win_h - 1)
		elif dx < 0:
			written += _write_toroidal_rect(new_ox, new_oz, old_ox - 1, new_oz + _win_h - 1)
		var vx0: int = new_ox
		var vx1: int = new_ox + _win_w - 1
		if dx > 0:
			vx1 = old_ox + _win_w - 1
		elif dx < 0:
			vx0 = old_ox
		if vx0 <= vx1:
			if dz > 0:
				written += _write_toroidal_rect(vx0, old_oz + _win_h, vx1, new_oz + _win_h - 1)
			elif dz < 0:
				written += _write_toroidal_rect(vx0, new_oz, vx1, old_oz - 1)

	_last_stream_texels_written = written
	if written > 0 or _active_gpu_dirty:
		_flush_active_gpu()

	_active_mesh.position = Vector3(_win_center_xz.x, Y_ACTIVE_SHEET, _win_center_xz.y)
	_apply_toroidal_uv_offset(_active_material)


func _update_local_streaming_focus(focus_pos: Vector3) -> void:
	var desired: Vector2i = _compute_snapped_local_origin(focus_pos)
	if desired.x == _loc_origin_x and desired.y == _loc_origin_z:
		return

	var old_ox: int = _loc_origin_x
	var old_oz: int = _loc_origin_z
	var new_ox: int = desired.x
	var new_oz: int = desired.y
	var dx: int = new_ox - old_ox
	var dz: int = new_oz - old_oz

	_loc_origin_x = new_ox
	_loc_origin_z = new_oz
	_update_local_world_bounds()

	var written: int = 0
	if absi(dx) >= _loc_w or absi(dz) >= _loc_h:
		written = _write_local_toroidal_rect(new_ox, new_oz, new_ox + _loc_w - 1, new_oz + _loc_h - 1)
	else:
		if dx > 0:
			written += _write_local_toroidal_rect(old_ox + _loc_w, new_oz, new_ox + _loc_w - 1, new_oz + _loc_h - 1)
		elif dx < 0:
			written += _write_local_toroidal_rect(new_ox, new_oz, old_ox - 1, new_oz + _loc_h - 1)
		var vx0: int = new_ox
		var vx1: int = new_ox + _loc_w - 1
		if dx > 0:
			vx1 = old_ox + _loc_w - 1
		elif dx < 0:
			vx0 = old_ox
		if vx0 <= vx1:
			if dz > 0:
				written += _write_local_toroidal_rect(vx0, old_oz + _loc_h, vx1, new_oz + _loc_h - 1)
			elif dz < 0:
				written += _write_local_toroidal_rect(vx0, new_oz, vx1, old_oz - 1)

	if written > 0:
		_local_texture.update(_local_image)

	_local_mesh.position = Vector3(_loc_center_xz.x, Y_LOCAL_SHEET, _loc_center_xz.y)
	_apply_local_toroidal_uv_offset(_local_material)


func set_dusk_factor(dusk: float) -> void:
	var d: float = clampf(dusk, 0.0, 1.0)
	if absf(_dusk_factor - d) < 0.005:
		return
	_dusk_factor = d
	_refresh_material_tint()


func _compute_tint_color() -> Color:
	var base := Color.WHITE.lerp(Color(0.42, 0.54, 0.78, 1.0), _dusk_factor)
	if _highlight_active:
		return base.lerp(COL_HIGHLIGHT, 0.45)
	return base


func _refresh_material_tint() -> void:
	var tint: Color = _compute_tint_color()
	if _active_material != null:
		_active_material.albedo_color = tint
	if _local_material != null:
		_local_material.albedo_color = tint
	if _distant_material != null:
		_distant_material.albedo_color = Color.WHITE.lerp(Color(0.42, 0.54, 0.78, 1.0), _dusk_factor)


func _apply_toroidal_uv_offset(mat: StandardMaterial3D) -> void:
	if mat == null or _grid == null:
		return
	if _covers_full_grid:
		mat.uv1_scale = Vector3.ONE
		mat.uv1_offset = Vector3.ZERO
		return
	if _win_w > 2 and _win_h > 2:
		mat.uv1_scale = Vector3(float(_win_w - 2) / float(_win_w), float(_win_h - 2) / float(_win_h), 1.0)
		mat.uv1_offset = Vector3(float(_win_origin_x + 1) / float(_win_w), float(_win_origin_z + 1) / float(_win_h), 0.0)
	else:
		mat.uv1_scale = Vector3.ONE
		mat.uv1_offset = Vector3(float(_win_origin_x) / float(maxi(_win_w, 1)), float(_win_origin_z) / float(maxi(_win_h, 1)), 0.0)


func _apply_local_toroidal_uv_offset(mat: StandardMaterial3D) -> void:
	if mat == null or _grid == null:
		return
	if _local_covers_full_grid:
		mat.uv1_scale = Vector3.ONE
		mat.uv1_offset = Vector3.ZERO
		return
	if _loc_w > 2 and _loc_h > 2:
		mat.uv1_scale = Vector3(float(_loc_w - 2) / float(_loc_w), float(_loc_h - 2) / float(_loc_h), 1.0)
		mat.uv1_offset = Vector3(float(_loc_origin_x + 1) / float(_loc_w), float(_loc_origin_z + 1) / float(_loc_h), 0.0)
	else:
		mat.uv1_scale = Vector3.ONE
		mat.uv1_offset = Vector3(float(_loc_origin_x) / float(maxi(_loc_w, 1)), float(_loc_origin_z) / float(maxi(_loc_h, 1)), 0.0)


func get_sync_count() -> int:
	return _sync_count


func get_texture_size() -> Vector2i:
	if _grid == null:
		return Vector2i.ZERO
	return Vector2i(_grid.width, _grid.height)


func get_chunk_count() -> int:
	if _grid == null:
		return 0
	var cg: Vector2i = _grid.get_chunk_grid_size()
	return cg.x * cg.y


func get_materialized_chunk_count() -> int:
	return 1 if _active_mesh != null else 0


func get_visible_chunk_count() -> int:
	if _grid == null:
		return 0
	var cg: Vector2i = _grid.get_chunk_grid_size()
	var cnt: int = 0
	for cz in range(cg.y):
		for cx in range(cg.x):
			if _grid.get_chunk_snow_count(Vector2i(cx, cz)) > 0:
				cnt += 1
	return cnt


func get_last_updated_chunk_count() -> int:
	return _last_updated_chunks


func get_last_stream_texels_written() -> int:
	return _last_stream_texels_written


func get_active_window_size() -> Vector2i:
	return Vector2i(_win_w, _win_h)


func _compute_snapped_window_origin(focus_pos: Vector3) -> Vector2i:
	if _covers_full_grid:
		return Vector2i.ZERO
	var focus_cell: Vector2i = _grid.world_to_cell(focus_pos)
	var raw_x: int = focus_cell.x - (_win_w / 2)
	var raw_z: int = focus_cell.y - (_win_h / 2)
	var snapped_x: int = int(round(float(raw_x) / float(WINDOW_SNAP_CELLS))) * WINDOW_SNAP_CELLS
	var snapped_z: int = int(round(float(raw_z) / float(WINDOW_SNAP_CELLS))) * WINDOW_SNAP_CELLS
	return Vector2i(
		clampi(snapped_x, 0, maxi(_grid.width - _win_w, 0)),
		clampi(snapped_z, 0, maxi(_grid.height - _win_h, 0))
	)


func _compute_snapped_local_origin(focus_pos: Vector3) -> Vector2i:
	if _local_covers_full_grid:
		return Vector2i.ZERO
	var focus_cell: Vector2i = _grid.world_to_cell(focus_pos)
	var raw_x: int = focus_cell.x - (_loc_w / 2)
	var raw_z: int = focus_cell.y - (_loc_h / 2)
	var snapped_x: int = int(round(float(raw_x - LOCAL_SNAP_PHASE) / float(LOCAL_SNAP_CELLS))) * LOCAL_SNAP_CELLS + LOCAL_SNAP_PHASE
	var snapped_z: int = int(round(float(raw_z - LOCAL_SNAP_PHASE) / float(LOCAL_SNAP_CELLS))) * LOCAL_SNAP_CELLS + LOCAL_SNAP_PHASE
	return Vector2i(
		clampi(snapped_x, 0, maxi(_grid.width - _loc_w, 0)),
		clampi(snapped_z, 0, maxi(_grid.height - _loc_h, 0))
	)


func _update_window_world_bounds() -> void:
	var cell_sz: float = maxf(_grid.config.cell_size, 0.01)
	var grid_orig: Vector2 = _grid.get_origin_offset()
	_win_world_origin = Vector2(
		grid_orig.x + float(_win_origin_x) * cell_sz,
		grid_orig.y + float(_win_origin_z) * cell_sz
	)
	_win_center_xz = _win_world_origin + _win_world_size * 0.5


func _update_local_world_bounds() -> void:
	var cell_sz: float = maxf(_grid.config.cell_size, 0.01)
	var grid_orig: Vector2 = _grid.get_origin_offset()
	_loc_world_origin = Vector2(
		grid_orig.x + float(_loc_origin_x) * cell_sz,
		grid_orig.y + float(_loc_origin_z) * cell_sz
	)
	_loc_center_xz = _loc_world_origin + _loc_world_size * 0.5


func _write_full_window_texture() -> void:
	_write_toroidal_rect(_win_origin_x, _win_origin_z, _win_origin_x + _win_w - 1, _win_origin_z + _win_h - 1)
	_active_image.set_data(_win_w * TEXELS_PER_CELL, _win_h * TEXELS_PER_CELL, false, Image.FORMAT_RGBA8, _active_bytes)


func _write_full_local_texture() -> void:
	_write_local_toroidal_rect(_loc_origin_x, _loc_origin_z, _loc_origin_x + _loc_w - 1, _loc_origin_z + _loc_h - 1)


func _write_toroidal_rect(gx0: int, gz0: int, gx1: int, gz1: int) -> int:
	var ix0: int = maxi(gx0, _win_origin_x)
	var iz0: int = maxi(gz0, _win_origin_z)
	var ix1: int = mini(gx1, _win_origin_x + _win_w - 1)
	var iz1: int = mini(gz1, _win_origin_z + _win_h - 1)
	if ix0 > ix1 or iz0 > iz1:
		return 0

	var gw: int = _grid.width
	var types: PackedByteArray = _grid.types
	var heights: PackedFloat32Array = _grid.heights
	var berms: PackedFloat32Array = _grid.berms
	var bytes: PackedByteArray = _active_bytes
	var ww: int = _win_w
	var wh: int = _win_h
	var use_wrap: bool = not _covers_full_grid
	var count: int = 0

	var gr_r8: int = COL_GROUND.r8
	var gr_g8: int = COL_GROUND.g8
	var gr_b8: int = COL_GROUND.b8
	var lo_r8: int = COL_LOOSE.r8
	var lo_g8: int = COL_LOOSE.g8
	var lo_b8: int = COL_LOOSE.b8
	var cr_r8: int = COL_CRUST.r8
	var cr_g8: int = COL_CRUST.g8
	var cr_b8: int = COL_CRUST.b8
	var bm_r8: int = COL_BERM.r8
	var bm_g8: int = COL_BERM.g8
	var bm_b8: int = COL_BERM.b8

	var gr_r: float = float(gr_r8)
	var gr_g: float = float(gr_g8)
	var gr_b: float = float(gr_b8)
	var lo_r: float = float(lo_r8)
	var lo_g: float = float(lo_g8)
	var lo_b: float = float(lo_b8)
	var cr_r: float = float(cr_r8)
	var cr_g: float = float(cr_g8)
	var cr_b: float = float(cr_b8)

	for gz in range(iz0, iz1 + 1):
		var g_row: int = gz * gw
		var tz: int = (gz % wh) if use_wrap else gz
		var w_row: int = tz * ww
		for gx in range(ix0, ix1 + 1):
			var g_idx: int = g_row + gx
			var ctype: int = types[g_idx]
			var h: float = heights[g_idx]
			var tx: int = (gx % ww) if use_wrap else gx
			var p_off: int = (w_row + tx) * 4

			if ctype == SnowGridData.CELL_LOOSE and h >= 0.99:
				bytes[p_off] = lo_r8
				bytes[p_off + 1] = lo_g8
				bytes[p_off + 2] = lo_b8
				bytes[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_CRUST and h >= 0.99:
				bytes[p_off] = cr_r8
				bytes[p_off + 1] = cr_g8
				bytes[p_off + 2] = cr_b8
				bytes[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_EMPTY and berms[g_idx] <= 0.02:
				bytes[p_off] = gr_r8
				bytes[p_off + 1] = gr_g8
				bytes[p_off + 2] = gr_b8
				bytes[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_CRUST and h > 0.01:
				var sf: float = clampf(0.84 + 0.16 * h, 0.84, 1.0)
				var st: float = clampf(h * 4.0, 0.0, 1.0)
				bytes[p_off] = int(lerpf(gr_r, cr_r * sf, st))
				bytes[p_off + 1] = int(lerpf(gr_g, cr_g * sf, st))
				bytes[p_off + 2] = int(lerpf(gr_b, cr_b * sf, st))
				bytes[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_LOOSE and h > 0.01:
				var sf: float = clampf(0.84 + 0.16 * h, 0.84, 1.0)
				var st: float = clampf(h * 4.0, 0.0, 1.0)
				bytes[p_off] = int(lerpf(gr_r, lo_r * sf, st))
				bytes[p_off + 1] = int(lerpf(gr_g, lo_g * sf, st))
				bytes[p_off + 2] = int(lerpf(gr_b, lo_b * sf, st))
				bytes[p_off + 3] = 255
			elif berms[g_idx] > 0.02:
				bytes[p_off] = bm_r8
				bytes[p_off + 1] = bm_g8
				bytes[p_off + 2] = bm_b8
				bytes[p_off + 3] = 255
			else:
				bytes[p_off] = gr_r8
				bytes[p_off + 1] = gr_g8
				bytes[p_off + 2] = gr_b8
				bytes[p_off + 3] = 255
			count += 1
	return count


func _write_local_toroidal_rect(gx0: int, gz0: int, gx1: int, gz1: int) -> int:
	var ix0: int = maxi(gx0, _loc_origin_x)
	var iz0: int = maxi(gz0, _loc_origin_z)
	var ix1: int = mini(gx1, _loc_origin_x + _loc_w - 1)
	var iz1: int = mini(gz1, _loc_origin_z + _loc_h - 1)
	if ix0 > ix1 or iz0 > iz1:
		return 0

	var gw: int = _grid.width
	var gh: int = _grid.height
	var types: PackedByteArray = _grid.types
	var heights: PackedFloat32Array = _grid.heights
	var berms: PackedFloat32Array = _grid.berms
	var lw: int = _loc_w
	var lh: int = _loc_h
	var use_wrap: bool = not _local_covers_full_grid

	# Build a tiny padded 1x1 cell patch (pad = 2 cells on all sides for seamless bicubic support)
	const PAD: int = 2
	var cw: int = ix1 - ix0 + 1
	var ch: int = iz1 - iz0 + 1
	var sw: int = cw + PAD * 2
	var sh: int = ch + PAD * 2
	var needed: int = sw * sh * 4
	if _local_scratch.size() != needed:
		_local_scratch.resize(needed)
	var buf: PackedByteArray = _local_scratch

	var gr_r8: int = COL_GROUND.r8
	var gr_g8: int = COL_GROUND.g8
	var gr_b8: int = COL_GROUND.b8
	var lo_r8: int = COL_LOOSE.r8
	var lo_g8: int = COL_LOOSE.g8
	var lo_b8: int = COL_LOOSE.b8
	var cr_r8: int = COL_CRUST.r8
	var cr_g8: int = COL_CRUST.g8
	var cr_b8: int = COL_CRUST.b8
	var bm_r8: int = COL_BERM.r8
	var bm_g8: int = COL_BERM.g8
	var bm_b8: int = COL_BERM.b8

	var gr_r: float = float(gr_r8)
	var gr_g: float = float(gr_g8)
	var gr_b: float = float(gr_b8)
	var lo_r: float = float(lo_r8)
	var lo_g: float = float(lo_g8)
	var lo_b: float = float(lo_b8)
	var cr_r: float = float(cr_r8)
	var cr_g: float = float(cr_g8)
	var cr_b: float = float(cr_b8)

	var p_off: int = 0
	for sz in range(sh):
		var gz: int = clampi(iz0 - PAD + sz, 0, gh - 1)
		var g_row: int = gz * gw
		for sx in range(sw):
			var gx: int = clampi(ix0 - PAD + sx, 0, gw - 1)
			var g_idx: int = g_row + gx
			var ctype: int = types[g_idx]
			var h: float = heights[g_idx]
			if ctype == SnowGridData.CELL_LOOSE and h >= 0.99:
				buf[p_off] = lo_r8; buf[p_off + 1] = lo_g8; buf[p_off + 2] = lo_b8; buf[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_CRUST and h >= 0.99:
				buf[p_off] = cr_r8; buf[p_off + 1] = cr_g8; buf[p_off + 2] = cr_b8; buf[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_EMPTY and berms[g_idx] <= 0.02:
				buf[p_off] = gr_r8; buf[p_off + 1] = gr_g8; buf[p_off + 2] = gr_b8; buf[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_CRUST and h > 0.01:
				var sf: float = clampf(0.84 + 0.16 * h, 0.84, 1.0)
				var st: float = clampf(h * 4.0, 0.0, 1.0)
				buf[p_off] = int(lerpf(gr_r, cr_r * sf, st))
				buf[p_off + 1] = int(lerpf(gr_g, cr_g * sf, st))
				buf[p_off + 2] = int(lerpf(gr_b, cr_b * sf, st))
				buf[p_off + 3] = 255
			elif ctype == SnowGridData.CELL_LOOSE and h > 0.01:
				var sf: float = clampf(0.84 + 0.16 * h, 0.84, 1.0)
				var st: float = clampf(h * 4.0, 0.0, 1.0)
				buf[p_off] = int(lerpf(gr_r, lo_r * sf, st))
				buf[p_off + 1] = int(lerpf(gr_g, lo_g * sf, st))
				buf[p_off + 2] = int(lerpf(gr_b, lo_b * sf, st))
				buf[p_off + 3] = 255
			elif berms[g_idx] > 0.02:
				buf[p_off] = bm_r8; buf[p_off + 1] = bm_g8; buf[p_off + 2] = bm_b8; buf[p_off + 3] = 255
			else:
				buf[p_off] = gr_r8; buf[p_off + 1] = gr_g8; buf[p_off + 2] = gr_b8; buf[p_off + 3] = 255
			p_off += 4

	# Ultra-fast integer 5-tap cross pre-smoothing on the tiny 1x1 patch (removes diagonal saw-tooth)
	var smooth_buf: PackedByteArray = buf.duplicate()
	var row_bytes: int = sw * 4
	for sz in range(1, sh - 1):
		var r0: int = sz * row_bytes
		var rm: int = r0 - row_bytes
		var rp: int = r0 + row_bytes
		for sx in range(1, sw - 1):
			var o: int = r0 + sx * 4
			var c0: int = buf[o]
			var ol: int = o - 4
			var or_: int = o + 4
			var ou: int = rm + sx * 4
			var od: int = rp + sx * 4
			if c0 == buf[ol] and c0 == buf[or_] and c0 == buf[ou] and c0 == buf[od]:
				continue
			smooth_buf[o] = (c0 * 4 + buf[ol] + buf[or_] + buf[ou] + buf[od] + 4) >> 3
			smooth_buf[o + 1] = (buf[o + 1] * 4 + buf[ol + 1] + buf[or_ + 1] + buf[ou + 1] + buf[od + 1] + 4) >> 3
			smooth_buf[o + 2] = (buf[o + 2] * 4 + buf[ol + 2] + buf[or_ + 2] + buf[ou + 2] + buf[od + 2] + 4) >> 3

	# Native C++ 4x bicubic spline upscale (zero GDScript sub-texel loops!)
	var patch_img := Image.create_from_data(sw, sh, false, Image.FORMAT_RGBA8, smooth_buf)
	patch_img.resize(sw * LOCAL_TEXELS_PER_CELL, sh * LOCAL_TEXELS_PER_CELL, Image.INTERPOLATE_CUBIC)

	# Toroidal blit (1 to 4 C++ blit_rect calls handling wrap across 256x256 boundaries)
	var pad_px: int = PAD * LOCAL_TEXELS_PER_CELL
	var tex_w: int = lw * LOCAL_TEXELS_PER_CELL
	var tex_h: int = lh * LOCAL_TEXELS_PER_CELL
	var dst_x0: int = ((ix0 % lw) if use_wrap else ix0) * LOCAL_TEXELS_PER_CELL
	var dst_z0: int = ((iz0 % lh) if use_wrap else iz0) * LOCAL_TEXELS_PER_CELL
	var rw: int = cw * LOCAL_TEXELS_PER_CELL
	var rh: int = ch * LOCAL_TEXELS_PER_CELL

	var x_w1: int = mini(rw, tex_w - dst_x0)
	var x_w2: int = rw - x_w1
	var z_h1: int = mini(rh, tex_h - dst_z0)
	var z_h2: int = rh - z_h1

	_local_image.blit_rect(patch_img, Rect2i(pad_px, pad_px, x_w1, z_h1), Vector2i(dst_x0, dst_z0))
	if x_w2 > 0:
		_local_image.blit_rect(patch_img, Rect2i(pad_px + x_w1, pad_px, x_w2, z_h1), Vector2i(0, dst_z0))
	if z_h2 > 0:
		_local_image.blit_rect(patch_img, Rect2i(pad_px, pad_px + z_h1, x_w1, z_h2), Vector2i(dst_x0, 0))
		if x_w2 > 0:
			_local_image.blit_rect(patch_img, Rect2i(pad_px + x_w1, pad_px + z_h1, x_w2, z_h2), Vector2i(0, 0))

	return rw * rh


func _build_distant_horizon() -> void:
	_macro_bytes = PackedByteArray()
	_macro_bytes.resize(MACRO_TEX_SIZE * MACRO_TEX_SIZE * 3)
	_rebuild_macro_snow_map()
	_macro_image = Image.create_from_data(MACRO_TEX_SIZE, MACRO_TEX_SIZE, false, Image.FORMAT_RGB8, _macro_bytes)
	_macro_texture = ImageTexture.create_from_image(_macro_image)

	var wsize: Vector2 = _grid.get_world_size()
	var worig: Vector2 = _grid.get_origin_offset()
	var wcenter: Vector2 = worig + wsize * 0.5

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _macro_texture
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.roughness = 0.90
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.albedo_color = Color.WHITE.lerp(Color(0.42, 0.54, 0.78, 1.0), _dusk_factor)
	mat.render_priority = 0
	_distant_material = mat

	var plane := PlaneMesh.new()
	plane.size = wsize
	plane.subdivide_width = 0
	plane.subdivide_depth = 0

	var mi := MeshInstance3D.new()
	mi.name = "DistantSnowHorizon"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(wcenter.x, Y_DISTANT_SHEET, wcenter.y)
	add_child(mi)
	_distant_mesh = mi


func _rebuild_macro_snow_map() -> void:
	if _grid == null or _macro_bytes.is_empty():
		return
	_update_macro_region(0, 0, _grid.width, _grid.height)
	_macro_dirty = false


func _update_macro_region(start_x: int, start_z: int, cells_w: int, cells_h: int) -> void:
	if _grid == null or _macro_bytes.is_empty():
		return
	var gw: int = _grid.width
	var gh: int = _grid.height
	var types: PackedByteArray = _grid.types
	var heights: PackedFloat32Array = _grid.heights
	var mx0: int = clampi(int(floor(float(start_x) * float(MACRO_TEX_SIZE) / float(gw))), 0, MACRO_TEX_SIZE - 1)
	var mx1: int = clampi(int(ceil(float(start_x + cells_w) * float(MACRO_TEX_SIZE) / float(gw))), mx0, MACRO_TEX_SIZE - 1)
	var mz0: int = clampi(int(floor(float(start_z) * float(MACRO_TEX_SIZE) / float(gh))), 0, MACRO_TEX_SIZE - 1)
	var mz1: int = clampi(int(ceil(float(start_z + cells_h) * float(MACRO_TEX_SIZE) / float(gh))), mz0, MACRO_TEX_SIZE - 1)

	for mz in range(mz0, mz1 + 1):
		var gz0: int = int(float(mz) * float(gh) / float(MACRO_TEX_SIZE))
		var gz1: int = clampi(int(float(mz + 1) * float(gh) / float(MACRO_TEX_SIZE)), gz0 + 1, gh)
		var step_z: int = maxi((gz1 - gz0) / 2, 1)
		for mx in range(mx0, mx1 + 1):
			var gx0: int = int(float(mx) * float(gw) / float(MACRO_TEX_SIZE))
			var gx1: int = clampi(int(float(mx + 1) * float(gw) / float(MACRO_TEX_SIZE)), gx0 + 1, gw)
			var step_x: int = maxi((gx1 - gx0) / 2, 1)
			var loose_sum: float = 0.0
			var crust_sum: float = 0.0
			var samples: int = 0
			var gz: int = gz0
			while gz < gz1:
				var row_off: int = gz * gw
				var gx: int = gx0
				while gx < gx1:
					var idx: int = row_off + gx
					var t: int = types[idx]
					if t == SnowGridData.CELL_LOOSE and heights[idx] > 0.01:
						loose_sum += 1.0
					elif t == SnowGridData.CELL_CRUST and heights[idx] > 0.01:
						crust_sum += 1.0
					samples += 1
					gx += step_x
				gz += step_z
			var inv_s: float = 1.0 / float(maxi(samples, 1))
			var l_f: float = loose_sum * inv_s
			var c_f: float = crust_sum * inv_s
			var g_f: float = maxf(1.0 - l_f - c_f, 0.0)
			var off: int = (mz * MACRO_TEX_SIZE + mx) * 3
			_macro_bytes[off] = int(clampf(COL_GROUND.r8 * g_f + COL_LOOSE.r8 * l_f + COL_CRUST.r8 * c_f, 0.0, 255.0))
			_macro_bytes[off + 1] = int(clampf(COL_GROUND.g8 * g_f + COL_LOOSE.g8 * l_f + COL_CRUST.g8 * c_f, 0.0, 255.0))
			_macro_bytes[off + 2] = int(clampf(COL_GROUND.b8 * g_f + COL_LOOSE.b8 * l_f + COL_CRUST.b8 * c_f, 0.0, 255.0))
	_macro_dirty = true


func _clear_all() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_active_mesh = null
	_active_material = null
	_active_image = null
	_active_texture = null
	_active_bytes = PackedByteArray()
	_active_gpu_dirty = false
	_active_sync_ticks = 0
	_local_mesh = null
	_local_material = null
	_local_image = null
	_local_texture = null
	_local_scratch = PackedByteArray()
	_distant_mesh = null
	_distant_material = null
	_macro_image = null
	_macro_texture = null
	_macro_bytes = PackedByteArray()
	_macro_dirty = false
	_pending_macro_chunks.clear()
	_macro_sync_ticks = 0
	_win_w = 0
	_win_h = 0
	_loc_w = 0
	_loc_h = 0
	_sync_count = 0
	_last_updated_chunks = 0
	_last_stream_texels_written = 0
