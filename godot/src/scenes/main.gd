extends Node3D
## Main 3D open-world gameplay entry scene for Snow Cleaners (Godot 4.8 Mobile).
## Hosts the 224x224 m WinterWorld (.glb), Day/Dusk Lookdev controller (F5 toggle),
## Player, UnloadStation, and GameHUD.

@onready var lookdev: WinterLookdev = $WinterLookdev


func set_lighting_preset(preset: WinterLookdev.LightingPreset) -> void:
	if lookdev != null:
		lookdev.apply_preset(preset)


func toggle_day_dusk() -> void:
	if lookdev != null:
		lookdev.toggle_day_dusk()
