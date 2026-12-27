class_name UnloadStation
extends Node3D
## Unlockable cozy brick snow-melting stove station: clickable in medium radius to unlock, zone-only unloading, cached state visuals.

signal station_unlocked(station: UnloadStation, cost: int)

const STATION_MODEL_SCENE: PackedScene = preload("res://assets/models/unload_station/unload_station.glb")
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
var _furnace_body: Node3D = null
var _embers_mesh: MeshInstance3D = null
var _chimney_cap: Node3D = null
var _chimney_cap_rest_pos: Vector3 = Vector3.ZERO
var _locked_cap: MeshInstance3D = null
var _zone_ring: MeshInstance3D = null
var _label_3d: Label3D = null
var _pick_body: StaticBody3D = null

var _embers_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null
var _beacon_beam: MeshInstance3D = null
var _beacon_orb: MeshInstance3D = null
var _beacon_mat: StandardMaterial3D = null

var _anim_time: float = 0.0
var _unlock_pop_timer: float = 0.0
var _deny_shake_timer: float = 0.0

# Visual state cache to prevent per-tick Label3D rebuilds & string allocations
var _visual_cache_valid: bool = false
var _cached_unlocked: bool = false
var _cached_in_range: bool = false
var _cached_unloading: bool = false
var _cached_can_afford: bool = false
var _cached_cost: int = -1


func _ready() -> void:
	_build_visuals()
	_visual_cache_valid = false
	_apply_state_visuals(0)


func get_stove_part_names() -> PackedStringArray:
	var out := PackedStringArray()
	if _furnace_body != null:
		out.append(_furnace_body.name)
	if _embers_mesh != null:
		out.append(_embers_mesh.name)
	if _chimney_cap != null:
		out.append(_chimney_cap.name)
	return out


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
	global_position = world_pos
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
	_visual_cache_valid = false
	_update_ring_scale()
	_apply_state_visuals(0)


func get_unload_radius() -> float:
	return base_unload_radius + maxf(radius_bonus, 0.0)


func set_radius_bonus(bonus: float) -> void:
	radius_bonus = maxf(bonus, 0.0)
	_update_ring_scale()


func get_intake_world_position() -> Vector3:
	return global_position + Vector3(0.08, 1.52, 0.04)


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


func force_unlock(current_coins: int = 0) -> void:
	is_unlocked = true
	_unlock_pop_timer = 0.0
	_visual_cache_valid = false
	_update_ring_scale()
	_apply_state_visuals(current_coins)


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
	_visual_cache_valid = false
	_update_ring_scale()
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
			var bounce: float = 1.0 + sin(t * PI * 2.0) * (1.0 - t) * 0.22
			scale_vec = Vector3(bounce, 1.0 / maxf(bounce, 0.78), bounce)
		elif _deny_shake_timer > 0.0:
			_deny_shake_timer = maxf(_deny_shake_timer - delta, 0.0)
			_visual_root.position.x = sin(_deny_shake_timer * 48.0) * 0.10
		elif is_player_unloading:
			var thump: float = 1.0 + 0.025 * sin(_anim_time * 12.0)
			scale_vec = Vector3(thump, 1.0 / thump, thump)
			_visual_root.position.x = 0.0
		else:
			_visual_root.position.x = 0.0
		_visual_root.scale = scale_vec
	if _beacon_orb != null and _beacon_orb.visible:
		_beacon_orb.position.y = 5.4 + sin(_anim_time * 3.2) * 0.35
		_beacon_orb.rotation.y += delta * 1.8

	# Procedural chimney cap steam-pressure rattle when melting snow
	if _chimney_cap != null:
		if is_player_unloading:
			_chimney_cap.position.y = _chimney_cap_rest_pos.y + absf(sin(_anim_time * 16.0)) * 0.045
			_chimney_cap.rotation.z = sin(_anim_time * 19.0) * 0.11
			_chimney_cap.rotation.x = cos(_anim_time * 15.0) * 0.07
		elif is_unlocked:
			_chimney_cap.position.y = _chimney_cap_rest_pos.y + absf(sin(_anim_time * 3.5)) * 0.008
			_chimney_cap.rotation.z = sin(_anim_time * 3.0) * 0.02
			_chimney_cap.rotation.x = 0.0
		else:
			_chimney_cap.position = _chimney_cap_rest_pos
			_chimney_cap.rotation = Vector3.ZERO

	_apply_state_visuals(player_coins)

	if _label_3d != null and (not is_unlocked and is_player_in_interact_range):
		_label_3d.position.y = 2.72 + sin(_anim_time * 3.8) * 0.08
	elif _label_3d != null and not is_equal_approx(_label_3d.position.y, 2.72):
		_label_3d.position.y = 2.72

	# Warm cozy firebox coal flicker
	if _embers_mat != null:
		if is_unlocked:
			var flicker: float = sin(_anim_time * 9.5) * 0.35 + cos(_anim_time * 15.3) * 0.18
			if is_player_unloading:
				_embers_mat.emission = Color(1.0, 0.62, 0.17, 1.0)
				_embers_mat.emission_energy_multiplier = 3.2 + flicker * 0.8
			else:
				_embers_mat.emission = Color(1.0, 0.62, 0.17, 1.0)
				_embers_mat.emission_energy_multiplier = 1.65 + flicker * 0.4
		elif is_player_in_interact_range and player_coins >= unlock_cost:
			_embers_mat.emission = Color(0.95, 0.55, 0.12, 1.0)
			_embers_mat.emission_energy_multiplier = 0.55 + 0.35 * sin(_anim_time * 5.0)
		else:
			_embers_mat.emission = Color(0.28, 0.10, 0.04, 1.0)
			_embers_mat.emission_energy_multiplier = 0.12


