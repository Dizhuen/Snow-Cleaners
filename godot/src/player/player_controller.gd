class_name PlayerController
extends CharacterBody3D
## 2.5D top-down XZ character controller with fixed 54-deg FOV-28 camera, 1:1 tool-width scaling,
## dedicated ProceduralAnimator (world-space foot-locking, 2nd-order spring-damper spine/backpack physics,
## idle personality fidgets, tool-locked 2-bone arm IK), blade-only shovel scaling, and Genshin cel shader.

const BASE_SHOVEL_MESH_WIDTH: float = 0.85
const BASE_SHOVEL_MESH_DEPTH: float = 0.6065
const BASE_BLOWER_MESH_WIDTH: float = 1.25
const BASE_BLOWER_MESH_DEPTH: float = 0.7178

const ANIME_TOON_SHADER: Shader = preload("res://src/player/anime_toon.gdshader")

@export var move_speed: float = 5.4
@export var acceleration: float = 28.0
@export var friction: float = 24.0
@export var camera_offset: Vector3 = Vector3(0.0, 15.5, 11.25)
@export var camera_follow_speed: float = 8.0
@export var follow_world_terrain: bool = false

var orbit_camera: FreeOrbitCamera = null
var animator: ProceduralAnimator = ProceduralAnimator.new()

var facing_direction: Vector3 = Vector3(0.0, 0.0, -1.0)
var _joystick_input: Vector2 = Vector2.ZERO
var _arena_half_extents: Vector2 = Vector2(9.4, 7.4)
var _world_min_xz: Vector2 = Vector2(-9.4, -7.4)
var _world_max_xz: Vector2 = Vector2(9.4, 7.4)
var _wind_vector: Vector3 = Vector3.ZERO
var _snow_speed_scale: float = 1.0
var _target_snow_speed_scale: float = 1.0
var _backpack_fill_ratio: float = 0.0

var _skeleton: Skeleton3D = null
var _shovel_handle_node: Node3D = null

var _blower_chassis: Node3D = null
var _blower_auger: Node3D = null
var _blower_chute: Node3D = null
var _blower_wheel_l: Node3D = null
var _blower_wheel_r: Node3D = null
var _blower_chassis_rest_y: float = 0.0

var _anim_time: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _fwd_accel: float = 0.0
var _turn_rate: float = 0.0
var _wall_bump_timer: float = 0.0
var _wall_bump_side: float = 0.0
var _shovel_rest_y: float = 0.02
var _shovel_rest_z: float = 0.70

@onready var tool_controller: ToolController = $ToolController
@onready var visual_root: Node3D = $VisualRoot
@onready var cleaner_model: Node3D = $VisualRoot/CleanerModel
@onready var backpack_fill_mesh: MeshInstance3D = $VisualRoot/BackpackFill
@onready var shovel_visual: Node3D = $VisualRoot/ShovelVisual
@onready var shovel_blade_mesh: Node3D = $VisualRoot/ShovelVisual/ShovelBlade
@onready var blower_visual: Node3D = $VisualRoot/BlowerVisual
@onready var blower_body_mesh: Node3D = $VisualRoot/BlowerVisual/BlowerBody
@onready var camera_rig: Node3D = $CameraRig
@onready var camera_3d: Camera3D = $CameraRig/Camera3D


