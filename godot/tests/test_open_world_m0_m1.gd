class_name TestOpenWorldM0M1
extends RefCounted
## Unit tests for Open-World Milestone M0 & M1 foundation:
## - M0: UpgradePanel helper upgrade branch, AudioManager 12-channel pool + Ambient bus + Limiter, SettingsManager haptics
## - M1: WorldDistricts 192x192m partition integrity (0 overlaps, 0 gaps), WorldStreamer hysteresis, SaveManager v2 ZSTD binary chunks


static func run_all(t: TestFramework, _root: Node) -> void:
	_test_m0_upgrade_panel_helper_branch(t)
	_test_m0_audio_and_settings(t)
	_test_m1_world_districts_partition(t)
	_test_m1_world_streamer_hysteresis(t)
	_test_m1_save_manager_v2_binary_zstd(t)


static func _test_m0_upgrade_panel_helper_branch(t: TestFramework) -> void:
	t.assert_true(
		UpgradePanel.BRANCH_ORDER.has(UpgradeConfig.BRANCH_HELPER_UPGRADE),
		"M0: UpgradePanel.BRANCH_ORDER exposes BRANCH_HELPER_UPGRADE"
	)
	t.assert_eq(UpgradePanel.BRANCH_ORDER.size(), 6, "M0: UpgradePanel exposes all 6 upgrade branches")


static func _test_m0_audio_and_settings(t: TestFramework) -> void:
	t.assert_eq(AudioManager.SFX_POOL_SIZE, 12, "M0: AudioManager expanded to 12 SFX channels")
	t.assert_eq(AudioManager.PRIORITY_SFX_SLOTS, 4, "M0: AudioManager reserves 4 priority UI slots")
	t.assert_eq(AudioManager.AMBIENT_CHANNELS, 2, "M0: AudioManager provides 2 ambient channels")

	var ambient_idx: int = AudioServer.get_bus_index(&"Ambient")
	t.assert_true(ambient_idx != -1, "M0: default_bus_layout.tres defines Ambient bus")
	if ambient_idx != -1:
		t.assert_true(AudioServer.get_bus_effect_count(ambient_idx) >= 1, "M0: Ambient bus has LowPassFilter")
		AudioManager.set_ambient_lowpass_cutoff(1800.0)
		var fx: AudioEffect = AudioServer.get_bus_effect(ambient_idx, 0)
		t.assert_true(fx is AudioEffectLowPassFilter, "M0: Ambient bus fx[0] is AudioEffectLowPassFilter")
		if fx is AudioEffectLowPassFilter:
			t.assert_true(absf((fx as AudioEffectLowPassFilter).cutoff_hz - 1800.0) < 1.0, "M0: set_ambient_lowpass_cutoff updates cutoff_hz")
		AudioManager.set_ambient_lowpass_cutoff(4500.0)

	var master_idx: int = AudioServer.get_bus_index(&"Master")
	t.assert_true(AudioServer.get_bus_effect_count(master_idx) >= 1, "M0: Master bus has AudioEffectLimiter")

	var cfg_path: String = "user://test_m0_settings_%d.cfg" % Time.get_ticks_usec()
	SettingsManager.set_settings_path(cfg_path)
	SettingsManager.load_settings()
	t.assert_true(SettingsManager.is_haptics_enabled(), "M0: SettingsManager enables haptics by default")
	SettingsManager.set_value("gameplay", "haptics_enabled", false, false)
	t.assert_true(not SettingsManager.is_haptics_enabled(), "M0: SettingsManager toggles haptics_enabled")
	SettingsManager.trigger_haptic(18, 0.35) # Must be safe in headless mode
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)


static func _test_m1_world_districts_partition(t: TestFramework) -> void:
	var districts: Array[Dictionary] = WorldDistricts.get_all_districts()
	t.assert_eq(districts.size(), 10, "M1: WorldDistricts defines all 10 districts (D0, D0b, D1..D8)")
	t.assert_true(
		absf(WorldDistricts.get_total_world_area() - WorldDistricts.WORLD_AREA_M2) < 0.01,
		"M1: Total district area equals exact 192x192m (36,864 m^2)"
	)

	# Verify zero overlaps between any pair of districts
	var overlap_found: bool = false
	for i in range(districts.size()):
		var ra: Rect2 = districts[i]["bounds"] as Rect2
		for j in range(i + 1, districts.size()):
			var rb: Rect2 = districts[j]["bounds"] as Rect2
			var inter: Rect2 = ra.intersection(rb)
			if inter.size.x > 0.001 and inter.size.y > 0.001:
				overlap_found = true
	t.assert_true(not overlap_found, "M1: Zero pairwise overlap among all 10 districts")

	# Verify Courtyard Hub D0 matches existing 20x16m arena
	var d0: Dictionary = WorldDistricts.get_district_at(Vector3(0.0, 0.0, 0.0))
	t.assert_eq(d0.get("id", &""), &"D0", "M1: Origin (0,0,0) resolves to D0 Cozy Courtyard Hub")
	var d7: Dictionary = WorldDistricts.get_district_at(Vector3(-44.0, 0.0, -92.0))
	t.assert_eq(d7.get("id", &""), &"D7", "M1: Summit Lighthouse (-44,-92) resolves to D7")


