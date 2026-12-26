class_name PlayerController
extends CharacterBody3D
## 2.5D top-down XZ character controller with fixed 54-deg FOV-28 camera, 1:1 tool-width scaling,
## and zero-skinning articulated procedural body & snow-blower animations reacting to snow, tools, and wall collisions.

const BASE_SHOVEL_MESH_WIDTH: float = 0.85
const BASE_SHOVEL_MESH_DEPTH: float = 0.6065
const BASE_BLOWER_MESH_WIDTH: float = 1.25
const BASE_BLOWER_MESH_DEPTH: float = 0.7178

@export var move_speed: float = 5.4
@export var acceleration: float = 28.0
@export var friction: float = 24.0
@export var camera_offset: Vector3 = Vector3(0.0, 15.5, 11.25)
@export var camera_follow_speed: float = 8.0

var facing_direction: Vector3 = Vector3(0.0, 0.0, -1.0)
var _joystick_input: Vector2 = Vector2.ZERO
var _arena_half_extents: Vector2 = Vector2(9.4, 7.4)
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

# Rigid snow-blower mechanical nodes
var _blower_chassis: Node3D = null
var _blower_auger: Node3D = null
var _blower_chute: Node3D = null
var _blower_wheel_l: Node3D = null
var _blower_wheel_r: Node3D = null
var _blower_chassis_rest_y: float = 0.0

# Procedural animation state
var _anim_time: float = 0.0
var _walk_phase: float = 0.0
var _turn_rate: float = 0.0
var _wall_bump_timer: float = 0.0
var _wall_bump_side: float = 0.0
var _shovel_rest_y: float = 0.02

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
		camera_3d.look_at(global_position, Vector3.UP)
	if shovel_visual != null:
		_shovel_rest_y = shovel_visual.position.y
	_bind_articulated_parts()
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

	_snow_speed_scale = lerpf(_snow_speed_scale, _target_snow_speed_scale, minf(12.0 * delta, 1.0))
	var eff_speed: float = move_speed * _snow_speed_scale
	var target_vel := Vector3(input_dir.x * eff_speed, 0.0, input_dir.y * eff_speed)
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

	var clamped_x: float = clampf(global_position.x, -_arena_half_extents.x, _arena_half_extents.x)
	var clamped_z: float = clampf(global_position.z, -_arena_half_extents.y, _arena_half_extents.y)
	if (absf(global_position.x - clamped_x) > 0.002 or absf(global_position.z - clamped_z) > 0.002) and input_dir.length_squared() > 0.05:
		hit_wall = true
		_wall_bump_side = sin(_anim_time * 7.0) * 0.6
	global_position = Vector3(clamped_x, 0.0, clamped_z)

	if hit_wall and _wall_bump_timer <= 0.08:
		_wall_bump_timer = 0.28

	var prev_yaw: float = visual_root.rotation.y if visual_root != null else 0.0
	if input_dir.length_squared() > 0.01:
		facing_direction = Vector3(input_dir.x, 0.0, input_dir.y).normalized()
		if visual_root != null:
			var target_yaw: float = atan2(facing_direction.x, facing_direction.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(14.0 * delta, 1.0))
			var yaw_delta: float = wrapf(visual_root.rotation.y - prev_yaw, -PI, PI)
			_turn_rate = lerpf(_turn_rate, clampf(yaw_delta / maxf(delta, 0.001), -8.0, 8.0), minf(12.0 * delta, 1.0))
	else:
		_turn_rate = lerpf(_turn_rate, 0.0, minf(10.0 * delta, 1.0))

	if camera_rig != null:
		var desired_cam: Vector3 = global_position + camera_offset
		camera_rig.global_position = camera_rig.global_position.lerp(desired_cam, minf(camera_follow_speed * delta, 1.0))
		if camera_3d != null:
			camera_3d.look_at(global_position, Vector3.UP)

	var moved_dist: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
	_update_procedural_animations(delta, moved_dist)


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

	if blower_body_mesh != null:
		_blower_chassis = blower_body_mesh.find_child("Blower_Chassis", true, false) as Node3D
		_blower_auger = blower_body_mesh.find_child("Auger_Rotor", true, false) as Node3D
		_blower_chute = blower_body_mesh.find_child("Chute_Nozzle", true, false) as Node3D
		_blower_wheel_l = blower_body_mesh.find_child("Wheel_L", true, false) as Node3D
		_blower_wheel_r = blower_body_mesh.find_child("Wheel_R", true, false) as Node3D
		if _blower_chassis != null:
			_blower_chassis_rest_y = _blower_chassis.position.y


