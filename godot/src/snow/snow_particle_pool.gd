class_name SnowParticlePool
extends Node3D
## Zero-GC pooled powdery snow/crust burst puffs backed by core ObjectPool (soft spheres, no RigidBody3D).

@export var pool_size: int = 64
@export var gravity: float = 8.5
@export var lifetime_sec: float = 0.42

var _pool: ObjectPool = null
var _mesh: SphereMesh = null
var _loose_mat: StandardMaterial3D = null
var _crust_mat: StandardMaterial3D = null

var _active_nodes: Array[MeshInstance3D] = []
var _velocities: PackedVector3Array = PackedVector3Array()
var _ages: PackedFloat32Array = PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4802026
	_mesh = SphereMesh.new()
	_mesh.radius = 0.09
	_mesh.height = 0.18
	_mesh.radial_segments = 6
	_mesh.rings = 4

	_loose_mat = StandardMaterial3D.new()
	_loose_mat.albedo_color = Color(0.97, 0.99, 1.0, 1.0)
	_loose_mat.roughness = 0.88

	_crust_mat = StandardMaterial3D.new()
	_crust_mat.albedo_color = Color(0.58, 0.82, 0.99, 1.0)
	_crust_mat.roughness = 0.42

	_pool = ObjectPool.new()
	_pool.name = "SnowPuffObjectPool"
	add_child(_pool)
	_pool.configure(_create_puff, pool_size, pool_size)


func spawn_burst(world_pos: Vector3, is_crust: bool, count: int = 4) -> void:
	if _pool == null or count <= 0:
		return
	var mat: StandardMaterial3D = _crust_mat if is_crust else _loose_mat
	for _i in range(count):
		var node: Node = _pool.acquire()
		if node == null:
			break
		var puff: MeshInstance3D = node as MeshInstance3D
		puff.material_override = mat
		puff.position = world_pos + Vector3(
			_rng.randf_range(-0.24, 0.24),
			0.22,
			_rng.randf_range(-0.24, 0.24)
		)
		var base_s: float = _rng.randf_range(0.75, 1.35)
		puff.scale = Vector3(base_s, base_s, base_s)
		var vel := Vector3(
			_rng.randf_range(-2.0, 2.0),
			_rng.randf_range(2.0, 3.6),
			_rng.randf_range(-2.0, 2.0)
		)
		_active_nodes.append(puff)
		_velocities.append(vel)
		_ages.append(0.0)


func get_active_particle_count() -> int:
	return _active_nodes.size()


func get_available_particle_count() -> int:
	return _pool.get_available_count() if _pool != null else 0


func _physics_process(delta: float) -> void:
	var i: int = _active_nodes.size() - 1
	while i >= 0:
		var age: float = _ages[i] + delta
		if age >= lifetime_sec:
			var expired: MeshInstance3D = _active_nodes[i]
			_active_nodes.remove_at(i)
			_velocities.remove_at(i)
			_ages.remove_at(i)
			_pool.release(expired)
		else:
			_ages[i] = age
			var vel: Vector3 = _velocities[i]
			vel.y -= gravity * delta
			_velocities[i] = vel
			var puff: MeshInstance3D = _active_nodes[i]
			puff.position += vel * delta
			var s: float = maxf(1.0 - (age / maxf(lifetime_sec, 0.01)), 0.05)
			puff.scale = Vector3(s, s, s)
		i -= 1


func _create_puff() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _mesh
	m.material_override = _loose_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