static func _test_m1_world_streamer_hysteresis(t: TestFramework) -> void:
	var streamer := WorldStreamer.new()
	t.assert_eq(WorldStreamer.snow_chunk_to_prop_sector(Vector2i(0, 0)), Vector2i(0, 0), "M1: Chunk (0,0) maps to sector (0,0)")
	t.assert_eq(WorldStreamer.snow_chunk_to_prop_sector(Vector2i(-1, -1)), Vector2i(-1, -1), "M1: Negative chunk (-1,-1) floor-maps to sector (-1,-1)")

	var diff1: Dictionary = streamer.update_focus(Vector3.ZERO, Vector3.ZERO)
	t.assert_true((diff1["snow_load"] as Array).size() > 20, "M1: WorldStreamer loads initial snow chunk ring around origin")
	t.assert_true(streamer.active_snow_chunks.size() <= WorldStreamer.SNOW_POOL_CAPACITY, "M1: Active snow chunks respect 64-slot pool cap")
	t.assert_true((diff1["sector_activate"] as Array).size() >= 4, "M1: WorldStreamer activates nearby 32x32m prop sectors")

	# Small movement inside hysteresis band should not thrash/unload chunks
	var diff_small: Dictionary = streamer.update_focus(Vector3(2.0, 0.0, 0.0), Vector3.ZERO)
	t.assert_eq((diff_small["snow_unload"] as Array).size(), 0, "M1: Small 2m move triggers 0 snow unloads (hysteresis)")

	# Far jump should cleanly unload old chunks and load new ring
	var diff_far: Dictionary = streamer.update_focus(Vector3(80.0, 0.0, -80.0), Vector3.ZERO)
	t.assert_true((diff_far["snow_unload"] as Array).size() > 20, "M1: Far jump unloads distant snow chunks")
	t.assert_true((diff_far["sector_unload"] as Array).size() > 0, "M1: Far jump unloads distant prop sectors")


static func _test_m1_save_manager_v2_binary_zstd(t: TestFramework) -> void:
	var tmp_dir: String = "user://test_saves_v2_%d" % Time.get_ticks_usec()
	SaveManager.set_base_dir(tmp_dir)

	var manifest: Dictionary = {
		"world_seed": 20261226,
		"coins": 14500,
		"warmth_stars": 6,
		"frost_crystals": 3,
		"unlocked_districts": ["D0", "D0b", "D1", "D2"],
	}
	# Build 20 modified chunks (16 KB each) + 50 cleared chunks
	var chunks: Dictionary = {}
	var sample_chunk := PackedByteArray()
	sample_chunk.resize(64 * 64 * 4)
	for i in range(sample_chunk.size()):
		sample_chunk[i] = (i % 7) * 32
	for cx in range(20):
		chunks[Vector2i(cx, -2)] = {
			"state": SaveManager.CHUNK_FLAG_MODIFIED,
			"data": sample_chunk,
		}
	for cx in range(50):
		chunks[Vector2i(cx, 5)] = {"state": SaveManager.CHUNK_FLAG_CLEARED}

	var t0: int = Time.get_ticks_usec()
	var err: Error = SaveManager.save_world_v2("ow_slot", manifest, chunks)
	var save_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	t.assert_eq(err, OK, "M1: SaveManager.save_world_v2 succeeds")
	t.assert_true(SaveManager.has_world_save_v2("ow_slot"), "M1: SaveManager.has_world_save_v2 returns true")
	t.assert_true(save_ms < 250.0, "M1: SaveManager v2 save latency well within budget (%.2f ms)" % save_ms)

	var bin_path: String = "%s/snow_chunks.bin" % SaveManager.get_world_slot_dir("ow_slot")
	var bin_size: int = FileAccess.get_file_as_bytes(bin_path).size()
	t.assert_true(bin_size > 0 and bin_size < 500000, "M1: ZSTD snow_chunks.bin stays under 500 KB (%d B)" % bin_size)

	var loaded: Dictionary = SaveManager.load_world_v2("ow_slot")
	t.assert_eq(int(loaded.get("schema_version", 0)), SaveManager.SCHEMA_VERSION_V2, "M1: Loaded schema_version is 2")
	var loaded_manifest: Dictionary = loaded.get("manifest", {}) as Dictionary
	t.assert_eq(int(loaded_manifest.get("coins", 0)), 14500, "M1: Manifest coins preserved")
	t.assert_eq(int(loaded_manifest.get("warmth_stars", 0)), 6, "M1: Manifest warmth_stars preserved")

	var loaded_chunks: Dictionary = loaded.get("chunks", {}) as Dictionary
	t.assert_eq(loaded_chunks.size(), 70, "M1: All 70 chunk records (20 modified + 50 cleared) roundtrip cleanly")
	var rec_mod: Dictionary = loaded_chunks.get(Vector2i(0, -2), {}) as Dictionary
	t.assert_eq(int(rec_mod.get("state", 0)), SaveManager.CHUNK_FLAG_MODIFIED, "M1: Modified chunk flag preserved")
	t.assert_eq((rec_mod.get("data", PackedByteArray()) as PackedByteArray), sample_chunk, "M1: Modified chunk ZSTD bytes match 100%")
	var rec_clr: Dictionary = loaded_chunks.get(Vector2i(10, 5), {}) as Dictionary
	t.assert_eq(int(rec_clr.get("state", 0)), SaveManager.CHUNK_FLAG_CLEARED, "M1: Cleared chunk flag preserved")

	SaveManager.delete_world_save_v2("ow_slot")
	t.assert_true(not SaveManager.has_world_save_v2("ow_slot"), "M1: delete_world_save_v2 cleans up slot")
