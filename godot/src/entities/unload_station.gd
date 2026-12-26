class_name UnloadStation
extends Node3D
## Unlockable snow unloading station (Quadrillion Carrots style): clickable in medium radius to unlock, zone-only unloading.

signal station_unlocked(station: UnloadStation, cost: int)

const PICK_COLLISION_LAYER: int = 8

@export var station_id: StringName = &"station_0"
@export var unlock_cost: int = 0
@export var base_unload_radius: float = 2.6
@export var interact_radius: float = 6.2
@export var unload_rate: float = 22.0

var is_unlocked: bool = false
var radius_bonus: float = 0.0
var is_player_in_interact_range: bool = false
var is_player_unloading: bool = false

var _visual_root: Node3D = null
var _pipe_mesh: MeshInstance3D = null
var _funnel_mesh: MeshInstance3D = null
var _locked_cap: MeshInstance3D = null
var _beacon_mesh: MeshInstance3D = null
var _zone_ring: MeshInstance3D = null
var _label_3d: Label3D = null
var _pick_body: StaticBody3D = null
var _anim_player: AnimationPlayer = null
var _current_clip: StringName = &""

var _pipe_mat: StandardMaterial3D = null
var _beacon_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null

var _anim_time: float = 0.0
var _unlock_pop_timer: float = 0.0
var _deny_shake_timer: float = 0.0


func _ready() -> void:
	_build_visuals()
	_apply_state_visuals(0)


func get_animation_player() -> AnimationPlayer:
	return _anim_player


func setup(
	p_id: StringName,
	world_pos: Vector3,
	p_unlock_cost: int,
	p_unlocked: bool,
	p_base_unload_radius: float = 2.6,
	p_interact_radius: float = 6.2,
	p_unload_rate: float = 22.0
) -> void:
	station_id = p_id
	global_position = Vector3(world_pos.x, 0.0, world_pos.z)
	unlock_cost = maxi(p_unlock_cost, 0)
	is_unlocked = p_unlocked or unlock_cost <= 0
	base_unload_radius = maxf(p_base_unload_radius, 1.2)
	interact_radius = maxf(p_interact_radius, 2.5)
	unload_rate = maxf(p_unload_rate, 4.0)
	radius_bonus = 0.0
	is_player_in_interact_range = false
	is_player_unloading = false
	_unlock_pop_timer = 0.0
	_deny_shake_timer = 0.0
	_apply_state_visuals(0)


func get_unload_radius() -> float:
	return base_unload_radius + maxf(radius_bonus, 0.0)


func set_radius_bonus(bonus: float) -> void:
	radius_bonus = maxf(bonus, 0.0)
	_update_ring_scale()


func get_intake_world_position() -> Vector3:
	return global_position + Vector3(0.0, 1.15, 0.05)


func get_distance_xz(world_pos: Vector3) -> float:
	var dx: float = world_pos.x - global_position.x
	var dz: float = world_pos.z - global_position.z
	return sqrt(dx * dx + dz * dz)


func is_player_within_interact_radius(player_pos: Vector3) -> bool:
	return get_distance_xz(player_pos) <= interact_radius


func is_in_unload_zone(world_pos: Vector3) -> bool:
	if not is_unlocked:
		return false
	return get_distance_xz(world_pos) <= get_unload_radius()


func can_click_to_unlock(player_pos: Vector3) -> bool:
	return (not is_unlocked) and is_player_within_interact_radius(player_pos)


func try_unlock(player_pos: Vector3, available_coins: int) -> Dictionary:
	var result: Dictionary = {
		"unlocked": false,
		"cost": unlock_cost,
		"reason": "",
	}
	if is_unlocked:
		result["reason"] = "already_unlocked"
		return result
	if not is_player_within_interact_radius(player_pos):
		result["reason"] = "out_of_range"
		return result
	if available_coins < unlock_cost:
		_deny_shake_timer = 0.28
		result["reason"] = "not_enough_coins"
		return result

	is_unlocked = true
	_unlock_pop_timer = 0.36
	_apply_state_visuals(available_coins - unlock_cost)
	station_unlocked.emit(self, unlock_cost)
	if EventBus != null:
		EventBus.station_unlocked.emit(station_id, unlock_cost)
	result["unlocked"] = true
	return result


