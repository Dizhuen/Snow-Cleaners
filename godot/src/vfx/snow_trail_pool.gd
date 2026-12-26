class_name SnowTrailPool
extends MultiMeshInstance3D
## Single-draw-call pooled MultiMesh footprint & vehicle tire-track trail renderer.
## Stamped at Y = 0.018 m on snow surfaces, fading out automatically over TRAIL_LIFETIME_SEC (6.0 s).

const MAX_TRAILS: int = 96
const TRAIL_LIFETIME_SEC: float = 6.0
const FOOTPRINT_SPACING_M: float = 0.35
const VEHICLE_TRACK_SPACING_M: float = 0.45
const TRAIL_Y_OFFSET: float = 0.018

var _ages: PackedFloat32Array = PackedFloat32Array()
var _active: PackedByteArray = PackedByteArray()
var _base_colors: Array[Color] = []
var _cursor: int = 0
var _active_count: int = 0
var _last_stamp_pos: Vector3 = Vector3(1e9, 0.0, 1e9)


func _ready() -> void:
	if multimesh == null:
		initialize_pool()


func initialize_pool() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = MAX_TRAILS

	var qm := QuadMesh.new()
	qm.size = Vector2(0.28, 0.42)
	qm.orientation = PlaneMesh.FACE_Y
	mm.mesh = qm
	multimesh = mm

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material_override = mat

	_ages.resize(MAX_TRAILS)
	_ages.fill(0.0)
	_active.resize(MAX_TRAILS)
	_active.fill(0)
	_base_colors.clear()
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -50.0, 0.0))
	for i in range(MAX_TRAILS):
		_base_colors.append(Color(0.72, 0.80, 0.90, 0.45))
		mm.set_instance_transform(i, hidden)
		mm.set_instance_color(i, Color(0.72, 0.80, 0.90, 0.0))


func get_active_trail_count() -> int:
	return _active_count


func try_stamp(world_pos: Vector3, yaw_rad: float, is_vehicle: bool = false) -> bool:
	if multimesh == null:
		initialize_pool()
	var min_spacing: float = VEHICLE_TRACK_SPACING_M if is_vehicle else FOOTPRINT_SPACING_M
	var flat_dist: float = Vector2(world_pos.x - _last_stamp_pos.x, world_pos.z - _last_stamp_pos.z).length()
	if flat_dist < min_spacing:
		return false
	_last_stamp_pos = world_pos
	stamp_at(world_pos, yaw_rad, Vector2(1.45, 1.35) if is_vehicle else Vector2(1.0, 1.0))
	return true


func stamp_at(world_pos: Vector3, yaw_rad: float, scale_xz: Vector2 = Vector2.ONE) -> void:
	if multimesh == null:
		initialize_pool()
	var idx: int = _cursor
	_cursor = (_cursor + 1) % MAX_TRAILS
	if _active[idx] == 0:
		_active[idx] = 1
		_active_count += 1
	_ages[idx] = 0.0

	var basis := Basis(Vector3.UP, yaw_rad).scaled(Vector3(scale_xz.x, 1.0, scale_xz.y))
	var xform := Transform3D(basis, Vector3(world_pos.x, TRAIL_Y_OFFSET, world_pos.z))
	multimesh.set_instance_transform(idx, xform)
	multimesh.set_instance_color(idx, _base_colors[idx])


func step_trails(delta: float) -> void:
	if multimesh == null or _active_count <= 0:
		return
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -50.0, 0.0))
	for i in range(MAX_TRAILS):
		if _active[i] == 0:
			continue
		_ages[i] += delta
		if _ages[i] >= TRAIL_LIFETIME_SEC:
			_active[i] = 0
			_active_count = maxi(0, _active_count - 1)
			multimesh.set_instance_transform(i, hidden)
			multimesh.set_instance_color(i, Color(0.72, 0.80, 0.90, 0.0))
		else:
			var t: float = 1.0 - (_ages[i] / TRAIL_LIFETIME_SEC)
			var c: Color = _base_colors[i]
			c.a *= t
			multimesh.set_instance_color(i, c)


func _process(delta: float) -> void:
	step_trails(delta)
