class_name HelperWorkerLOD
extends Node3D
## Distance-based LOD controller for open-world helper bots (M3):
## - LOD_HIGH (0): dist <= 18 m -> full GLB rig
## - LOD_LOW  (1): 18 m < dist <= 42 m -> lightweight archetype-tinted proxy mesh (cast_shadow = OFF)
## - LOD_CULLED (2): dist > 42 m or outside per-district visible cap -> hidden (SIM_MODE_STATISTICAL)

const LOD_HIGH: int = 0
const LOD_LOW: int = 1
const LOD_CULLED: int = 2

const HIGH_DIST_M: float = 18.0
const LOW_DIST_M: float = 42.0

var archetype_id: StringName = HelperFleetManager.TYPE_VACUUM
var current_lod: int = LOD_HIGH

var _high_node: Node3D = null
var _low_node: MeshInstance3D = null


func setup(type_id: StringName, high_detail_node: Node3D = null) -> void:
	archetype_id = type_id
	_high_node = high_detail_node
	if _high_node != null and _high_node.get_parent() == null:
		add_child(_high_node)
	_ensure_low_proxy()
	_apply_lod(LOD_HIGH)


func _ensure_low_proxy() -> void:
	if _low_node != null:
		return
	var arch: Dictionary = HelperFleetManager.get_archetype(archetype_id)
	var tint: Color = arch.get("tint", Color(0.3, 0.78, 0.95)) as Color

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.70, 0.55, 0.85)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.65
	mesh.material = mat

	_low_node = MeshInstance3D.new()
	_low_node.name = "HelperLowLODProxy"
	_low_node.mesh = mesh
	_low_node.position = Vector3(0.0, 0.30, 0.0)
	_low_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_low_node)


func update_lod(player_pos: Vector3, within_visible_cap: bool = true) -> int:
	if not within_visible_cap:
		_apply_lod(LOD_CULLED)
		return current_lod
	var dist: float = Vector2(global_position.x - player_pos.x, global_position.z - player_pos.z).length()
	if dist <= HIGH_DIST_M:
		_apply_lod(LOD_HIGH)
	elif dist <= LOW_DIST_M:
		_apply_lod(LOD_LOW)
	else:
		_apply_lod(LOD_CULLED)
	return current_lod


func _apply_lod(lod: int) -> void:
	current_lod = lod
	visible = (lod != LOD_CULLED)
	if _high_node != null:
		_high_node.visible = (lod == LOD_HIGH)
	if _low_node != null:
		_low_node.visible = (lod == LOD_LOW) or (lod == LOD_HIGH and _high_node == null)
