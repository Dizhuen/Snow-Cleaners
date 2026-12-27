class_name WinterAtmosphereFX
extends Node3D
## High-impact mobile-calibrated atmospheric & gameplay juice VFX controller (GL Compatibility, 60 FPS):
## 1. 3D Falling Snowfall around the player (1 MultiMeshInstance3D draw call, 220 flakes)
## 2. Aurora Borealis sky ribbon in Dusk mode (1 shader mesh)
## 3. Warm golden lantern halos & stove chimney embers/smoke (2 MultiMeshInstance3D draw calls)
## 4. Frosty breath puffs from the character's head bone (1 MultiMeshInstance3D draw call)
## 5. Blizzard Fever / Snow-Clearing Combo Sparks & tier-up bursts (1 MultiMeshInstance3D draw call)

const AURORA_SHADER: Shader = preload("res://src/vfx/aurora_borealis.gdshader")
const SOFT_PARTICLE_SHADER: Shader = preload("res://src/vfx/soft_particle.gdshader")

const SNOWFLAKE_COUNT: int = 220
const EMBER_COUNT: int = 44
const BREATH_COUNT: int = 18
const SPARK_COUNT: int = 72

var _player: Node3D = null
var _head_skel: Skeleton3D = null
var _head_bone_idx: int = -1
var _dusk_factor: float = 0.0
var _time: float = 0.0

# 1. Falling Snowfall
var _snow_mm: MultiMeshInstance3D = null
var _snow_pos: PackedVector3Array = PackedVector3Array()
var _snow_speed: PackedFloat32Array = PackedFloat32Array()
var _snow_phase: PackedFloat32Array = PackedFloat32Array()
var _snow_size: PackedFloat32Array = PackedFloat32Array()

# 2. Aurora Borealis
var _aurora_mesh: MeshInstance3D = null
var _aurora_mat: ShaderMaterial = null

# 3. Lantern Halos & Stove Embers
var _halo_mm: MultiMeshInstance3D = null
var _halo_mat: ShaderMaterial = null
var _halo_positions: PackedVector3Array = PackedVector3Array()
var _halo_scales: PackedFloat32Array = PackedFloat32Array()

var _ember_mm: MultiMeshInstance3D = null
var _ember_sources: PackedVector3Array = PackedVector3Array()
var _ember_pos: PackedVector3Array = PackedVector3Array()
var _ember_vel: PackedVector3Array = PackedVector3Array()
var _ember_life: PackedFloat32Array = PackedFloat32Array()
var _ember_max_life: PackedFloat32Array = PackedFloat32Array()

# 4. Frosty Breath Puffs
var _breath_mm: MultiMeshInstance3D = null
var _breath_pos: PackedVector3Array = PackedVector3Array()
var _breath_vel: PackedVector3Array = PackedVector3Array()
var _breath_life: PackedFloat32Array = PackedFloat32Array()
var _breath_max_life: PackedFloat32Array = PackedFloat32Array()
var _breath_cd: float = 0.6
var _breath_cursor: int = 0

# 5. Blizzard Fever Combo System & Sparks
var _spark_mm: MultiMeshInstance3D = null
var _spark_pos: PackedVector3Array = PackedVector3Array()
var _spark_vel: PackedVector3Array = PackedVector3Array()
var _spark_life: PackedFloat32Array = PackedFloat32Array()
var _spark_max_life: PackedFloat32Array = PackedFloat32Array()
var _spark_is_gold: PackedByteArray = PackedByteArray()
var _spark_cursor: int = 0

var combo_score: float = 0.0
var combo_timer: float = 0.0
var combo_tier: int = 0 # 0=none, 1=x1.5, 2=x2.0, 3=x3.0 FEVER!
var combo_multiplier: float = 1.0


func setup(player_node: Node3D, world_root: Node3D, stations: Array) -> void:
	_player = player_node
	if _player != null:
		_head_skel = _player.find_child("Skeleton3D", true, false) as Skeleton3D
		if _head_skel != null:
			_head_bone_idx = _head_skel.find_bone("Head")

	_build_snowfall()
	_build_aurora()
	_build_lantern_halos_and_embers(world_root, stations)
	_build_breath_puffs()
	_build_combo_sparks()


