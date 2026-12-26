extends Node
## Versioned SaveManager with atomic temp-file writes, backup recovery,
## v1 JSON persistence, and v2 Open-World binary ZSTD chunk delta storage (SCV2).

const SAVE_DIR: String = "user://saves"
const SCHEMA_VERSION: int = 1
const SCHEMA_VERSION_V2: int = 2
const CHUNK_MAGIC: String = "SCV2"
const CHUNK_FLAG_CLEARED: int = 1
const CHUNK_FLAG_MODIFIED: int = 2

var _base_dir: String = SAVE_DIR


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_base_dir)


func set_base_dir(path: String) -> void:
	_base_dir = path
	DirAccess.make_dir_recursive_absolute(_base_dir)


func _sanitize_slot(slot: String) -> String:
	var safe_slot: String = slot.strip_edges().replace("/", "_").replace("\\", "_")
	if safe_slot.is_empty():
		safe_slot = "default"
	return safe_slot


func get_slot_path(slot: String) -> String:
	return "%s/%s.json" % [_base_dir, _sanitize_slot(slot)]


func get_world_slot_dir(slot: String) -> String:
	return "%s/%s_v2" % [_base_dir, _sanitize_slot(slot)]


func save_data(slot: String, payload: Dictionary) -> Error:
	DirAccess.make_dir_recursive_absolute(_base_dir)
	var target_path: String = get_slot_path(slot)
	var envelope: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"data": payload,
	}
	var err: Error = _atomic_write_string(target_path, JSON.stringify(envelope, "\t"))
	EventBus.save_completed.emit(slot, err == OK)
	return err


func load_data(slot: String, default_payload: Dictionary = {}) -> Dictionary:
	var target_path: String = get_slot_path(slot)
	var parsed: Dictionary = _read_json_file(target_path)
	if not parsed.is_empty():
		return _migrate_if_needed(parsed)

	var bak_path: String = target_path + ".bak"
	parsed = _read_json_file(bak_path)
	if not parsed.is_empty():
		return _migrate_if_needed(parsed)

	return default_payload.duplicate(true)


func has_save(slot: String) -> bool:
	return FileAccess.file_exists(get_slot_path(slot))


