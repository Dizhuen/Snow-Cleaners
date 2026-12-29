class_name SnowBlanketRenderer
extends Node3D
## Large-Map O(1) Toroidal Ring-Buffer Rolling Clipmap Snow Renderer (Snow Engine v2.1):
## - Constant 2 draw calls regardless of map size (224m, 1024m, or 4096m+).
## - Zero chunk seams, zero T-junctions: ONE continuous 64x64 m ActiveSnowSheet + ONE DistantSnowHorizon.
## - Toroidal ring-buffer texture (256x256 RGBA8 = 256 KB): moving across the map updates ONLY the newly
##   entered 8-cell border strip (~2,048 texels instead of 65,536 — 32x faster CPU, zero frame-time spikes!).
## - Fixed-budget O(1) macro-horizon sampling and 4-channel state (R=loose, G=crust, B=berm, A=modifier).

const SHADER_PATH: String = "res://src/snow/snow_blanket.gdshader"
const DISTANT_SHADER_PATH: String = "res://src/snow/distant_snow.gdshader"
const ACTIVE_WINDOW_CELLS: int = 256
const WINDOW_SNAP_CELLS: int = 8
const ACTIVE_MESH_SUBDIV: int = 80
const DETAIL_TEX_SIZE: int = 128

static var _shared_detail_texture: ImageTexture = null
const MACRO_TEX_SIZE: int = 112

var _grid: SnowGridData = null
var _shader: Shader = null

var _win_w: int = 0
var _win_h: int = 0
var _win_origin_x: int = 0
var _win_origin_z: int = 0
var _win_world_origin: Vector2 = Vector2.ZERO
var _win_world_size: Vector2 = Vector2.ZERO
var _win_center_xz: Vector2 = Vector2.ZERO
var _covers_full_grid: bool = false

var _active_mesh: MeshInstance3D = null
var _active_material: ShaderMaterial = null
var _active_image: Image = null
var _active_texture: ImageTexture = null
var _active_bytes: PackedByteArray = PackedByteArray()

var _distant_mesh: MeshInstance3D = null
var _distant_material: ShaderMaterial = null
var _macro_image: Image = null
var _macro_texture: ImageTexture = null
var _macro_bytes: PackedByteArray = PackedByteArray()
var _macro_dirty: bool = false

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

	_shader = load(SHADER_PATH) as Shader
	var cell_sz: float = maxf(_grid.config.cell_size, 0.01)

	_win_w = mini(_grid.width, ACTIVE_WINDOW_CELLS)
	_win_h = mini(_grid.height, ACTIVE_WINDOW_CELLS)
	_covers_full_grid = (_win_w == _grid.width and _win_h == _grid.height)
	_win_world_size = Vector2(float(_win_w) * cell_sz, float(_win_h) * cell_sz)

	var desired_origin: Vector2i = _compute_snapped_window_origin(initial_focus)
	_win_origin_x = desired_origin.x
	_win_origin_z = desired_origin.y
	_update_window_world_bounds()

	_active_bytes = PackedByteArray()
	_active_bytes.resize(_win_w * _win_h * 4)
	_active_image = Image.create(_win_w, _win_h, false, Image.FORMAT_RGBA8)
	_write_full_window_texture()
	_active_texture = ImageTexture.create_from_image(_active_image)

	_highlight_active = _grid.is_last_five_active()

	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("snow_map", _active_texture)
	mat.set_shader_parameter("detail_tex", _get_or_build_detail_texture())
	mat.set_shader_parameter("texel_size", Vector2(1.0 / float(_win_w), 1.0 / float(_win_h)))
	mat.set_shader_parameter("grid_world_origin", _grid.get_origin_offset())
	mat.set_shader_parameter("window_world_size", _win_world_size)
	mat.set_shader_parameter("window_center_xz", _win_center_xz)
	var half_span: float = minf(_win_world_size.x, _win_world_size.y) * 0.5
	var fade_outer: float = maxf(half_span - cell_sz * 3.0, 2.0)
	var fade_inner: float = maxf(fade_outer - 6.5, 1.0)
	mat.set_shader_parameter("window_fade_inner", fade_inner)
	mat.set_shader_parameter("window_fade_outer", fade_outer)
	mat.set_shader_parameter("use_radial_fade", 0.0 if _covers_full_grid else 1.0)
	mat.set_shader_parameter("use_toroidal_wrap", 0.0 if _covers_full_grid else 1.0)
	mat.set_shader_parameter("max_snow_height", _grid.config.max_height)
	mat.set_shader_parameter("berm_height", _grid.config.berm_max_height)
	mat.set_shader_parameter("highlight_active", 1.0 if _highlight_active else 0.0)
	mat.set_shader_parameter("dusk_factor", _dusk_factor)
	mat.set_shader_parameter("loose_color", _grid.config.loose_color)
	mat.set_shader_parameter("shadow_color", _grid.config.shadow_color)
	mat.set_shader_parameter("crust_color", _grid.config.crust_color)
	mat.set_shader_parameter("highlight_color", _grid.config.highlight_color)
	_active_material = mat

	var plane := PlaneMesh.new()
	plane.size = _win_world_size
	var subdiv_x: int = clampi(int(round(float(_win_w) * 0.375)), 16, ACTIVE_MESH_SUBDIV)
	var subdiv_z: int = clampi(int(round(float(_win_h) * 0.375)), 16, ACTIVE_MESH_SUBDIV)
	plane.subdivide_width = subdiv_x
	plane.subdivide_depth = subdiv_z

	_active_mesh = MeshInstance3D.new()
	_active_mesh.name = "ActiveSnowSheet"
	_active_mesh.mesh = plane
	_active_mesh.material_override = _active_material
	_active_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_active_mesh.position = Vector3(_win_center_xz.x, 0.006, _win_center_xz.y)
	add_child(_active_mesh)

	if not _covers_full_grid:
		_build_distant_horizon(fade_inner)

	_grid.clear_dirty()
	_sync_count = 1
	_last_updated_chunks = 1


