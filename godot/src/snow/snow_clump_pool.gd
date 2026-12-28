class_name SnowClumpPool
extends Node3D
## Single-draw-call MultiMesh pool of juicy 3D flying snow clumps arcing into backpack or unload station funnel.

const MAX_CLUMPS: int = 72

var _mmi: MultiMeshInstance3D = null
var _mm: MultiMesh = null
var _rng := RandomNumberGenerator.new()

var _active: PackedByteArray = PackedByteArray()
var _start_pos: PackedVector3Array = PackedVector3Array()
var _end_pos: PackedVector3Array = PackedVector3Array()
var _target_nodes: Array[Node3D] = []
var _target_offsets: PackedVector3Array = PackedVector3Array()
var _ages: PackedFloat32Array = PackedFloat32Array()
var _durations: PackedFloat32Array = PackedFloat32Array()
var _arc_heights: PackedFloat32Array = PackedFloat32Array()
var _base_scales: PackedFloat32Array = PackedFloat32Array()
var _colors: PackedColorArray = PackedColorArray()
var _active_count: int = 0


func _ready() -> void:
	_rng.seed = 20261226
	_active.resize(MAX_CLUMPS)
	_active.fill(0)
	_start_pos.resize(MAX_CLUMPS)
	_end_pos.resize(MAX_CLUMPS)
	_target_nodes.resize(MAX_CLUMPS)
	_target_offsets.resize(MAX_CLUMPS)
	_ages.resize(MAX_CLUMPS)
	_durations.resize(MAX_CLUMPS)
	_arc_heights.resize(MAX_CLUMPS)
	_base_scales.resize(MAX_CLUMPS)
	_colors.resize(MAX_CLUMPS)

	var sphere := SphereMesh.new()
	sphere.radius = 0.068
	sphere.height = 0.115
	sphere.radial_segments = 6
	sphere.rings = 4

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.roughness = 0.96
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.metallic = 0.0

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = sphere
	_mm.instance_count = MAX_CLUMPS
	_mm.visible_instance_count = 0

	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "FlyingSnowClumps"
	_mmi.multimesh = _mm
	_mmi.material_override = mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mmi)


func spawn_collect_clump(
	from_pos: Vector3,
	target_node: Node3D,
	target_offset: Vector3,
	is_crust: bool = false
) -> void:
	var slot: int = _find_free_slot()
	if slot == -1:
		return
	_active[slot] = 1
	_start_pos[slot] = from_pos + Vector3(
		_rng.randf_range(-0.22, 0.22),
		_rng.randf_range(0.12, 0.28),
		_rng.randf_range(-0.22, 0.22)
	)
	_target_nodes[slot] = target_node
	_target_offsets[slot] = target_offset
	_end_pos[slot] = target_node.global_position + target_offset if is_instance_valid(target_node) else from_pos + Vector3.UP
	_ages[slot] = 0.0
	_durations[slot] = _rng.randf_range(0.28, 0.40)
	_arc_heights[slot] = _rng.randf_range(0.85, 1.35)
	_base_scales[slot] = _rng.randf_range(0.60, 0.92)
	_colors[slot] = Color(0.62, 0.84, 0.99, 1.0) if is_crust else Color(0.97, 0.99, 1.0, 1.0)
	_active_count += 1


func spawn_unload_clump(from_pos: Vector3, to_pos: Vector3) -> void:
	var slot: int = _find_free_slot()
	if slot == -1:
		return
	_active[slot] = 1
	_start_pos[slot] = from_pos + Vector3(
		_rng.randf_range(-0.15, 0.15),
		_rng.randf_range(-0.08, 0.14),
		_rng.randf_range(-0.15, 0.15)
	)
	_target_nodes[slot] = null
	_target_offsets[slot] = Vector3.ZERO
	_end_pos[slot] = to_pos + Vector3(_rng.randf_range(-0.12, 0.12), 0.0, _rng.randf_range(-0.12, 0.12))
	_ages[slot] = 0.0
	_durations[slot] = _rng.randf_range(0.30, 0.44)
	_arc_heights[slot] = _rng.randf_range(1.25, 1.85)
	_base_scales[slot] = _rng.randf_range(0.68, 0.98)
	_colors[slot] = Color(0.96, 0.99, 1.0, 1.0)
	_active_count += 1


func get_active_clump_count() -> int:
	return _active_count


func _process(delta: float) -> void:
	if _mm == null:
		return
	if _active_count <= 0:
		if _mm.visible_instance_count != 0:
			_mm.visible_instance_count = 0
		return

	var vis_idx: int = 0
	var alive: int = 0
	for i in range(MAX_CLUMPS):
		if _active[i] == 0:
			continue
		var age: float = _ages[i] + delta
		var dur: float = maxf(_durations[i], 0.05)
		if age >= dur:
			_active[i] = 0
			_target_nodes[i] = null
			continue

		_ages[i] = age
		alive += 1
		var t: float = clampf(age / dur, 0.0, 1.0)
		var dest: Vector3 = _end_pos[i]
		var tnode: Node3D = _target_nodes[i]
		if tnode != null and is_instance_valid(tnode):
			dest = tnode.global_position + _target_offsets[i]

		var pos: Vector3 = _start_pos[i].lerp(dest, t)
		pos.y += sin(t * PI) * _arc_heights[i]

		# Squash-and-stretch pop curve: pops in fast, shrinks softly into backpack/funnel
		var pop: float = sin(minf(t * 4.0, 1.0) * PI * 0.5)
		var shrink: float = 1.0 - maxf((t - 0.72) / 0.28, 0.0) * 0.65
		var s: float = maxf(_base_scales[i] * pop * shrink, 0.12)
		var stretch: float = 1.0 + sin(t * PI) * 0.25

		var basis := Basis.from_euler(Vector3(age * 6.5, age * 4.2, 0.0)).scaled(Vector3(s, s * stretch, s))
		_mm.set_instance_transform(vis_idx, Transform3D(basis, pos))
		_mm.set_instance_color(vis_idx, _colors[i])
		vis_idx += 1

	_active_count = alive
	_mm.visible_instance_count = vis_idx


func _find_free_slot() -> int:
	for i in range(MAX_CLUMPS):
		if _active[i] == 0:
			return i
	return -1
