class_name PlayerController
extends CharacterBody3D
## 2.5D top-down XZ character controller with fixed 54-deg FOV-28 camera, 1:1 tool-width scaling,
## roly-poly (spring-damper) body physics, world-space procedural foot-stepping string-legs,
## and analytical 2-bone arm IK locked to active tool handles (zero Skeleton3D overhead).

const BASE_SHOVEL_MESH_WIDTH: float = 0.85
const BASE_SHOVEL_MESH_DEPTH: float = 0.6065
const BASE_BLOWER_MESH_WIDTH: float = 1.25
const BASE_BLOWER_MESH_DEPTH: float = 0.7178

# Socket offsets in Pelvis / Torso local space (matching player_cleaner.glb)
const HIP_OFFSET_L := Vector3(-0.125, -0.03, 0.0)
const HIP_OFFSET_R := Vector3(0.125, -0.03, 0.0)
const SHOULDER_OFFSET_L := Vector3(-0.23, 0.35, 0.0)
const SHOULDER_OFFSET_R := Vector3(0.23, 0.35, 0.0)

# Procedural 2-bone limb lengths
const LEG_UPPER_LEN: float = 0.31
const LEG_LOWER_LEN: float = 0.31
const ARM_UPPER_LEN: float = 0.38
const ARM_LOWER_LEN: float = 0.38

# Foot-stepper parameters
const FOOT_STANCE_X: float = 0.135
const FOOT_GROUND_Y: float = 0.032
const STEP_TRIGGER_MOVING: float = 0.23
const STEP_TRIGGER_IDLE: float = 0.32
const STEP_LEAD_TIME: float = 0.14
const STEP_MAX_LEAD: float = 0.30
const STEP_DURATION_BASE: float = 0.155

@export var move_speed: float = 5.4
@export var acceleration: float = 28.0
@export var friction: float = 24.0
@export var camera_offset: Vector3 = Vector3(0.0, 15.5, 11.25)
@export var camera_follow_speed: float = 8.0
@export var camera_yaw_speed: float = 10.0
@export var follow_world_terrain: bool = false

var camera_yaw: float = 0.0
var _target_camera_yaw: float = 0.0
var _xray_mat: StandardMaterial3D = null

var facing_direction: Vector3 = Vector3(0.0, 0.0, -1.0)
var _joystick_input: Vector2 = Vector2.ZERO
var _arena_half_extents: Vector2 = Vector2(9.4, 7.4)
var _world_min_xz: Vector2 = Vector2(-9.4, -7.4)
var _world_max_xz: Vector2 = Vector2(9.4, 7.4)
var _wind_vector: Vector3 = Vector3.ZERO
var _snow_speed_scale: float = 1.0
var _target_snow_speed_scale: float = 1.0
var _backpack_fill_ratio: float = 0.0

# Articulated rigid-part body nodes (zero Skeleton3D skinning overhead)
var _pelvis: Node3D = null
var _torso: Node3D = null
var _head: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _backpack_node: Node3D = null
var _rest_pos: Dictionary = {}

# Procedural 2-segment string-legs & IK arms (world-space top_level meshes)
var _ik_rig_root: Node3D = null
var _thigh_l: MeshInstance3D = null
var _shin_l: MeshInstance3D = null
var _boot_l: MeshInstance3D = null
var _thigh_r: MeshInstance3D = null
var _shin_r: MeshInstance3D = null
var _boot_r: MeshInstance3D = null
var _upper_arm_l: MeshInstance3D = null
var _fore_arm_l: MeshInstance3D = null
var _mitten_l: MeshInstance3D = null
var _upper_arm_r: MeshInstance3D = null
var _fore_arm_r: MeshInstance3D = null
var _mitten_r: MeshInstance3D = null

# Rigid snow-blower mechanical nodes
var _blower_chassis: Node3D = null
var _blower_auger: Node3D = null
var _blower_chute: Node3D = null
var _blower_wheel_l: Node3D = null
var _blower_wheel_r: Node3D = null
var _blower_chassis_rest_y: float = 0.0

# Roly-poly (2nd-order spring-damper) dynamic state
var _anim_time: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _turn_rate: float = 0.0
var _wall_bump_timer: float = 0.0
var _wall_bump_side: float = 0.0
var _shovel_rest_y: float = 0.02

var _pelvis_tilt := Vector2.ZERO       # x = pitch, y = roll
var _pelvis_tilt_vel := Vector2.ZERO
var _pelvis_bob: float = 0.0
var _pelvis_bob_vel: float = 0.0
var _torso_tilt := Vector2.ZERO
var _torso_tilt_vel := Vector2.ZERO
var _head_tilt := Vector2.ZERO
var _head_tilt_vel := Vector2.ZERO
var _pack_pitch: float = 0.0
var _pack_pitch_vel: float = 0.0

