extends Node
## Global typed EventBus for decoupled communication across scenes and systems.

signal game_paused(is_paused: bool)
signal scene_change_requested(scene_path: String, transition_duration: float)
signal scene_changed(scene_path: String)
signal audio_sfx_requested(stream: AudioStream, bus: StringName, volume_db: float, pitch_scale: float)
signal audio_music_requested(stream: AudioStream, fade_duration: float)
signal audio_ambient_requested(stream: AudioStream, channel: int, fade_duration: float)
signal save_requested(slot: String)
signal save_completed(slot: String, success: bool)
signal settings_changed(section: String, key: String, value: Variant)
signal toast_requested(message: String, duration: float)

# Snow Cleaners gameplay signals
signal snow_collected(amount: float)
signal backpack_changed(current: float, max_cap: float)
signal active_tool_changed(tool_id: int)
signal snow_unloaded(amount: float, coins_earned: int, was_full_bonus: bool)
signal station_unlocked(station_id: StringName, cost: int)
signal coins_changed(total_coins: int)
signal clear_ratio_changed(ratio: float, remaining_cells: int)
signal upgrade_purchased(branch_id: StringName, new_level: int)
signal location_completed(location_id: StringName, bonus_mult: float)

# Open-world expansion signals (M1+)
signal district_unlocked(district_id: StringName, cost: int)
signal district_changed(district_id: StringName)
signal district_completed(district_id: StringName, bonus_mult: float)
signal buried_object_revealed(object_id: StringName, world_pos: Vector3)
signal weather_changed(weather_id: StringName, intensity: float)
signal vehicle_mounted(vehicle_id: StringName)
signal vehicle_dismounted(vehicle_id: StringName)