func set_dusk_factor(dusk: float) -> void:
	_dusk_factor = clampf(dusk, 0.0, 1.0)
	if _aurora_mat != null:
		# Subtle shimmer at golden morning, dazzling full curtain at dusk/aurora!
		_aurora_mat.set_shader_parameter("aurora_strength", lerpf(0.06, 1.0, smoothstep(0.15, 0.90, _dusk_factor)))
	if _halo_mat != null:
		var glow_a: float = lerpf(0.18, 0.72, _dusk_factor)
		_halo_mat.set_shader_parameter("tint_color", Color(1.0, 0.76, 0.32, glow_a))


func register_snow_work(cleared_amount: float, broke_crust: bool, world_pos: Vector3, fwd_dir: Vector3) -> int:
	## Call when player actively clears snow. Returns new combo_tier if player just leveled up a tier, else -1.
	if cleared_amount <= 0.001:
		return -1
	combo_score += cleared_amount * (1.8 if broke_crust else 1.0)
	combo_timer = 3.2

	var old_tier: int = combo_tier
	if combo_score >= 65.0:
		combo_tier = 3
		combo_multiplier = 3.0
	elif combo_score >= 28.0:
		combo_tier = 2
		combo_multiplier = 2.0
	elif combo_score >= 9.0:
		combo_tier = 1
		combo_multiplier = 1.5
	else:
		combo_tier = 0
		combo_multiplier = 1.0

	# Emit celebratory ice/gold sparks when carving crust or riding a combo streak
	var burst: int = (6 if broke_crust else 2) + combo_tier * 2
	var use_gold: bool = (combo_tier >= 2)
	spawn_spark_burst(world_pos + fwd_dir * 0.65 + Vector3(0.0, 0.25, 0.0), burst, use_gold)

	if combo_tier > old_tier:
		spawn_spark_burst(world_pos + Vector3(0.0, 0.75, 0.0), 18, true)
		return combo_tier
	return -1


func spawn_spark_burst(origin: Vector3, count: int, gold: bool = true) -> void:
	if _spark_mm == null:
		return
	for _i in range(count):
		var idx: int = _spark_cursor % SPARK_COUNT
		_spark_cursor += 1
		var ang: float = randf() * TAU
		var spd: float = randf_range(1.6, 4.4)
		_spark_pos[idx] = origin + Vector3(randf_range(-0.22, 0.22), randf_range(0.0, 0.22), randf_range(-0.22, 0.22))
		_spark_vel[idx] = Vector3(cos(ang) * spd, randf_range(2.2, 5.2), sin(ang) * spd)
		_spark_max_life[idx] = randf_range(0.38, 0.78)
		_spark_life[idx] = _spark_max_life[idx]
		_spark_is_gold[idx] = 1 if gold else 0


func tick(delta: float, player_velocity: Vector3) -> void:
	var dt: float = clampf(delta, 0.001, 0.05)
	_time += dt

	# Decay combo if player stops clearing
	if combo_timer > 0.0:
		combo_timer = maxf(combo_timer - dt, 0.0)
		if combo_timer <= 0.0:
			combo_score = 0.0
			combo_tier = 0
			combo_multiplier = 1.0

	var anchor: Vector3 = _player.global_position if _player != null else Vector3.ZERO
	_tick_snowfall(dt, anchor)
	_tick_aurora(anchor)
	_tick_halos()
	_tick_embers(dt)
	_tick_breath(dt, player_velocity)
	_tick_sparks(dt)


func _build_snowfall() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.instance_count = SNOWFLAKE_COUNT

	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.115, 0.115)
	var mat := ShaderMaterial.new()
	mat.shader = SOFT_PARTICLE_SHADER
	mat.set_shader_parameter("tint_color", Color(0.96, 0.99, 1.0, 0.92))
	mat.set_shader_parameter("softness", 0.58)
	mat.set_shader_parameter("use_additive_glow", 0.15)
	mesh.material = mat
	mm.mesh = mesh

	_snow_mm = MultiMeshInstance3D.new()
	_snow_mm.name = "FallingSnowfallMM"
	_snow_mm.multimesh = mm
	_snow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow_mm.extra_cull_margin = 40.0
	add_child(_snow_mm)

	_snow_pos.resize(SNOWFLAKE_COUNT)
	_snow_speed.resize(SNOWFLAKE_COUNT)
	_snow_phase.resize(SNOWFLAKE_COUNT)
	_snow_size.resize(SNOWFLAKE_COUNT)
	for i in range(SNOWFLAKE_COUNT):
		_snow_pos[i] = Vector3(randf_range(-14.0, 14.0), randf_range(0.5, 13.5), randf_range(-14.0, 14.0))
		_snow_speed[i] = randf_range(1.15, 2.35)
		_snow_phase[i] = randf() * TAU
		_snow_size[i] = randf_range(0.55, 1.35)