# World-space procedural foot-stepping state
var _feet_initialized: bool = false
var _foot_pos_l := Vector3.ZERO
var _foot_pos_r := Vector3.ZERO
var _step_start_l := Vector3.ZERO
var _step_target_l := Vector3.ZERO
var _step_progress_l: float = 1.0
var _step_start_r := Vector3.ZERO
var _step_target_r := Vector3.ZERO
var _step_progress_r: float = 1.0
var _last_stepped_left: bool = false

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
	if camera_rig != null:
		camera_rig.top_level = true
		camera_rig.global_position = global_position + camera_offset
	if camera_3d != null:
		camera_3d.fov = 28.0
		camera_3d.far = 190.0
		camera_3d.look_at(global_position, Vector3.UP)
	if shovel_visual != null:
		_shovel_rest_y = shovel_visual.position.y
	# Pre-enable emission on backpack fill material to avoid runtime GLES3 shader-variant stall at 98% fill
	if backpack_fill_mesh != null:
		var bp_mat: StandardMaterial3D = backpack_fill_mesh.material_override as StandardMaterial3D
		if bp_mat != null:
			bp_mat.emission_enabled = true
			bp_mat.emission = Color(1.0, 0.88, 0.35, 1.0)
			bp_mat.emission_energy_multiplier = 0.0
	_bind_articulated_parts()
	_build_procedural_ik_limbs()
	_apply_player_xray_pass()
	reset_procedural_pose()
	if tool_controller != null:
		tool_controller.active_tool_changed.connect(_on_active_tool_changed)
		tool_controller.backpack_changed.connect(_on_backpack_changed)
		tool_controller.tool_dimensions_changed.connect(_update_tool_visual_scale)
		_on_active_tool_changed(tool_controller.active_tool)
		_on_backpack_changed(tool_controller.backpack_snow, tool_controller.get_backpack_capacity())
		_update_tool_visual_scale()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_joystick_input = Vector2.ZERO
		velocity = Vector3.ZERO


func reset_procedural_pose() -> void:
	_prev_velocity = Vector3.ZERO
	_pelvis_tilt = Vector2.ZERO
	_pelvis_tilt_vel = Vector2.ZERO
	_pelvis_bob = 0.0
	_pelvis_bob_vel = 0.0
	_torso_tilt = Vector2.ZERO
	_torso_tilt_vel = Vector2.ZERO
	_head_tilt = Vector2.ZERO
	_head_tilt_vel = Vector2.ZERO
	_pack_pitch = 0.0
	_pack_pitch_vel = 0.0
	_wall_bump_timer = 0.0
	_snap_feet_to_rest()


func get_articulated_part_names() -> PackedStringArray:
	var out := PackedStringArray()
	for node: Node3D in [_pelvis, _torso, _head, _arm_l, _arm_r, _leg_l, _leg_r, _backpack_node]:
		if node != null:
			out.append(node.name)
	return out


func get_blower_part_names() -> PackedStringArray:
	var out := PackedStringArray()
	for node: Node3D in [_blower_chassis, _blower_auger, _blower_chute, _blower_wheel_l, _blower_wheel_r]:
		if node != null:
			out.append(node.name)
	return out


func rotate_camera_yaw(delta_rad: float) -> void:
	_target_camera_yaw = wrapf(_target_camera_yaw + delta_rad, -PI, PI)


func snap_camera_yaw(step_rad: float) -> void:
	_target_camera_yaw = wrapf(_target_camera_yaw + step_rad, -PI, PI)


func get_camera_yaw() -> float:
	return camera_yaw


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
	if backpack_fill_mesh != null:
		return backpack_fill_mesh.global_position
	return global_position + Vector3(0.0, 0.95, 0.0)


