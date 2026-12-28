class_name SnowBlanketRenderer
extends Node3D
## Open-world chunked deformable snow blanket renderer:
## - Splits any map size (up to full 224x224 m) into 64x64-cell chunks with 1-texel border padding
## - Lazy on-demand GPU chunk materialization (instant startup + throttled streaming around player)
## - O(1) localized GPU texture uploads (only modified chunks update)
## - Automatic zero-cost hiding of completely cleared or out-of-range chunks

const SHADER_PATH: String = "res://src/snow/snow_blanket.gdshader"
const DISTANT_SHADER_PATH: String = "res://src/snow/distant_snow.gdshader"
const CHUNK_CELLS: int = SnowGridData.CHUNK_SIZE_CELLS
const MESH_SUBDIV_HI: int = 36
const MESH_SUBDIV_LOD: int = 14
const MAX_CHUNKS_BUILT_PER_TICK: int = 3
const MACRO_TEX_SIZE: int = 112


class SnowChunk extends RefCounted:
	var coord: Vector2i = Vector2i.ZERO
	var start_x: int = 0
	var start_z: int = 0
	var cells_w: int = 0
	var cells_h: int = 0
	var tex_w: int = 0
	var tex_h: int = 0
	var world_w: float = 0.0
	var world_h: float = 0.0
	var world_center: Vector3 = Vector3.ZERO
	var is_full_chunk: bool = true
	var materialized: bool = false
	var needs_upload: bool = true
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
var _dusk_factor: float = 0.0
var _use_terrain_height: bool = false
var _sync_count: int = 0
var _last_updated_chunks: int = 0
var _distant_mesh: MeshInstance3D = null
var _distant_material: ShaderMaterial = null
var _macro_image: Image = null
var _macro_texture: ImageTexture = null
var _macro_bytes: PackedByteArray = PackedByteArray()
var _macro_dirty: bool = false


func build(
	grid_data: SnowGridData,
	lazy_streaming: bool = false,
	initial_focus: Vector3 = Vector3.ZERO,
	active_radius: float = 52.0,
	lod_radius: float = 26.0,
	use_terrain_height: bool = false
) -> void:
	_clear_chunks()
	_grid = grid_data
	if _grid == null:
		return

	_use_terrain_height = use_terrain_height
	_shader = load(SHADER_PATH) as Shader
	var cell_sz: float = _grid.config.cell_size
	var full_world_sz: float = float(CHUNK_CELLS) * cell_sz

	# Shared vertex meshes (per-pixel normals & bevels come from full 66x66 texture)
	_shared_mesh_hi = PlaneMesh.new()
	_shared_mesh_hi.size = Vector2(full_world_sz, full_world_sz)
	_shared_mesh_hi.subdivide_width = MESH_SUBDIV_HI
	_shared_mesh_hi.subdivide_depth = MESH_SUBDIV_HI

	_shared_mesh_lod = PlaneMesh.new()
	_shared_mesh_lod.size = Vector2(full_world_sz, full_world_sz)
	_shared_mesh_lod.subdivide_width = MESH_SUBDIV_LOD
	_shared_mesh_lod.subdivide_depth = MESH_SUBDIV_LOD

	var chunk_grid: Vector2i = _grid.get_chunk_grid_size()
	var origin: Vector2 = _grid.get_origin_offset()
	_highlight_active = _grid.is_last_five_active()
	var active_sq: float = active_radius * active_radius
	var lod_sq: float = lod_radius * lod_radius
	var built_now: int = 0

	for cz in range(chunk_grid.y):
		var start_z: int = cz * CHUNK_CELLS
		var cells_h: int = mini(CHUNK_CELLS, _grid.height - start_z)
		for cx in range(chunk_grid.x):
			var start_x: int = cx * CHUNK_CELLS
			var cells_w: int = mini(CHUNK_CELLS, _grid.width - start_x)
			var chunk := _register_chunk(Vector2i(cx, cz), start_x, start_z, cells_w, cells_h, cell_sz, origin)
			_chunks[chunk.coord] = chunk
			_chunk_list.append(chunk)

			if not lazy_streaming:
				_materialize_chunk(chunk)
				built_now += 1
			else:
				var dx: float = chunk.world_center.x - initial_focus.x
				var dz: float = chunk.world_center.z - initial_focus.z
				var dsq: float = dx * dx + dz * dz
				chunk.in_range = dsq <= active_sq
				if chunk.in_range:
					_materialize_chunk(chunk)
					if chunk.is_full_chunk and dsq > lod_sq:
						chunk.using_lod = true
						chunk.mesh_instance.mesh = _shared_mesh_lod
					_update_chunk_visibility(chunk)
					built_now += 1

	_build_distant_horizon(initial_focus, active_radius)
	_grid.clear_dirty()
	_sync_count = 1
	_last_updated_chunks = built_now


