class_name PlayerController
extends CharacterBody3D
## 2.5D top-down XZ character controller with FreeOrbitCamera, 1:1 tool-width scaling, and cel shader (static character pose, no animations).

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

var _shovel_handle_node: Node3D = null
var _blower_chassis: Node3D = null
var _blower_auger: Node3D = null
var _blower_chute: Node3D = null
var _blower_wheel_l: Node3D = null
var _blower_wheel_r: Node3D = null

@onready var tool_controller: ToolController = $ToolController
@onready var visual_root: Node3D = $VisualRoot
@onready var cleaner_model: Node3D = $VisualRoot/CleanerModel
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
	_stop_embedded_animations()
	_bind_tool_parts()
	_apply_anime_toon_shader()
	PsxRetro.apply_to_node(shovel_blade_mesh, 52.0, 0.42, Vector2(220.0, 124.0))
	PsxRetro.apply_to_node(blower_body_mesh, 64.0, 0.42, Vector2(220.0, 124.0))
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

	move_and_slide()

	var clamped_x: float = clampf(global_position.x, _world_min_xz.x, _world_max_xz.x)
	var clamped_z: float = clampf(global_position.z, _world_min_xz.y, _world_max_xz.y)
	var ground_y: float = WorldTerrain.get_height(clamped_x, clamped_z) if follow_world_terrain else 0.0
	global_position = Vector3(clamped_x, ground_y, clamped_z)

	if input_dir.length_squared() > 0.01:
		facing_direction = Vector3(move_world_x, 0.0, move_world_z).normalized()
		if visual_root != null:
			var target_yaw: float = atan2(facing_direction.x, facing_direction.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, minf(14.0 * delta, 1.0))

	if orbit_camera != null:
		orbit_camera.step_camera(delta)


func _stop_embedded_animations() -> void:
	if cleaner_model == null:
		return
	for node in cleaner_model.find_children("*", "AnimationPlayer", true, false):
		var ap: AnimationPlayer = node as AnimationPlayer
		if ap != null:
			ap.stop()
			ap.autoplay = ""


func _bind_tool_parts() -> void:
	if shovel_blade_mesh != null:
		_shovel_handle_node = shovel_blade_mesh.find_child("Shovel_Handle", true, false) as Node3D

	if blower_body_mesh != null:
		_blower_chassis = blower_body_mesh.find_child("Blower_Chassis", true, false) as Node3D
		_blower_auger = blower_body_mesh.find_child("Auger_Rotor", true, false) as Node3D
		_blower_chute = blower_body_mesh.find_child("Chute_Nozzle", true, false) as Node3D
		_blower_wheel_l = blower_body_mesh.find_child("Wheel_L", true, false) as Node3D
		_blower_wheel_r = blower_body_mesh.find_child("Wheel_R", true, false) as Node3D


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
					smat.set_shader_parameter("albedo_color", std.albedo_color * Color(0.97, 0.90, 0.86, 1.0))
				smat.set_shader_parameter("shadow_tint", Color(0.90, 0.68, 0.68))
				smat.set_shader_parameter("cel_threshold", 0.08)
				smat.set_shader_parameter("cel_smoothness", 0.032)
				smat.set_shader_parameter("shadow_floor", 0.56)
				smat.set_shader_parameter("light_gain", 0.52)
				smat.set_shader_parameter("shadow_map_soften", 0.78)
				smat.set_shader_parameter("rim_strength", 0.36)
				smat.set_shader_parameter("spec_strength", 0.14)
				smat.set_shader_parameter("ink_rim_strength", 0.16)
			else:
				smat.set_shader_parameter("shadow_tint", Color(0.60, 0.64, 0.88))
				smat.set_shader_parameter("cel_threshold", 0.12)
				smat.set_shader_parameter("cel_smoothness", 0.020)
				smat.set_shader_parameter("shadow_floor", 0.44)
				smat.set_shader_parameter("light_gain", 0.68)
				smat.set_shader_parameter("shadow_map_soften", 0.55)
				smat.set_shader_parameter("rim_strength", 0.68)
				smat.set_shader_parameter("spec_strength", 0.38)
				smat.set_shader_parameter("ink_rim_strength", 0.24)
			mi.set_surface_override_material(s, smat)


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
		shovel_visual.position.x = 0.34
		shovel_visual.position.z = cfg.shovel_forward_offset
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
	_backpack_fill_ratio = clampf(current / maxf(max_cap, 1.0), 0.0, 1.0)