func _physics_process(delta: float) -> void:
	var kb_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var input_dir: Vector2 = _joystick_input if _joystick_input.length_squared() > 0.01 else kb_dir
	if input_dir.length_squared() > 1.0:
		input_dir = input_dir.normalized()

	# Desktop Q/E smooth camera orbit
	var yaw_input: float = 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		yaw_input -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		yaw_input += 1.0
	if absf(yaw_input) > 0.01:
		_target_camera_yaw = wrapf(_target_camera_yaw + yaw_input * 1.9 * delta, -PI, PI)
	camera_yaw = lerp_angle(camera_yaw, _target_camera_yaw, minf(camera_yaw_speed * delta, 1.0))

	# Screen-aligned movement relative to current camera yaw (at yaw=0: right=+X, down=+Z)
	var cos_y: float = cos(camera_yaw)
	var sin_y: float = sin(camera_yaw)
	var move_world_x: float = input_dir.x * cos_y + input_dir.y * sin_y
	var move_world_z: float = -input_dir.x * sin_y + input_dir.y * cos_y

	_snow_speed_scale = lerpf(_snow_speed_scale, _target_snow_speed_scale, minf(12.0 * delta, 1.0))
	var eff_speed: float = move_speed * _snow_speed_scale
	var target_vel := Vector3(move_world_x * eff_speed, 0.0, move_world_z * eff_speed)
	var rate: float = acceleration if input_dir.length_squared() > 0.001 else friction
	velocity = velocity.move_toward(target_vel, rate * delta)
	velocity.y = 0.0

	var prev_pos: Vector3 = global_position
	move_and_slide()

	# Detect 3D obstacle wall collision or arena boundary bump while pushing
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
		# Direct roly-poly spring velocity impulse on wall impact
		_pelvis_tilt_vel.x -= 2.9
		_pelvis_tilt_vel.y += _wall_bump_side * 2.6
		_head_tilt_vel.x -= 3.9
		_pelvis_bob_vel -= 0.85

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

	if camera_rig != null:
		var rotated_offset: Vector3 = camera_offset.rotated(Vector3.UP, camera_yaw)
		var desired_cam: Vector3 = global_position + rotated_offset
		camera_rig.global_position = camera_rig.global_position.lerp(desired_cam, minf(camera_follow_speed * delta, 1.0))
		if camera_3d != null:
			camera_3d.look_at(global_position + Vector3(0.0, 0.5, 0.0), Vector3.UP)

	var moved_dist: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
	_update_procedural_animations(delta, moved_dist)
	_prev_velocity = velocity


func _bind_articulated_parts() -> void:
	if cleaner_model != null:
		_pelvis = cleaner_model.find_child("Pelvis", true, false) as Node3D
		_torso = cleaner_model.find_child("Torso", true, false) as Node3D
		_head = cleaner_model.find_child("Head", true, false) as Node3D
		_arm_l = cleaner_model.find_child("Arm_L", true, false) as Node3D
		_arm_r = cleaner_model.find_child("Arm_R", true, false) as Node3D
		_leg_l = cleaner_model.find_child("Leg_L", true, false) as Node3D
		_leg_r = cleaner_model.find_child("Leg_R", true, false) as Node3D
		_backpack_node = cleaner_model.find_child("Backpack", true, false) as Node3D
		for node: Node3D in [_pelvis, _torso, _head, _arm_l, _arm_r, _leg_l, _leg_r, _backpack_node]:
			if node != null:
				_rest_pos[node.name] = node.position
		# Hide rigid 1-piece limb meshes while keeping node references intact for tests & sockets
		if _leg_l != null:
			_leg_l.visible = false
		if _leg_r != null:
			_leg_r.visible = false
		if _arm_l != null:
			_arm_l.visible = false
		if _arm_r != null:
			_arm_r.visible = false

	if blower_body_mesh != null:
		_blower_chassis = blower_body_mesh.find_child("Blower_Chassis", true, false) as Node3D
		_blower_auger = blower_body_mesh.find_child("Auger_Rotor", true, false) as Node3D
		_blower_chute = blower_body_mesh.find_child("Chute_Nozzle", true, false) as Node3D
		_blower_wheel_l = blower_body_mesh.find_child("Wheel_L", true, false) as Node3D
		_blower_wheel_r = blower_body_mesh.find_child("Wheel_R", true, false) as Node3D
		if _blower_chassis != null:
			_blower_chassis_rest_y = _blower_chassis.position.y


