class_name LastFiveHighlighter
extends Node3D
## Pooled golden beacon markers for the last 5% of uncleared snow cells (Risk R-05 mitigation).

const MAX_MARKERS: int = 24

var _grid: SnowGridData = null
var _markers: Array[MeshInstance3D] = []
var _active: bool = false
var _visible_count: int = 0
var _anim_time: float = 0.0


func _ready() -> void:
	_build_marker_pool()


func setup(grid_data: SnowGridData) -> void:
	_grid = grid_data
	refresh()


func is_highlight_active() -> bool:
	return _active


func get_visible_marker_count() -> int:
	return _visible_count


func refresh() -> void:
	if _grid == null:
		_hide_all()
		return
	var should_show: bool = _grid.is_last_five_active()
	_active = should_show
	if not should_show:
		_hide_all()
		return

	var positions: PackedVector3Array = _grid.get_remaining_cell_positions(MAX_MARKERS)
	_visible_count = mini(positions.size(), _markers.size())
	for i in range(_markers.size()):
		var m: MeshInstance3D = _markers[i]
		if i < _visible_count:
			var p: Vector3 = positions[i]
			m.position = Vector3(p.x, 0.85, p.z)
			m.visible = true
		else:
			m.visible = false


func _process(delta: float) -> void:
	if not _active or _visible_count <= 0:
		return
	_anim_time += delta
	var bob: float = sin(_anim_time * 4.5) * 0.14
	for i in range(_visible_count):
		var m: MeshInstance3D = _markers[i]
		m.position.y = 0.85 + bob


func _hide_all() -> void:
	_active = false
	_visible_count = 0
	for m in _markers:
		if is_instance_valid(m):
			m.visible = false


func _build_marker_pool() -> void:
	if not _markers.is_empty():
		return
	var cone := CylinderMesh.new()
	cone.top_radius = 0.22
	cone.bottom_radius = 0.02
	cone.height = 0.55

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.84, 0.22, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.15, 1.0)
	mat.emission_energy_multiplier = 0.7
	mat.roughness = 0.4

	_markers.resize(MAX_MARKERS)
	for i in range(MAX_MARKERS):
		var m := MeshInstance3D.new()
		m.name = "LastFiveMarker_%d" % i
		m.mesh = cone
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_markers[i] = m
