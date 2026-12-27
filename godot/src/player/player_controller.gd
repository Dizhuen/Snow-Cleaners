class_name PlayerController
extends CharacterBody3D
## 2.5D top-down XZ character controller with fixed 54-deg FOV-28 camera, 1:1 tool-width scaling,
## full-body 22-bone procedural Skeleton3D animation (cycloid 2-bone leg IK with heel-strike/toe-off,
## phase-delayed spine/chest/backpack spring inertia, clavicle protraction, wrist-aligned 2-bone arm IK,
## contrapposto idle breathing & gaze), blade-only shovel scaling, and Genshin-style cel/toon shader.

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

var facing_direction: Vector3 = Vector3(0.0, 0.0, -1.0)
var _joystick_input: Vector2 = Vector2.ZERO
var _arena_half_extents: Vector2 = Vector2(9.4, 7.4)
var _world_min_xz: Vector2 = Vector2(-9.4, -7.4)
var _world_max_xz: Vector2 = Vector2(9.4, 7.4)
var _wind_vector: Vector3 = Vector3.ZERO
var _snow_speed_scale: float = 1.0
var _target_snow_speed_scale: float = 1.0
var _backpack_fill_ratio: float = 0.0

# Real Skeleton3D humanoid rig from player_cleaner.glb (all 22 bones)
var _skeleton: Skeleton3D = null
var _bones: Dictionary = {}  # bone_name -> bone_idx
var _rest_rot: Dictionary = {}  # bone_idx -> Quaternion
var _rest_pos: Dictionary = {}  # bone_idx -> Vector3

# Shovel handle node (compensated against scale.x so only the steel scoop widens!)
var _shovel_handle_node: Node3D = null

# Rigid snow-blower mechanical nodes
var _blower_chassis: Node3D = null
var _blower_auger: Node3D = null
var _blower_chute: Node3D = null
var _blower_wheel_l: Node3D = null
var _blower_wheel_r: Node3D = null
var _blower_chassis_rest_y: float = 0.0

# Dynamic spring-damper full-body animation state
var _anim_time: float = 0.0
var _walk_phase: float = 0.0
var _move_blend: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _fwd_accel: float = 0.0
var _turn_rate: float = 0.0
var _wall_bump_timer: float = 0.0
var _wall_bump_side: float = 0.0
var _shovel_rest_y: float = 0.02
var _shovel_rest_z: float = 0.70

# Secondary spring-damper channels for organic follow-through & inertia
var _spine_pitch: float = 0.0
var _spine_pitch_vel: float = 0.0
var _spine_roll: float = 0.0
var _spine_roll_vel: float = 0.0
var _chest_lag_pitch: float = 0.0
var _chest_lag_pitch_vel: float = 0.0
var _chest_lag_yaw: float = 0.0
var _chest_lag_yaw_vel: float = 0.0
var _head_yaw: float = 0.0
var _head_yaw_vel: float = 0.0
var _head_roll: float = 0.0
var _head_roll_vel: float = 0.0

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
	_spine_pitch = 0.0
	_spine_pitch_vel = 0.0
	_spine_roll = 0.0
	_spine_roll_vel = 0.0
	_chest_lag_pitch = 0.0
	_chest_lag_pitch_vel = 0.0
	_chest_lag_yaw = 0.0
	_chest_lag_yaw_vel = 0.0
	_head_yaw = 0.0
	_head_yaw_vel = 0.0
	_head_roll = 0.0
	_head_roll_vel = 0.0
	_wall_bump_timer = 0.0
	_walk_phase = 0.0
	_move_blend = 0.0