func _apply_state_visuals(player_coins: int) -> void:
	var can_afford: bool = player_coins >= unlock_cost
	if (
		_visual_cache_valid
		and _cached_unlocked == is_unlocked
		and _cached_in_range == is_player_in_interact_range
		and _cached_unloading == is_player_unloading
		and _cached_can_afford == can_afford
		and _cached_cost == unlock_cost
	):
		return

	_visual_cache_valid = true
	_cached_unlocked = is_unlocked
	_cached_in_range = is_player_in_interact_range
	_cached_unloading = is_player_unloading
	_cached_can_afford = can_afford
	_cached_cost = unlock_cost

	_update_ring_scale()
	if _locked_cap != null:
		_locked_cap.visible = not is_unlocked

	if is_unlocked:
		if _ring_mat != null:
			if is_player_unloading:
				_ring_mat.albedo_color = Color(1.0, 0.56, 0.18, 0.72)
				_ring_mat.emission = Color(1.0, 0.48, 0.12, 1.0)
				_ring_mat.emission_energy_multiplier = 0.95
			else:
				_ring_mat.albedo_color = Color(0.96, 0.64, 0.24, 0.44)
				_ring_mat.emission = Color(0.94, 0.52, 0.16, 1.0)
				_ring_mat.emission_energy_multiplier = 0.45
		if _zone_ring != null:
			_zone_ring.visible = true
		if _label_3d != null:
			_label_3d.text = "ПЕЧЬ-ПЛАВИЛКА" if not is_player_unloading else "ТОПИМ СНЕГ..."
			_label_3d.modulate = Color(1.0, 0.88, 0.68, 0.92) if not is_player_unloading else Color(1.0, 0.74, 0.36, 1.0)
	else:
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
				_label_3d.text = "Затопить: %s 🪙" % cost_str
				_label_3d.modulate = Color(0.45, 1.0, 0.56, 1.0) if can_afford else Color(1.0, 0.76, 0.38, 0.96)
			else:
				_label_3d.text = "🔒 %s" % cost_str
				_label_3d.modulate = Color(0.85, 0.88, 0.94, 0.65)


	_update_beacon_visual(can_afford)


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

	if STATION_MODEL_SCENE != null:
		var model: Node3D = STATION_MODEL_SCENE.instantiate() as Node3D
		if model != null:
			model.name = "StationModel"
			_visual_root.add_child(model)
			_furnace_body = model.find_child("Furnace_Body", true, false) as Node3D
			_embers_mesh = model.find_child("Firebox_Embers", true, false) as MeshInstance3D
			_chimney_cap = model.find_child("Chimney_Cap", true, false) as Node3D
			if _chimney_cap != null:
				_chimney_cap_rest_pos = _chimney_cap.position

	_embers_mat = StandardMaterial3D.new()
	_embers_mat.albedo_color = Color(1.0, 0.62, 0.17, 1.0)
	_embers_mat.roughness = 0.42
	_embers_mat.emission_enabled = true
	_embers_mat.emission = Color(1.0, 0.62, 0.17, 1.0)
	_embers_mat.emission_energy_multiplier = 1.6
	if _embers_mesh != null:
		_embers_mesh.material_override = _embers_mat

	# Snow drift cover sitting over the cauldron while the stove is locked/unlit
	_locked_cap = MeshInstance3D.new()
	_locked_cap.name = "LockedCover"
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.46
	cap_mesh.height = 0.30
	cap_mesh.radial_segments = 12
	cap_mesh.rings = 6
	_locked_cap.mesh = cap_mesh
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.86, 0.91, 0.96, 1.0)
	cap_mat.roughness = 0.9
	_locked_cap.material_override = cap_mat
	_locked_cap.position = Vector3(0.08, 1.54, 0.04)
	_visual_root.add_child(_locked_cap)

	# Ground warm hearth unload zone ring
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.96, 0.64, 0.24, 0.45)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.94, 0.52, 0.16, 1.0)
	_ring_mat.emission_energy_multiplier = 0.5
	_ring_mat.roughness = 0.4

	_zone_ring = MeshInstance3D.new()
	_zone_ring.name = "UnloadZoneRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.90
	torus.outer_radius = 1.00
	torus.rings = 24
	torus.ring_segments = 6
	_zone_ring.mesh = torus
	_zone_ring.material_override = _ring_mat
	_zone_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone_ring.position = Vector3(0.0, 0.05, 0.0)
	add_child(_zone_ring)

	# Floating 3D price/status label
	_label_3d = Label3D.new()
	_label_3d.name = "StationLabel"
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.fixed_size = true
	_label_3d.no_depth_test = true
	_label_3d.font_size = 28
	_label_3d.outline_size = 7
	_label_3d.pixel_size = 0.00145
	_label_3d.position = Vector3(0.0, 2.72, 0.0)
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
	_build_beacon()


