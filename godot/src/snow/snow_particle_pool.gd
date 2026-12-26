class_name SnowParticlePool
extends Node3D
## Single-draw-call MultiMesh pool of powdery snow/crust burst puffs (zero GC, zero array shifts).

const LOOSE_COLOR := Color(0.97, 0.99, 1.0, 1.0)
const CRUST_COLOR := Color(0.58, 0.82, 0.99, 1.0)
var _hidden_transform: Transform3D = Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -50.0, 0.0))

@export var pool_size: int = 64
@export var gravity: float = 8.5
@export var lifetime_sec: float = 0.42

var _mmi: MultiMeshInstance3D = null
var _mm: MultiMesh = null
var _active: PackedByteArray = PackedByteArray()
var _positions: PackedVector3Array = PackedVector3Array()
var _velocities: PackedVector3Array = PackedVector3Array()
var _ages: PackedFloat32Array = PackedFloat32Array()
var _base_scales: PackedFloat32Array = PackedFloat32Array()
var _active_count: int = 0
var _cursor: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4802026
	_active.resize(pool_size)
	_positions.resize(pool_size)
	_velocities.resize(pool_size)
	_ages.resize(pool_size)
	_base_scales.resize(pool_size)

	var sph := SphereMesh.new()
	sph.radius = 0.09
	sph.height = 0.18
	sph.radial_segments = 6
	sph.rings = 4

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.78

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.instance_count = pool_size
	_mm.mesh = sph

	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "SnowPuffMultiMesh"
	_mmi.multimesh = _mm
	_mmi.material_override = mat
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mmi)

	for i in range(pool_size):
		_active[i] = 0
		_mm.set_instance_transform(i, _hidden_transform)
		_mm.set_instance_color(i, LOOSE_COLOR)


func spawn_burst(world_pos: Vector3, is_crust: bool, count: int = 4) -> void:
	if _mm == null or count <= 0:
		return
	var col: Color = CRUST_COLOR if is_crust else LOOSE_COLOR
	for _i in range(count):
		var slot: int = _find_free_slot()
		if slot == -1:
			break
		_active[slot] = 1
		_active_count += 1
		var p: Vector3 = world_pos + Vector3(
			_rng.randf_range(-0.24, 0.24),
			0.22,
			_rng.randf_range(-0.24, 0.24)
		)
		var base_s: float = _rng.randf_range(0.75, 1.35)
		_positions[slot] = p
		_velocities[slot] = Vector3(
			_rng.randf_range(-2.0, 2.0),
			_rng.randf_range(2.0, 3.6),
			_rng.randf_range(-2.0, 2.0)
		)
		_ages[slot] = 0.0
		_base_scales[slot] = base_s
		_mm.set_instance_color(slot, col)
		_mm.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3(base_s, base_s, base_s)), p))


func get_active_particle_count() -> int:
	return _active_count


func get_available_particle_count() -> int:
	return maxi(pool_size - _active_count, 0)


func _physics_process(delta: float) -> void:
	if _mm == null or _active_count <= 0:
		return
	var inv_life: float = 1.0 / maxf(lifetime_sec, 0.01)
	for i in range(pool_size):
		if _active[i] == 0:
			continue
		var age: float = _ages[i] + delta
		if age >= lifetime_sec:
			_active[i] = 0
			_active_count -= 1
			_mm.set_instance_transform(i, _hidden_transform)
		else:
			_ages[i] = age
			var vel: Vector3 = _velocities[i]
			vel.y -= gravity * delta
			_velocities[i] = vel
			var pos: Vector3 = _positions[i] + vel * delta
			_positions[i] = pos
			var s: float = maxf((1.0 - age * inv_life) * _base_scales[i], 0.05)
			_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), pos))


func _find_free_slot() -> int:
	if _active_count >= pool_size:
		return -1
	for _step in range(pool_size):
		var idx: int = _cursor
		_cursor = (_cursor + 1) % pool_size
		if _active[idx] == 0:
			return idx
	return -1