func _build_procedural_ik_limbs() -> void:
	if _ik_rig_root != null:
		return
	_ik_rig_root = Node3D.new()
	_ik_rig_root.name = "ProceduralIKLimbs"
	add_child(_ik_rig_root)

	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.212, 0.231, 0.259, 1.0)
	leg_mat.roughness = 0.82

	var boot_mat := StandardMaterial3D.new()
	boot_mat.albedo_color = Color(0.486, 0.329, 0.220, 1.0)
	boot_mat.roughness = 0.78

	var fur_cuff_mat := StandardMaterial3D.new()
	fur_cuff_mat.albedo_color = Color(0.847, 0.765, 0.647, 1.0)
	fur_cuff_mat.roughness = 0.86

	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.961, 0.714, 0.137, 1.0)
	sleeve_mat.roughness = 0.76

	var mitten_mat := StandardMaterial3D.new()
	mitten_mat.albedo_color = Color(0.839, 0.271, 0.227, 1.0)
	mitten_mat.roughness = 0.84

	# Thin flexible "string-leg" unit cylinders (height = 1.0 along Y, scaled dynamically)
	var thigh_mesh := CylinderMesh.new()
	thigh_mesh.top_radius = 0.030
	thigh_mesh.bottom_radius = 0.024
	thigh_mesh.height = 1.0
	thigh_mesh.radial_segments = 8
	thigh_mesh.rings = 1

	var shin_mesh := CylinderMesh.new()
	shin_mesh.top_radius = 0.024
	shin_mesh.bottom_radius = 0.020
	shin_mesh.height = 1.0
	shin_mesh.radial_segments = 8
	shin_mesh.rings = 1

	var boot_capsule_mesh := CapsuleMesh.new()
	boot_capsule_mesh.radius = 0.048
	boot_capsule_mesh.height = 0.19
	boot_capsule_mesh.radial_segments = 8
	boot_capsule_mesh.rings = 4

	var boot_cuff_mesh := TorusMesh.new()
	boot_cuff_mesh.inner_radius = 0.022
	boot_cuff_mesh.outer_radius = 0.056
	boot_cuff_mesh.rings = 10
	boot_cuff_mesh.ring_segments = 8

	var upper_arm_mesh := CylinderMesh.new()
	upper_arm_mesh.top_radius = 0.044
	upper_arm_mesh.bottom_radius = 0.036
	upper_arm_mesh.height = 1.0
	upper_arm_mesh.radial_segments = 8
	upper_arm_mesh.rings = 1

	var fore_arm_mesh := CylinderMesh.new()
	fore_arm_mesh.top_radius = 0.036
	fore_arm_mesh.bottom_radius = 0.030
	fore_arm_mesh.height = 1.0
	fore_arm_mesh.radial_segments = 8
	fore_arm_mesh.rings = 1

	var mitten_mesh := SphereMesh.new()
	mitten_mesh.radius = 0.052
	mitten_mesh.height = 0.104
	mitten_mesh.radial_segments = 8
	mitten_mesh.rings = 4

	_thigh_l = _create_ik_mesh("IK_Thigh_L", thigh_mesh, leg_mat)
	_shin_l = _create_ik_mesh("IK_Shin_L", shin_mesh, leg_mat)
	_boot_l = _create_ik_boot("IK_Boot_L", boot_capsule_mesh, boot_mat, boot_cuff_mesh, fur_cuff_mat)
	_thigh_r = _create_ik_mesh("IK_Thigh_R", thigh_mesh, leg_mat)
	_shin_r = _create_ik_mesh("IK_Shin_R", shin_mesh, leg_mat)
	_boot_r = _create_ik_boot("IK_Boot_R", boot_capsule_mesh, boot_mat, boot_cuff_mesh, fur_cuff_mat)

	_upper_arm_l = _create_ik_mesh("IK_UpperArm_L", upper_arm_mesh, sleeve_mat)
	_fore_arm_l = _create_ik_mesh("IK_ForeArm_L", fore_arm_mesh, sleeve_mat)
	_mitten_l = _create_ik_mesh("IK_Mitten_L", mitten_mesh, mitten_mat)
	_upper_arm_r = _create_ik_mesh("IK_UpperArm_R", upper_arm_mesh, sleeve_mat)
	_fore_arm_r = _create_ik_mesh("IK_ForeArm_R", fore_arm_mesh, sleeve_mat)
	_mitten_r = _create_ik_mesh("IK_Mitten_R", mitten_mesh, mitten_mat)


func _create_ik_mesh(node_name: String, mesh_res: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = mesh_res
	m.material_override = mat
	m.top_level = true
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_ik_rig_root.add_child(m)
	return m


func _create_ik_boot(
	node_name: String,
	boot_mesh: Mesh,
	boot_mat: Material,
	cuff_mesh: Mesh,
	cuff_mat: Material
) -> MeshInstance3D:
	var root := MeshInstance3D.new()
	root.name = node_name
	root.top_level = true
	root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ik_rig_root.add_child(root)

	var body := MeshInstance3D.new()
	body.name = "BootBody"
	body.mesh = boot_mesh
	body.material_override = boot_mat
	body.position = Vector3(0.0, 0.012, 0.032)
	body.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(body)

	var cuff := MeshInstance3D.new()
	cuff.name = "FurCuff"
	cuff.mesh = cuff_mesh
	cuff.material_override = cuff_mat
	cuff.position = Vector3(0.0, 0.048, -0.025)
	cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(cuff)
	return root


func _snap_feet_to_rest() -> void:
	var vis_basis: Basis = visual_root.global_transform.basis if visual_root != null else Basis.IDENTITY
	var base_p: Vector3 = global_position
	_foot_pos_l = base_p + vis_basis * Vector3(-FOOT_STANCE_X, FOOT_GROUND_Y, 0.0)
	_foot_pos_r = base_p + vis_basis * Vector3(FOOT_STANCE_X, FOOT_GROUND_Y, 0.0)
	_step_start_l = _foot_pos_l
	_step_target_l = _foot_pos_l
	_step_progress_l = 1.0
	_step_start_r = _foot_pos_r
	_step_target_r = _foot_pos_r
	_step_progress_r = 1.0
	_feet_initialized = true


static func _spring_step(val: float, vel: float, target: float, stiffness: float, damping: float, dt: float) -> Vector2:
	var accel: float = (target - val) * stiffness - vel * damping
	vel += accel * dt
	val += vel * dt
	return Vector2(val, vel)


static func _solve_2bone_ik(root: Vector3, target: Vector3, pole_dir: Vector3, l1: float, l2: float) -> Vector3:
	var to_t: Vector3 = target - root
	var raw_len: float = to_t.length()
	var dist: float = clampf(raw_len, absf(l1 - l2) + 0.005, l1 + l2 - 0.004)
	var dir: Vector3 = (to_t / raw_len) if raw_len > 0.0001 else Vector3.DOWN
	var proj_pole: Vector3 = pole_dir - dir * pole_dir.dot(dir)
	var bend_dir: Vector3 = proj_pole.normalized() if proj_pole.length_squared() > 0.0001 else Vector3.FORWARD
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(1.0 - cos_a * cos_a, 0.0))
	return root + (dir * cos_a + bend_dir * sin_a) * l1