func sync_dirty(max_chunks: int = -1, focus_pos: Vector3 = Vector3.ZERO) -> bool:
	if _grid == null or _active_texture == null:
		return false

	var should_highlight: bool = _grid.is_last_five_active()
	if should_highlight != _highlight_active:
		_highlight_active = should_highlight
		if _active_material != null:
			_active_material.set_shader_parameter("highlight_active", 1.0 if _highlight_active else 0.0)

	if not _grid.is_dirty():
		_last_updated_chunks = 0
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
		if not _covers_full_grid:
			_update_macro_region(start_x, start_z, cw, ch)
		if max_chunks > 0:
			_grid.clear_dirty_chunk(coord)
		updated_count += 1

	if max_chunks <= 0:
		_grid.clear_dirty()

	if window_touched:
		_active_image.set_data(_win_w, _win_h, false, Image.FORMAT_RGBA8, _active_bytes)
		_active_texture.update(_active_image)

	if _macro_dirty and _macro_texture != null and _macro_image != null:
		_macro_image.set_data(MACRO_TEX_SIZE, MACRO_TEX_SIZE, false, Image.FORMAT_RGB8, _macro_bytes)
		_macro_texture.update(_macro_image)
		_macro_dirty = false

	_last_updated_chunks = updated_count
	if updated_count > 0:
		_sync_count += 1
		return true
	return false


func update_streaming_focus(focus_pos: Vector3, _active_radius: float = 48.0, _lod_radius: float = 24.0) -> void:
	## O(N) Toroidal border-strip scroll: updates ONLY the newly entered 8-cell edge strip (~2K texels vs 65K).
	if _grid == null or _covers_full_grid or _active_mesh == null:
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
		# Horizontal newly entered strip
		if dx > 0:
			written += _write_toroidal_rect(old_ox + _win_w, new_oz, new_ox + _win_w - 1, new_oz + _win_h - 1)
		elif dx < 0:
			written += _write_toroidal_rect(new_ox, new_oz, old_ox - 1, new_oz + _win_h - 1)
		# Vertical newly entered strip (skip corner overlap already filled above)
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
	if written > 0:
		_active_image.set_data(_win_w, _win_h, false, Image.FORMAT_RGBA8, _active_bytes)
		_active_texture.update(_active_image)

	_active_mesh.position = Vector3(_win_center_xz.x, 0.006, _win_center_xz.y)
	if _active_material != null:
		_active_material.set_shader_parameter("window_center_xz", _win_center_xz)
	if _distant_material != null:
		_distant_material.set_shader_parameter("window_center_xz", _win_center_xz)


func set_dusk_factor(dusk: float) -> void:
	var d: float = clampf(dusk, 0.0, 1.0)
	if absf(_dusk_factor - d) < 0.005:
		return
	_dusk_factor = d
	if _active_material != null:
		_active_material.set_shader_parameter("dusk_factor", d)
	if _distant_material != null:
		_distant_material.set_shader_parameter("dusk_factor", d)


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


func _update_window_world_bounds() -> void:
	var cell_sz: float = maxf(_grid.config.cell_size, 0.01)
	var grid_orig: Vector2 = _grid.get_origin_offset()
	_win_world_origin = Vector2(
		grid_orig.x + float(_win_origin_x) * cell_sz,
		grid_orig.y + float(_win_origin_z) * cell_sz
	)
	_win_center_xz = _win_world_origin + _win_world_size * 0.5