func get_articulated_part_names() -> PackedStringArray:
	var out := PackedStringArray()
	for bname: String in _bones.keys():
		out.append(bname)
	return out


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
		_spine_pitch_vel -= 2.8
		_chest_lag_pitch_vel -= 3.2
		_spine_roll_vel += _wall_bump_side * 2.5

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

	# Track forward acceleration for start-anticipation & stop-follow-through inertia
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
		if _skeleton != null:
			for bname: String in [
				"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
				"Shoulder_L", "UpperArm_L", "LowerArm_L", "Hand_L",
				"Shoulder_R", "UpperArm_R", "LowerArm_R", "Hand_R",
				"UpperLeg_L", "LowerLeg_L", "Foot_L", "Toe_L",
				"UpperLeg_R", "LowerLeg_R", "Foot_R", "Toe_R"
			]:
				var idx: int = _skeleton.find_bone(bname)
				if idx >= 0:
					_bones[bname] = idx
					var rest_t: Transform3D = _skeleton.get_bone_rest(idx)
					_rest_rot[idx] = rest_t.basis.get_rotation_quaternion()
					_rest_pos[idx] = rest_t.origin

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


static func _spring_step(val: float, vel: float, target: float, stiffness: float, damping: float, dt: float) -> Vector2:
	var accel: float = (target - val) * stiffness - vel * damping
	vel += accel * dt
	val += vel * dt
	return Vector2(val, vel)


func _set_bone_euler_offset(bname: String, euler_rad: Vector3) -> void:
	if _skeleton == null or not _bones.has(bname):
		return
	var idx: int = _bones[bname]
	var base_q: Quaternion = _rest_rot[idx]
	_skeleton.set_bone_pose_rotation(idx, (base_q * Quaternion.from_euler(euler_rad)).normalized())


func _set_bone_skel_euler(bname: String, euler_skel_rad: Vector3) -> void:
	## Applies a world/skeleton-space Euler rotation cleanly on top of a bone's rest pose,
	## immune to arbitrary local bone roll/flip conventions (ideal for shoulders, clavicles, ankles).
	if _skeleton == null or not _bones.has(bname):
		return
	var idx: int = _bones[bname]
	var parent_idx: int = _skeleton.get_bone_parent(idx)
	var parent_gq: Quaternion = _skeleton.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion() if parent_idx >= 0 else Quaternion.IDENTITY
	var parent_rest_gq: Quaternion = _skeleton.get_bone_global_rest(parent_idx).basis.get_rotation_quaternion() if parent_idx >= 0 else Quaternion.IDENTITY
	var rest_gq: Quaternion = _skeleton.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	var inherited_gq: Quaternion = (parent_gq * parent_rest_gq.inverse()) * rest_gq
	var delta_q: Quaternion = Quaternion.from_euler(euler_skel_rad)
	_skeleton.set_bone_pose_rotation(idx, (parent_gq.inverse() * (delta_q * inherited_gq)).normalized())