static func _place_limb_segment(seg: MeshInstance3D, p_start: Vector3, p_end: Vector3) -> void:
	if seg == null:
		return
	var diff: Vector3 = p_end - p_start
	var dist: float = diff.length()
	if dist < 0.001:
		seg.visible = false
		return
	seg.visible = true
	var up_y: Vector3 = diff / dist
	var ref: Vector3 = Vector3.FORWARD if absf(up_y.z) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = up_y.cross(ref).normalized()
	var z_axis: Vector3 = x_axis.cross(up_y).normalized()
	var basis := Basis(x_axis, up_y * dist, z_axis)
	seg.global_transform = Transform3D(basis, (p_start + p_end) * 0.5)


func _update_procedural_animations(delta: float, moved_dist: float) -> void:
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

	var vis_basis: Basis = visual_root.global_transform.basis if visual_root != null else Basis.IDENTITY
	var world_accel: Vector3 = (flat_vel - Vector3(_prev_velocity.x, 0.0, _prev_velocity.z)) / dt
	var local_accel: Vector3 = vis_basis.inverse() * world_accel
	local_accel.x = clampf(local_accel.x, -22.0, 22.0)
	local_accel.z = clampf(local_accel.z, -22.0, 22.0)

	# 1. Step world-space procedural feet first so body bob & hip twist react to actual steps
	_update_procedural_feet(dt, flat_vel, speed_norm, snow_effort, vis_basis)
	var step_lift: float = maxf(
		sin(_step_progress_l * PI) if _step_progress_l < 1.0 else 0.0,
		sin(_step_progress_r * PI) if _step_progress_r < 1.0 else 0.0
	)
	var step_side: float = 0.0
	if _step_progress_l < 1.0:
		step_side = sin(_step_progress_l * PI)
	elif _step_progress_r < 1.0:
		step_side = -sin(_step_progress_r * PI)

	# 2. Pelvis: roly-poly (неваляшка) 2nd-order spring-damper tilt & bounce
	var target_pelvis_pitch: float = clampf(-local_accel.z * 0.015 + (0.065 if is_blower else 0.10) * snow_effort, -0.24, 0.24)
	var target_pelvis_roll: float = clampf(-local_accel.x * 0.019 - _turn_rate * 0.024 + step_side * 0.056, -0.25, 0.25)
	var sp_px: Vector2 = _spring_step(_pelvis_tilt.x, _pelvis_tilt_vel.x, target_pelvis_pitch, 128.0, 12.2, dt)
	var sp_pz: Vector2 = _spring_step(_pelvis_tilt.y, _pelvis_tilt_vel.y, target_pelvis_roll, 128.0, 12.2, dt)
	_pelvis_tilt = Vector2(sp_px.x, sp_pz.x)
	_pelvis_tilt_vel = Vector2(sp_px.y, sp_pz.y)

	var target_bob: float = step_lift * (0.036 + snow_effort * 0.015) + sin(_anim_time * 2.5) * 0.007 * (1.0 - speed_norm)
	var sp_bob: Vector2 = _spring_step(_pelvis_bob, _pelvis_bob_vel, target_bob, 185.0, 15.0, dt)
	_pelvis_bob = sp_bob.x
	_pelvis_bob_vel = sp_bob.y

	if _pelvis != null:
		var rest_p: Vector3 = _rest_pos.get(_pelvis.name, _pelvis.position)
		_pelvis.position = rest_p + Vector3(-_pelvis_tilt.y * 0.055, _pelvis_bob, -bump_wave * 0.042)
		_pelvis.rotation.x = _pelvis_tilt.x
		_pelvis.rotation.z = _pelvis_tilt.y
		_pelvis.rotation.y = lerpf(_pelvis.rotation.y, step_side * 0.11, minf(14.0 * dt, 1.0))
		var squash_y: float = clampf(1.0 + _pelvis_bob * 0.85 - bump_wave * 0.085, 0.89, 1.10)
		var squash_xz: float = 1.0 / sqrt(squash_y)
		_pelvis.scale = Vector3(squash_xz, squash_y, squash_xz)

	# 3. Torso: secondary roly-poly spring lag on top of pelvis
	var target_torso_pitch: float = (0.075 if is_blower else 0.125) * speed_norm + snow_effort * 0.145 + _pelvis_tilt.x * 0.28 + sin(_anim_time * 2.5) * 0.018 * (1.0 - speed_norm)
	var target_torso_roll: float = _pelvis_tilt.y * 0.36 + bump_wave * _wall_bump_side * 0.12
	var sp_tx: Vector2 = _spring_step(_torso_tilt.x, _torso_tilt_vel.x, target_torso_pitch, 148.0, 13.0, dt)
	var sp_tz: Vector2 = _spring_step(_torso_tilt.y, _torso_tilt_vel.y, target_torso_roll, 148.0, 13.0, dt)
	_torso_tilt = Vector2(sp_tx.x, sp_tz.x)
	_torso_tilt_vel = Vector2(sp_tx.y, sp_tz.y)

	if _torso != null:
		_torso.rotation.x = _torso_tilt.x
		_torso.rotation.z = _torso_tilt.y
		_torso.rotation.y = lerpf(_torso.rotation.y, -step_side * (0.05 if is_blower else 0.11), minf(14.0 * dt, 1.0))

	# 4. Head: bouncy bobblehead spring lag + turn anticipation
	var target_head_pitch: float = snow_effort * 0.13 - _pelvis_tilt.x * 0.18 + _pelvis_bob * 0.85
	var target_head_roll: float = -_pelvis_tilt.y * 0.40 + bump_wave * _wall_bump_side * 0.16
	var sp_hx: Vector2 = _spring_step(_head_tilt.x, _head_tilt_vel.x, target_head_pitch, 108.0, 9.6, dt)
	var sp_hz: Vector2 = _spring_step(_head_tilt.y, _head_tilt_vel.y, target_head_roll, 108.0, 9.6, dt)
	_head_tilt = Vector2(sp_hx.x, sp_hz.x)
	_head_tilt_vel = Vector2(sp_hx.y, sp_hz.y)

	if _head != null:
		var head_yaw: float = clampf(-_turn_rate * 0.10, -0.38, 0.38) + sin(_anim_time * 1.35) * 0.14 * (1.0 - speed_norm)
		_head.rotation.x = _head_tilt.x
		_head.rotation.z = _head_tilt.y
		_head.rotation.y = lerpf(_head.rotation.y, head_yaw, minf(12.0 * dt, 1.0))

	# 5. Backpack: heavy pendular spring scaled by snow fullness
	if _backpack_node != null:
		var pack_stiff: float = lerpf(130.0, 58.0, _backpack_fill_ratio)
		var pack_damp: float = lerpf(12.0, 6.2, _backpack_fill_ratio)
		var pack_target: float = 0.08 * _backpack_fill_ratio + snow_effort * 0.06 - local_accel.z * 0.012
		var sp_bp: Vector2 = _spring_step(_pack_pitch, _pack_pitch_vel, pack_target, pack_stiff, pack_damp, dt)
		_pack_pitch = sp_bp.x
		_pack_pitch_vel = sp_bp.y
		_backpack_node.rotation.x = clampf(_pack_pitch, -0.25, 0.35)

	# 6. Tool visuals (shovel scoop & snow-blower mechanics) updated BEFORE Arm IK for 0-frame lag
	var smooth_k: float = minf(16.0 * dt, 1.0)
	if shovel_visual != null and shovel_visual.visible:
		var scoop_y: float = _shovel_rest_y + step_lift * (0.028 + snow_effort * 0.028) * speed_norm
		var scoop_pitch: float = -snow_effort * 0.11 - bump_wave * 0.16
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

	# 7. Solve analytical 2-bone IK for string-legs (Hip -> Planted World Foot) and arms (Shoulder -> Tool Grip)
	_solve_leg_ik_visuals(vis_basis)
	_solve_arm_ik_visuals(is_blower)