func sync_dirty(max_chunks: int = -1, focus_pos: Vector3 = Vector3.ZERO) -> bool:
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
	var visible_dirty: Array[SnowChunk] = []
	for coord in dirty_coords:
		var chunk: SnowChunk = _chunks.get(coord, null) as SnowChunk
		if chunk == null:
			if max_chunks > 0:
				_grid.clear_dirty_chunk(coord)
			continue
		if not chunk.materialized or not chunk.in_range:
			# Defer off-screen / unmaterialized chunks (zero CPU/GPU work until player enters range!)
			chunk.needs_upload = true
			if max_chunks > 0:
				_grid.clear_dirty_chunk(coord)
			continue
		visible_dirty.append(chunk)

	if max_chunks > 0 and visible_dirty.size() > max_chunks:
		visible_dirty.sort_custom(func(a: SnowChunk, b: SnowChunk) -> bool:
			var dax: float = a.world_center.x - focus_pos.x
			var daz: float = a.world_center.z - focus_pos.z
			var dbx: float = b.world_center.x - focus_pos.x
			var dbz: float = b.world_center.z - focus_pos.z
			return (dax * dax + daz * daz) < (dbx * dbx + dbz * dbz)
		)

	var updated_count: int = 0
	var budget: int = visible_dirty.size() if max_chunks <= 0 else mini(max_chunks, visible_dirty.size())
	for i in range(budget):
		var chunk: SnowChunk = visible_dirty[i]
		if chunk.needs_upload:
			_write_chunk_texture(chunk)
		else:
			var drect: Rect2i = _grid.get_dirty_chunk_rect(chunk.coord)
			if drect.size.x > 0 and drect.size.y > 0:
				_write_chunk_texture_rect(chunk, drect)
			else:
				_write_chunk_texture(chunk)
		chunk.texture.update(chunk.image)
		chunk.needs_upload = false
		_update_macro_region_for_chunk(chunk)
		_update_chunk_visibility(chunk)
		if max_chunks > 0:
			_grid.clear_dirty_chunk(chunk.coord)
		updated_count += 1

	if max_chunks <= 0:
		_grid.clear_dirty()

	if _macro_dirty and _macro_texture != null and _macro_image != null:
		_macro_image.set_data(MACRO_TEX_SIZE, MACRO_TEX_SIZE, false, Image.FORMAT_RGB8, _macro_bytes)
		_macro_texture.update(_macro_image)
		_macro_dirty = false
	_last_updated_chunks = updated_count
	if updated_count > 0:
		_sync_count += 1
		return true
	return false