func _build_beacon() -> void:
	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_beacon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beacon_mat.albedo_color = Color(0.45, 0.85, 1.0, 0.24)

	_beacon_beam = MeshInstance3D.new()
	_beacon_beam.name = "BeaconBeam"
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.08
	beam_mesh.bottom_radius = 0.24
	beam_mesh.height = 4.6
	beam_mesh.radial_segments = 8
	_beacon_beam.mesh = beam_mesh
	_beacon_beam.position = Vector3(0.0, 3.0, 0.0)
	_beacon_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon_beam.visibility_range_end = 115.0
	_beacon_beam.material_override = _beacon_mat
	add_child(_beacon_beam)

	_beacon_orb = MeshInstance3D.new()
	_beacon_orb.name = "BeaconOrb"
	var orb_mesh := PrismMesh.new()
	orb_mesh.size = Vector3(0.65, 0.85, 0.65)
	_beacon_orb.mesh = orb_mesh
	_beacon_orb.position = Vector3(0.0, 5.4, 0.0)
	_beacon_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon_orb.visibility_range_end = 115.0
	_beacon_orb.material_override = _beacon_mat
	add_child(_beacon_orb)


func _update_beacon_visual(can_afford: bool) -> void:
	if _beacon_beam == null or _beacon_orb == null or _beacon_mat == null:
		return
	if is_unlocked:
		_beacon_beam.visible = false
		_beacon_orb.visible = false
	else:
		_beacon_beam.visible = true
		_beacon_orb.visible = true
		if can_afford:
			_beacon_mat.albedo_color = Color(1.0, 0.84, 0.24, 0.56)
		else:
			_beacon_mat.albedo_color = Color(0.45, 0.84, 1.0, 0.24)
