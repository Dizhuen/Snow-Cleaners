class_name PlayerController
extends CharacterBody3D
## 2.5D top-down XZ character controller with fixed 54-deg FOV-28 camera, 1:1 tool-width scaling,
## real Skeleton3D humanoid bone posing + 2-bone analytical arm IK (zero procedural cylinder limbs),
## blade-only shovel scaling, and Genshin-style cel/toon + rim-light shading for Godot 4.8 GL Compatibility.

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

# Real Skeleton3D humanoid rig from player_cleaner.glb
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

# Dynamic spring-damper animation state
var _anim_time: float = 0.0
var _walk_phase: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _turn_rate: float = 0.0
var _wall_bump_timer: float = 0.0
var _wall_bump_side: float = 0.0
var _shovel_rest_y: float = 0.02

var _spine_pitch: float = 0.0
var _spine_pitch_vel: float = 0.0
var _spine_roll: float = 0.0
var _spine_roll_vel: float = 0.0
var _head_yaw: float = 0.0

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
	_spine_pitch = 0.0
	_spine_pitch_vel = 0.0
	_spine_roll = 0.0
	_spine_roll_vel = 0.0
	_head_yaw = 0.0
	_wall_bump_timer = 0.0
	_walk_phase = 0.0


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
		_wall_bump_timer = 0.30
		_spine_pitch_vel -= 2.4
		_spine_roll_vel += _wall_bump_side * 2.2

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
				"UpperLeg_L", "LowerLeg_L", "Foot_L",
				"UpperLeg_R", "LowerLeg_R", "Foot_R"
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
			# Luminous Genshin 2-tone cel shading (warm peach skin shadow on Face, crisp lavender-rose shadow on clothes)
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
	_skeleton.set_bone_pose_rotation(idx, base_q * Quaternion.from_euler(euler_rad))