func update_streaming_focus(focus_pos: Vector3, active_radius: float = 48.0, lod_radius: float = 24.0) -> void:
	## Open-world distance culling, throttled lazy chunk materialization, and LOD switching.
	if _distant_material != null:
		_distant_material.set_shader_parameter("focus_world_pos", focus_pos)
		_distant_material.set_shader_parameter("active_radius", active_radius)
	if _chunk_list.is_empty():
		return
	var active_sq: float = active_radius * active_radius
	var lod_sq: float = lod_radius * lod_radius
	var built_this_tick: int = 0
	var uploaded_this_tick: int = 0

	for chunk in _chunk_list:
		var dx: float = chunk.world_center.x - focus_pos.x
		var dz: float = chunk.world_center.z - focus_pos.z
		var dsq: float = dx * dx + dz * dz
		chunk.in_range = dsq <= active_sq

		if chunk.in_range and not chunk.materialized:
			if built_this_tick < MAX_CHUNKS_BUILT_PER_TICK:
				_materialize_chunk(chunk)
				built_this_tick += 1
			else:
				continue

		if chunk.materialized:
			if chunk.in_range and chunk.needs_upload and uploaded_this_tick < 2:
				_write_chunk_texture(chunk)
				chunk.texture.update(chunk.image)
				chunk.needs_upload = false
				uploaded_this_tick += 1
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


func get_materialized_chunk_count() -> int:
	var cnt: int = 0
	for chunk in _chunk_list:
		if chunk.materialized:
			cnt += 1
	return cnt


func get_visible_chunk_count() -> int:
	var cnt: int = 0
	for chunk in _chunk_list:
		if chunk.mesh_instance != null and chunk.mesh_instance.visible:
			cnt += 1
	return cnt


func get_last_updated_chunk_count() -> int:
	return _last_updated_chunks