func _solve_two_bone_ik(upper_name: String, lower_name: String, end_name: String, target_skel: Vector3, pole_skel: Vector3) -> void:
	## Exact analytical 2-bone IK solver in Skeleton3D space (works cleanly for both legs and arms!).
	if _skeleton == null or not _bones.has(upper_name) or not _bones.has(lower_name) or not _bones.has(end_name):
		return
	var u_idx: int = _bones[upper_name]
	var l_idx: int = _bones[lower_name]
	var e_idx: int = _bones[end_name]
	_skeleton.set_bone_pose_rotation(u_idx, _rest_rot[u_idx])
	_skeleton.set_bone_pose_rotation(l_idx, _rest_rot[l_idx])

	var p_root: Vector3 = _skeleton.get_bone_global_pose(u_idx).origin
	var p_mid: Vector3 = _skeleton.get_bone_global_pose(l_idx).origin
	var p_end: Vector3 = _skeleton.get_bone_global_pose(e_idx).origin
	var l1: float = p_root.distance_to(p_mid)
	var l2: float = p_mid.distance_to(p_end)
	if l1 < 0.01 or l2 < 0.01:
		return

	var to_t: Vector3 = target_skel - p_root
	var raw_dist: float = to_t.length()
	if raw_dist < 0.001:
		return
	var dir_t: Vector3 = to_t / raw_dist
	var dist: float = clampf(raw_dist, absf(l1 - l2) + 0.025, (l1 + l2) - 0.008)
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	var pole_vec: Vector3 = (pole_skel - p_root) - dir_t * (pole_skel - p_root).dot(dir_t)
	if pole_vec.length_squared() < 0.0001:
		pole_vec = Vector3.FORWARD
	else:
		pole_vec = pole_vec.normalized()
	var target_mid: Vector3 = p_root + dir_t * (l1 * cos_a) + pole_vec * (l1 * sin_a)

	# Aim upper bone -> target_mid
	var cur_u_dir: Vector3 = (p_mid - p_root).normalized()
	var des_u_dir: Vector3 = (target_mid - p_root).normalized()
	var q_u_delta := Quaternion(cur_u_dir, des_u_dir)
	var u_parent: int = _skeleton.get_bone_parent(u_idx)
	var u_parent_q: Quaternion = _skeleton.get_bone_global_pose(u_parent).basis.get_rotation_quaternion() if u_parent >= 0 else Quaternion.IDENTITY
	var u_cur_gq: Quaternion = _skeleton.get_bone_global_pose(u_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(u_idx, (u_parent_q.inverse() * (q_u_delta * u_cur_gq)).normalized())

	# Aim lower bone -> target_skel
	var p_mid2: Vector3 = _skeleton.get_bone_global_pose(l_idx).origin
	var p_end2: Vector3 = _skeleton.get_bone_global_pose(e_idx).origin
	var cur_l_dir: Vector3 = (p_end2 - p_mid2).normalized()
	var des_l_dir: Vector3 = (target_skel - p_mid2).normalized()
	var q_l_delta := Quaternion(cur_l_dir, des_l_dir)
	var l_parent_q: Quaternion = _skeleton.get_bone_global_pose(u_idx).basis.get_rotation_quaternion()
	var l_cur_gq: Quaternion = _skeleton.get_bone_global_pose(l_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(l_idx, (l_parent_q.inverse() * (q_l_delta * l_cur_gq)).normalized())


func _solve_foot_orientation(foot_name: String, toe_name: String, desired_pitch: float, desired_yaw: float, toe_flex: float) -> void:
	## Keep foot planted cleanly in world-forward orientation with heel-strike / toe-off roll & toe flex!
	if _skeleton == null or not _bones.has(foot_name):
		return
	var f_idx: int = _bones[foot_name]
	var f_parent: int = _skeleton.get_bone_parent(f_idx)
	var parent_gq: Quaternion = _skeleton.get_bone_global_pose(f_parent).basis.get_rotation_quaternion() if f_parent >= 0 else Quaternion.IDENTITY
	var rest_gq: Quaternion = _skeleton.get_bone_global_rest(f_idx).basis.get_rotation_quaternion()
	var desired_gq: Quaternion = (Quaternion(Vector3.UP, desired_yaw) * Quaternion(Vector3.RIGHT, desired_pitch)) * rest_gq
	_skeleton.set_bone_pose_rotation(f_idx, (parent_gq.inverse() * desired_gq).normalized())
	if _bones.has(toe_name):
		_set_bone_euler_offset(toe_name, Vector3(toe_flex, 0.0, 0.0))


static func _eval_gait_foot(phase: float, stride_z: float, step_h: float) -> Vector3:
	## Asymmetric biomechanical gait curve: 60% grounded stance sweep + 40% snappy knee-lift swing.
	## Returns Vector3(z_offset, y_lift, foot_pitch_rad).
	var u: float = fposmod(phase / TAU, 1.0)
	if u < 0.42:
		# Swing phase (0.0 -> 0.42): lift foot early, swing forward, prepare heel-strike
		var t: float = u / 0.42
		var smooth_t: float = t * t * (3.0 - 2.0 * t)
		var z_off: float = lerpf(-stride_z, stride_z, smooth_t)
		var lift: float = pow(sin(t * PI), 0.78) * step_h
		# Relaxed plantarflexion at lift-off -> dorsiflexed heel-strike anticipation at landing
		var pitch: float = lerpf(-0.30, 0.24, smooth_t) * sin(t * PI * 0.85 + 0.15)
		return Vector3(z_off, lift, pitch)
	else:
		# Stance phase (0.42 -> 1.0): planted firmly on snow, linear backward push -> toe-off
		var t: float = (u - 0.42) / 0.58
		var z_off: float = lerpf(stride_z, -stride_z, t)
		var pitch: float = 0.0
		if t < 0.18:
			# Heel-strike settle to flat foot
			pitch = lerpf(0.22, 0.0, t / 0.18)
		elif t > 0.72:
			# Toe-off roll
			var push_t: float = (t - 0.72) / 0.28
			pitch = -push_t * 0.34
		return Vector3(z_off, 0.0, pitch)


func _update_skeleton_animation(delta: float, moved_dist: float) -> void:
	var dt: float = clampf(delta, 0.001, 0.033)
	_anim_time += delta
	if _wall_bump_timer > 0.0:
		_wall_bump_timer = maxf(_wall_bump_timer - delta, 0.0)

	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var horiz_speed: float = flat_vel.length()
	var speed_norm: float = clampf(horiz_speed / maxf(move_speed, 0.1), 0.0, 1.2)
	_move_blend = lerpf(_move_blend, clampf(speed_norm, 0.0, 1.0), minf(11.0 * dt, 1.0))
	var idle_w: float = 1.0 - _move_blend

	var is_blower: bool = (
		tool_controller != null
		and tool_controller.active_tool == ToolController.ToolType.BLOWER
	)
	var snow_effort: float = clampf((1.0 - _snow_speed_scale) / 0.34, 0.0, 1.0)
	var bump_ratio: float = (_wall_bump_timer / 0.32) if _wall_bump_timer > 0.0 else 0.0
	var bump_wave: float = sin(bump_ratio * PI)

	if speed_norm > 0.04:
		# Crisp, lively stride cadence scaled to ground speed & effort
		_walk_phase += delta * (7.2 + speed_norm * 5.2)

	var walk_sin: float = sin(_walk_phase)
	var walk_cos: float = cos(_walk_phase)
	# Phase-delayed waves for authentic spine/chest/shoulder follow-through (overlap!)
	var spine_sin: float = sin(_walk_phase - 0.35)
	var chest_cos: float = cos(_walk_phase - 0.65)
	var breath: float = sin(_anim_time * 2.2)
	var breath_lag: float = sin(_anim_time * 2.2 - 0.45)
	var idle_sway: float = sin(_anim_time * 0.88)

	# 1. Tool visuals FIRST so analytical arm IK locks 100% onto the live animated tool handles!
	var smooth_k: float = minf(16.0 * dt, 1.0)
	var shovel_thrust: float = 0.0
	if shovel_visual != null and shovel_visual.visible:
		# Rhythmic push-scoop-thrust synced with stride + deep-snow effort + warm idle breathing sway
		var idle_bob_y: float = breath * 0.020 * idle_w
		var idle_sway_x: float = idle_sway * 0.032 * idle_w
		var idle_sway_z: float = cos(_anim_time * 2.2) * 0.018 * idle_w
		var walk_thrust_z: float = walk_sin * (0.075 * _move_blend + 0.055 * snow_effort)
		var walk_dip_y: float = -walk_cos * 0.028 * _move_blend + absf(walk_sin) * 0.024 * _move_blend
		var walk_sweep_x: float = walk_sin * 0.048 * _move_blend + clampf(-_turn_rate * 0.020, -0.07, 0.07)

		shovel_thrust = walk_thrust_z
		var target_sh_x: float = idle_sway_x + walk_sweep_x
		var target_sh_y: float = _shovel_rest_y + idle_bob_y + walk_dip_y
		var target_sh_z: float = _shovel_rest_z + idle_sway_z + walk_thrust_z - bump_wave * 0.07
		var target_sh_pitch: float = -snow_effort * 0.16 - walk_sin * 0.09 * _move_blend - bump_wave * 0.18 + breath * 0.028 * idle_w
		var target_sh_yaw: float = walk_sin * 0.10 * _move_blend + idle_sway * 0.05 * idle_w + clampf(-_turn_rate * 0.035, -0.14, 0.14)

		shovel_visual.position.x = lerpf(shovel_visual.position.x, target_sh_x, smooth_k)
		shovel_visual.position.y = lerpf(shovel_visual.position.y, target_sh_y, smooth_k)
		shovel_visual.position.z = lerpf(shovel_visual.position.z, target_sh_z, smooth_k)
		shovel_visual.rotation.x = lerpf(shovel_visual.rotation.x, target_sh_pitch, smooth_k)
		shovel_visual.rotation.y = lerpf(shovel_visual.rotation.y, target_sh_yaw, smooth_k)

	var blower_vib: float = 0.0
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

	# 2. Multi-spring torso inertia (start anticipation, stop follow-through, turn bank & backpack weight)
	var accel_lean: float = clampf(_fwd_accel * 0.012, -0.14, 0.16)
	var target_pitch: float = (0.12 if is_blower else 0.19) * _move_blend + snow_effort * 0.18 + accel_lean + breath * 0.032 * idle_w
	var target_roll: float = clampf(-_turn_rate * 0.048 + spine_sin * 0.075 * _move_blend + idle_sway * 0.040 * idle_w, -0.26, 0.26)
	var sp_p: Vector2 = _spring_step(_spine_pitch, _spine_pitch_vel, target_pitch, 110.0, 12.0, dt)
	var sp_r: Vector2 = _spring_step(_spine_roll, _spine_roll_vel, target_roll, 110.0, 12.0, dt)
	_spine_pitch = sp_p.x
	_spine_pitch_vel = sp_p.y
	_spine_roll = sp_r.x
	_spine_roll_vel = sp_r.y

	# Secondary softer spring on UpperChest/backpack for realistic follow-through
	var ch_p: Vector2 = _spring_step(_chest_lag_pitch, _chest_lag_pitch_vel, _spine_pitch + snow_effort * 0.06, 68.0, 9.5, dt)
	var ch_y: Vector2 = _spring_step(_chest_lag_yaw, _chest_lag_yaw_vel, -chest_cos * 0.18 * _move_blend + (0.09 if not is_blower else 0.0) - clampf(_turn_rate * 0.05, -0.18, 0.18), 72.0, 10.0, dt)
	_chest_lag_pitch = ch_p.x
	_chest_lag_pitch_vel = ch_p.y
	_chest_lag_yaw = ch_y.x
	_chest_lag_yaw_vel = ch_y.y

	# Expressive idle gaze & turn look-ahead via soft springs
	var idle_look_yaw: float = (sin(_anim_time * 0.68) * 0.18 + sin(_anim_time * 1.42) * 0.07) * idle_w
	var idle_head_tilt: float = sin(_anim_time * 0.88 + 0.7) * 0.09 * idle_w
	var target_head_yaw: float = clampf(-_turn_rate * 0.14, -0.40, 0.40) + idle_look_yaw - walk_sin * 0.06 * _move_blend
	var target_head_roll: float = idle_head_tilt - _spine_roll * 0.48
	var hy: Vector2 = _spring_step(_head_yaw, _head_yaw_vel, target_head_yaw, 64.0, 10.5, dt)
	var hr: Vector2 = _spring_step(_head_roll, _head_roll_vel, target_head_roll, 58.0, 10.0, dt)
	_head_yaw = hy.x
	_head_yaw_vel = hy.y
	_head_roll = hr.x
	_head_roll_vel = hr.y

	if _skeleton != null:
		# 3. Hips: double-frequency vertical bounce, lateral weight transfer, Trendelenburg pelvic tilt & yaw
		var hips_yaw: float = walk_cos * 0.16 * _move_blend + idle_sway * 0.07 * idle_w
		if _bones.has("Hips"):
			var h_idx: int = _bones["Hips"]
			var h_pos: Vector3 = _rest_pos[h_idx]
			# Lowest at double-support contact, highest at single-leg passing; drops lower in deep snow!
			var walk_bob_y: float = (-0.032 - absf(walk_cos) * 0.038 - snow_effort * 0.038) * _move_blend
			var idle_bob_y: float = (-0.018 + breath * 0.009) * idle_w
			var hips_sway_x: float = walk_sin * 0.036 * _move_blend + idle_sway * 0.026 * idle_w
			var hips_fwd_z: float = 0.032 * _move_blend + 0.028 * snow_effort
			_skeleton.set_bone_pose_position(h_idx, h_pos + Vector3(hips_sway_x, walk_bob_y + idle_bob_y, hips_fwd_z))

			var hips_roll: float = walk_sin * 0.085 * _move_blend + idle_sway * 0.055 * idle_w
			var hips_pitch: float = 0.045 * _move_blend + 0.04 * snow_effort
			_set_bone_euler_offset("Hips", Vector3(hips_pitch, hips_yaw, hips_roll))

		# 4. Full Spine -> Chest -> UpperChest -> Clavicles -> Neck -> Head chain
		_set_bone_euler_offset("Spine", Vector3(_spine_pitch * 0.36, _chest_lag_yaw * 0.38, _spine_roll * 0.34))
		_set_bone_euler_offset("Chest", Vector3(_spine_pitch * 0.34 + breath * 0.028 * idle_w, _chest_lag_yaw * 0.34, _spine_roll * 0.34))
		_set_bone_euler_offset("UpperChest", Vector3(_chest_lag_pitch * 0.30 + breath_lag * 0.018 * idle_w, _chest_lag_yaw * 0.28, _spine_roll * 0.32))

		# Clavicles (Shoulder_L / Shoulder_R): breath rise + forward protraction during shovel thrust!
		var sh_lift: float = breath_lag * 0.045 * idle_w + bump_wave * 0.08
		var sh_protract_l: float = 0.08 * _move_blend + shovel_thrust * 1.1 + walk_sin * 0.09 * _move_blend
		var sh_protract_r: float = 0.08 * _move_blend + shovel_thrust * 1.1 - walk_sin * 0.09 * _move_blend
		_set_bone_skel_euler("Shoulder_L", Vector3(0.0, sh_protract_l, sh_lift))
		_set_bone_skel_euler("Shoulder_R", Vector3(0.0, -sh_protract_r, -sh_lift))

		# Neck & Head counter-stabilization + living gaze
		_set_bone_euler_offset("Neck", Vector3(-_spine_pitch * 0.30, _head_yaw * 0.38, _head_roll * 0.36))
		_set_bone_euler_offset("Head", Vector3(-_chest_lag_pitch * 0.42 + breath * 0.022 * idle_w, _head_yaw * 0.62, _head_roll * 0.64))

		# 5. Biomechanical Cycloid 2-Bone Leg IK + Heel-Strike / Toe-Off Ankles & Toes
		var stride_z: float = (0.30 + 0.08 * snow_effort) * _move_blend
		var step_h: float = (0.15 + 0.06 * snow_effort) * _move_blend
		var stance_x: float = 0.086 + 0.022 * _move_blend + 0.025 * snow_effort

		# Left leg
		var gait_l: Vector3 = _eval_gait_foot(_walk_phase, stride_z, step_h)
		var foot_l_target := Vector3(
			stance_x + idle_sway * 0.004 * idle_w,
			0.089 + gait_l.y * _move_blend,
			lerpf(0.028, -0.025 + gait_l.x, _move_blend)
		)
		var knee_pole_l := Vector3(stance_x + 0.08 + hips_yaw * 0.25, 0.47, 0.72)
		_solve_two_bone_ik("UpperLeg_L", "LowerLeg_L", "Foot_L", foot_l_target, knee_pole_l)
		var foot_l_pitch: float = gait_l.z * _move_blend
		_solve_foot_orientation("Foot_L", "Toe_L", foot_l_pitch, 0.08 * idle_w, clampf(-foot_l_pitch * 0.75, -0.15, 0.42))

		# Right leg (half-cycle offset)
		var gait_r: Vector3 = _eval_gait_foot(_walk_phase + PI, stride_z, step_h)
		var foot_r_target := Vector3(
			-stance_x + idle_sway * 0.004 * idle_w,
			0.089 + gait_r.y * _move_blend,
			lerpf(-0.058, -0.025 + gait_r.x, _move_blend)
		)
		var knee_pole_r := Vector3(-stance_x - 0.08 + hips_yaw * 0.25, 0.47, 0.72)
		_solve_two_bone_ik("UpperLeg_R", "LowerLeg_R", "Foot_R", foot_r_target, knee_pole_r)
		var foot_r_pitch: float = gait_r.z * _move_blend
		_solve_foot_orientation("Foot_R", "Toe_R", foot_r_pitch, -0.12 * idle_w, clampf(-foot_r_pitch * 0.75, -0.15, 0.42))

		# 6. Expressive 2-Bone Arm IK + Wrist Alignment locked directly to live shovel / snowblower handles!
		var elbow_breath: float = breath * 0.040 * idle_w
		var elbow_pump: float = walk_sin * 0.085 * _move_blend + snow_effort * 0.06
		var pole_l := Vector3(0.48 + elbow_breath, 0.84 + elbow_pump, -0.05)
		var pole_r := Vector3(-0.50 - elbow_breath, 0.90 - elbow_pump, -0.12)

		if is_blower and blower_visual != null:
			var bl_tf: Transform3D = blower_visual.transform
			var grip_l: Vector3 = bl_tf * Vector3(0.18, 0.92 + blower_vib, -0.38 + walk_sin * 0.03 * _move_blend)
			var grip_r: Vector3 = bl_tf * Vector3(-0.18, 0.92 - blower_vib, -0.38 - walk_sin * 0.03 * _move_blend)
			_solve_two_bone_ik("UpperArm_L", "LowerArm_L", "Hand_L", grip_l, pole_l)
			_solve_two_bone_ik("UpperArm_R", "LowerArm_R", "Hand_R", grip_r, pole_r)
			_set_bone_euler_offset("Hand_L", Vector3(0.18, 0.0, -0.10))
			_set_bone_euler_offset("Hand_R", Vector3(0.18, 0.0, 0.10))
		elif shovel_visual != null:
			var sh_tf: Transform3D = shovel_visual.transform
			var grip_r: Vector3 = sh_tf * Vector3(-0.022, 0.865, -0.420)
			var grip_l: Vector3 = sh_tf * Vector3(0.018, 0.710, -0.325)
			_solve_two_bone_ik("UpperArm_R", "LowerArm_R", "Hand_R", grip_r, pole_r)
			_solve_two_bone_ik("UpperArm_L", "LowerArm_L", "Hand_L", grip_l, Vector3(0.45 + elbow_breath, 0.78 + elbow_pump, 0.08))
			# Natural wrist grip curl around D-handle & wooden shaft
			_set_bone_euler_offset("Hand_R", Vector3(0.22, -0.12, 0.15))
			_set_bone_euler_offset("Hand_L", Vector3(0.16, 0.18, -0.18))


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