func _ready() -> void:
	if visual_root != null:
		visual_root.rotation.y = atan2(facing_direction.x, facing_direction.z)
	orbit_camera = FreeOrbitCamera.new()
	orbit_camera.name = "FreeOrbitCamera"
	add_child(orbit_camera)
	orbit_camera.setup(self, camera_rig, camera_3d)
	if shovel_visual != null:
		_shovel_rest_y = shovel_visual.position.y
		_shovel_rest_z = shovel_visual.position.z
	if backpack_fill_mesh != null:
		backpack_fill_mesh.visible = false
		var bp_mat: StandardMaterial3D = backpack_fill_mesh.material_override as StandardMaterial3D
		if bp_mat != null:
			bp_mat.emission_enabled = true
			bp_mat.emission = Color(1.0, 0.88, 0.35, 1.0)
			bp_mat.emission_energy_multiplier = 0.0
	_bind_skeleton_and_parts()
	_apply_anime_toon_shader()
	reset_procedural_pose()
	if tool_controller != null:
		tool_controller.active_tool_changed.connect(_on_active_tool_changed)
		tool_controller.backpack_changed.connect(_on_backpack_changed)
		tool_controller.tool_dimensions_changed.connect(_update_tool_visual_scale)
		_on_active_tool_changed(tool_controller.active_tool)
		_on_backpack_changed(tool_controller.backpack_snow, tool_controller.get_backpack_capacity())
		_update_tool_visual_scale()
	_update_skeleton_animation(0.016, 0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_joystick_input = Vector2.ZERO
		velocity = Vector3.ZERO


func reset_procedural_pose() -> void:
	_prev_velocity = Vector3.ZERO
	_fwd_accel = 0.0
	_wall_bump_timer = 0.0
	if animator != null:
		animator.reset(visual_root)


func get_articulated_part_names() -> PackedStringArray:
	return animator.get_bone_names() if animator != null else PackedStringArray()


func get_blower_part_names() -> PackedStringArray:
	var out := PackedStringArray()
	for node: Node3D in [_blower_chassis, _blower_auger, _blower_chute, _blower_wheel_l, _blower_wheel_r]:
		if node != null:
			out.append(node.name)
	return out


func rotate_camera_yaw(delta_rad: float) -> void:
	if orbit_camera != null:
		orbit_camera.add_orbit(delta_rad, 0.0)


func get_camera_yaw() -> float:
	return orbit_camera.get_yaw() if orbit_camera != null else 0.0


func set_joystick_direction(dir: Vector2) -> void:
	if dir.length_squared() > 1.0:
		_joystick_input = dir.normalized()
	else:
		_joystick_input = dir


func set_arena_bounds(half_extents: Vector2, margin: float = 0.55) -> void:
	_arena_half_extents = Vector2(
		maxf(half_extents.x - margin, 1.0),
		maxf(half_extents.y - margin, 1.0)
	)
	_world_min_xz = -_arena_half_extents
	_world_max_xz = _arena_half_extents


func set_world_bounds(min_xz: Vector2, max_xz: Vector2, margin: float = 0.55) -> void:
	_world_min_xz = Vector2(min_xz.x + margin, min_xz.y + margin)
	_world_max_xz = Vector2(max_xz.x - margin, max_xz.y - margin)
	_arena_half_extents = (_world_max_xz - _world_min_xz) * 0.5


func set_wind_velocity(wind: Vector3) -> void:
	_wind_vector = wind


func set_snow_resistance_scale(scale_val: float) -> void:
	_target_snow_speed_scale = clampf(scale_val, 0.60, 1.0)


func get_snow_resistance_scale() -> float:
	return _snow_speed_scale


func get_tool_forward_direction() -> Vector3:
	if visual_root != null:
		var yaw: float = visual_root.rotation.y
		return Vector3(sin(yaw), 0.0, cos(yaw)).normalized()
	return facing_direction


func get_backpack_world_position() -> Vector3:
	if visual_root != null:
		return visual_root.to_global(Vector3(0.0, 1.15, -0.25))
	return global_position + Vector3(0.0, 1.15, 0.0)


func _physics_process(delta: float) -> void:
	var kb_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var input_dir: Vector2 = _joystick_input if _joystick_input.length_squared() > 0.01 else kb_dir
	if input_dir.length_squared() > 1.0:
		input_dir = input_dir.normalized()

	var move_vec: Vector3 = orbit_camera.get_move_vector_xz(input_dir) if orbit_camera != null else Vector3(input_dir.x, 0.0, input_dir.y)
	var move_world_x: float = move_vec.x
	var move_world_z: float = move_vec.z

	_snow_speed_scale = lerpf(_snow_speed_scale, _target_snow_speed_scale, minf(12.0 * delta, 1.0))
	var eff_speed: float = move_speed * _snow_speed_scale
	var target_vel := Vector3(move_world_x * eff_speed, 0.0, move_world_z * eff_speed)
	var rate: float = acceleration if input_dir.length_squared() > 0.001 else friction
	velocity = velocity.move_toward(target_vel, rate * delta)
	velocity.y = 0.0

	var prev_pos: Vector3 = global_position
	move_and_slide()

	var hit_wall: bool = false
	if get_slide_collision_count() > 0 and input_dir.length_squared() > 0.05:
		for i in range(get_slide_collision_count()):
			var col: KinematicCollision3D = get_slide_collision(i)
			if col != null and absf(col.get_normal().y) < 0.5:
				hit_wall = true
				var fwd: Vector3 = get_tool_forward_direction()
				var right: Vector3 = Vector3(fwd.z, 0.0, -fwd.x)
				_wall_bump_side = clampf(col.get_normal().dot(right), -1.0, 1.0)
				break

	var clamped_x: float = clampf(global_position.x, _world_min_xz.x, _world_max_xz.x)
	var clamped_z: float = clampf(global_position.z, _world_min_xz.y, _world_max_xz.y)
	if (absf(global_position.x - clamped_x) > 0.002 or absf(global_position.z - clamped_z) > 0.002) and input_dir.length_squared() > 0.05:
		hit_wall = true
		_wall_bump_side = sin(_anim_time * 7.0) * 0.6
	var ground_y: float = WorldTerrain.get_height(clamped_x, clamped_z) if follow_world_terrain else maxf(global_position.y, 0.0)
	global_position = Vector3(clamped_x, ground_y, clamped_z)

	if hit_wall and _wall_bump_timer <= 0.08:
		_wall_bump_timer = 0.32
		if animator != null:
			animator.trigger_wall_bump(_wall_bump_side)

	var prev_yaw: float = visual_root.rotation.y if visual_root != null else 0.0
	if input_dir.length_squared() > 0.01:
		facing_direction = Vector3(move_world_x, 0.0, move_world_z).normalized()
		if visual_root != null:
			var target_yaw: float = atan2(facing_direction.x, facing_direction.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(14.0 * delta, 1.0))
			var yaw_delta: float = wrapf(visual_root.rotation.y - prev_yaw, -PI, PI)
			_turn_rate = lerpf(_turn_rate, clampf(yaw_delta / maxf(delta, 0.001), -8.0, 8.0), minf(12.0 * delta, 1.0))
	else:
		_turn_rate = lerpf(_turn_rate, 0.0, minf(10.0 * delta, 1.0))

	var fwd_dir: Vector3 = get_tool_forward_direction()
	var dv_fwd: float = (velocity - _prev_velocity).dot(fwd_dir) / maxf(delta, 0.001)
	_fwd_accel = lerpf(_fwd_accel, clampf(dv_fwd, -18.0, 18.0), minf(10.0 * delta, 1.0))

	if orbit_camera != null:
		orbit_camera.step_camera(delta)

	var moved_dist: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
	_update_skeleton_animation(delta, moved_dist)
	_prev_velocity = velocity


func _bind_skeleton_and_parts() -> void:
	if cleaner_model != null:
		_skeleton = cleaner_model.find_child("Skeleton3D", true, false) as Skeleton3D
		if _skeleton == null:
			for child in cleaner_model.find_children("*", "Skeleton3D", true, false):
				_skeleton = child as Skeleton3D
				break
		if _skeleton != null and animator != null:
			animator.bind(_skeleton)

	if shovel_blade_mesh != null:
		_shovel_handle_node = shovel_blade_mesh.find_child("Shovel_Handle", true, false) as Node3D

	if blower_body_mesh != null:
		_blower_chassis = blower_body_mesh.find_child("Blower_Chassis", true, false) as Node3D
		_blower_auger = blower_body_mesh.find_child("Auger_Rotor", true, false) as Node3D
		_blower_chute = blower_body_mesh.find_child("Chute_Nozzle", true, false) as Node3D
		_blower_wheel_l = blower_body_mesh.find_child("Wheel_L", true, false) as Node3D
		_blower_wheel_r = blower_body_mesh.find_child("Wheel_R", true, false) as Node3D
		if _blower_chassis != null:
			_blower_chassis_rest_y = _blower_chassis.position.y


func _apply_anime_toon_shader() -> void:
	if cleaner_model == null or ANIME_TOON_SHADER == null:
		return
	var meshes: Array[Node] = cleaner_model.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var surf_count: int = mi.mesh.get_surface_count()
		for s in range(surf_count):
			var orig_mat: Material = mi.get_active_material(s)
			var std: StandardMaterial3D = orig_mat as StandardMaterial3D
			if std == null:
				continue
			var smat := ShaderMaterial.new()
			smat.shader = ANIME_TOON_SHADER
			smat.set_shader_parameter("albedo_color", std.albedo_color)
			if std.albedo_texture != null:
				smat.set_shader_parameter("albedo_tex", std.albedo_texture)
				smat.set_shader_parameter("use_albedo_tex", true)
			var is_alpha: bool = (
				std.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				or std.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			)
			smat.set_shader_parameter("use_alpha_scissor", is_alpha)
			if mi.name == "Face":
				if not is_alpha:
					smat.set_shader_parameter("albedo_color", std.albedo_color * Color(0.95, 0.87, 0.83, 1.0))
				smat.set_shader_parameter("shadow_tint", Color(0.92, 0.72, 0.70))
				smat.set_shader_parameter("cel_threshold", 0.06)
				smat.set_shader_parameter("cel_smoothness", 0.035)
				smat.set_shader_parameter("shadow_floor", 0.64)
				smat.set_shader_parameter("light_gain", 0.32)
				smat.set_shader_parameter("shadow_map_soften", 0.88)
				smat.set_shader_parameter("rim_strength", 0.12)
			else:
				smat.set_shader_parameter("shadow_tint", Color(0.84, 0.70, 0.82))
				smat.set_shader_parameter("cel_threshold", 0.08)
				smat.set_shader_parameter("cel_smoothness", 0.015)
				smat.set_shader_parameter("shadow_floor", 0.62)
				smat.set_shader_parameter("light_gain", 0.36)
				smat.set_shader_parameter("shadow_map_soften", 0.65)
				smat.set_shader_parameter("rim_strength", 0.26)
			mi.set_surface_override_material(s, smat)


func _update_skeleton_animation(delta: float, moved_dist: float) -> void:
	var dt: float = clampf(delta, 0.001, 0.033)
	_anim_time += delta
	if _wall_bump_timer > 0.0:
		_wall_bump_timer = maxf(_wall_bump_timer - delta, 0.0)

	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var speed_norm: float = clampf(flat_vel.length() / maxf(move_speed, 0.1), 0.0, 1.2)
	var is_blower: bool = (
		tool_controller != null
		and tool_controller.active_tool == ToolController.ToolType.BLOWER
	)
	var snow_effort: float = clampf((1.0 - _snow_speed_scale) / 0.34, 0.0, 1.0)
	var bump_ratio: float = (_wall_bump_timer / 0.32) if _wall_bump_timer > 0.0 else 0.0
	var bump_wave: float = sin(bump_ratio * PI)

	# Drive mechanical snow-blower parts
	var blower_vib: float = 0.0
	var smooth_k: float = minf(16.0 * dt, 1.0)
	if blower_visual != null and blower_visual.visible:
		var running: float = 1.0 if (speed_norm > 0.08 or snow_effort > 0.05) else 0.22
		blower_vib = sin(_anim_time * 42.0) * 0.008 * running
		if _blower_auger != null:
			_blower_auger.rotation.x += delta * (18.0 * running + snow_effort * 8.0)
		var wheel_roll: float = moved_dist / 0.17
		if _blower_wheel_l != null:
			_blower_wheel_l.rotation.x += wheel_roll
		if _blower_wheel_r != null:
			_blower_wheel_r.rotation.x += wheel_roll
		if _blower_chute != null:
			var chute_yaw: float = sin(_anim_time * (4.2 if running > 0.5 else 1.2)) * (0.28 if running > 0.5 else 0.07)
			_blower_chute.rotation.y = lerpf(_blower_chute.rotation.y, chute_yaw, smooth_k)
		if _blower_chassis != null:
			_blower_chassis.position.y = _blower_chassis_rest_y + absf(blower_vib)
			_blower_chassis.rotation.z = sin(_anim_time * 36.0) * 0.015 * running

	if animator != null:
		animator.update(
			dt,
			visual_root,
			velocity,
			move_speed,
			_fwd_accel,
			_turn_rate,
			snow_effort,
			bump_wave,
			is_blower,
			shovel_visual,
			_shovel_rest_y,
			_shovel_rest_z,
			blower_visual,
			blower_vib
		)


func _on_active_tool_changed(tool_id: int) -> void:
	if shovel_visual != null:
		shovel_visual.visible = (tool_id == ToolController.ToolType.SHOVEL)
	if blower_visual != null:
		blower_visual.visible = (tool_id == ToolController.ToolType.BLOWER)
	_update_tool_visual_scale()


func _update_tool_visual_scale() -> void:
	if tool_controller == null or tool_controller.config == null:
		return
	var cfg: UpgradeConfig = tool_controller.config
	if shovel_visual != null:
		_shovel_rest_z = cfg.shovel_forward_offset
		shovel_visual.position.z = _shovel_rest_z
	if shovel_blade_mesh != null:
		var sw: float = cfg.get_shovel_width(tool_controller.shovel_level)
		var sd: float = maxf(cfg.shovel_depth, 0.1)
		var sx: float = sw / BASE_SHOVEL_MESH_WIDTH
		shovel_blade_mesh.scale = Vector3(sx, 1.0, sd / BASE_SHOVEL_MESH_DEPTH)
		if _shovel_handle_node != null:
			_shovel_handle_node.scale.x = 1.0 / maxf(sx, 0.01)
	if blower_visual != null:
		blower_visual.position.z = cfg.blower_forward_offset
	if blower_body_mesh != null:
		var bl_lvl: int = maxi(tool_controller.blower_level, 1)
		var bw: float = cfg.get_blower_width(bl_lvl)
		var bd: float = maxf(cfg.blower_depth, 0.1)
		blower_body_mesh.scale = Vector3(bw / BASE_BLOWER_MESH_WIDTH, 1.0, bd / BASE_BLOWER_MESH_DEPTH)


func _on_backpack_changed(current: float, max_cap: float) -> void:
	var ratio: float = clampf(current / maxf(max_cap, 1.0), 0.0, 1.0)
	_backpack_fill_ratio = ratio
	if backpack_fill_mesh == null:
		return
	backpack_fill_mesh.visible = false
