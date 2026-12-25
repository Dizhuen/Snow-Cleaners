class_name SnowConfig
extends Resource
## Configuration resource for Snow Cleaners grid and MultiMesh chunk rendering.

@export var cell_size: float = 0.5
@export var chunk_size: int = 16
@export var max_height: float = 0.5
@export var crust_to_loose_ratio: float = 1.5
@export var auto_finish_threshold: float = 0.15
@export var last_five_threshold: float = 0.95
@export var loose_color: Color = Color(0.95, 0.97, 1.0, 1.0)
@export var crust_color: Color = Color(0.62, 0.80, 0.96, 1.0)
@export var highlight_color: Color = Color(1.0, 0.82, 0.25, 1.0)