func update_visuals(delta: float, player_pos: Vector3, player_coins: int, unloading_now: bool) -> void:
	_anim_time += delta
	is_player_in_interact_range = is_player_within_interact_radius(player_pos)
	is_player_unloading = is_unlocked and unloading_now

	if _visual_root != null:
		var scale_vec := Vector3.ONE
		if _unlock_pop_timer > 0.0:
			_unlock_pop_timer = maxf(_unlock_pop_timer - delta, 0.0)
			var t: float = 1.0 - (_unlock_pop_timer / 0.36)
			var bounce: float = 1.0 + sin(t * PI * 2.0) * (1.0 - t) * 0.24
			scale_vec = Vector3(bounce, 1.0 / maxf(bounce, 0.75), bounce)
		elif _deny_shake_timer > 0.0:
			_deny_shake_timer = maxf(_deny_shake_timer - delta, 0.0)
			_visual_root.position.x = sin(_deny_shake_timer * 48.0) * 0.10
		else:
			_visual_root.position.x = 0.0
		_visual_root.scale = scale_vec

	_apply_state_visuals(player_coins)

	if _label_3d != null:
		var bob: float = sin(_anim_time * 3.8) * 0.08 if (not is_unlocked and is_player_in_interact_range) else 0.0
		_label_3d.position.y = 2.68 + bob

	if _beacon_mat != null:
		if is_unlocked:
			var pulse: float = 0.85 + 0.35 * sin(_anim_time * (7.5 if is_player_unloading else 2.8))
			_beacon_mat.emission_energy_multiplier = pulse
		elif is_player_in_interact_range and player_coins >= unlock_cost:
			_beacon_mat.emission_energy_multiplier = 0.55 + 0.45 * sin(_anim_time * 6.0)
		else:
			_beacon_mat.emission_energy_multiplier = 0.12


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


func _update_station_animation() -> void:
	if _anim_player == null:
		return
	var target_clip: StringName = &"Active" if (is_unlocked and is_player_unloading) else &"Idle"
	if _current_clip != target_clip and _anim_player.has_animation(target_clip):
		_anim_player.play(target_clip, 0.15)
		_current_clip = target_clip


func _apply_state_visuals(player_coins: int) -> void:
	_update_ring_scale()
	_update_station_animation()
	if _locked_cap != null:
		_locked_cap.visible = not is_unlocked

	if is_unlocked:
		if _pipe_mat != null:
			_pipe_mat.albedo_color = Color(0.18, 0.52, 0.88, 1.0)
		if _beacon_mat != null:
			_beacon_mat.albedo_color = Color(0.32, 0.92, 1.0, 1.0)
			_beacon_mat.emission = Color(0.24, 0.86, 1.0, 1.0)
		if _ring_mat != null:
			if is_player_unloading:
				_ring_mat.albedo_color = Color(0.32, 0.96, 0.72, 0.72)
				_ring_mat.emission = Color(0.24, 0.95, 0.68, 1.0)
				_ring_mat.emission_energy_multiplier = 0.95
			else:
				_ring_mat.albedo_color = Color(0.26, 0.78, 1.0, 0.44)
				_ring_mat.emission = Color(0.20, 0.72, 1.0, 1.0)
				_ring_mat.emission_energy_multiplier = 0.45
		if _zone_ring != null:
			_zone_ring.visible = true
		if _label_3d != null:
			_label_3d.text = "ВЫГРУЗКА" if not is_player_unloading else "ПРИЁМ СНЕГА..."
			_label_3d.modulate = Color(0.74, 0.96, 1.0, 0.92) if not is_player_unloading else Color(0.45, 1.0, 0.76, 1.0)
	else:
		var can_afford: bool = player_coins >= unlock_cost
		if _pipe_mat != null:
			_pipe_mat.albedo_color = Color(0.38, 0.42, 0.48, 1.0)
		if _beacon_mat != null:
			var bcol: Color = Color(0.36, 0.92, 0.46, 1.0) if (is_player_in_interact_range and can_afford) else Color(0.92, 0.62, 0.22, 1.0)
			_beacon_mat.albedo_color = bcol
			_beacon_mat.emission = bcol
		if _zone_ring != null:
			_zone_ring.visible = is_player_in_interact_range
		if _ring_mat != null:
			if can_afford:
				_ring_mat.albedo_color = Color(0.35, 0.95, 0.48, 0.50)
				_ring_mat.emission = Color(0.28, 0.92, 0.42, 1.0)
				_ring_mat.emission_energy_multiplier = 0.65
			else:
				_ring_mat.albedo_color = Color(0.95, 0.64, 0.22, 0.34)
				_ring_mat.emission = Color(0.90, 0.56, 0.18, 1.0)
				_ring_mat.emission_energy_multiplier = 0.30
		if _label_3d != null:
			var cost_str: String = NumberFormatter.format_compact(float(unlock_cost), 1)
			if is_player_in_interact_range:
				_label_3d.text = "Нажмите: %s 🪙" % cost_str
				_label_3d.modulate = Color(0.45, 1.0, 0.56, 1.0) if can_afford else Color(1.0, 0.76, 0.38, 0.96)
			else:
				_label_3d.text = "🔒 %s" % cost_str
				_label_3d.modulate = Color(0.85, 0.88, 0.94, 0.65)