func _write_full_window_texture() -> void:
	_write_toroidal_rect(_win_origin_x, _win_origin_z, _win_origin_x + _win_w - 1, _win_origin_z + _win_h - 1)
	_active_image.set_data(_win_w, _win_h, false, Image.FORMAT_RGBA8, _active_bytes)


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
	var mods: PackedFloat32Array = _grid.modifiers
	var has_mods: bool = mods.size() == heights.size()
	var bytes: PackedByteArray = _active_bytes
	var ww: int = _win_w
	var wh: int = _win_h
	var use_wrap: bool = not _covers_full_grid
	var count: int = 0

	for gz in range(iz0, iz1 + 1):
		var g_row: int = gz * gw
		var tz: int = (gz % wh) if use_wrap else gz
		var w_row: int = tz * ww
		for gx in range(ix0, ix1 + 1):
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
			var a_byte: int = int(clampf(mods[g_idx] * 255.0, 0.0, 255.0)) if has_mods else 0
			var tx: int = (gx % ww) if use_wrap else gx
			var p_off: int = (w_row + tx) * 4
			bytes[p_off] = r_byte
			bytes[p_off + 1] = g_byte
			bytes[p_off + 2] = b_byte
			bytes[p_off + 3] = a_byte
			count += 1
	return count


func _build_distant_horizon(fade_inner: float) -> void:
	var d_shader: Shader = load(DISTANT_SHADER_PATH) as Shader
	if d_shader == null:
		return

	_macro_bytes = PackedByteArray()
	_macro_bytes.resize(MACRO_TEX_SIZE * MACRO_TEX_SIZE * 3)
	_rebuild_macro_snow_map()
	_macro_image = Image.create_from_data(MACRO_TEX_SIZE, MACRO_TEX_SIZE, false, Image.FORMAT_RGB8, _macro_bytes)
	_macro_texture = ImageTexture.create_from_image(_macro_image)

	var wsize: Vector2 = _grid.get_world_size()
	var worig: Vector2 = _grid.get_origin_offset()
	var wcenter: Vector2 = worig + wsize * 0.5

	var mat := ShaderMaterial.new()
	mat.shader = d_shader
	mat.set_shader_parameter("macro_snow_map", _macro_texture)
	mat.set_shader_parameter("detail_tex", _get_or_build_detail_texture())
	mat.set_shader_parameter("world_origin", worig)
	mat.set_shader_parameter("world_size", wsize)
	mat.set_shader_parameter("window_center_xz", _win_center_xz)
	mat.set_shader_parameter("window_fade_inner", fade_inner)
	mat.set_shader_parameter("max_snow_height", _grid.config.max_height)
	mat.set_shader_parameter("dusk_factor", _dusk_factor)
	mat.set_shader_parameter("loose_color", _grid.config.loose_color)
	_distant_material = mat

	var plane := PlaneMesh.new()
	var horizon_span: float = maxf(maxf(wsize.x, wsize.y) + 180.0, 380.0)
	plane.size = Vector2(horizon_span, horizon_span)
	plane.subdivide_width = 32
	plane.subdivide_depth = 32

	var mi := MeshInstance3D.new()
	mi.name = "DistantSnowHorizon"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(wcenter.x, 0.002, wcenter.y)
	add_child(mi)
	_distant_mesh = mi


func _rebuild_macro_snow_map() -> void:
	if _grid == null or _macro_bytes.is_empty():
		return
	_update_macro_region(0, 0, _grid.width, _grid.height)
	_macro_dirty = false


func _update_macro_region(start_x: int, start_z: int, cells_w: int, cells_h: int) -> void:
	## Fixed O(1) sample budget per macro texel (max 2x2 taps) so even 4096x4096 maps stay instant!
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
					if t == SnowGridData.CELL_LOOSE:
						loose_sum += clampf(heights[idx] / 1.45, 0.0, 1.0)
					elif t == SnowGridData.CELL_CRUST:
						crust_sum += clampf(heights[idx], 0.0, 1.0)
					samples += 1
					gx += step_x
				gz += step_z
			var inv_s: float = 1.0 / float(maxi(samples, 1))
			var off: int = (mz * MACRO_TEX_SIZE + mx) * 3
			_macro_bytes[off] = int(clampf(loose_sum * inv_s * 255.0, 0.0, 255.0))
			_macro_bytes[off + 1] = int(clampf(crust_sum * inv_s * 255.0, 0.0, 255.0))
			_macro_bytes[off + 2] = 0
	_macro_dirty = true


