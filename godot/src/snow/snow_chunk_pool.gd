class_name SnowChunkPool
extends Node3D
## Fixed-size 64-slot GPU render pool for open-world 8x8 m snow chunks.
## Pre-allocates all MeshInstance3D, ShaderMaterial, 66x66 RGBA8 Image, and ImageTexture slots
## up front so streaming causes zero runtime allocations and caps GPU uploads at 4 chunks/frame.

const POOL_CAPACITY: int = WorldStreamer.SNOW_POOL_CAPACITY # 64
const MAX_UPLOADS_PER_FRAME: int = WorldStreamer.MAX_SNOW_UPLOADS_PER_FRAME # 4
const PADDED_TEX_SIZE: int = SparseSnowWorld.CHUNK_CELLS + 2 # 66
const MESH_SUBDIV_HI: int = 24
const MESH_SUBDIV_LOD: int = 10
const SHADER_PATH: String = "res://src/snow/snow_blanket.gdshader"

var _shared_mesh_hi: PlaneMesh
var _shared_mesh_lod: PlaneMesh
var _shader: Shader
var _slots: Array[Dictionary] = []
var _free_indices: Array[int] = []
var _assigned: Dictionary = {} # Vector2i -> int (slot index)
var _upload_queue: Array[Vector2i] = []
var _upload_set: Dictionary = {}


func _ready() -> void:
	if _slots.is_empty():
		initialize_pool()


func initialize_pool() -> void:
	if not _slots.is_empty():
		return
	_shader = load(SHADER_PATH) as Shader
	_shared_mesh_hi = _build_chunk_mesh(MESH_SUBDIV_HI)
	_shared_mesh_lod = _build_chunk_mesh(MESH_SUBDIV_LOD)

	for i in range(POOL_CAPACITY):
		var img := Image.create_empty(PADDED_TEX_SIZE, PADDED_TEX_SIZE, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		var tex := ImageTexture.create_from_image(img)
		var mat := ShaderMaterial.new()
		if _shader != null:
			mat.shader = _shader
			mat.set_shader_parameter("snow_map", tex)
			mat.set_shader_parameter("uv_remap", Vector4(64.0 / 66.0, 64.0 / 66.0, 1.0 / 66.0, 1.0 / 66.0))
			mat.set_shader_parameter("texel_size", Vector2(1.0 / 66.0, 1.0 / 66.0))

		var mi := MeshInstance3D.new()
		mi.name = "SnowPoolSlot_%02d" % i
		mi.mesh = _shared_mesh_lod
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)

		var bytes := PackedByteArray()
		bytes.resize(PADDED_TEX_SIZE * PADDED_TEX_SIZE * 4)
		_slots.append({
			"node": mi,
			"image": img,
			"texture": tex,
			"material": mat,
			"bytes": bytes,
			"coord": Vector2i(999999, 999999),
		})
		_free_indices.append(i)


func _build_chunk_mesh(subdiv: int) -> PlaneMesh:
	var pm := PlaneMesh.new()
	pm.size = Vector2(SparseSnowWorld.CHUNK_SIZE_M, SparseSnowWorld.CHUNK_SIZE_M)
	pm.subdivide_width = subdiv
	pm.subdivide_depth = subdiv
	return pm


func get_active_slot_count() -> int:
	return _assigned.size()


func get_free_slot_count() -> int:
	return _free_indices.size()


func get_pending_upload_count() -> int:
	return _upload_queue.size()


func acquire_chunk(coord: Vector2i, use_hi_lod: bool) -> bool:
	if _slots.is_empty():
		initialize_pool()
	if _assigned.has(coord):
		set_chunk_lod(coord, use_hi_lod)
		return true
	if _free_indices.is_empty():
		return false

	var slot_idx: int = _free_indices.pop_back()
	var slot: Dictionary = _slots[slot_idx]
	var mi: MeshInstance3D = slot["node"] as MeshInstance3D
	var center: Vector2 = WorldStreamer.snow_chunk_center(coord)
	mi.position = Vector3(center.x, 0.0, center.y)
	mi.mesh = _shared_mesh_hi if use_hi_lod else _shared_mesh_lod
	mi.visible = true
	slot["coord"] = coord
	_assigned[coord] = slot_idx
	queue_upload(coord)
	return true


func release_chunk(coord: Vector2i) -> void:
	if not _assigned.has(coord):
		return
	var slot_idx: int = int(_assigned[coord])
	_assigned.erase(coord)
	var slot: Dictionary = _slots[slot_idx]
	var mi: MeshInstance3D = slot["node"] as MeshInstance3D
	mi.visible = false
	slot["coord"] = Vector2i(999999, 999999)
	_free_indices.append(slot_idx)
	_upload_set.erase(coord)


func set_chunk_lod(coord: Vector2i, use_hi_lod: bool) -> void:
	if not _assigned.has(coord):
		return
	var slot: Dictionary = _slots[int(_assigned[coord])]
	var mi: MeshInstance3D = slot["node"] as MeshInstance3D
	mi.mesh = _shared_mesh_hi if use_hi_lod else _shared_mesh_lod


func queue_upload(coord: Vector2i) -> void:
	if not _assigned.has(coord) or _upload_set.has(coord):
		return
	_upload_set[coord] = true
	_upload_queue.append(coord)


## Applies WorldStreamer diff and queues dirty snow chunks for budget-capped GPU upload.
func apply_streamer_diff(streamer: WorldStreamer, diff: Dictionary, snow_world: SparseSnowWorld) -> void:
	for c in diff.get("snow_unload", []):
		release_chunk(c as Vector2i)
	for c in diff.get("snow_load", []):
		var coord: Vector2i = c as Vector2i
		var is_hi: bool = bool(streamer.active_snow_chunks.get(coord, false))
		acquire_chunk(coord, is_hi)
	for coord_key in streamer.active_snow_chunks.keys():
		var coord: Vector2i = coord_key as Vector2i
		if _assigned.has(coord):
			set_chunk_lod(coord, bool(streamer.active_snow_chunks[coord]))
	for dirty_c in snow_world.get_dirty_chunks():
		if _assigned.has(dirty_c):
			queue_upload(dirty_c)


## Processes up to MAX_UPLOADS_PER_FRAME GPU texture updates cleanly without heap churn.
func flush_gpu_uploads(snow_world: SparseSnowWorld, now_sec: float = 0.0) -> int:
	var uploaded: int = 0
	while uploaded < MAX_UPLOADS_PER_FRAME and not _upload_queue.is_empty():
		var coord: Vector2i = _upload_queue.pop_front()
		_upload_set.erase(coord)
		if not _assigned.has(coord):
			continue
		var slot: Dictionary = _slots[int(_assigned[coord])]
		var bytes: PackedByteArray = slot["bytes"]
		var has_snow: bool = snow_world.pack_chunk_rgba8(coord, bytes, now_sec)
		var mi: MeshInstance3D = slot["node"] as MeshInstance3D
		mi.visible = has_snow
		if has_snow:
			var img: Image = slot["image"] as Image
			img.set_data(PADDED_TEX_SIZE, PADDED_TEX_SIZE, false, Image.FORMAT_RGBA8, bytes)
			var tex: ImageTexture = slot["texture"] as ImageTexture
			tex.update(img)
		snow_world.clear_dirty_flag(coord)
		uploaded += 1
	return uploaded