func _build_aurora() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(120.0, 18.0)
	plane.subdivide_width = 28
	plane.subdivide_depth = 4

	_aurora_mat = ShaderMaterial.new()
	_aurora_mat.shader = AURORA_SHADER
	_aurora_mat.set_shader_parameter("aurora_strength", 0.06)

	_aurora_mesh = MeshInstance3D.new()
	_aurora_mesh.name = "AuroraBorealisRibbon"
	_aurora_mesh.mesh = plane
	_aurora_mesh.material_override = _aurora_mat
	_aurora_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aurora_mesh.rotation_degrees = Vector3(86.0, 0.0, 0.0)
	_aurora_mesh.position = Vector3(0.0, 16.0, -38.0)
	add_child(_aurora_mesh)


func _build_lantern_halos_and_embers(world_root: Node3D, stations: Array) -> void:
	_halo_positions.clear()
	_halo_scales.clear()
	_ember_sources.clear()

	# Find street lamps in WinterWorld for warm golden night/dusk halos
	if world_root != null:
		for node in world_root.find_children("*", "Node3D", true, false):
			var nlow: String = node.name.to_lower()
			if "street_lamp" in nlow and not ("mesh" in nlow or "col" in nlow):
				var p: Vector3 = (node as Node3D).global_position
				_halo_positions.append(p + Vector3(0.0, 3.65, 0.0))
				_halo_scales.append(1.15)
				if _halo_positions.size() >= 48:
					break

	# Add warm hearth glow & chimney ember emitters on every UnloadStation stove
	for st in stations:
		if st is Node3D:
			var p: Vector3 = (st as Node3D).global_position
			_halo_positions.append(p + Vector3(0.0, 1.35, 0.0))
			_halo_scales.append(1.05)
			_ember_sources.append(p + Vector3(0.0, 2.35, 0.0))

	if _halo_positions.size() > 0:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = _halo_positions.size()
		var halo_quad := QuadMesh.new()
		halo_quad.size = Vector2(2.4, 2.4)
		_halo_mat = ShaderMaterial.new()
		_halo_mat.shader = SOFT_PARTICLE_SHADER
		_halo_mat.set_shader_parameter("tint_color", Color(1.0, 0.76, 0.32, 0.18))
		_halo_mat.set_shader_parameter("softness", 0.95)
		_halo_mat.set_shader_parameter("use_additive_glow", 1.0)
		halo_quad.material = _halo_mat
		mm.mesh = halo_quad

		_halo_mm = MultiMeshInstance3D.new()
		_halo_mm.name = "WarmLanternHalosMM"
		_halo_mm.multimesh = mm
		_halo_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_halo_mm)

	# Chimney embers rising from stoves
	if _ember_sources.size() > 0:
		var emm := MultiMesh.new()
		emm.transform_format = MultiMesh.TRANSFORM_3D
		emm.instance_count = EMBER_COUNT
		var emesh := QuadMesh.new()
		emesh.size = Vector2(0.11, 0.11)
		var emat := StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		emat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		emat.albedo_color = Color(1.0, 0.62, 0.18, 0.92)
		emat.emission_enabled = true
		emat.emission = Color(1.0, 0.55, 0.14)
		emat.emission_energy_multiplier = 2.6
		emesh.material = emat
		emm.mesh = emesh

		_ember_mm = MultiMeshInstance3D.new()
		_ember_mm.name = "StoveEmbersMM"
		_ember_mm.multimesh = emm
		_ember_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ember_mm)

		_ember_pos.resize(EMBER_COUNT)
		_ember_vel.resize(EMBER_COUNT)
		_ember_life.resize(EMBER_COUNT)
		_ember_max_life.resize(EMBER_COUNT)
		for i in range(EMBER_COUNT):
			_respawn_ember(i, true)


