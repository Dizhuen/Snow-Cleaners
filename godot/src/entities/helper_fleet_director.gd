class_name HelperFleetDirector
extends Node3D
## Reconciles HelperFleetManager entries into live physical HelperActor3D units in the city.
## Spawns a visible 3D bot for every helper within SPAWN_RADIUS_M (55 m) of the player,
## and hands off to 1 Hz statistical simulation beyond DESPAWN_RADIUS_M (60 m) while
## preserving exact world position and carried snow.

signal helper_coins_deposited(amount: int, world_pos: Vector3)

const SPAWN_RADIUS_M: float = 55.0
const DESPAWN_RADIUS_M: float = 60.0
const MAX_HIGH_DETAIL_BOTS: int = 6

var _fleet: HelperFleetManager = null
var _grid: SnowGridData = null
var _sparse_snow: SparseSnowWorld = null
var _nav: WorldNavigation = null
var _hazards: DistrictHazards = null
var _furnace_ft: FurnaceFastTravel = null
var _progression: DistrictProgression = null

var _actors: Dictionary = {} # uid (int) -> HelperActor3D
var _reconcile_timer: float = 0.0
var _coin_pops: Array[Dictionary] = [] # {"label": Label3D, "age": float}


func configure(
	fleet: HelperFleetManager,
	grid: SnowGridData,
	sparse_snow: SparseSnowWorld,
	nav: WorldNavigation,
	hazards: DistrictHazards,
	furnace_ft: FurnaceFastTravel,
	progression: DistrictProgression
) -> void:
	_fleet = fleet
	_grid = grid
	_sparse_snow = sparse_snow
	_nav = nav
	_hazards = hazards
	_furnace_ft = furnace_ft
	_progression = progression


func get_active_actor_count() -> int:
	return _actors.size()


func get_physical_active_uids() -> Dictionary:
	var out: Dictionary = {}
	for uid in _actors.keys():
		out[uid] = true
	return out


func sync_now(player_pos: Vector3) -> void:
	_reconcile_actors(player_pos)


func tick(delta: float, player_pos: Vector3, melt_mult: float = 1.0) -> void:
	if _fleet == null:
		return
	_reconcile_timer += delta
	if _reconcile_timer >= 0.25:
		_reconcile_timer = 0.0
		_reconcile_actors(player_pos)

	# Step all live physical actors and write back their world coordinates
	var idx: int = 0
	for uid in _actors.keys():
		var actor: HelperActor3D = _actors[uid] as HelperActor3D
		if not is_instance_valid(actor):
			continue
		actor.set_high_detail(idx < MAX_HIGH_DETAIL_BOTS)
		actor.step_actor(delta, melt_mult)
		_fleet.set_helper_runtime_state(uid, actor.global_position, actor.rotation.y, actor.carried_snow, actor.state)
		idx += 1

	# Animate floating coin pops
	var keep_pops: Array[Dictionary] = []
	for p in _coin_pops:
		var lbl: Label3D = p["label"] as Label3D
		var age: float = float(p["age"]) + delta
		if not is_instance_valid(lbl) or age >= 0.95:
			if is_instance_valid(lbl):
				lbl.queue_free()
			continue
		lbl.position.y += delta * 1.15
		lbl.modulate.a = clampf(1.0 - age / 0.95, 0.0, 1.0)
		p["age"] = age
		keep_pops.append(p)
	_coin_pops = keep_pops


func _reconcile_actors(player_pos: Vector3) -> void:
	if _fleet == null:
		return
	var present_uids: Dictionary = {}
	for entry in _fleet.helpers:
		var uid: int = int(entry["uid"])
		present_uids[uid] = true
		var hpos: Vector3 = entry.get("world_pos", HelperFleetManager._default_spawn_for_district(entry["district_id"] as StringName)) as Vector3
		var dist: float = Vector2(hpos.x - player_pos.x, hpos.z - player_pos.z).length()
		var has_actor: bool = _actors.has(uid)

		if not has_actor and dist <= SPAWN_RADIUS_M:
			var actor := HelperActor3D.new()
			actor.name = "FleetBot_%d" % uid
			add_child(actor)
			actor.setup(entry, _grid, _sparse_snow, _nav, _hazards, _furnace_ft, _progression)
			actor.coins_earned.connect(_on_actor_coins_earned)
			_actors[uid] = actor
		elif has_actor and dist > DESPAWN_RADIUS_M:
			var old_actor: HelperActor3D = _actors[uid] as HelperActor3D
			if is_instance_valid(old_actor):
				_fleet.set_helper_runtime_state(uid, old_actor.global_position, old_actor.rotation.y, old_actor.carried_snow, old_actor.state)
				old_actor.queue_free()
			_actors.erase(uid)
		elif has_actor:
			# Keep district reassignment synchronized
			var cur_actor: HelperActor3D = _actors[uid] as HelperActor3D
			var target_d: StringName = entry["district_id"] as StringName
			if is_instance_valid(cur_actor) and cur_actor.district_id != target_d:
				cur_actor.district_id = target_d
				cur_actor._pick_new_patrol_target()

	# Clean up removed helpers
	for uid in _actors.keys():
		if not present_uids.has(uid):
			var dead: HelperActor3D = _actors[uid] as HelperActor3D
			if is_instance_valid(dead):
				dead.queue_free()
			_actors.erase(uid)


func _on_actor_coins_earned(amount: int, world_pos: Vector3) -> void:
	helper_coins_deposited.emit(amount, world_pos)
	if _coin_pops.size() >= 16:
		return
	var lbl := Label3D.new()
	lbl.text = "+%d" % amount
	lbl.position = world_pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 38
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.88, 0.30, 1.0)
	add_child(lbl)
	_coin_pops.append({"label": lbl, "age": 0.0})