func _solve_arm_ik(upper_name: String, lower_name: String, hand_name: String, target_skel: Vector3, pole_skel: Vector3) -> void:
	if _skeleton == null or not _bones.has(upper_name) or not _bones.has(lower_name) or not _bones.has(hand_name):
		return
	var u_idx: int = _bones[upper_name]
	var l_idx: int = _bones[lower_name]
	var h_idx: int = _bones[hand_name]
	_skeleton.set_bone_pose_rotation(u_idx, _rest_rot[u_idx])
	_skeleton.set_bone_pose_rotation(l_idx, _rest_rot[l_idx])

	var p_sh: Vector3 = _skeleton.get_bone_global_pose(u_idx).origin
	var p_el: Vector3 = _skeleton.get_bone_global_pose(l_idx).origin
	var p_ha: Vector3 = _skeleton.get_bone_global_pose(h_idx).origin
	var l1: float = p_sh.distance_to(p_el)
	var l2: float = p_el.distance_to(p_ha)
	if l1 < 0.01 or l2 < 0.01:
		return

	var to_t: Vector3 = target_skel - p_sh
	var raw_dist: float = to_t.length()
	if raw_dist < 0.001:
		return
	var dir_t: Vector3 = to_t / raw_dist
	var dist: float = clampf(raw_dist, absf(l1 - l2) + 0.02, (l1 + l2) - 0.012)
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	var pole_vec: Vector3 = (pole_skel - p_sh) - dir_t * (pole_skel - p_sh).dot(dir_t)
	if pole_vec.length_squared() < 0.0001:
		pole_vec = Vector3.DOWN
	else:
		pole_vec = pole_vec.normalized()
	var target_el: Vector3 = p_sh + dir_t * (l1 * cos_a) + pole_vec * (l1 * sin_a)

	# Aim UpperArm -> target_el
	var cur_u_dir: Vector3 = (p_el - p_sh).normalized()
	var des_u_dir: Vector3 = (target_el - p_sh).normalized()
	var q_u_delta := Quaternion(cur_u_dir, des_u_dir)
	var u_parent: int = _skeleton.get_bone_parent(u_idx)
	var u_parent_q: Quaternion = _skeleton.get_bone_global_pose(u_parent).basis.get_rotation_quaternion() if u_parent >= 0 else Quaternion.IDENTITY
	var u_cur_gq: Quaternion = _skeleton.get_bone_global_pose(u_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(u_idx, (u_parent_q.inverse() * (q_u_delta * u_cur_gq)).normalized())

	# Aim LowerArm -> target_skel
	var p_el2: Vector3 = _skeleton.get_bone_global_pose(l_idx).origin
	var p_ha2: Vector3 = _skeleton.get_bone_global_pose(h_idx).origin
	var cur_l_dir: Vector3 = (p_ha2 - p_el2).normalized()
	var des_l_dir: Vector3 = (target_skel - p_el2).normalized()
	var q_l_delta := Quaternion(cur_l_dir, des_l_dir)
	var l_parent_q: Quaternion = _skeleton.get_bone_global_pose(u_idx).basis.get_rotation_quaternion()
	var l_cur_gq: Quaternion = _skeleton.get_bone_global_pose(l_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(l_idx, (l_parent_q.inverse() * (q_l_delta * l_cur_gq)).normalized())


func _update_skeleton_animation(delta: float, moved_dist: float) -> void:
	var dt: float = clampf(delta, 0.001, 0.033)
	_anim_time += delta
	if _wall_bump_timer > 0.0:
		_wall_bump_timer = maxf(_wall_bump_timer - delta, 0.0)

	var flat_vel := Vector3(velocity.x, 0.0, velocity.z)
	var horiz_speed: float = flat_vel.length()
	var speed_norm: float = clampf(horiz_speed / maxf(move_speed, 0.1), 0.0, 1.15)
	var is_blower: bool = (
		tool_controller != null
		and tool_controller.active_tool == ToolController.ToolType.BLOWER
	)
	var snow_effort: float = clampf((1.0 - _snow_speed_scale) / 0.34, 0.0, 1.0)
	var bump_ratio: float = (_wall_bump_timer / 0.30) if _wall_bump_timer > 0.0 else 0.0
	var bump_wave: float = sin(bump_ratio * PI)

	if speed_norm > 0.05:
		_walk_phase += delta * (7.5 + speed_norm * 4.5)
	var walk_sin: float = sin(_walk_phase) * speed_norm
	var walk_cos: float = cos(_walk_phase) * speed_norm

	# 1. Spine / Chest / Head spring-damper lean & lively idle breathing
	var target_pitch: float = (0.08 if is_blower else 0.14) * speed_norm + snow_effort * 0.12 + sin(_anim_time * 2.4) * 0.02
	var target_roll: float = clampf(-_turn_rate * 0.03 + walk_sin * 0.04, -0.20, 0.20)
	var sp_p: Vector2 = _spring_step(_spine_pitch, _spine_pitch_vel, target_pitch, 120.0, 13.0, dt)
	var sp_r: Vector2 = _spring_step(_spine_roll, _spine_roll_vel, target_roll, 120.0, 13.0, dt)
	_spine_pitch = sp_p.x
	_spine_pitch_vel = sp_p.y
	_spine_roll = sp_r.x
	_spine_roll_vel = sp_r.y
	_head_yaw = lerpf(_head_yaw, clampf(-_turn_rate * 0.10, -0.32, 0.32) + sin(_anim_time * 1.4) * 0.08 * (1.0 - speed_norm), minf(10.0 * dt, 1.0))

	if _skeleton != null:
		if _bones.has("Hips"):
			var h_idx: int = _bones["Hips"]
			var h_pos: Vector3 = _rest_pos[h_idx]
			var bob_y: float = absf(walk_sin) * 0.028 + sin(_anim_time * 2.4) * 0.005 * (1.0 - speed_norm)
			_skeleton.set_bone_pose_position(h_idx, h_pos + Vector3(0.0, bob_y, 0.0))

		_set_bone_euler_offset("Spine", Vector3(_spine_pitch * 0.5, walk_sin * 0.06, _spine_roll * 0.5))
		_set_bone_euler_offset("Chest", Vector3(_spine_pitch * 0.5, -walk_sin * 0.05, _spine_roll * 0.5))
		_set_bone_euler_offset("Head", Vector3(-_spine_pitch * 0.45, _head_yaw, -_spine_roll * 0.4))

		# 2. Real Skeleton3D Leg Walk Cycle (zero fake stick-legs!)
		var hip_swing: float = 0.48 * walk_sin
		var knee_l: float = maxf(0.0, -walk_cos) * 0.55
		var knee_r: float = maxf(0.0, walk_cos) * 0.55
		_set_bone_euler_offset("UpperLeg_L", Vector3(hip_swing, 0.0, 0.0))
		_set_bone_euler_offset("LowerLeg_L", Vector3(-knee_l, 0.0, 0.0))
		_set_bone_euler_offset("UpperLeg_R", Vector3(-hip_swing, 0.0, 0.0))
		_set_bone_euler_offset("LowerLeg_R", Vector3(-knee_r, 0.0, 0.0))

		# 3. Real Skeleton3D 2-Bone Analytical IK gripping the active shovel or snowblower handles!
		var pole_l := Vector3(0.52, 0.92, -0.14)
		var pole_r := Vector3(-0.52, 0.92, -0.14)
		if is_blower:
			var bl_z: float = blower_visual.position.z - 0.38 if blower_visual != null else 0.34
			_solve_arm_ik("UpperArm_L", "LowerArm_L", "Hand_L", Vector3(0.18, 0.92, bl_z), pole_l)
			_solve_arm_ik("UpperArm_R", "LowerArm_R", "Hand_R", Vector3(-0.18, 0.92, bl_z), pole_r)
		else:
			# Natural asymmetric two-handed snow-shovel grip (right hand on top D-grip, left hand lower on wooden shaft!)
			var sh_y: float = (shovel_visual.position.y if shovel_visual != null else 0.02) + 0.855
			var sh_z: float = (shovel_visual.position.z if shovel_visual != null else 0.70) - 0.420
			var scoop_z: float = sin(_walk_phase) * 0.025 * speed_norm + snow_effort * 0.02
			_solve_arm_ik("UpperArm_R", "LowerArm_R", "Hand_R", Vector3(-0.022, sh_y + 0.01, sh_z + scoop_z), pole_r)
			_solve_arm_ik("UpperArm_L", "LowerArm_L", "Hand_L", Vector3(0.018, sh_y - 0.145, sh_z + 0.095 + scoop_z), Vector3(0.45, 0.82, 0.05))

	# 4. Tool visuals (shovel scoop & snowblower mechanics)
	var smooth_k: float = minf(16.0 * dt, 1.0)
	if shovel_visual != null and shovel_visual.visible:
		var scoop_y: float = _shovel_rest_y + absf(walk_sin) * (0.024 + snow_effort * 0.024)
		var scoop_pitch: float = -snow_effort * 0.10 - bump_wave * 0.14
		shovel_visual.position.y = lerpf(shovel_visual.position.y, scoop_y, smooth_k)
		shovel_visual.rotation.x = lerpf(shovel_visual.rotation.x, scoop_pitch, smooth_k)

	if blower_visual != null and blower_visual.visible:
		var running: float = 1.0 if (speed_norm > 0.08 or snow_effort > 0.05) else 0.18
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
			var rumble: float = sin(_anim_time * 48.0) * 0.008 * running
			_blower_chassis.position.y = _blower_chassis_rest_y + absf(rumble)
			_blower_chassis.rotation.z = sin(_anim_time * 36.0) * 0.015 * running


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
		shovel_visual.position.z = cfg.shovel_forward_offset
	if shovel_blade_mesh != null:
		var sw: float = cfg.get_shovel_width(tool_controller.shovel_level)
		var sd: float = maxf(cfg.shovel_depth, 0.1)
		var sx: float = sw / BASE_SHOVEL_MESH_WIDTH
		shovel_blade_mesh.scale = Vector3(sx, 1.0, sd / BASE_SHOVEL_MESH_DEPTH)
		# Blade-only width scaling: keep wooden shaft & D-handle at crisp 1.0 width (never a stretched steering wheel!)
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
