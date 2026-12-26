extends Node
## Global typed EventBus for decoupled communication across scenes and systems.

signal game_paused(is_paused: bool)
signal scene_change_requested(scene_path: String, transition_duration: float)
signal scene_changed(scene_path: String)
signal audio_sfx_requested(stream: AudioStream, bus: StringName, volume_db: float, pitch_scale: float)
signal audio_music_requested(stream: AudioStream, fade_duration: float)
signal save_requested(slot: String)
signal save_completed(slot: String, success: bool)
signal settings_changed(section: String, key: String, value: Variant)
signal toast_requested(message: String, duration: float)

# Snow Cleaners gameplay signals
signal snow_collected(amount: float)
signal backpack_changed(current: float, max_cap: float)
signal active_tool_changed(tool_id: int)
signal trailer_changed(current: float, max_cap: float)
signal trailer_unloaded(coins_earned: int, was_full: bool)
signal coins_changed(total_coins: int)
signal clear_ratio_changed(ratio: float, remaining_cells: int)
signal upgrade_purchased(branch_id: StringName, new_level: int)
signal manhole_triggered(world_pos: Vector3, melted_cells: int, coins: int)
signal location_completed(location_id: StringName, bonus_mult: float)
