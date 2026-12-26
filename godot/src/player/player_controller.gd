class_name PlayerController
extends CharacterBody3D
## 2.5D top-down XZ character controller with fixed 54-deg FOV-28 camera, 1:1 tool-width scaling, and GLB AnimationPlayer wiring.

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
var _cleaner_anim: AnimationPlayer = null
var _blower_anim: AnimationPlayer = null
var _current_cleaner_clip: StringName = &""
var _current_blower_clip: StringName = &""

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
	_cleaner_anim = _setup_model_animation_player(cleaner_model)
	_blower_anim = _setup_model_animation_player(blower_body_mesh)
	if tool_controller != null:
		tool_controller.active_tool_changed.connect(_on_active_tool_changed)
		tool_controller.backpack_changed.connect(_on_backpack_changed)
		tool_controller.tool_dimensions_changed.connect(_update_tool_visual_scale)
		_on_active_tool_changed(tool_controller.active_tool)
		_on_backpack_changed(tool_controller.backpack_snow, tool_controller.get_backpack_capacity())
		_update_tool_visual_scale()
	_update_animations()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_joystick_input = Vector2.ZERO
		velocity = Vector3.ZERO


func get_cleaner_animation_player() -> AnimationPlayer:
	return _cleaner_anim


func get_blower_animation_player() -> AnimationPlayer:
	return _blower_anim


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
	move_and_slide()

	# Keep strictly on XZ plane and inside courtyard bounds
	global_position = Vector3(
		clampf(global_position.x, -_arena_half_extents.x, _arena_half_extents.x),
		0.0,
		clampf(global_position.z, -_arena_half_extents.y, _arena_half_extents.y)
	)

	if input_dir.length_squared() > 0.01:
		facing_direction = Vector3(input_dir.x, 0.0, input_dir.y).normalized()
		if visual_root != null:
			var target_yaw: float = atan2(facing_direction.x, facing_direction.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(14.0 * delta, 1.0))

	if camera_rig != null:
		var desired_cam: Vector3 = global_position + camera_offset
		camera_rig.global_position = camera_rig.global_position.lerp(desired_cam, minf(camera_follow_speed * delta, 1.0))
		if camera_3d != null:
			camera_3d.look_at(global_position, Vector3.UP)

	_update_animations()


func _setup_model_animation_player(root_node: Node) -> AnimationPlayer:
	if root_node == null:
		return null
	var players: Array[Node] = root_node.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return null
	var ap: AnimationPlayer = players[0] as AnimationPlayer
	if ap == null:
		return null
	for anim_name: StringName in ap.get_animation_list():
		var anim: Animation = ap.get_animation(anim_name)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
	return ap


func _update_animations() -> void:
	var is_moving: bool = velocity.length_squared() > 0.04
	var is_blower: bool = (
		tool_controller != null
		and tool_controller.active_tool == ToolController.ToolType.BLOWER
	)
	var is_full: bool = (
		tool_controller != null
		and tool_controller.backpack_snow >= tool_controller.get_backpack_capacity() - 0.05
	)

	if _cleaner_anim != null:
		var target_clip: StringName = &"Idle"
		if is_moving:
			if is_blower:
				target_clip = &"PushBlower"
			elif is_full:
				target_clip = &"Walk"
			else:
				target_clip = &"PushShovel"
		if _current_cleaner_clip != target_clip and _cleaner_anim.has_animation(target_clip):
			_cleaner_anim.play(target_clip, 0.14)
			_current_cleaner_clip = target_clip

	if _blower_anim != null:
		var target_blower_clip: StringName = &"Run" if (is_blower and is_moving) else &"Idle"
		if _current_blower_clip != target_blower_clip and _blower_anim.has_animation(target_blower_clip):
			_blower_anim.play(target_blower_clip, 0.12)
			_current_blower_clip = target_blower_clip


func _on_active_tool_changed(tool_id: int) -> void:
	if shovel_visual != null:
		shovel_visual.visible = (tool_id == ToolController.ToolType.SHOVEL)
	if blower_visual != null:
		blower_visual.visible = (tool_id == ToolController.ToolType.BLOWER)
	_update_tool_visual_scale()
	_update_animations()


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
	if backpack_fill_mesh == null:
		return
	var ratio: float = clampf(current / maxf(max_cap, 1.0), 0.0, 1.0)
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
