class_name CourtyardPerimeterBuilder
extends Node3D
## Populates the open 4-way starting courtyard border (low decorative stone corners,
## flanked park fence, corner pine accents, and snow bushes) while leaving all 4 city
## street exits (East->D0b, South->D1, West->D2, North->D3) completely open and drivable.

const MODEL_STONE_WALL: String = "res://assets/models/stone_wall_seg/stone_wall_seg.glb"
const MODEL_WOOD_FENCE: String = "res://assets/models/wooden_fence_seg/wooden_fence_seg.glb"
const MODEL_PINE_TREE: String = "res://assets/models/winter_pine_tree/winter_pine_tree.glb"
const MODEL_SNOW_BUSH: String = "res://assets/models/snow_bush/snow_bush.glb"
const MODEL_SNOWBANK: String = "res://assets/models/sculpted_snowbank/sculpted_snowbank.glb"


func _ready() -> void:
	_build_all_batches()


func _build_all_batches() -> void:
	# 1. Decorative corner stone walls only (leaving wide 6-8m openings on N/S/E/W streets)
	var wall_transforms: Array[Transform3D] = []
	for x in [-9.6, -7.8, 5.4, 7.4, 9.4]:
		wall_transforms.append(_xform(Vector3(x, 0.0, 8.55), 0.0, 1.0))
	for x in [-10.0, 10.0]:
		wall_transforms.append(_xform(Vector3(x, 0.0, -8.55), 0.0, 1.0))
	_create_multimesh_batch("StoneWallBatch", MODEL_STONE_WALL, wall_transforms)

	# 2. West Park Wooden Fence flanking the 6m West Park Gate (Z in [-3.5, 3.5] kept open!)
	var fence_transforms: Array[Transform3D] = []
	for z in [-7.6, -5.6, 5.6, 7.6]:
		fence_transforms.append(_xform(Vector3(-10.65, 0.0, z), 90.0, 1.0))
	_create_multimesh_batch("WoodenFenceBatch", MODEL_WOOD_FENCE, fence_transforms)

	# 3. Corner pines framing D0 without intruding into D0b Alley or any road corridor
	var pine_specs: Array = [
		[Vector3(-12.8, 0.0, -9.8), 22.0, 1.15],
		[Vector3(-12.6, 0.0, 9.2), 198.0, 1.08],
		[Vector3(11.6, 0.0, -9.8), 41.0, 1.14],
		[Vector3(11.6, 0.0, 9.6), 135.0, 1.02],
	]
	var pine_transforms: Array[Transform3D] = []
	for spec in pine_specs:
		pine_transforms.append(_xform(spec[0] as Vector3, float(spec[1]), float(spec[2])))
	_create_multimesh_batch("PineGroveBatch", MODEL_PINE_TREE, pine_transforms)

	# 4. Corner snow bushes tucked beside walls (never blocking exits)
	var bush_specs: Array = [
		[Vector3(-9.4, 0.0, -7.4), 18.0, 1.0],
		[Vector3(9.4, 0.0, -7.4), 140.0, 1.0],
		[Vector3(-9.4, 0.0, 7.6), 25.0, 1.0],
		[Vector3(9.4, 0.0, 7.6), 85.0, 1.0],
	]
	var bush_transforms: Array[Transform3D] = []
	for spec in bush_specs:
		bush_transforms.append(_xform(spec[0] as Vector3, float(spec[1]), float(spec[2])))
	_create_multimesh_batch("SnowBushBatch", MODEL_SNOW_BUSH, bush_transforms)

	# 5. Subtle corner snowbanks outside street sightlines
	var bank_specs: Array = [
		[Vector3(-11.8, 0.0, -6.8), 88.0, 0.85],
		[Vector3(-11.8, 0.0, 6.8), 95.0, 0.85],
	]
	var bank_transforms: Array[Transform3D] = []
	for spec in bank_specs:
		bank_transforms.append(_xform(spec[0] as Vector3, float(spec[1]), float(spec[2])))
	_create_multimesh_batch("SnowbankBatch", MODEL_SNOWBANK, bank_transforms)


func _xform(pos: Vector3, rot_y_deg: float, uniform_scale: float) -> Transform3D:
	var b := Basis(Vector3.UP, deg_to_rad(rot_y_deg)).scaled(Vector3.ONE * uniform_scale)
	return Transform3D(b, pos)


func _create_multimesh_batch(batch_name: String, glb_path: String, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	var mesh_node: MeshInstance3D = _find_first_mesh_instance(inst)
	if mesh_node == null or mesh_node.mesh == null:
		inst.free()
		return
	var mesh_res: Mesh = mesh_node.mesh
	var local_xform: Transform3D = _compute_relative_transform(inst, mesh_node)
	inst.free()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_res
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i] * local_xform)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = batch_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _find_first_mesh_instance(root: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			return cur as MeshInstance3D
		for child in cur.get_children():
			stack.append(child)
	return null


func _compute_relative_transform(root: Node, target: Node3D) -> Transform3D:
	var acc := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root:
		if cur is Node3D:
			acc = (cur as Node3D).transform * acc
		cur = cur.get_parent()
	return acc