func _update_ring_scale() -> void:
	if _zone_ring == null:
		return
	var r: float = get_unload_radius() if is_unlocked else 1.75
	_zone_ring.scale = Vector3(r, 1.0, r)


func _build_visuals() -> void:
	if _visual_root != null:
		return

	_visual_root = Node3D.new()
	_visual_root.name = "StationVisual"
	add_child(_visual_root)

	var station_scene: PackedScene = load("res://assets/models/unload_station/unload_station.glb") as PackedScene
	if station_scene != null:
		var model: Node3D = station_scene.instantiate() as Node3D
		if model != null:
			model.name = "StationModel"
			_visual_root.add_child(model)
			_anim_player = _setup_model_animation_player(model)
			_beacon_mesh = model.find_child("Station_StatusBeacon", true, false) as MeshInstance3D
			_pipe_mesh = model.find_child("Station_PipeColumn", true, false) as MeshInstance3D

	_pipe_mat = StandardMaterial3D.new()
	_pipe_mat.albedo_color = Color(0.18, 0.52, 0.88, 1.0)
	_pipe_mat.roughness = 0.42
	_pipe_mat.metallic = 0.35
	if _pipe_mesh != null:
		_pipe_mesh.material_override = _pipe_mat

	# Frosted tarp/cap shown over the thermal hopper while locked
	_locked_cap = MeshInstance3D.new()
	_locked_cap.name = "LockedCover"
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.64
	cap_mesh.height = 0.38
	cap_mesh.radial_segments = 12
	cap_mesh.rings = 6
	_locked_cap.mesh = cap_mesh
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.78, 0.84, 0.90, 1.0)
	cap_mat.roughness = 0.9
	_locked_cap.material_override = cap_mat
	_locked_cap.position = Vector3(0.0, 1.08, 0.05)
	_visual_root.add_child(_locked_cap)

	# Glowing status beacon material applied to Station_StatusBeacon
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.albedo_color = Color(0.32, 0.92, 1.0, 1.0)
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(0.24, 0.86, 1.0, 1.0)
	_beacon_mat.emission_energy_multiplier = 0.85
	if _beacon_mesh != null:
		_beacon_mesh.material_override = _beacon_mat
	else:
		_beacon_mesh = MeshInstance3D.new()
		_beacon_mesh.name = "StatusBeacon"
		var orb := SphereMesh.new()
		orb.radius = 0.14
		orb.height = 0.28
		_beacon_mesh.mesh = orb
		_beacon_mesh.material_override = _beacon_mat
		_beacon_mesh.position = Vector3(0.52, 1.26, -0.20)
		_visual_root.add_child(_beacon_mesh)

	# Ground glowing unload zone ring (unit radius 1.0 scaled by get_unload_radius())
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.26, 0.78, 1.0, 0.45)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.20, 0.72, 1.0, 1.0)
	_ring_mat.emission_energy_multiplier = 0.5
	_ring_mat.roughness = 0.4

	_zone_ring = MeshInstance3D.new()
	_zone_ring.name = "UnloadZoneRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.90
	torus.outer_radius = 1.00
	torus.rings = 28
	torus.ring_segments = 8
	_zone_ring.mesh = torus
	_zone_ring.material_override = _ring_mat
	_zone_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone_ring.position = Vector3(0.0, 0.05, 0.0)
	add_child(_zone_ring)

	# Floating 3D price/status label
	_label_3d = Label3D.new()
	_label_3d.name = "StationLabel"
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.no_depth_test = true
	_label_3d.font_size = 44
	_label_3d.outline_size = 10
	_label_3d.pixel_size = 0.0085
	_label_3d.position = Vector3(0.0, 2.68, 0.0)
	add_child(_label_3d)

	# Generous clickable collider for mobile touch / mouse raycast
	_pick_body = StaticBody3D.new()
	_pick_body.name = "ClickCollider"
	_pick_body.collision_layer = PICK_COLLISION_LAYER
	_pick_body.collision_mask = 0
	_pick_body.set_meta("unload_station", self)
	var col_shape := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = 1.45
	cyl_shape.height = 2.8
	col_shape.shape = cyl_shape
	col_shape.position = Vector3(0.0, 1.3, 0.0)
	_pick_body.add_child(col_shape)
	add_child(_pick_body)