func _respawn_ember(i: int, random_progress: bool = false) -> void:
	var src: Vector3 = _ember_sources[i % _ember_sources.size()]
	_ember_max_life[i] = randf_range(1.6, 3.2)
	_ember_life[i] = randf_range(0.1, _ember_max_life[i]) if random_progress else _ember_max_life[i]
	_ember_pos[i] = src + Vector3(randf_range(-0.25, 0.25), randf_range(0.0, 0.4), randf_range(-0.25, 0.25))
	_ember_vel[i] = Vector3(randf_range(-0.35, 0.55), randf_range(0.85, 1.65), randf_range(-0.35, 0.35))


func _build_breath_puffs() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = BREATH_COUNT
	var sph := SphereMesh.new()
	sph.radius = 0.065
	sph.height = 0.13
	sph.radial_segments = 8
	sph.rings = 5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.92, 0.97, 1.0, 0.44)
	sph.material = mat
	mm.mesh = sph

	_breath_mm = MultiMeshInstance3D.new()
	_breath_mm.name = "FrostyBreathMM"
	_breath_mm.multimesh = mm
	_breath_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_breath_mm)

	_breath_pos.resize(BREATH_COUNT)
	_breath_vel.resize(BREATH_COUNT)
	_breath_life.resize(BREATH_COUNT)
	_breath_max_life.resize(BREATH_COUNT)
	var zero_tf := Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, -50.0, 0.0))
	for i in range(BREATH_COUNT):
		_breath_life[i] = 0.0
		_breath_max_life[i] = 1.0
		mm.set_instance_transform(i, zero_tf)


func _build_combo_sparks() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = SPARK_COUNT
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var mat := ShaderMaterial.new()
	mat.shader = SOFT_PARTICLE_SHADER
	mat.set_shader_parameter("tint_color", Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter("softness", 0.85)
	mat.set_shader_parameter("use_additive_glow", 1.0)
	quad.material = mat
	mm.mesh = quad

	_spark_mm = MultiMeshInstance3D.new()
	_spark_mm.name = "ComboSparksMM"
	_spark_mm.multimesh = mm
	_spark_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spark_mm)

	_spark_pos.resize(SPARK_COUNT)
	_spark_vel.resize(SPARK_COUNT)
	_spark_life.resize(SPARK_COUNT)
	_spark_max_life.resize(SPARK_COUNT)
	_spark_is_gold.resize(SPARK_COUNT)
	var zero_tf := Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, -50.0, 0.0))
	for i in range(SPARK_COUNT):
		_spark_life[i] = 0.0
		_spark_max_life[i] = 1.0
		mm.set_instance_transform(i, zero_tf)
		mm.set_instance_color(i, Color(0.5, 0.9, 1.0, 0.0))


func _tick_snowfall(dt: float, anchor: Vector3) -> void:
	if _snow_mm == null:
		return
	var mm: MultiMesh = _snow_mm.multimesh
	var wind_x: float = 0.95 + sin(_time * 0.45) * 0.55
	var wind_z: float = 0.35 + cos(_time * 0.32) * 0.30
	for i in range(SNOWFLAKE_COUNT):
		var p: Vector3 = _snow_pos[i]
		var ph: float = _snow_phase[i]
		p.x += (wind_x + sin(_time * 1.6 + ph) * 0.65) * dt
		p.y -= _snow_speed[i] * dt
		p.z += (wind_z + cos(_time * 1.4 + ph * 1.3) * 0.55) * dt

		# Wrap seamlessly in a 28x14x28 box centered on the player
		if p.y < anchor.y + 0.15:
			p.y = anchor.y + randf_range(10.5, 14.0)
			p.x = anchor.x + randf_range(-14.0, 14.0)
			p.z = anchor.z + randf_range(-14.0, 14.0)
		else:
			var dx: float = p.x - anchor.x
			var dz: float = p.z - anchor.z
			if dx > 14.0:
				p.x -= 28.0
			elif dx < -14.0:
				p.x += 28.0
			if dz > 14.0:
				p.z -= 28.0
			elif dz < -14.0:
				p.z += 28.0
		_snow_pos[i] = p
		var s: float = _snow_size[i] * clampf((p.y - anchor.y) * 1.4, 0.0, 1.0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), p))


func _tick_aurora(anchor: Vector3) -> void:
	if _aurora_mesh == null:
		return
	_aurora_mesh.position = Vector3(anchor.x, anchor.y + 16.0, anchor.z - 38.0)