func _register_chunk(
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
	chunk.tex_w = cells_w + 2
	chunk.tex_h = cells_h + 2
	chunk.is_full_chunk = (cells_w == CHUNK_CELLS and cells_h == CHUNK_CELLS)
	chunk.world_w = float(cells_w) * cell_sz
	chunk.world_h = float(cells_h) * cell_sz
	chunk.world_center = Vector3(
		origin.x + (float(start_x) + float(cells_w) * 0.5) * cell_sz,
		0.02,
		origin.y + (float(start_z) + float(cells_h) * 0.5) * cell_sz
	)
	return chunk


func _materialize_chunk(chunk: SnowChunk) -> void:
	if chunk.materialized:
		return
	chunk.pixel_bytes = PackedByteArray()
	chunk.pixel_bytes.resize(chunk.tex_w * chunk.tex_h * 4)
	chunk.image = Image.create(chunk.tex_w, chunk.tex_h, false, Image.FORMAT_RGBA8)

	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("texel_size", Vector2(1.0 / float(chunk.tex_w), 1.0 / float(chunk.tex_h)))
	mat.set_shader_parameter("chunk_world_size", Vector2(chunk.world_w, chunk.world_h))
	mat.set_shader_parameter("uv_remap", Vector4(
		float(chunk.cells_w) / float(chunk.tex_w),
		float(chunk.cells_h) / float(chunk.tex_h),
		1.0 / float(chunk.tex_w),
		1.0 / float(chunk.tex_h)
	))
	mat.set_shader_parameter("max_snow_height", _grid.config.max_height)
	mat.set_shader_parameter("berm_height", _grid.config.berm_max_height)
	mat.set_shader_parameter("highlight_active", 1.0 if _highlight_active else 0.0)
	mat.set_shader_parameter("use_terrain_height", 1.0 if _use_terrain_height else 0.0)
	mat.set_shader_parameter("dusk_factor", _dusk_factor)
	mat.set_shader_parameter("loose_color", _grid.config.loose_color)
	mat.set_shader_parameter("shadow_color", _grid.config.shadow_color)
	mat.set_shader_parameter("crust_color", _grid.config.crust_color)
	mat.set_shader_parameter("highlight_color", _grid.config.highlight_color)
	chunk.material = mat

	var mesh_res: PlaneMesh = _shared_mesh_hi
	if not chunk.is_full_chunk:
		mesh_res = PlaneMesh.new()
		mesh_res.size = Vector2(chunk.world_w, chunk.world_h)
		mesh_res.subdivide_width = clampi(int(round(float(chunk.cells_w) * float(MESH_SUBDIV_HI) / float(CHUNK_CELLS))), 6, MESH_SUBDIV_HI)
		mesh_res.subdivide_depth = clampi(int(round(float(chunk.cells_h) * float(MESH_SUBDIV_HI) / float(CHUNK_CELLS))), 6, MESH_SUBDIV_HI)

	var mi := MeshInstance3D.new()
	mi.name = "SnowChunk_%d_%d" % [chunk.coord.x, chunk.coord.y]
	mi.mesh = mesh_res
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _use_terrain_height:
		mi.extra_cull_margin = 10.0
	mi.position = chunk.world_center
	add_child(mi)
	chunk.mesh_instance = mi

	_write_chunk_texture(chunk)
	chunk.texture = ImageTexture.create_from_image(chunk.image)
	chunk.material.set_shader_parameter("snow_map", chunk.texture)
	chunk.materialized = true
	chunk.needs_upload = false
	_update_chunk_visibility(chunk)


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


func _write_chunk_texture_rect(chunk: SnowChunk, rect: Rect2i) -> void:
	## Partial dirty-rect pixel update: rewrites only modified texels (~25-300) instead of all 4,356!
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

	var min_tx: int = clampi(rect.position.x, 0, tw - 1)
	var min_tz: int = clampi(rect.position.y, 0, th - 1)
	var max_tx: int = clampi(rect.position.x + rect.size.x - 1, 0, tw - 1)
	var max_tz: int = clampi(rect.position.y + rect.size.y - 1, 0, th - 1)

	for tz in range(min_tz, max_tz + 1):
		var gz: int = clampi(sz + tz - 1, 0, gh - 1)
		var g_row: int = gz * gw
		var t_row: int = tz * tw
		for tx in range(min_tx, max_tx + 1):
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
			var p_off: int = (t_row + tx) * 4
			bytes[p_off] = r_byte
			bytes[p_off + 1] = g_byte
			bytes[p_off + 2] = b_byte
			bytes[p_off + 3] = 255

	if _grid.get_chunk_snow_count(chunk.coord) > 0:
		chunk.has_snow = true
	else:
		# O(1) counter says 0 snow cells; verify no lingering berms before hiding
		var any_left: bool = false
		for tz in range(1, chunk.cells_h + 1):
			var t_row: int = tz * tw
			for tx in range(1, chunk.cells_w + 1):
				var p_off: int = (t_row + tx) * 4
				if bytes[p_off] > 0 or bytes[p_off + 1] > 0 or bytes[p_off + 2] > 0:
					any_left = true
					break
			if any_left:
				break
		chunk.has_snow = any_left

	chunk.image.set_data(tw, th, false, Image.FORMAT_RGBA8, bytes)


func _update_chunk_visibility(chunk: SnowChunk) -> void:
	if chunk.mesh_instance != null:
		chunk.mesh_instance.visible = chunk.has_snow and chunk.in_range


func _clear_chunks() -> void:
	for chunk in _chunk_list:
		if chunk.mesh_instance != null and is_instance_valid(chunk.mesh_instance):
			chunk.mesh_instance.queue_free()
	if _distant_mesh != null and is_instance_valid(_distant_mesh):
		_distant_mesh.queue_free()
	_distant_mesh = null
	_distant_material = null
	_macro_image = null
	_macro_texture = null
	_macro_bytes = PackedByteArray()
	_macro_dirty = false
	_chunks.clear()
	_chunk_list.clear()
	_shared_mesh_hi = null
	_shared_mesh_lod = null


func set_dusk_factor(dusk: float) -> void:
	var d: float = clampf(dusk, 0.0, 1.0)
	if absf(_dusk_factor - d) < 0.005:
		return
	_dusk_factor = d
	if _distant_material != null:
		_distant_material.set_shader_parameter("dusk_factor", d)
	for chunk in _chunk_list:
		if chunk.material != null:
			chunk.material.set_shader_parameter("dusk_factor", d)


func _build_distant_horizon(initial_focus: Vector3, active_radius: float) -> void:
	## Single-draw-call seamless far-field snow horizon so snow never pops in against bare ground.
	if _grid == null:
		return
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
	mat.set_shader_parameter("world_origin", worig)
	mat.set_shader_parameter("world_size", wsize)
	mat.set_shader_parameter("focus_world_pos", initial_focus)
	mat.set_shader_parameter("active_radius", active_radius)
	mat.set_shader_parameter("max_snow_height", _grid.config.max_height)
	mat.set_shader_parameter("dusk_factor", _dusk_factor)
	_distant_material = mat

	var plane := PlaneMesh.new()
	var horizon_span: float = maxf(maxf(wsize.x, wsize.y) + 180.0, 380.0)
	plane.size = Vector2(horizon_span, horizon_span)
	plane.subdivide_width = 48
	plane.subdivide_depth = 48

	var mi := MeshInstance3D.new()
	mi.name = "DistantSnowHorizon"
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(wcenter.x, 0.0, wcenter.y)
	add_child(mi)
	_distant_mesh = mi


func _rebuild_macro_snow_map() -> void:
	if _grid == null or _macro_bytes.is_empty():
		return
	var gw: int = _grid.width
	var gh: int = _grid.height
	var types: PackedByteArray = _grid.types
	var heights: PackedFloat32Array = _grid.heights
	for mz in range(MACRO_TEX_SIZE):
		var gz0: int = int(float(mz) * float(gh) / float(MACRO_TEX_SIZE))
		var gz1: int = clampi(int(float(mz + 1) * float(gh) / float(MACRO_TEX_SIZE)), gz0 + 1, gh)
		var step_z: int = maxi((gz1 - gz0) / 3, 1)
		for mx in range(MACRO_TEX_SIZE):
			var gx0: int = int(float(mx) * float(gw) / float(MACRO_TEX_SIZE))
			var gx1: int = clampi(int(float(mx + 1) * float(gw) / float(MACRO_TEX_SIZE)), gx0 + 1, gw)
			var step_x: int = maxi((gx1 - gx0) / 3, 1)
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
						loose_sum += clampf(heights[idx], 0.0, 1.0)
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


func _update_macro_region_for_chunk(chunk: SnowChunk) -> void:
	if _grid == null or _macro_bytes.is_empty():
		return
	var gw: int = _grid.width
	var gh: int = _grid.height
	var types: PackedByteArray = _grid.types
	var heights: PackedFloat32Array = _grid.heights
	var mx0: int = clampi(int(floor(float(chunk.start_x) * float(MACRO_TEX_SIZE) / float(gw))), 0, MACRO_TEX_SIZE - 1)
	var mx1: int = clampi(int(ceil(float(chunk.start_x + chunk.cells_w) * float(MACRO_TEX_SIZE) / float(gw))), mx0, MACRO_TEX_SIZE - 1)
	var mz0: int = clampi(int(floor(float(chunk.start_z) * float(MACRO_TEX_SIZE) / float(gh))), 0, MACRO_TEX_SIZE - 1)
	var mz1: int = clampi(int(ceil(float(chunk.start_z + chunk.cells_h) * float(MACRO_TEX_SIZE) / float(gh))), mz0, MACRO_TEX_SIZE - 1)
	for mz in range(mz0, mz1 + 1):
		var gz0: int = int(float(mz) * float(gh) / float(MACRO_TEX_SIZE))
		var gz1: int = clampi(int(float(mz + 1) * float(gh) / float(MACRO_TEX_SIZE)), gz0 + 1, gh)
		var step_z: int = maxi((gz1 - gz0) / 3, 1)
		for mx in range(mx0, mx1 + 1):
			var gx0: int = int(float(mx) * float(gw) / float(MACRO_TEX_SIZE))
			var gx1: int = clampi(int(float(mx + 1) * float(gw) / float(MACRO_TEX_SIZE)), gx0 + 1, gw)
			var step_x: int = maxi((gx1 - gx0) / 3, 1)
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
						loose_sum += clampf(heights[idx], 0.0, 1.0)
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