func delete_save(slot: String) -> void:
	var target_path: String = get_slot_path(slot)
	for p in [target_path, target_path + ".bak", target_path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Open-World Save System v2:
## manifest: Dictionary (coins, stars, crystals, unlocked districts/gates/stations, helpers, player)
## chunk_deltas: Dictionary[Vector2i, Dictionary] where each value is:
##   {"state": CHUNK_FLAG_CLEARED} OR {"state": CHUNK_FLAG_MODIFIED, "data": PackedByteArray}
## PRISTINE chunks are omitted (0 bytes on disk).
func save_world_v2(slot: String, manifest: Dictionary, chunk_deltas: Dictionary) -> Error:
	var slot_dir: String = get_world_slot_dir(slot)
	DirAccess.make_dir_recursive_absolute(slot_dir)

	var manifest_path: String = "%s/manifest.json" % slot_dir
	var chunks_path: String = "%s/snow_chunks.bin" % slot_dir

	var envelope: Dictionary = {
		"schema_version": SCHEMA_VERSION_V2,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"manifest": manifest,
	}
	var m_err: Error = _atomic_write_string(manifest_path, JSON.stringify(envelope, "\t"))
	if m_err != OK:
		EventBus.save_completed.emit(slot, false)
		return m_err

	var bin_bytes: PackedByteArray = encode_chunks_v2(chunk_deltas)
	var c_err: Error = _atomic_write_bytes(chunks_path, bin_bytes)
	EventBus.save_completed.emit(slot, c_err == OK)
	return c_err


func load_world_v2(slot: String) -> Dictionary:
	var slot_dir: String = get_world_slot_dir(slot)
	var manifest_path: String = "%s/manifest.json" % slot_dir
	var chunks_path: String = "%s/snow_chunks.bin" % slot_dir

	var env: Dictionary = _read_json_file(manifest_path)
	if env.is_empty():
		env = _read_json_file(manifest_path + ".bak")
	if env.is_empty():
		return {}

	var manifest_val: Variant = env.get("manifest", {})
	var manifest: Dictionary = (manifest_val as Dictionary).duplicate(true) if typeof(manifest_val) == TYPE_DICTIONARY else {}

	var chunks: Dictionary = {}
	var raw_bytes: PackedByteArray = _read_bytes_file(chunks_path)
	if raw_bytes.is_empty():
		raw_bytes = _read_bytes_file(chunks_path + ".bak")
	if not raw_bytes.is_empty():
		chunks = decode_chunks_v2(raw_bytes)

	return {
		"schema_version": int(env.get("schema_version", SCHEMA_VERSION_V2)),
		"saved_at_unix": int(env.get("saved_at_unix", 0)),
		"manifest": manifest,
		"chunks": chunks,
	}


func has_world_save_v2(slot: String) -> bool:
	var slot_dir: String = get_world_slot_dir(slot)
	return FileAccess.file_exists("%s/manifest.json" % slot_dir)


func delete_world_save_v2(slot: String) -> void:
	var slot_dir: String = get_world_slot_dir(slot)
	for fname in ["manifest.json", "manifest.json.bak", "manifest.json.tmp", "snow_chunks.bin", "snow_chunks.bin.bak", "snow_chunks.bin.tmp"]:
		var full_path: String = "%s/%s" % [slot_dir, fname]
		if FileAccess.file_exists(full_path):
			DirAccess.remove_absolute(full_path)
	if DirAccess.dir_exists_absolute(slot_dir):
		DirAccess.remove_absolute(slot_dir)


func encode_chunks_v2(chunk_deltas: Dictionary) -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_data(CHUNK_MAGIC.to_ascii_buffer())
	buf.put_u16(SCHEMA_VERSION_V2)

	var entries: Array[Dictionary] = []
	for key in chunk_deltas.keys():
		if not (key is Vector2i):
			continue
		var val: Variant = chunk_deltas[key]
		if typeof(val) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = val as Dictionary
		var state: int = int(rec.get("state", 0))
		if state != CHUNK_FLAG_CLEARED and state != CHUNK_FLAG_MODIFIED:
			continue
		entries.append({
			"coord": key as Vector2i,
			"state": state,
			"data": rec.get("data", PackedByteArray()),
		})

	buf.put_u32(entries.size())
	for entry in entries:
		var coord: Vector2i = entry["coord"]
		var state: int = int(entry["state"])
		buf.put_16(coord.x)
		buf.put_16(coord.y)
		buf.put_u8(state)
		if state == CHUNK_FLAG_MODIFIED:
			var raw: PackedByteArray = entry["data"]
			var compressed: PackedByteArray = raw.compress(FileAccess.COMPRESSION_ZSTD)
			buf.put_u32(raw.size())
			buf.put_u32(compressed.size())
			buf.put_data(compressed)
	return buf.data_array


func decode_chunks_v2(bytes: PackedByteArray) -> Dictionary:
	var result: Dictionary = {}
	if bytes.size() < 10:
		return result
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.data_array = bytes
	var magic_res: Array = buf.get_data(4)
	if magic_res[0] != OK or (magic_res[1] as PackedByteArray).get_string_from_ascii() != CHUNK_MAGIC:
		return result
	var version: int = buf.get_u16()
	if version != SCHEMA_VERSION_V2:
		return result
	var count: int = buf.get_u32()
	for _i in range(count):
		if buf.get_available_bytes() < 5:
			break
		var cx: int = buf.get_16()
		var cz: int = buf.get_16()
		var state: int = buf.get_u8()
		var coord := Vector2i(cx, cz)
		if state == CHUNK_FLAG_CLEARED:
			result[coord] = {"state": CHUNK_FLAG_CLEARED}
		elif state == CHUNK_FLAG_MODIFIED:
			if buf.get_available_bytes() < 8:
				break
			var raw_len: int = buf.get_u32()
			var comp_len: int = buf.get_u32()
			if buf.get_available_bytes() < comp_len:
				break
			var comp_res: Array = buf.get_data(comp_len)
			if comp_res[0] != OK:
				break
			var raw: PackedByteArray = (comp_res[1] as PackedByteArray).decompress(raw_len, FileAccess.COMPRESSION_ZSTD)
			result[coord] = {"state": CHUNK_FLAG_MODIFIED, "data": raw}
	return result


func _atomic_write_string(target_path: String, text: String) -> Error:
	return _atomic_write_bytes(target_path, text.to_utf8_buffer())


func _atomic_write_bytes(target_path: String, bytes: PackedByteArray) -> Error:
	var tmp_path: String = target_path + ".tmp"
	var bak_path: String = target_path + ".bak"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.flush()
	file.close()

	if FileAccess.file_exists(target_path):
		DirAccess.copy_absolute(target_path, bak_path)
	return DirAccess.rename_absolute(tmp_path, target_path)


func _read_bytes_file(path: String) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)


func _read_json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data as Dictionary


func _migrate_if_needed(envelope: Dictionary) -> Dictionary:
	var data: Variant = envelope.get("data", {})
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return (data as Dictionary).duplicate(true)
