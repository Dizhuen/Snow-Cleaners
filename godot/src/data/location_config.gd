class_name LocationConfig
extends Resource
## Data-driven configuration for a Snow Cleaners location (Courtyard, Parking Lot, Square).

@export var location_id: StringName = &"courtyard"
@export var display_name: String = "Двор"
@export var grid_width: int = 40
@export var grid_height: int = 32
@export var crust_ratio: float = 0.22
@export var completion_multiplier: float = 1.25
@export var manhole_positions: PackedVector3Array = PackedVector3Array([Vector3(4.5, 0.0, -2.5)])
@export var manhole_melt_radius: float = 3.5
@export var spawn_position: Vector3 = Vector3(-5.5, 0.0, 4.5)
@export var trailer_spawn_position: Vector3 = Vector3(-3.0, 0.0, 4.5)
@export var spawn_clear_radius: float = 3.2
@export var max_helpers: int = 1
