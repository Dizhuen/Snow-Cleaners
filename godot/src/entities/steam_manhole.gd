class_name SteamManhole
extends Node3D
## Hidden thermal manhole under snow: emits steam hint within 5.5 m, melts snow circle when uncovered.

signal manhole_triggered(world_pos: Vector3, melted_cells: int, coins: int)

@export var melt_radius: float = 3.5
@export var hint_radius: float = 5.5
@export var coins_per_snow: float = 1.5

var is_triggered: bool = false
var is_hint_visible: bool = false

var _lid_mesh: MeshInstance3D = null
var _steam_root: Node3D = null
var _steam_puffs: Array[MeshInstance3D] = []
var _anim_time: float = 0.0


func _ready() -> void:
	_build_visuals()


func setup(world_pos: Vector3, p_melt_radius: float, p_hint_radius: float, p_coins_per_snow: float) -> void:
	global_position = Vector3(world_pos.x, 0.0, world_pos.z)
	melt_radius = p_melt_radius
	hint_radius = p_hint_radius
	coins_per_snow = p_coins_per_snow
	reset_manhole()


func reset_manhole() -> void:
	is_triggered = false
	is_hint_visible = false
	if _steam_root != null:
		_steam_root.visible = false
	if _lid_mesh != null:
		_lid_mesh.visible = false


func update_hint(player_pos: Vector3, delta: float) -> void:
	if is_triggered:
		is_hint_visible = false
		if _steam_root != null:
			_steam_root.visible = false
		return

	var dist: float = Vector2(player_pos.x - global_position.x, player_pos.z - global_position.z).length()
	is_hint_visible = dist <= hint_radius
	if _steam_root != null:
		_steam_root.visible = is_hint_visible
	if is_hint_visible:
		_anim_time += delta
		for i in range(_steam_puffs.size()):
			var puff: MeshInstance3D = _steam_puffs[i]
			var phase: float = fmod(_anim_time * 0.9 + float(i) * 0.33, 1.0)
			puff.position = Vector3(
				sin(_anim_time * 2.2 + float(i) * 2.1) * 0.16,
				0.35 + phase * 1.45,
				cos(_anim_time * 1.8 + float(i) * 1.7) * 0.16
			)
			var s: float = 0.55 + phase * 0.85
			puff.scale = Vector3(s, s, s)


func check_and_trigger(
	grid: SnowGridData,
	particle_pool: SnowParticlePool,
	income_multiplier: float = 1.0
) -> Dictionary:
	var empty_res: Dictionary = {
		"triggered": false,
		"melted_cells": 0,
		"coins": 0,
	}
	if is_triggered or grid == null:
		return empty_res

	var center_cell: Vector2i = grid.world_to_cell(global_position)
	var idx: int = grid.get_cell_index(center_cell.x, center_cell.y)
	if idx == -1:
		return empty_res

	# Trigger once the snow cell directly over the manhole is cleared
	if grid.types[idx] != SnowGridData.CELL_EMPTY:
		return empty_res

	is_triggered = true
	is_hint_visible = false
	if _steam_root != null:
		_steam_root.visible = false
	if _lid_mesh != null:
		_lid_mesh.visible = true

	var melt_res: Dictionary = grid.melt_radius(global_position, melt_radius)
	var melted_cells: int = int(melt_res["melted_cells"])
	var snow_value: float = float(melt_res["snow_value"])
	var coins: int = int(round(snow_value * coins_per_snow * maxf(income_multiplier, 0.1)))

	if particle_pool != null:
		particle_pool.spawn_burst(global_position, false, 16)

	manhole_triggered.emit(global_position, melted_cells, coins)
	if EventBus != null:
		EventBus.manhole_triggered.emit(global_position, melted_cells, coins)

	return {
		"triggered": true,
		"melted_cells": melted_cells,
		"coins": coins,
	}


func _build_visuals() -> void:
	if _lid_mesh != null:
		return
	var lid := MeshInstance3D.new()
	lid.name = "LidMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.52
	cyl.bottom_radius = 0.55
	cyl.height = 0.08
	lid.mesh = cyl
	var lid_mat := StandardMaterial3D.new()
	lid_mat.albedo_color = Color(0.28, 0.24, 0.22, 1.0)
	lid_mat.roughness = 0.7
	lid.material_override = lid_mat
	lid.position = Vector3(0.0, 0.04, 0.0)
	lid.visible = false
	add_child(lid)
	_lid_mesh = lid

	var steam := Node3D.new()
	steam.name = "SteamHint"
	steam.visible = false
	add_child(steam)
	_steam_root = steam

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.18
	puff_mesh.height = 0.36
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(0.95, 0.98, 1.0, 0.65)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.roughness = 1.0

	_steam_puffs.clear()
	for i in range(3):
		var m := MeshInstance3D.new()
		m.name = "SteamPuff_%d" % i
		m.mesh = puff_mesh
		m.material_override = puff_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		steam.add_child(m)
		_steam_puffs.append(m)