func _update_procedural_feet(dt: float, flat_vel: Vector3, speed_norm: float, snow_effort: float, vis_basis: Basis) -> void:
	if not _feet_initialized:
		_snap_feet_to_rest()
		return

	# Snap if player teleported (e.g., level restart)
	if global_position.distance_squared_to(_foot_pos_l) > 2.25 or global_position.distance_squared_to(_foot_pos_r) > 2.25:
		_snap_feet_to_rest()
		return

	var lead: Vector3 = flat_vel * STEP_LEAD_TIME
	if lead.length() > STEP_MAX_LEAD:
		lead = lead.normalized() * STEP_MAX_LEAD

	var rest_l: Vector3 = global_position + vis_basis * Vector3(-FOOT_STANCE_X, FOOT_GROUND_Y, 0.0)
	var rest_r: Vector3 = global_position + vis_basis * Vector3(FOOT_STANCE_X, FOOT_GROUND_Y, 0.0)
	var ideal_l: Vector3 = rest_l + lead
	var ideal_r: Vector3 = rest_r + lead

	var trigger_dist: float = STEP_TRIGGER_MOVING if speed_norm > 0.08 else STEP_TRIGGER_IDLE
	var step_dur: float = clampf(STEP_DURATION_BASE / maxf(0.85 + speed_norm * 0.55, 0.8), 0.095, 0.19)
	var step_h: float = 0.115 + snow_effort * 0.055

	var l_stepping: bool = _step_progress_l < 1.0
	var r_stepping: bool = _step_progress_r < 1.0

	var foot_base_y: float = global_position.y + FOOT_GROUND_Y
	if not l_stepping and not r_stepping:
		var dist_l: float = Vector2(_foot_pos_l.x - ideal_l.x, _foot_pos_l.z - ideal_l.z).length()
		var dist_r: float = Vector2(_foot_pos_r.x - ideal_r.x, _foot_pos_r.z - ideal_r.z).length()
		if dist_l > trigger_dist and (dist_l >= dist_r or not _last_stepped_left):
			_step_start_l = Vector3(_foot_pos_l.x, foot_base_y, _foot_pos_l.z)
			_step_target_l = ideal_l
			_step_progress_l = 0.0
			_last_stepped_left = true
			l_stepping = true
		elif dist_r > trigger_dist:
			_step_start_r = Vector3(_foot_pos_r.x, foot_base_y, _foot_pos_r.z)
			_step_target_r = ideal_r
			_step_progress_r = 0.0
			_last_stepped_left = false
			r_stepping = true

	if l_stepping:
		_step_progress_l = minf(_step_progress_l + dt / step_dur, 1.0)
		var s: float = _step_progress_l * _step_progress_l * (3.0 - 2.0 * _step_progress_l)
		_foot_pos_l = _step_start_l.lerp(_step_target_l, s)
		_foot_pos_l.y = foot_base_y + sin(_step_progress_l * PI) * step_h
	else:
		_foot_pos_l.y = foot_base_y

	if r_stepping:
		_step_progress_r = minf(_step_progress_r + dt / step_dur, 1.0)
		var s: float = _step_progress_r * _step_progress_r * (3.0 - 2.0 * _step_progress_r)
		_foot_pos_r = _step_start_r.lerp(_step_target_r, s)
		_foot_pos_r.y = foot_base_y + sin(_step_progress_r * PI) * step_h
	else:
		_foot_pos_r.y = foot_base_y


