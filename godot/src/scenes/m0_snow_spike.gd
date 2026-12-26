extends Node3D
## Performance Benchmark Scene: 160x128 deformable heightmap snow blanket + MultiMesh snow clumps + ObjectPool puffs.

@export var grid_width: int = 160
@export var grid_height: int = 128
@export var crust_ratio: float = 0.28
@export var auto_stress_sweep: bool = true
@export var snow_config: SnowConfig = preload("res://src/snow/snow_config.tres")

var grid_data: SnowGridData = null
var blanket_renderer: SnowBlanketRenderer = null
var clump_pool: SnowClumpPool = null
var particle_pool: SnowParticlePool = null

var _sweep_angle: float = 0.0
var _sweep_timer: float = 0.0


func _ready() -> void:
	_setup_lighting_and_camera()
	_setup_asphalt_floor()

	grid_data = SnowGridData.new()
	grid_data.setup(grid_width, grid_height, snow_config)
	grid_data.populate_test_field(crust_ratio)

	blanket_renderer = SnowBlanketRenderer.new()
	blanket_renderer.name = "SnowBlanketRenderer"
	add_child(blanket_renderer)
	blanket_renderer.build(grid_data)

	clump_pool = SnowClumpPool.new()
	clump_pool.name = "SnowClumpPool"
	add_child(clump_pool)

	particle_pool = SnowParticlePool.new()
	particle_pool.name = "SnowParticlePool"
	add_child(particle_pool)


func _physics_process(delta: float) -> void:
	if not auto_stress_sweep or grid_data == null or blanket_renderer == null:
		return

	_sweep_angle += delta * 1.4
	_sweep_timer += delta
	var sweep_pos := Vector3(
		cos(_sweep_angle) * 6.5,
		0.0,
		sin(_sweep_angle * 1.3) * 5.0
	)
	var is_shovel: bool = int(_sweep_timer * 2.0) % 2 == 0
	var res: Dictionary = grid_data.clear_radius(sweep_pos, 1.35, delta * 4.5, is_shovel)
	if int(res["crust_broken"]) > 0 or int(res["cells_cleared"]) > 0:
		particle_pool.spawn_burst(sweep_pos, int(res["crust_broken"]) > 0, 3)
		clump_pool.spawn_unload_clump(sweep_pos, sweep_pos + Vector3(0.0, 1.4, -1.2))

	blanket_renderer.sync_dirty()


func _setup_lighting_and_camera() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_AGX

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var cam := Camera3D.new()
	cam.name = "MainCamera"
	cam.fov = 28.0
	cam.position = Vector3(0.0, 20.0, 14.5)
	cam.rotation_degrees = Vector3(-54.0, 0.0, 0.0)
	cam.current = true
	add_child(cam)


func _setup_asphalt_floor() -> void:
	var floor_mesh := BoxMesh.new()
	var w: float = float(grid_width) * snow_config.cell_size + 4.0
	var d: float = float(grid_height) * snow_config.cell_size + 4.0
	floor_mesh.size = Vector3(w, 0.2, d)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.16, 0.18, 0.21, 1.0)
	floor_mat.roughness = 0.92

	var floor_node := MeshInstance3D.new()
	floor_node.name = "AsphaltFloor"
	floor_node.mesh = floor_mesh
	floor_node.material_override = floor_mat
	floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_node.position = Vector3(0.0, -0.1, 0.0)
	add_child(floor_node)
