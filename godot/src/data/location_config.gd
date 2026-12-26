class_name LocationConfig
extends Resource
## Data-driven configuration for a Snow Cleaners location (Courtyard, Parking Lot, Square).

@export var location_id: StringName = &"courtyard"
@export var display_name: String = "Двор"
@export var grid_width: int = 160
@export var grid_height: int = 128
@export var crust_ratio: float = 0.22
@export var completion_multiplier: float = 1.25
@export var spawn_position: Vector3 = Vector3(-5.5, 0.0, 4.8)
@export var spawn_clear_radius: float = 3.2
@export var station_positions: PackedVector3Array = PackedVector3Array([
	Vector3(-7.4, 0.0, 5.2),
	Vector3(-1.2, 0.0, -0.5),
	Vector3(6.8, 0.0, 4.6),
	Vector3(6.8, 0.0, -5.0),
])
@export var station_costs: PackedInt32Array = PackedInt32Array([0, 65, 160, 320])
@export var mound_positions: PackedVector3Array = PackedVector3Array([
	Vector3(-6.2, 0.0, -4.6),
	Vector3(1.8, 0.0, 4.4),
	Vector3(3.2, 0.0, -4.8),
])
@export var max_helpers: int = 1