func _solve_leg_ik_visuals(vis_basis: Basis) -> void:
	if _pelvis == null or _thigh_l == null:
		return
	var hip_l: Vector3 = _pelvis.to_global(HIP_OFFSET_L)
	var hip_r: Vector3 = _pelvis.to_global(HIP_OFFSET_R)
	var pole_l: Vector3 = (vis_basis * Vector3(-0.24, 0.05, 1.0)).normalized()
	var pole_r: Vector3 = (vis_basis * Vector3(0.24, 0.05, 1.0)).normalized()

	var knee_l: Vector3 = _solve_2bone_ik(hip_l, _foot_pos_l, pole_l, LEG_UPPER_LEN, LEG_LOWER_LEN)
	var knee_r: Vector3 = _solve_2bone_ik(hip_r, _foot_pos_r, pole_r, LEG_UPPER_LEN, LEG_LOWER_LEN)

	_place_limb_segment(_thigh_l, hip_l, knee_l)
	_place_limb_segment(_shin_l, knee_l, _foot_pos_l)
	_place_limb_segment(_thigh_r, hip_r, knee_r)
	_place_limb_segment(_shin_r, knee_r, _foot_pos_r)

	var boot_yaw: float = visual_root.rotation.y if visual_root != null else 0.0
	var pitch_l: float = -sin(_step_progress_l * PI) * 0.24 if _step_progress_l < 1.0 else 0.0
	var pitch_r: float = -sin(_step_progress_r * PI) * 0.24 if _step_progress_r < 1.0 else 0.0
	if _boot_l != null:
		_boot_l.global_position = _foot_pos_l + Vector3(0.0, 0.0, 0.0)
		_boot_l.global_rotation = Vector3(pitch_l, boot_yaw, 0.0)
	if _boot_r != null:
		_boot_r.global_position = _foot_pos_r + Vector3(0.0, 0.0, 0.0)
		_boot_r.global_rotation = Vector3(pitch_r, boot_yaw, 0.0)


