class_name SnowParticlePool
extends Node3D
## Zero-GC pooled snow/crust burst particles backed by core ObjectPool (no RigidBody3D).

@export var pool_size: int = 64
@export var gravity: float = 12.0
@export var lifetime_sec: float = 0.45

var _pool: ObjectPool = null
var _mesh: BoxMesh = null
var _loose_mat: StandardMaterial3D = null
var _crust_mat: StandardMaterial3D = null

var _active_nodes: Array[MeshInstance3D] = []
var _velocities: PackedVector3Array = PackedVector3Array()
var _ages: PackedFloat32Array = PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4802026
	_mesh = BoxMesh.new()
	_mesh.size = Vector3(0.14, 0.14, 0.14)

	_loose_mat = StandardMaterial3D.new()
	_loose_mat.albedo_color = Color(0.96, 0.98, 1.0, 1.0)
	_loose_mat.roughness = 0.9

	_crust_mat = StandardMaterial3D.new()
	_crust_mat.albedo_color = Color(0.62, 0.82, 0.98, 1.0)
	_crust_mat.roughness = 0.6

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
			_rng.randf_range(-0.2, 0.2),
			0.25,
			_rng.randf_range(-0.2, 0.2)
		)
		puff.scale = Vector3.ONE
		var vel := Vector3(
			_rng.randf_range(-2.2, 2.2),
			_rng.randf_range(2.4, 4.2),
			_rng.randf_range(-2.2, 2.2)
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
