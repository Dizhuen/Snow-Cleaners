class_name SnowConfig
extends Resource
## Configuration resource for Snow Cleaners deformable heightmap blanket, berms, and visual palette.

@export var cell_size: float = 0.125
@export var max_height: float = 0.50
@export var berm_max_height: float = 0.32
@export var berm_push_ratio: float = 0.30
@export var crust_to_loose_ratio: float = 1.5
@export var auto_finish_threshold: float = 0.14
@export var last_five_threshold: float = 0.95
@export var loose_color: Color = Color(0.87, 0.91, 0.96, 1.0)
@export var shadow_color: Color = Color(0.60, 0.73, 0.88, 1.0)
@export var crust_color: Color = Color(0.48, 0.73, 0.92, 1.0)
@export var highlight_color: Color = Color(1.0, 0.84, 0.28, 1.0)