func _solve_arm_ik_visuals(is_blower: bool) -> void:
	if _torso == null or _upper_arm_l == null:
		return
	var sh_l: Vector3 = _torso.to_global(SHOULDER_OFFSET_L)
	var sh_r: Vector3 = _torso.to_global(SHOULDER_OFFSET_R)

	var grip_l: Vector3
	var grip_r: Vector3
	if is_blower and blower_visual != null:
		var sx: float = blower_body_mesh.scale.x if blower_body_mesh != null else 1.0
		var sz: float = blower_body_mesh.scale.z if blower_body_mesh != null else 0.9195
		var half_bar_x: float = clampf(0.24 * lerpf(1.0, sx, 0.22), 0.24, 0.34)
		grip_l = blower_visual.to_global(Vector3(-half_bar_x, 0.905, -0.375 * sz))
		grip_r = blower_visual.to_global(Vector3(half_bar_x, 0.905, -0.375 * sz))
	elif shovel_visual != null:
		var sz: float = shovel_blade_mesh.scale.z if shovel_blade_mesh != null else 0.8574
		# Staggered ergonomic shovel grip: left hand on D-handle top, right hand lower on shaft (immune to scale.x!)
		grip_l = shovel_visual.to_global(Vector3(-0.04, 0.548, (-0.272 + 0.0055) * sz))
		grip_r = shovel_visual.to_global(Vector3(0.035, 0.415, (-0.155 + 0.0055) * sz))
	else:
		grip_l = sh_l + Vector3(0.0, -0.45, 0.15)
		grip_r = sh_r + Vector3(0.0, -0.45, 0.15)

	var torso_basis: Basis = _torso.global_transform.basis
	var pole_l: Vector3 = (torso_basis * Vector3(-0.68, -0.52, -0.45)).normalized()
	var pole_r: Vector3 = (torso_basis * Vector3(0.68, -0.52, -0.45)).normalized()

	var elbow_l: Vector3 = _solve_2bone_ik(sh_l, grip_l, pole_l, ARM_UPPER_LEN, ARM_LOWER_LEN)
	var elbow_r: Vector3 = _solve_2bone_ik(sh_r, grip_r, pole_r, ARM_UPPER_LEN, ARM_LOWER_LEN)

	_place_limb_segment(_upper_arm_l, sh_l, elbow_l)
	_place_limb_segment(_fore_arm_l, elbow_l, grip_l)
	_place_limb_segment(_upper_arm_r, sh_r, elbow_r)
	_place_limb_segment(_fore_arm_r, elbow_r, grip_r)

	if _mitten_l != null:
		_mitten_l.global_position = grip_l
	if _mitten_r != null:
		_mitten_r.global_position = grip_r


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
		shovel_blade_mesh.scale = Vector3(sw / BASE_SHOVEL_MESH_WIDTH, 1.0, sd / BASE_SHOVEL_MESH_DEPTH)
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
	backpack_fill_mesh.visible = ratio > 0.02
	var s_xz: float = lerpf(0.62, 1.12, ratio)
	var s_y: float = lerpf(0.25, 1.18, ratio)
	backpack_fill_mesh.scale = Vector3(s_xz, s_y, s_xz)
	var mat: StandardMaterial3D = backpack_fill_mesh.material_override as StandardMaterial3D
	if mat != null:
		var is_full: bool = ratio >= 0.98
		mat.emission_energy_multiplier = 0.38 if is_full else 0.0


func _apply_player_xray_pass() -> void:
	## Subtle warm see-through silhouette pass so the player is always visible behind roofs/trees.
	if _xray_mat == null:
		_xray_mat = StandardMaterial3D.new()
		_xray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_xray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_xray_mat.albedo_color = Color(1.0, 0.86, 0.42, 0.26)
		_xray_mat.no_depth_test = true
		_xray_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_xray_mat.render_priority = 2
	for root_node: Node in [cleaner_model, _ik_rig_root]:
		if root_node == null:
			continue
		_attach_xray_recursive(root_node)


func _attach_xray_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.material_override != null:
			var dup_m: Material = mi.material_override.duplicate() as Material
			if dup_m != null:
				dup_m.next_pass = _xray_mat
				mi.material_override = dup_m
		elif mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.get_active_material(s)
				if sm != null:
					var dup_s: Material = sm.duplicate() as Material
					if dup_s != null:
						dup_s.next_pass = _xray_mat
						mi.set_surface_override_material(s, dup_s)
	for child in node.get_children():
		_attach_xray_recursive(child)
