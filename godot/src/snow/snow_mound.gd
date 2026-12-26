class_name SnowMound
extends Node3D
## Tactile bonus dense snow drift mound that squashes on hit, launches snow clumps, and yields bonus snow.

signal cleared(mound: SnowMound, bonus_coins: int)

@export var max_snow: float = 9.0
@export var hit_radius: float = 1.25
@export var bonus_coins: int = 15

var remaining_snow: float = 9.0
var is_cleared: bool = false

var _visual_root: Node3D = null
var _jiggle_timer: float = 0.0
var _clump_cooldown: float = 0.0
var _scale_dirty: bool = true


func _ready() -> void:
	_build_visuals()
	_apply_scale(1.0, 1.0)


func setup(world_pos: Vector3, snow_amount: float = 9.0, reward_coins: int = 15) -> void:
	global_position = Vector3(world_pos.x, 0.0, world_pos.z)
	max_snow = maxf(snow_amount, 1.0)
	remaining_snow = max_snow
	bonus_coins = maxi(reward_coins, 0)
	is_cleared = false
	visible = true
	_jiggle_timer = 0.0
	_scale_dirty = true
	if _visual_root != null:
		_apply_scale(1.0, 1.0)


func harvest(
	delta: float,
	work_pos: Vector3,
	work_radius: float,
	rate: float,
	free_space: float,
	clump_pool: SnowClumpPool,
	particle_pool: SnowParticlePool,
	backpack_target: Node3D
) -> Dictionary:
	var out: Dictionary = {
		"collected": 0.0,
		"just_cleared": false,
		"bonus_coins": 0,
	}
	if is_cleared or free_space <= 0.01 or rate <= 0.0:
		return out

	var dx: float = work_pos.x - global_position.x
	var dz: float = work_pos.z - global_position.z
	var touch_r: float = hit_radius + work_radius * 0.65
	if dx * dx + dz * dz > touch_r * touch_r:
		return out

	var scoop_rate: float = maxf(rate * 1.6, 22.0)
	var take: float = minf(minf(scoop_rate * delta, remaining_snow), free_space)
	if take <= 0.0001:
		return out

	remaining_snow = maxf(remaining_snow - take, 0.0)
	_jiggle_timer = 0.22
	_scale_dirty = true
	out["collected"] = take

	_clump_cooldown = maxf(_clump_cooldown - delta, 0.0)
	if _clump_cooldown <= 0.0:
		_clump_cooldown = 0.11
		if clump_pool != null and backpack_target != null:
			clump_pool.spawn_collect_clump(global_position + Vector3(0.0, 0.45, 0.0), backpack_target, Vector3(0.0, 0.95, 0.0), false)
		if particle_pool != null:
			particle_pool.spawn_burst(global_position + Vector3(0.0, 0.35, 0.0), false, 2)

	if remaining_snow <= 0.12:
		remaining_snow = 0.0
		is_cleared = true
		visible = false
		_jiggle_timer = 0.0
		_scale_dirty = false
		out["just_cleared"] = true
		out["bonus_coins"] = bonus_coins
		if particle_pool != null:
			particle_pool.spawn_burst(global_position + Vector3(0.0, 0.4, 0.0), false, 8)
		cleared.emit(self, bonus_coins)

	return out


func _process(delta: float) -> void:
	if is_cleared or _visual_root == null:
		return
	if _jiggle_timer <= 0.0 and not _scale_dirty:
		return
	var squash_x: float = 1.0
	var squash_y: float = 1.0
	if _jiggle_timer > 0.0:
		_jiggle_timer = maxf(_jiggle_timer - delta, 0.0)
		var w: float = sin(_jiggle_timer * 38.0) * (_jiggle_timer / 0.22) * 0.16
		squash_x = 1.0 + w
		squash_y = 1.0 - w
	_apply_scale(squash_x, squash_y)
	if _jiggle_timer <= 0.0:
		_scale_dirty = false


func _apply_scale(squash_x: float, squash_y: float) -> void:
	if _visual_root == null:
		return
	var ratio: float = clampf(remaining_snow / maxf(max_snow, 1.0), 0.22, 1.0)
	var size_mult: float = clampf(sqrt(max_snow / 9.0), 0.78, 1.25)
	var base_s: float = lerpf(0.38, 1.0, ratio) * size_mult
	_visual_root.scale = Vector3(base_s * squash_x, base_s * squash_y, base_s * squash_x)


func _build_visuals() -> void:
	if _visual_root != null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "MoundVisual"
	add_child(_visual_root)

	var snow_mat := StandardMaterial3D.new()
	snow_mat.albedo_color = Color(0.95, 0.98, 1.0, 1.0)
	snow_mat.roughness = 0.80

	var frost_mat := StandardMaterial3D.new()
	frost_mat.albedo_color = Color(0.84, 0.92, 0.99, 1.0)
	frost_mat.roughness = 0.65

	var main_sph := SphereMesh.new()
	main_sph.radius = 0.92
	main_sph.height = 1.05
	main_sph.radial_segments = 12
	main_sph.rings = 6

	var main_m := MeshInstance3D.new()
	main_m.name = "MainDrift"
	main_m.mesh = main_sph
	main_m.material_override = snow_mat
	main_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	main_m.position = Vector3(0.0, 0.26, 0.0)
	main_m.scale = Vector3(1.15, 0.72, 1.05)
	_visual_root.add_child(main_m)

	var side_sph := SphereMesh.new()
	side_sph.radius = 0.56
	side_sph.height = 0.68
	side_sph.radial_segments = 10
	side_sph.rings = 5

	var side_a := MeshInstance3D.new()
	side_a.name = "SideDriftA"
	side_a.mesh = side_sph
	side_a.material_override = frost_mat
	side_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	side_a.position = Vector3(0.55, 0.18, 0.28)
	side_a.scale = Vector3(1.1, 0.7, 1.0)
	_visual_root.add_child(side_a)

	var side_b := MeshInstance3D.new()
	side_b.name = "SideDriftB"
	side_b.mesh = side_sph
	side_b.material_override = snow_mat
	side_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	side_b.position = Vector3(-0.48, 0.20, -0.32)
	side_b.scale = Vector3(1.0, 0.75, 1.1)
	_visual_root.add_child(side_b)