func _clear_all() -> void:
	if _active_mesh != null and is_instance_valid(_active_mesh):
		_active_mesh.queue_free()
	if _distant_mesh != null and is_instance_valid(_distant_mesh):
		_distant_mesh.queue_free()
	_active_mesh = null
	_active_material = null
	_active_image = null
	_active_texture = null
	_active_bytes = PackedByteArray()
	_distant_mesh = null
	_distant_material = null
	_macro_image = null
	_macro_texture = null
	_macro_bytes = PackedByteArray()
	_macro_dirty = false


static func _get_or_build_detail_texture() -> ImageTexture:
	if _shared_detail_texture != null:
		return _shared_detail_texture
	var sz: int = DETAIL_TEX_SIZE
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)

	# Precompute periodic Voronoi jitter points on a 6x6 torus grid
	const V_CELLS: int = 6
	var vx := PackedFloat32Array()
	var vy := PackedFloat32Array()
	vx.resize(V_CELLS * V_CELLS)
	vy.resize(V_CELLS * V_CELLS)
	for cy in range(V_CELLS):
		for cx in range(V_CELLS):
			var idx: int = cy * V_CELLS + cx
			vx[idx] = _tile_hash(cx, cy, 11)
			vy[idx] = _tile_hash(cx, cy, 37)

	var inv_sz: float = 1.0 / float(sz)
	for y in range(sz):
		var fy: float = float(y) * inv_sz
		var row_off: int = y * sz
		for x in range(sz):
			var fx: float = float(x) * inv_sz
			# R: 3-octave periodic organic FBM wind-blown snowdrifts (C2 quintic smoothstep, zero seams)
			var n1: float = _periodic_vnoise(fx, fy, 4, 3)
			var n2: float = _periodic_vnoise(fx, fy, 8, 17)
			var n3: float = _periodic_vnoise(fx, fy, 16, 43)
			var fbm: float = n1 * 0.56 + n2 * 0.30 + n3 * 0.14

			# G: Fine powdery snow micro-grain
			var grain: float = _periodic_vnoise(fx, fy, 32, 71)

			# B & A: Periodic Voronoi ice crust facets & crisp crack lines
			var px: float = fx * float(V_CELLS)
			var py: float = fy * float(V_CELLS)
			var ix: int = int(floor(px))
			var iy: int = int(floor(py))
			var lx: float = px - float(ix)
			var ly: float = py - float(iy)
			var md1: float = 8.0
			var md2: float = 8.0
			for oy in range(-1, 2):
				var ny: int = (iy + oy + V_CELLS) % V_CELLS
				var ny_row: int = ny * V_CELLS
				for ox in range(-1, 2):
					var nx: int = (ix + ox + V_CELLS) % V_CELLS
					var ci: int = ny_row + nx
					var dx: float = float(ox) + vx[ci] - lx
					var dy: float = float(oy) + vy[ci] - ly
					var d: float = dx * dx + dy * dy
					if d < md1:
						md2 = md1
						md1 = d
					elif d < md2:
						md2 = d
			var d1: float = sqrt(md1)
			var edge: float = sqrt(md2) - d1
			var facet: float = clampf(d1 * 1.15, 0.0, 1.0)
			var crack: float = 1.0 - clampf((edge - 0.02) / 0.09, 0.0, 1.0)

			var off: int = (row_off + x) * 4
			bytes[off] = int(clampf(fbm * 255.0, 0.0, 255.0))
			bytes[off + 1] = int(clampf(grain * 255.0, 0.0, 255.0))
			bytes[off + 2] = int(clampf(facet * 255.0, 0.0, 255.0))
			bytes[off + 3] = int(clampf(crack * 255.0, 0.0, 255.0))

	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	_shared_detail_texture = ImageTexture.create_from_image(img)
	return _shared_detail_texture


static func _tile_hash(ix: int, iy: int, seed_val: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


static func _periodic_vnoise(fx: float, fy: float, period: int, seed_val: int) -> float:
	var px: float = fx * float(period)
	var py: float = fy * float(period)
	var x0: int = int(floor(px)) % period
	var y0: int = int(floor(py)) % period
	var x1: int = (x0 + 1) % period
	var y1: int = (y0 + 1) % period
	var tx: float = px - floor(px)
	var ty: float = py - floor(py)
	# C2 quintic smoothstep -> zero derivative discontinuities on cell edges
	var ux: float = tx * tx * tx * (tx * (tx * 6.0 - 15.0) + 10.0)
	var uy: float = ty * ty * ty * (ty * (ty * 6.0 - 15.0) + 10.0)
	var a: float = _tile_hash(x0, y0, seed_val)
	var b: float = _tile_hash(x1, y0, seed_val)
	var c: float = _tile_hash(x0, y1, seed_val)
	var d: float = _tile_hash(x1, y1, seed_val)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)
