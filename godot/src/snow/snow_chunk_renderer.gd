class_name SnowChunkRenderer
extends Node3D
## Chunked MultiMeshInstance3D renderer for SnowGridData (GL Compatibility friendly).

var _grid: SnowGridData = null
var _chunks: Array[MultiMeshInstance3D] = []
var _cell_mesh: Mesh = null
var _cell_material: StandardMaterial3D = null
var _highlight_active: bool = false


func build(grid_data: SnowGridData, custom_mesh: Mesh = null) -> void:
	_clear_chunks()
	_grid = grid_data
	if _grid == null:
		return

	if custom_mesh != null:
		_cell_mesh = custom_mesh
	else:
		var box := BoxMesh.new()
		var footprint: float = _grid.config.cell_size * 1.04
		box.size = Vector3(footprint, _grid.config.max_height, footprint)
		_cell_mesh = box

	_cell_material = StandardMaterial3D.new()
	_cell_material.vertex_color_use_as_albedo = true
	_cell_material.albedo_color = Color.WHITE
	_cell_material.roughness = 0.88
	_cell_material.metallic = 0.0

	var csize: int = maxi(_grid.config.chunk_size, 1)
	var max_per_chunk: int = csize * csize
	var total_chunks: int = _grid.get_chunk_count()
	_chunks.resize(total_chunks)

	for ch_idx in range(total_chunks):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _cell_mesh
		mm.instance_count = max_per_chunk
		mm.visible_instance_count = 0

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "SnowChunk_%d" % ch_idx
		mmi.multimesh = mm
		mmi.material_override = _cell_material
		# Receive shadows from props/characters without duplicating 3,000 cells into shadow maps
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_chunks[ch_idx] = mmi

	sync_dirty_chunks()


func sync_dirty_chunks() -> int:
	if _grid == null:
		return 0

	var should_highlight: bool = _grid.is_last_five_active()
	if should_highlight != _highlight_active:
		_highlight_active = should_highlight
		_grid.dirty_chunks.fill(1)

	var updated_count: int = 0
	var total_chunks: int = _chunks.size()
	for ch_idx in range(total_chunks):
		if _grid.dirty_chunks[ch_idx] == 1:
			_rebuild_chunk(ch_idx)
			_grid.dirty_chunks[ch_idx] = 0
			updated_count += 1

	return updated_count


func get_chunk_node_count() -> int:
	return _chunks.size()


func get_total_visible_instances() -> int:
	var total: int = 0
	for mmi in _chunks:
		if mmi != null and mmi.multimesh != null:
			total += mmi.multimesh.visible_instance_count
	return total


func _rebuild_chunk(ch_idx: int) -> void:
	var mmi: MultiMeshInstance3D = _chunks[ch_idx]
	if mmi == null or mmi.multimesh == null:
		return
	var mm: MultiMesh = mmi.multimesh

	var csize: int = maxi(_grid.config.chunk_size, 1)
	var chx: int = ch_idx % _grid.chunk_cols
	var chz: int = ch_idx / _grid.chunk_cols
	var start_x: int = chx * csize
	var start_z: int = chz * csize
	var end_x: int = mini(start_x + csize, _grid.width)
	var end_z: int = mini(start_z + csize, _grid.height)

	var max_h: float = _grid.config.max_height
	var loose_col: Color = _grid.config.loose_color
	var crust_col: Color = _grid.config.crust_color
	var hi_col: Color = _grid.config.highlight_color

	var vis_idx: int = 0
	for cz in range(start_z, end_z):
		var row_offset: int = cz * _grid.width
		for cx in range(start_x, end_x):
			var idx: int = row_offset + cx
			var cell_type: int = _grid.types[idx]
			if cell_type != SnowGridData.CELL_LOOSE and cell_type != SnowGridData.CELL_CRUST:
				continue
			var h: float = _grid.heights[idx]
			if h <= 0.001:
				continue

			var scale_y: float = clampf(h, 0.12, 1.5)
			var wpos: Vector3 = _grid.cell_to_world(cx, cz)
			wpos.y = (max_h * scale_y) * 0.5

			var xform := Transform3D(Basis.from_scale(Vector3(1.0, scale_y, 1.0)), wpos)
			mm.set_instance_transform(vis_idx, xform)

			var col: Color = crust_col if cell_type == SnowGridData.CELL_CRUST else loose_col
			if _highlight_active:
				col = col.lerp(hi_col, 0.55)
			mm.set_instance_color(vis_idx, col)
			vis_idx += 1

	mm.visible_instance_count = vis_idx


func _clear_chunks() -> void:
	for mmi in _chunks:
		if is_instance_valid(mmi):
			mmi.queue_free()
	_chunks.clear()