func _tick_halos() -> void:
	if _halo_mm == null:
		return
	var mm: MultiMesh = _halo_mm.multimesh
	var dusk_boost: float = lerpf(0.75, 1.45, _dusk_factor)
	for i in range(_halo_positions.size()):
		var pulse: float = 1.0 + sin(_time * 3.8 + float(i) * 1.7) * 0.09
		var sc: float = _halo_scales[i] * dusk_boost * pulse
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), _halo_positions[i]))


func _tick_embers(dt: float) -> void:
	if _ember_mm == null or _ember_sources.is_empty():
		return
	var mm: MultiMesh = _ember_mm.multimesh
	for i in range(EMBER_COUNT):
		_ember_life[i] -= dt
		if _ember_life[i] <= 0.0:
			_respawn_ember(i, false)
		var p: Vector3 = _ember_pos[i] + _ember_vel[i] * dt
		p.x += sin(_time * 2.8 + float(i)) * 0.25 * dt
		_ember_pos[i] = p
		var u: float = clampf(_ember_life[i] / maxf(_ember_max_life[i], 0.01), 0.0, 1.0)
		var sc: float = sin(u * PI) * 1.25
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), p))


func _tick_breath(dt: float, player_velocity: Vector3) -> void:
	if _breath_mm == null or _player == null:
		return
	var spd: float = Vector2(player_velocity.x, player_velocity.z).length()
	_breath_cd -= dt * (2.1 if spd > 1.2 else 1.0)
	if _breath_cd <= 0.0:
		_breath_cd = randf_range(1.9, 2.6)
		var mouth_pos: Vector3 = _player.global_position + Vector3(0.0, 1.38, 0.0)
		var fwd: Vector3 = Vector3(0.0, 0.0, 1.0)
		if _player.has_method("get_tool_forward_direction"):
			fwd = _player.get_tool_forward_direction()
		if _head_skel != null and _head_bone_idx >= 0:
			mouth_pos = _head_skel.to_global(_head_skel.get_bone_global_pose(_head_bone_idx).origin) + fwd * 0.16 + Vector3(0.0, 0.03, 0.0)
		# Emit 3 layered soft puffs per exhale
		for k in range(3):
			var idx: int = _breath_cursor % BREATH_COUNT
			_breath_cursor += 1
			_breath_pos[idx] = mouth_pos + fwd * (0.04 * float(k))
			_breath_vel[idx] = fwd * randf_range(0.45, 0.78) + Vector3(randf_range(-0.12, 0.12), randf_range(0.28, 0.48), randf_range(-0.12, 0.12))
			_breath_max_life[idx] = randf_range(0.72, 1.08)
			_breath_life[idx] = _breath_max_life[idx]

	var mm: MultiMesh = _breath_mm.multimesh
	var zero_tf := Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, -50.0, 0.0))
	for i in range(BREATH_COUNT):
		if _breath_life[i] <= 0.0:
			mm.set_instance_transform(i, zero_tf)
			continue
		_breath_life[i] -= dt
		if _breath_life[i] <= 0.0:
			mm.set_instance_transform(i, zero_tf)
			continue
		_breath_vel[i] *= maxf(1.0 - 2.2 * dt, 0.0)
		_breath_pos[i] += _breath_vel[i] * dt
		var u: float = 1.0 - clampf(_breath_life[i] / maxf(_breath_max_life[i], 0.01), 0.0, 1.0)
		var sc: float = (0.55 + u * 1.45) * sin(u * PI)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), _breath_pos[i]))


func _tick_sparks(dt: float) -> void:
	if _spark_mm == null:
		return
	var mm: MultiMesh = _spark_mm.multimesh
	var zero_tf := Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), Vector3(0.0, -50.0, 0.0))
	for i in range(SPARK_COUNT):
		if _spark_life[i] <= 0.0:
			mm.set_instance_transform(i, zero_tf)
			continue
		_spark_life[i] -= dt
		if _spark_life[i] <= 0.0:
			mm.set_instance_transform(i, zero_tf)
			continue
		_spark_vel[i].y -= 7.8 * dt
		_spark_pos[i] += _spark_vel[i] * dt
		var u: float = clampf(_spark_life[i] / maxf(_spark_max_life[i], 0.01), 0.0, 1.0)
		var sc: float = (0.4 + u * 1.35)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sc, sc, sc)), _spark_pos[i]))
		if _spark_is_gold[i] == 1:
			mm.set_instance_color(i, Color(1.0, 0.86, 0.30, u))
		else:
			mm.set_instance_color(i, Color(0.45, 0.94, 1.0, u))