func _update_procedural_animations(delta: float, moved_dist: float) -> void:
	_anim_time += delta
	if _wall_bump_timer > 0.0:
		_wall_bump_timer = maxf(_wall_bump_timer - delta, 0.0)

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var speed_norm: float = clampf(horiz_speed / maxf(move_speed, 0.1), 0.0, 1.15)
	var is_blower: bool = (
		tool_controller != null
		and tool_controller.active_tool == ToolController.ToolType.BLOWER
	)
	# Snow effort factor: 0.0 on clear asphalt, 1.0 when plowing deep/dense snow
	var snow_effort: float = clampf((1.0 - _snow_speed_scale) / 0.34, 0.0, 1.0)
	var bump_ratio: float = (_wall_bump_timer / 0.28) if _wall_bump_timer > 0.0 else 0.0
	var bump_wave: float = sin(bump_ratio * PI)

	# Advance stride phase proportional to actual ground speed
	var stride_freq: float = lerpf(2.2, 11.5 + snow_effort * 3.0, speed_norm)
	_walk_phase += delta * stride_freq
	var stride_sin: float = sin(_walk_phase)
	var stride_cos: float = cos(_walk_phase)
	var double_bounce: float = absf(stride_sin)
	var smooth_k: float = minf(16.0 * delta, 1.0)

	# 1. Pelvis: playful waddle bounce, turn banking, wall recoil squash-and-stretch
	if _pelvis != null:
		var rest_p: Vector3 = _rest_pos.get(_pelvis.name, _pelvis.position)
		var bounce_y: float = double_bounce * (0.052 + snow_effort * 0.025) * speed_norm + sin(_anim_time * 2.6) * 0.008 * (1.0 - speed_norm)
		var waddle_x: float = stride_sin * 0.032 * speed_norm
		var recoil_z: float = -bump_wave * 0.085
		_pelvis.position = _pelvis.position.lerp(rest_p + Vector3(waddle_x, bounce_y, recoil_z), smooth_k)
		var pelvis_roll: float = stride_sin * (0.095 + snow_effort * 0.05) * speed_norm - clampf(_turn_rate * 0.035, -0.18, 0.18)
		var pelvis_yaw: float = stride_sin * 0.11 * speed_norm
		_pelvis.rotation.z = lerpf(_pelvis.rotation.z, pelvis_roll, smooth_k)
		_pelvis.rotation.y = lerpf(_pelvis.rotation.y, pelvis_yaw, smooth_k)
		var squash_y: float = 1.0 - bump_wave * 0.14 + (double_bounce - 0.5) * 0.055 * speed_norm
		var squash_xz: float = 1.0 / sqrt(maxf(squash_y, 0.75))
		_pelvis.scale = _pelvis.scale.lerp(Vector3(squash_xz, squash_y, squash_xz), smooth_k)

	# 2. Legs: counter-phase stride swing + wider energetic waddle in snow
	if _leg_l != null and _leg_r != null:
		var leg_amp: float = (0.58 + snow_effort * 0.18) * speed_norm
		var leg_l_pitch: float = stride_sin * leg_amp - bump_wave * 0.22
		var leg_r_pitch: float = -stride_sin * leg_amp - bump_wave * 0.22
		var leg_splay: float = 0.05 + snow_effort * 0.08
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, leg_l_pitch, smooth_k)
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, leg_r_pitch, smooth_k)
		_leg_l.rotation.z = lerpf(_leg_l.rotation.z, leg_splay + maxf(0.0, stride_cos) * 0.08 * speed_norm, smooth_k)
		_leg_r.rotation.z = lerpf(_leg_r.rotation.z, -leg_splay - maxf(0.0, -stride_cos) * 0.08 * speed_norm, smooth_k)

	# 3. Torso: dynamic forward effort lean into snow/tool, idle breathing, recoil pitch-back on wall hit
	if _torso != null:
		var lean_fwd: float = (0.14 if is_blower else 0.20) * speed_norm + snow_effort * 0.24 - bump_wave * 0.34
		var idle_breath: float = sin(_anim_time * 2.6) * 0.028 * (1.0 - speed_norm)
		var torso_twist: float = -stride_sin * (0.06 if is_blower else 0.12) * speed_norm
		var torso_roll: float = stride_sin * 0.06 * speed_norm + bump_wave * _wall_bump_side * 0.22
		_torso.rotation.x = lerpf(_torso.rotation.x, lean_fwd + idle_breath, smooth_k)
		_torso.rotation.y = lerpf(_torso.rotation.y, torso_twist, smooth_k)
		_torso.rotation.z = lerpf(_torso.rotation.z, torso_roll, smooth_k)

	# 4. Head: looks into turns, nods toward snow when scooping, jolts back on wall bump, curious idle look
	if _head != null:
		var head_yaw: float = clampf(-_turn_rate * 0.09, -0.35, 0.35) + sin(_anim_time * 1.4) * 0.14 * (1.0 - speed_norm)
		var head_pitch: float = snow_effort * 0.22 + double_bounce * 0.06 * speed_norm - bump_wave * 0.38
		var head_roll: float = -stride_sin * 0.08 * speed_norm + bump_wave * _wall_bump_side * 0.28
		_head.rotation.x = lerpf(_head.rotation.x, head_pitch, smooth_k)
		_head.rotation.y = lerpf(_head.rotation.y, head_yaw, smooth_k)
		_head.rotation.z = lerpf(_head.rotation.z, head_roll, smooth_k)

	# 5. Arms: tool-aware grip! Reach forward to push shovel / hold blower handlebars, react to snow & wall bumps
	if _arm_l != null and _arm_r != null:
		var arm_l_x: float = 0.0
		var arm_r_x: float = 0.0
		var arm_inward: float = 0.0
		if is_blower:
			# Firm two-hand handlebar grip + subtle engine vibration
			var vib: float = sin(_anim_time * 42.0) * 0.035 * (0.3 + speed_norm)
			arm_l_x = -0.92 - snow_effort * 0.14 + vib + bump_wave * 0.45
			arm_r_x = -0.92 - snow_effort * 0.14 - vib + bump_wave * 0.45
			arm_inward = 0.08
		else:
			# Active shovel pushing & rhythmic scooping cadence in snow; relaxed swing when idle
			var push_base: float = lerpf(-0.32, -0.78, speed_norm) - snow_effort * 0.22
			var scoop_pump: float = stride_cos * (0.14 + snow_effort * 0.18) * speed_norm
			arm_l_x = push_base + scoop_pump + bump_wave * 0.48
			arm_r_x = push_base - scoop_pump * 0.55 + bump_wave * 0.48
			arm_inward = lerpf(0.06, 0.22, speed_norm)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, arm_l_x, smooth_k)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_r_x, smooth_k)
		_arm_l.rotation.z = lerpf(_arm_l.rotation.z, -arm_inward, smooth_k)
		_arm_r.rotation.z = lerpf(_arm_r.rotation.z, arm_inward, smooth_k)

	# 6. Backpack: weight bob proportional to snow fullness
	if _backpack_node != null:
		var pack_bob: float = (0.04 + _backpack_fill_ratio * 0.08) * stride_cos * speed_norm
		_backpack_node.rotation.x = lerpf(_backpack_node.rotation.x, pack_bob + snow_effort * 0.06, smooth_k)

	# 7. Shovel visual subtle scoop bob when pushing snow
	if shovel_visual != null and shovel_visual.visible:
		var scoop_y: float = _shovel_rest_y + maxf(0.0, stride_sin) * (0.025 + snow_effort * 0.03) * speed_norm
		var scoop_pitch: float = -snow_effort * 0.12 - bump_wave * 0.18
		shovel_visual.position.y = lerpf(shovel_visual.position.y, scoop_y, smooth_k)
		shovel_visual.rotation.x = lerpf(shovel_visual.rotation.x, scoop_pitch, smooth_k)

	# 8. Snow Blower rigid mechanical animation (spinning auger, rolling wheels, oscillating chute, engine rumble)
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
		mat.emission_enabled = is_full
		mat.emission = Color(1.0, 0.88, 0.35, 1.0) if is_full else Color.BLACK
		mat.emission_energy_multiplier = 0.38 if is_full else 0.0
