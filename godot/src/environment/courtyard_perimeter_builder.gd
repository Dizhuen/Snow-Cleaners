class_name CourtyardPerimeterBuilder
extends Node3D
## Populates the outer winter courtyard diorama (stone walls, wooden fence, pine grove,
## snow bushes, and sculpted snowbanks) using batched MultiMeshInstance3D nodes with
## cast_shadow = OFF for minimal draw calls under GL Compatibility.

const MODEL_STONE_WALL: String = "res://assets/models/stone_wall_seg/stone_wall_seg.glb"
const MODEL_WOOD_FENCE: String = "res://assets/models/wooden_fence_seg/wooden_fence_seg.glb"
const MODEL_PINE_TREE: String = "res://assets/models/winter_pine_tree/winter_pine_tree.glb"
const MODEL_SNOW_BUSH: String = "res://assets/models/snow_bush/snow_bush.glb"
const MODEL_SNOWBANK: String = "res://assets/models/sculpted_snowbank/sculpted_snowbank.glb"


func _ready() -> void:
	_build_all_batches()


func _build_all_batches() -> void:
	# 1. Stone Wall perimeter (North flanks around cottage/porch, South low border around archway, East garden backing wall)
	var wall_transforms: Array[Transform3D] = []
	# North wall flanking the central/west cottage + porch backdrop (Z = -8.75)
	for x in [-10.0, -8.0, 8.8, 10.8, 12.6]:
		wall_transforms.append(_xform(Vector3(x, 0.0, -8.75), 0.0, 1.0))
	# South low stone border (Z = +8.55), leaving clean 3.8m gap at X in [-7.4, -3.6] for GardenArchway
	for x in [-9.6, -8.2, -2.5, -0.5, 1.5, 3.5, 5.5, 7.5, 9.5, 11.5]:
		wall_transforms.append(_xform(Vector3(x, 0.0, 8.55), 0.0, 1.0))
	# East garden nook backing wall (X = +13.15)
	for z in [-7.6, -5.6, -3.6, -1.6, 0.4, 2.4, 4.4, 6.4, 7.8]:
		wall_transforms.append(_xform(Vector3(13.15, 0.0, z), 90.0, 1.0))
	_create_multimesh_batch("StoneWallBatch", MODEL_STONE_WALL, wall_transforms)

	# 2. West Wooden Fence perimeter (X = -10.65)
	var fence_transforms: Array[Transform3D] = []
	for z in [-7.6, -5.6, -3.6, -1.6, 0.4, 2.4, 4.4, 6.4, 7.8]:
		fence_transforms.append(_xform(Vector3(-10.65, 0.0, z), 90.0, 1.0))
	_create_multimesh_batch("WoodenFenceBatch", MODEL_WOOD_FENCE, fence_transforms)

	# 3. Winter Pine Grove framing North, East, West & far corners (South kept open for camera!)
	var pine_specs: Array = [
		[Vector3(-13.4, 0.0, -10.2), 22.0, 1.18],
		[Vector3(-9.8, 0.0, -11.4), 145.0, 1.02],
		[Vector3(-15.2, 0.0, -6.4), 78.0, 1.24],
		[Vector3(-13.2, 0.0, -1.8), 280.0, 1.06],
		[Vector3(-13.8, 0.0, 3.4), 54.0, 1.16],
		[Vector3(-13.2, 0.0, 8.8), 198.0, 1.05],
		[Vector3(-16.5, 0.0, 0.8), 115.0, 1.30],
		[Vector3(-6.4, 0.0, -13.6), 310.0, 1.12],
		[Vector3(2.0, 0.0, -14.2), 64.0, 1.22],
		[Vector3(8.6, 0.0, -11.4), 192.0, 1.08],
		[Vector3(12.2, 0.0, -11.6), 41.0, 1.18],
		[Vector3(15.6, 0.0, -8.8), 168.0, 1.28],
		[Vector3(15.8, 0.0, -3.6), 95.0, 1.10],
		[Vector3(16.2, 0.0, 1.8), 224.0, 1.22],
		[Vector3(15.4, 0.0, 7.2), 12.0, 1.14],
		[Vector3(13.4, 0.0, 11.2), 135.0, 0.96],
		[Vector3(17.8, 0.0, -0.8), 260.0, 1.32],
		[Vector3(-16.2, 0.0, 6.4), 35.0, 1.18],
	]
	var pine_transforms: Array[Transform3D] = []
	for spec in pine_specs:
		pine_transforms.append(_xform(spec[0] as Vector3, float(spec[1]), float(spec[2])))
	_create_multimesh_batch("PineGroveBatch", MODEL_PINE_TREE, pine_transforms)

	# 4. Cozy Snow Bushes tucked along walls, garden nook, and porch flanks
	var bush_specs: Array = [
		[Vector3(-9.2, 0.0, -9.4), 18.0, 1.05],
		[Vector3(8.2, 0.0, -9.4), 140.0, 1.00],
		[Vector3(11.9, 0.0, -6.6), 65.0, 0.95],
		[Vector3(12.1, 0.0, -4.8), 18.0, 1.08],
		[Vector3(12.2, 0.0, 1.4), 110.0, 0.95],
		[Vector3(12.0, 0.0, 4.9), 215.0, 1.10],
		[Vector3(-9.4, 0.0, 9.4), 25.0, 1.00],
		[Vector3(-1.4, 0.0, 9.3), 160.0, 0.92],
		[Vector3(6.6, 0.0, 9.3), 85.0, 1.02],
		[Vector3(-11.5, 0.0, -4.4), 205.0, 1.05],
		[Vector3(-11.4, 0.0, 1.8), 42.0, 0.98],
		[Vector3(-11.5, 0.0, 6.8), 130.0, 1.04],
	]
	var bush_transforms: Array[Transform3D] = []
	for spec in bush_specs:
		bush_transforms.append(_xform(spec[0] as Vector3, float(spec[1]), float(spec[2])))
	_create_multimesh_batch("SnowBushBatch", MODEL_SNOW_BUSH, bush_transforms)

	# 5. Sculpted Organic Snowbanks replacing crude SphereMesh drifts
	var bank_specs: Array = [
		[Vector3(-11.2, 0.0, -10.8), 12.0, 1.05],
		[Vector3(10.8, 0.0, -10.6), -14.0, 1.10],
		[Vector3(14.8, 0.0, -5.2), -86.0, 1.00],
		[Vector3(14.9, 0.0, 3.8), -94.0, 1.08],
		[Vector3(-12.6, 0.0, -4.6), 88.0, 0.96],
		[Vector3(-12.5, 0.0, 3.6), 95.0, 1.02],
		[Vector3(8.8, 0.0, 10.6), 174.0, 0.95],
		[Vector3(-10.8, 0.0, 10.6), -168.0, 0.90],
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
