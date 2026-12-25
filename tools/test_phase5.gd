extends SceneTree
## Phase 5 gate test: run drops (gold / material shards / heal motes + drop tables),
## persistent JSON profile, permanent currencies & meta upgrades, permanent bonuses in
## PlayerStats, formal settlement, Workshop overlay input and F1-F5 debug actions.
## Launched via --script, so CombatScene uses the in-memory profile (the player's real
## user://abyss_profile.json is never read or written); file I/O is exercised against
## an isolated temp path that is deleted at the end.

const Data = preload("res://scripts/combat/combat_data.gd")
const ProfileScript = preload("res://scripts/combat/profile_manager.gd")
const StatsScript = preload("res://scripts/combat/player_stats.gd")
const TEST_PATH := "user://abyss_profile_test_p5.json"

var _scene
var _combat
var _player
var _pool
var _um
var _fm
var _dm
var _pm
var _events: Array = []
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _near(a: float, b: float, eps: float = 0.004) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _send_key(keycode: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _tap_key(keycode: int) -> void:
	_send_key(keycode, true)
	await _frames(4)
	_send_key(keycode, false)
	await _frames(2)


func _named(id: String, extra_filter: Dictionary = {}) -> Array:
	var out: Array = []
	for e in _events:
		if str(e.id) != id:
			continue
		var ok: bool = true
		for k in extra_filter.keys():
			if e.payload.get(k, null) != extra_filter[k]:
				ok = false
				break
		if ok:
			out.append(e)
	return out


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null


func _silence_director() -> void:
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_clear_enemies()


func _fresh(character_id: String = "wanderer") -> void:
	_combat.start_run(character_id)
	_combat.events.allow_random_crits = false
	_silence_director()
	if _combat.projectiles != null:
		_combat.projectiles.clear()
	_events.clear()
	_pool.enabled = false
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.0)
	_dm.clear()


func _spawn_high(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp
	return e


func _kill_enemy(e, dmg: float = 5000.0) -> void:
	if e == null or not is_instance_valid(e):
		return
	_combat.effect_damage(e, _combat.events.make_damage({"source": "p5_test", "base_damage": dmg, "is_critical": false}))
	_combat._prune_enemies()


func _tick_dm(rounds: int = 80, step: float = 0.05) -> void:
	for i in rounds:
		_dm.update(step)


func _mouse_click(pos: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	return ev


func _key_event(keycode: int, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	return ev


func _remove_file(path: String) -> void:
	for p in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _run() -> void:
	Engine.time_scale = 2.0
	_remove_file(TEST_PATH)
	var real_profile := ProjectSettings.globalize_path(Data.PROFILE_PATH)
	var real_existed_before: bool = FileAccess.file_exists(Data.PROFILE_PATH)
	var real_mtime_before: int = FileAccess.get_modified_time(real_profile) if real_existed_before else 0
	var real_text_before: String = FileAccess.get_file_as_string(Data.PROFILE_PATH) if real_existed_before else ""

	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_player = _combat.player
	_pool = _combat.ball_pool
	_um = _combat.upgrade_manager
	_fm = _combat.fusion_manager
	_dm = _combat.drop_manager
	_pm = _combat.profile_manager
	_combat.events.triggered.connect(func(id, payload): _events.append({"id": id, "payload": payload}))
	_combat.events.allow_random_crits = false

	_test_launch_profile_defaults_and_data()
	_test_meta_catalog_and_profile_logic()
	_test_stats_permanent_bonuses()
	_test_profile_file_io()
	_test_drop_tables_and_rolls()
	await _test_drop_spawn_and_collect()
	await _test_enemy_drops_in_scene()
	await _test_meta_in_live_run()
	await _test_settlement()
	await _test_workshop_and_select_input()
	await _test_debug_actions()
	await _test_restart_from_settlement_and_isolation(real_existed_before, real_mtime_before, real_text_before)

	# The scene may have been reloaded by the [R] checks above: clean up whatever is current.
	paused = false
	var live_scene = current_scene if current_scene != null and is_instance_valid(current_scene) else (_combat if is_instance_valid(_combat) else null)
	if live_scene != null:
		if live_scene.get("projectiles") != null:
			live_scene.projectiles.clear()
		if live_scene.get("ball_pool") != null:
			live_scene.ball_pool.clear_active()
		if live_scene.get("drop_manager") != null:
			live_scene.drop_manager.clear()
		live_scene.queue_free()
	await _frames(2)
	_remove_file(TEST_PATH)
	print("PHASE5_RESULT pass=%d fail=%d" % [_pass, _fail])
	Engine.time_scale = 1.0
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. Launch configuration + static Phase 5 data defaults
# ===========================================================================
func _test_launch_profile_defaults_and_data() -> void:
	_check(Data.PROFILE_PATH == "user://abyss_profile.json" and ProfileScript.default_path() == Data.PROFILE_PATH, "profile_default_path_is_user_json")
	_check(_pm.disk_enabled == false and _pm.storage_path == Data.PROFILE_PATH, "script_launch_uses_in_memory_profile", "disk=%s path=%s" % [str(_pm.disk_enabled), str(_pm.storage_path)])
	var launcher = ProfileScript.new()
	launcher.configure_for_launch(PackedStringArray(), false)
	_check(launcher.disk_enabled and launcher.storage_path == Data.PROFILE_PATH, "normal_launch_uses_disk_default_path")
	launcher.configure_for_launch(PackedStringArray(["--script"]), true)
	_check(not launcher.disk_enabled and launcher.storage_path == Data.PROFILE_PATH, "script_launch_without_override_is_memory_only")
	launcher.configure_for_launch(PackedStringArray(["--profile=user://custom_profile.json"]), true)
	_check(launcher.disk_enabled and launcher.storage_path == "user://custom_profile.json", "profile_arg_overrides_even_in_script_mode")
	launcher.configure_for_launch(PackedStringArray(["--profile=user://custom2.json"]), false)
	_check(launcher.disk_enabled and launcher.storage_path == "user://custom2.json", "profile_arg_overrides_normal_launch")

	_check(Data.CURRENCY_IDS.size() == 4 and Data.CURRENCY_IDS.has("aether") and Data.MATERIAL_IDS.all(func(m): return Data.CURRENCY_IDS.has(m)), "four_permanent_currencies_with_aether")
	var cur: Dictionary = Data.empty_currencies()
	_check(cur.size() == 4 and int(cur.ember_shard) == 0 and int(cur.frost_shard) == 0 and int(cur.void_ash) == 0 and int(cur.aether) == 0, "empty_currencies_zeroed")
	_check(int(Data.AETHER_GOLD_COST) == 5 and _near(float(Data.MATERIAL_WEIGHTS.ember_shard) + float(Data.MATERIAL_WEIGHTS.frost_shard) + float(Data.MATERIAL_WEIGHTS.void_ash), 1.0), "aether_rate_and_material_weights")
	_check(Data.material_color("ember_shard") != Data.material_color("frost_shard") and Data.material_color("frost_shard") != Data.material_color("void_ash"), "material_colors_distinct")
	_check(str(Data.currency_name("aether")) == "乙太" and str(Data.currency_name("void_ash")) == "虛空", "currency_display_names")

	# defaults / fresh in-memory profile
	_pm.reset_to_defaults()
	_check(_pm.best_score() == 0 and _pm.best_wave() == 0 and _pm.last_character() == "" and _pm.history().is_empty() and _pm.total_meta_levels() == 0, "fresh_profile_defaults_zeroed")
	_check(_pm.currencies() == Data.empty_currencies() and _pm.permanent_bonuses().is_empty(), "fresh_profile_no_currency_no_bonuses")
	var lt: Dictionary = _pm.lifetime()
	_check(int(lt.runs) == 0 and int(lt.victories) == 0 and int(lt.kills) == 0 and int(lt.fusions) == 0 and int(lt.evolutions) == 0, "fresh_profile_lifetime_zeroed")
	_check(_pm.load_profile() == false and _pm.disk_enabled == false, "in_memory_load_does_not_touch_disk")
	_check(int(_pm.meta_level("warded_soul")) == 0 and int(_pm.meta_level("fortune_charm")) == 0, "meta_levels_initialised_for_all_ids")


# ===========================================================================
# 2. Meta catalog + in-memory purchase logic
# ===========================================================================
func _test_meta_catalog_and_profile_logic() -> void:
	_check(Data.meta_count() == 6 and Data.meta_upgrade_ids().size() == 6, "six_meta_upgrades")
	var valid: bool = true
	var detail: String = ""
	for id in Data.meta_upgrade_ids():
		var sid: String = str(id)
		var d: Dictionary = Data.meta_upgrade(sid)
		var n: int = int(d.get("values", []).size())
		if d.is_empty() or n < 2 or n > 5 or d.get("costs", []).size() != n or d.get("level_texts", []).size() != n or str(d.get("bonus_key", "")) == "":
			valid = false
			detail = sid
		if d.has("color") and not (d.color is Color):
			valid = false
			detail = sid + "_color"
		for ci in int(d.get("costs", []).size()):
			var cost: Dictionary = d.costs[ci]
			if cost.is_empty():
				valid = false
				detail = sid + "_empty_cost"
			for ck in cost.keys():
				if not Data.CURRENCY_IDS.has(str(ck)) or int(cost[ck]) <= 0:
					valid = false
					detail = sid + "_bad_currency_" + str(ck)
	_check(valid, "meta_catalog_costs_values_texts_consistent", detail)
	_check(Data.meta_max_level("warded_soul") == 5 and Data.meta_max_level("ember_edge") == 5 and Data.meta_max_level("magnet_sigil") == 4 and Data.meta_max_level("gilded_pact") == 4 and Data.meta_max_level("scholar_lamp") == 4 and Data.meta_max_level("fortune_charm") == 2, "meta_max_levels")
	_check(Data.meta_upgrade("nope").is_empty() and Data.meta_max_level("nope") == 0 and Data.meta_cost("nope", 1).is_empty(), "meta_unknown_id_safe")
	_check(Data.meta_cost("fortune_charm", 3).is_empty() and not Data.meta_cost("fortune_charm", 1).is_empty(), "meta_cost_out_of_range_empty")

	var pm = ProfileScript.new()
	pm.configure_storage(Data.PROFILE_PATH, false)
	_check(not pm.can_buy_meta("warded_soul") and not pm.buy_meta("warded_soul"), "cannot_buy_without_shards")
	pm.add_currency("ember_shard", 2)
	_check(pm.currency("ember_shard") == 2 and pm.can_buy_meta("warded_soul"), "can_buy_after_banking_shards")
	var saves_before: int = pm.save_count
	_check(pm.buy_meta("warded_soul") and pm.meta_level("warded_soul") == 1 and pm.currency("ember_shard") == 0, "buy_deducts_cost_and_raises_level", "ember=%d" % pm.currency("ember_shard"))
	_check(pm.save_count == saves_before + 1 and pm.permanent_bonuses().get("max_hp_add", 0.0) == 10.0, "buy_saves_immediately_and_updates_bonuses")
	_check(not pm.buy_meta("warded_soul") and pm.meta_level("warded_soul") == 1, "cannot_buy_again_without_shards")
	pm.add_currency("bogus_currency", 99)
	_check(pm.currency("bogus_currency") == 0 and not pm.currencies().has("bogus_currency"), "unknown_currency_ignored")
	# Drive warded_soul to max and confirm nothing beyond it can be bought.
	for cid in Data.CURRENCY_IDS:
		pm.add_currency(str(cid), 500)
	for i in 10:
		pm.buy_meta("warded_soul")
	var ember_at_max: int = pm.currency("ember_shard")
	_check(pm.meta_level("warded_soul") == 5 and pm.permanent_bonuses().get("max_hp_add", 0.0) == 50.0, "warded_soul_max_level_5_bonus_50", "lv=%d" % pm.meta_level("warded_soul"))
	_check(not pm.can_buy_meta("warded_soul") and not pm.buy_meta("warded_soul") and pm.currency("ember_shard") == ember_at_max, "maxed_upgrade_cannot_be_bought_or_charged")
	_check(pm.next_meta_cost("warded_soul").is_empty(), "maxed_upgrade_next_cost_empty")

	# Build a mixed meta profile: warded 3, ember_edge 2, magnet 2, gilded 2, scholar 1, fortune 2
	var pm2 = ProfileScript.new()
	pm2.configure_storage(Data.PROFILE_PATH, false)
	for cid in Data.CURRENCY_IDS:
		pm2.add_currency(str(cid), 999)
	var plan := {"warded_soul": 3, "ember_edge": 2, "magnet_sigil": 2, "gilded_pact": 2, "scholar_lamp": 1, "fortune_charm": 2}
	for id in plan.keys():
		for i in int(plan[id]):
			_check_quiet(pm2.buy_meta(str(id)), "buy_plan_" + str(id))
	var bonus: Dictionary = pm2.permanent_bonuses()
	_check(_near(float(bonus.get("max_hp_add", 0.0)), 30.0) and _near(float(bonus.get("damage_mult", 0.0)), 1.08), "permanent_bonuses_hp_and_damage", str(bonus))
	_check(_near(float(bonus.get("pickup_radius_add", 0.0)), 0.50) and _near(float(bonus.get("gold_find_mult", 0.0)), 1.20), "permanent_bonuses_pickup_and_gold")
	_check(_near(float(bonus.get("xp_gain_mult", 0.0)), 1.08) and int(bonus.get("reroll_free_add", 0)) == 2, "permanent_bonuses_xp_and_reroll")
	_check(bonus.size() == 6 and pm2.total_meta_levels() == 12, "permanent_bonus_keys_and_total_levels", "k=%d total=%d" % [bonus.size(), pm2.total_meta_levels()])
	# Aether-only upgrade path + insufficient mixed cost
	var pm3 = ProfileScript.new()
	pm3.configure_storage(Data.PROFILE_PATH, false)
	pm3.add_currency("ember_shard", 2)
	pm3.add_currency("frost_shard", 2)
	_check(pm3.buy_meta("gilded_pact") and pm3.currency("ember_shard") == 0 and pm3.currency("frost_shard") == 0, "gilded_pact_level1_mixed_cost")
	pm3.add_currency("frost_shard", 4)
	_check(not pm3.can_buy_meta("gilded_pact"), "mixed_cost_requires_every_currency")
	pm3.add_currency("ember_shard", 4)
	_check(pm3.buy_meta("gilded_pact") and pm3.meta_level("gilded_pact") == 2 and _near(float(pm3.permanent_bonuses().gold_find_mult), 1.20), "gilded_pact_level2_x1_20")


func _check_quiet(cond: bool, label: String) -> void:
	if not cond:
		_check(false, label)


# ===========================================================================
# 3. PlayerStats permanent bonuses
# ===========================================================================
func _test_stats_permanent_bonuses() -> void:
	var st = StatsScript.new()
	st.recalculate(Data.character("wanderer"), [])
	_check(_near(st.max_hp, 100.0) and _near(st.base_damage, 18.0) and _near(st.pickup_radius, 1.5) and _near(st.gold_find_mult, 1.0) and _near(st.xp_gain_mult, 1.0) and st.reroll_free_add == 0, "stats_neutral_without_permanent_bonuses")
	var bonus := {"max_hp_add": 30.0, "damage_mult": 1.08, "pickup_radius_add": 0.5, "gold_find_mult": 1.2, "xp_gain_mult": 1.08, "reroll_free_add": 2}
	st.recalculate(Data.character("wanderer"), [], bonus)
	_check(_near(st.max_hp, 130.0), "stats_permanent_max_hp", "%.1f" % st.max_hp)
	_check(_near(st.base_damage, 19.44), "stats_permanent_damage_mult", "%.3f" % st.base_damage)
	_check(_near(st.pickup_radius, 2.0) and _near(st.catch_radius, 1.32), "stats_permanent_pickup_radius_only", "pickup=%.2f" % st.pickup_radius)
	_check(_near(st.gold_find_mult, 1.2) and _near(st.xp_gain_mult, 1.08) and st.reroll_free_add == 2, "stats_permanent_find_and_reroll_fields")
	_check(_near(st.fire_interval, 0.58) and _near(st.move_speed, 7.2) and _near(st.crit_chance, 0.05), "stats_permanent_leaves_other_formulas_intact")
	# Character trait still multiplies on top: Rapidist (Str 4 -> 16 base, x0.75 trait, x1.08 meta)
	st.recalculate(Data.character("rapidist"), [], {"damage_mult": 1.08, "max_hp_add": 10.0})
	_check(_near(st.base_damage, 12.96) and _near(st.max_hp, 102.0), "stats_meta_stacks_with_character_traits", "dmg=%.3f hp=%.1f" % [st.base_damage, st.max_hp])
	# Empty bonuses == old behaviour
	st.recalculate(Data.character("piercer"), [], {})
	_check(_near(st.base_damage, 20.0 * 0.85) and _near(st.max_hp, 100.0) and st.pierce_enemies, "stats_empty_bonus_dict_matches_phase4")


# ===========================================================================
# 4. Profile JSON persistence (isolated temp path)
# ===========================================================================
func _test_profile_file_io() -> void:
	_remove_file(TEST_PATH)
	var disk = ProfileScript.new()
	disk.configure_storage(TEST_PATH, true)
	_check(disk.load_profile() == false and disk.last_load_error == "" and disk.best_score() == 0, "missing_profile_loads_defaults_gracefully")
	disk.add_currency("ember_shard", 6)
	disk.add_currency("frost_shard", 4)
	disk.add_currency("void_ash", 2)
	disk.add_currency("aether", 1)
	_check(disk.buy_meta("warded_soul") and disk.buy_meta("warded_soul"), "disk_profile_buys_two_warded_levels")
	var stl: Dictionary = disk.record_run({
		"character": "piercer", "result": "victory", "score": 7777, "wave_reached": 3, "kills": 88,
		"time": 240.5, "level": 9, "gold_collected": 54, "gold_unspent": 19,
		"materials": {"ember_shard": 5, "frost_shard": 3, "void_ash": 1},
		"fusions": 2, "fissions": 1, "evolutions": 1,
	})
	_check(FileAccess.file_exists(TEST_PATH), "profile_json_written_to_disk", TEST_PATH)
	var raw_txt: String = FileAccess.get_file_as_string(TEST_PATH)
	var parsed = JSON.parse_string(raw_txt)
	_check(parsed is Dictionary and int(parsed.get("best_score", -1)) == 7777 and int(parsed.get("best_wave", -1)) == 3, "profile_json_parses_with_bests")
	_check(str(parsed.get("last_character", "")) == "piercer" and int(parsed.get("meta_levels", {}).get("warded_soul", 0)) == 2, "profile_json_stores_character_and_meta")
	# gains: ember 5, frost 3, void 1, aether 19/5=3; bank started 6/4/2/1 - costs(2+4 ember, 1 frost) = 0/3/2/1 then +
	_check(int(stl.gains.ember_shard) == 5 and int(stl.gains.frost_shard) == 3 and int(stl.gains.void_ash) == 1 and int(stl.gains.aether) == 3, "record_run_gains_materials_and_aether_from_unspent_gold", str(stl.gains))
	_check(int(stl.currencies.ember_shard) == 5 and int(stl.currencies.frost_shard) == 6 and int(stl.currencies.void_ash) == 3 and int(stl.currencies.aether) == 4, "record_run_banks_currencies", str(stl.currencies))
	_check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "temp_file_cleaned_up_after_save")

	var disk2 = ProfileScript.new()
	disk2.configure_storage(TEST_PATH, true)
	_check(disk2.load_profile() == true and disk2.last_load_error == "", "second_manager_loads_saved_profile")
	_check(disk2.best_score() == 7777 and disk2.best_wave() == 3 and disk2.last_character() == "piercer", "loaded_bests_and_character_roundtrip")
	_check(disk2.currency("ember_shard") == 5 and disk2.currency("frost_shard") == 6 and disk2.currency("void_ash") == 3 and disk2.currency("aether") == 4, "loaded_currencies_roundtrip")
	_check(disk2.meta_level("warded_soul") == 2 and _near(float(disk2.permanent_bonuses().get("max_hp_add", 0.0)), 20.0), "loaded_meta_levels_roundtrip")
	var lt2: Dictionary = disk2.lifetime()
	_check(int(lt2.runs) == 1 and int(lt2.victories) == 1 and int(lt2.kills) == 88 and int(lt2.fusions) == 2 and int(lt2.fissions) == 1 and int(lt2.evolutions) == 1 and _near(float(lt2.play_time), 240.5), "loaded_lifetime_roundtrip")
	_check(disk2.history().size() == 1 and str(disk2.history()[0].result) == "victory" and int(disk2.history()[0].score) == 7777, "loaded_history_roundtrip")

	# Corrupt file -> graceful defaults, does not crash, next save repairs it
	var fw := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	fw.store_string("{{{ not valid json ]]]")
	fw.close()
	var disk3 = ProfileScript.new()
	disk3.configure_storage(TEST_PATH, true)
	_check(disk3.load_profile() == false and disk3.last_load_error == "invalid_json" and disk3.best_score() == 0 and disk3.currencies() == Data.empty_currencies(), "corrupt_json_falls_back_to_defaults")
	# Non-object JSON (array) also rejected
	var fa := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	fa.store_string("[1, 2, 3]")
	fa.close()
	_check(disk3.load_profile() == false and disk3.best_score() == 0, "non_object_json_rejected")
	# Partially invalid values are clamped / sanitised
	var fb := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	fb.store_string(JSON.stringify({
		"best_score": -50, "best_wave": 99, "last_character": "nobody",
		"currencies": {"ember_shard": 7, "frost_shard": -3, "bogus": 5},
		"meta_levels": {"warded_soul": 99, "ember_edge": -3, "bogus": 4},
		"lifetime": {"runs": 4, "kills": -2},
		"history": "oops",
	}))
	fb.close()
	_check(disk3.load_profile() == true and disk3.best_score() == 0 and disk3.best_wave() == 3 and disk3.last_character() == "", "sanitize_clamps_bests_and_bad_character")
	_check(disk3.currency("ember_shard") == 7 and disk3.currency("frost_shard") == 0 and not disk3.currencies().has("bogus"), "sanitize_currencies")
	_check(disk3.meta_level("warded_soul") == 5 and disk3.meta_level("ember_edge") == 0 and not disk3.profile.meta_levels.has("bogus"), "sanitize_meta_levels_clamped")
	_check(int(disk3.lifetime().runs) == 4 and int(disk3.lifetime().kills) == 0 and disk3.history().is_empty(), "sanitize_lifetime_and_bad_history")

	# History cap + best tracking across many runs
	var pm4 = ProfileScript.new()
	pm4.configure_storage(Data.PROFILE_PATH, false)
	var last_out: Dictionary = {}
	for i in int(Data.HISTORY_MAX) + 8:
		last_out = pm4.record_run({"character": "wanderer", "result": "game_over", "score": 100 + i, "wave_reached": 2, "kills": 3, "time": 10.0, "level": 2, "gold_collected": 1, "gold_unspent": 4, "materials": {"ember_shard": 1}})
	_check(pm4.history().size() == int(Data.HISTORY_MAX) and int(pm4.history()[pm4.history().size() - 1].score) == 100 + int(Data.HISTORY_MAX) + 7, "history_capped_at_max_with_newest_last")
	_check(pm4.best_score() == 100 + int(Data.HISTORY_MAX) + 7 and bool(last_out.new_best_score) and not bool(pm4.record_run({"result": "game_over", "score": 1})["new_best_score"]), "bests_track_highest_score")
	_check(int(last_out.gains.aether) == 0 and int(pm4.currency("aether")) == 0, "unspent_gold_under_5_converts_to_zero_aether")
	_check(int(pm4.record_run({"result": "game_over", "score": 0, "gold_unspent": 14})["gains"]["aether"]) == 2, "unspent_gold_14_gives_2_aether")
	_remove_file(TEST_PATH)


# ===========================================================================
# 5. Drop table data + deterministic rolls
# ===========================================================================
func _test_drop_tables_and_rolls() -> void:
	var ranges_ok: bool = true
	var rdetail: String = ""
	for id in Data.enemy_ids():
		var def: EnemyDefinition = Data.enemy(str(id))
		if def.gold_min < 0 or def.gold_max < def.gold_min or def.gold_chunks < 1 or def.material_chance < 0.0 or def.material_chance > 1.0 or def.material_min < 0 or def.material_max < def.material_min or def.heal_chance < 0.0 or def.heal_chance > 1.0 or def.heal_amount < 0.0:
			ranges_ok = false
			rdetail = str(id)
	_check(ranges_ok, "drop_tables_valid_for_all_nine_enemies", rdetail)
	var boss: EnemyDefinition = Data.enemy("gravemaw")
	_check(boss.material_chance == 1.0 and boss.heal_chance == 1.0 and boss.gold_min >= 20 and boss.material_min >= 4 and boss.material_max == 6 and boss.heal_chunks == 2, "boss_drop_table_guarantees_big_payout")
	var mire: EnemyDefinition = Data.enemy("mireling")
	_check(mire.gold_min == 1 and mire.gold_max == 2 and _near(mire.material_chance, 0.07) and mire.xp == 4, "mireling_drop_table_values")
	var bare: EnemyDefinition = EnemyDefinition.from_dict({})
	_check(bare.gold_min == Data.DROP_DEFAULT_GOLD_MIN and bare.gold_max == Data.DROP_DEFAULT_GOLD_MAX and _near(bare.heal_amount, Data.DROP_DEFAULT_HEAL_AMOUNT), "enemy_definition_drop_defaults")

	_fresh()
	# Determinism: same seed -> identical rolls
	_dm.set_drop_seed(4242)
	var seq_a: Array = []
	for i in 6:
		seq_a.append(_dm.roll_drops(def_brute()))
	_dm.set_drop_seed(4242)
	var det: bool = true
	for i in 6:
		if _dm.roll_drops(def_brute()) != seq_a[i]:
			det = false
	_check(det, "drop_rolls_deterministic_for_same_seed")

	# Brute distribution (600 rolls)
	_dm.set_drop_seed(12345)
	var brute: EnemyDefinition = Data.enemy("brute")
	var gold_ok: bool = true
	var mat_rolls: int = 0
	var mat_ok: bool = true
	var mat_seen: Dictionary = {}
	var heal_rolls: int = 0
	var chunks_ok: bool = true
	for i in 600:
		var r: Dictionary = _dm.roll_drops(brute)
		var g: int = int(r.gold)
		if g < brute.gold_min or g > brute.gold_max:
			gold_ok = false
		if int(r.gold_chunks) < 1 or int(r.gold_chunks) > g:
			chunks_ok = false
		var mats: Dictionary = r.materials
		if not mats.is_empty():
			mat_rolls += 1
			var total_m: int = 0
			for mk in mats.keys():
				total_m += int(mats[mk])
				mat_seen[mk] = true
				if not Data.MATERIAL_IDS.has(str(mk)) or int(mats[mk]) < 1 or int(mats[mk]) > 2:
					mat_ok = false
			if total_m < 1 or total_m > 2:
				mat_ok = false
		if float(r.heal) > 0.0:
			heal_rolls += 1
			if not _near(float(r.heal), brute.heal_amount):
				mat_ok = false
	_check(gold_ok and chunks_ok, "brute_rolls_gold_in_range_with_valid_chunks")
	_check(mat_rolls > 90 and mat_rolls < 260 and mat_ok, "brute_material_rolls_rate_and_bounds", "mat_rolls=%d/600" % mat_rolls)
	_check(heal_rolls > 20 and heal_rolls < 110, "brute_heal_roll_rate_around_10pct", "heal_rolls=%d/600" % heal_rolls)
	_check(mat_seen.size() == 3, "all_three_material_types_rollable", str(mat_seen.keys()))

	# Boss rolls (120): guaranteed 4-6 shards, heal 30, gold 24-34
	_dm.set_drop_seed(777)
	var boss_ok: bool = true
	var boss_seen: Dictionary = {}
	for i in 120:
		var rb: Dictionary = _dm.roll_drops(boss)
		var total_b: int = 0
		for bk in rb.materials.keys():
			total_b += int(rb.materials[bk])
			boss_seen[bk] = true
		if int(rb.gold) < 24 or int(rb.gold) > 34 or total_b < 4 or total_b > 6 or not _near(float(rb.heal), 30.0) or int(rb.heal_chunks) != 2:
			boss_ok = false
	_check(boss_ok and boss_seen.size() == 3, "boss_rolls_guaranteed_gold_shards_and_heal", str(boss_seen.keys()))
	_check(_dm.roll_drops(null) == {"gold": 0, "gold_chunks": 1, "materials": {}, "heal": 0.0, "heal_chunks": 1}, "roll_drops_null_safe")


func def_brute() -> EnemyDefinition:
	return Data.enemy("brute")


# ===========================================================================
# 6. Direct spawn + magnet collect for gold / materials / heal / xp
# ===========================================================================
func _test_drop_spawn_and_collect() -> void:
	_combat.profile_manager.reset_to_defaults()
	_fresh()
	_player.position = Vector3(0.0, 0.0, 3.0)

	# --- gold ---
	var gold_before: int = int(_um.gold)
	_dm.spawn_gold(Vector2(2.0, 3.0), 4, 2)
	_check(_dm.gold_coins.size() == 2 and _dm.gold_on_floor() == 4 and _dm.total_gold_spawned == 4 and _dm.pickup_count() == 2, "spawn_gold_splits_into_two_coins_total_4", "coins=%d floor=%d" % [_dm.gold_coins.size(), _dm.gold_on_floor()])
	_dm.update(0.05)
	_check(_dm.gold_coins.size() >= 1 and int(_um.gold) == gold_before, "gold_not_collected_instantly_before_magnet_arrives")
	_tick_dm(90)
	_check(_dm.gold_coins.is_empty() and int(_um.gold) == gold_before + 4 and _dm.total_gold_collected == 4 and _dm.gold_coins_collected == 2, "gold_collected_into_upgrade_manager_gold", "gold=%d total=%d" % [int(_um.gold), _dm.total_gold_collected])
	_check(_named("on_gold_collected").size() == 2 and int(_named("on_gold_collected")[1].payload.total) == 4 and int(_named("on_gold_collected")[1].payload.gold) == gold_before + 4, "on_gold_collected_events_payload")
	_check(_combat.hud._gold_flash > 0.0 and _combat.hud._floats.size() >= 2, "gold_collect_pulses_hud_and_spawns_float_text", "floats=%d" % _combat.hud._floats.size())

	# far gold stays on the floor
	_events.clear()
	_dm.spawn_gold(Vector2(0.0, -8.0), 1)
	_tick_dm(30)
	_check(_dm.gold_coins.size() == 1 and int(_um.gold) == gold_before + 4, "gold_outside_magnet_stays_on_floor")
	_dm.clear()

	# --- materials ---
	for mid in Data.MATERIAL_IDS:
		_events.clear()
		_combat.hud._mat_flash = 0.0
		_dm.spawn_material(Vector2(0.9, 3.05), str(mid), 2)
		_check(_dm.shard_count() == 1 and int(_dm.materials_on_floor().get(mid, 0)) == 2 and _dm.total_materials_spawned >= 2, "spawn_material_%s_count_2" % str(mid))
		_tick_dm(80)
		var evs: Array = _named("on_material_collected", {"id": str(mid)})
		_check(int(_combat.materials[str(mid)]) == 2 and int(_dm.total_materials_collected) >= 2 and _dm.shard_count() == 0, "collect_material_%s_into_combat_materials" % str(mid), "n=%d" % int(_combat.materials[str(mid)]))
		_check(evs.size() == 1 and int(evs[0].payload.amount) == 2 and int(evs[0].payload.total) == 2, "on_material_collected_event_%s" % str(mid))
	_check(_combat.materials.ember_shard == 2 and _combat.materials.frost_shard == 2 and _combat.materials.void_ash == 2 and int(_dm.total_materials_collected) == 6, "materials_tracker_totals_6")
	_check(int(_dm.shards_by_material.get("ember_shard", 0)) == 2 and _combat.hud._mat_flash > 0.0, "material_collect_updates_hud_pulse")
	# invalid material id is ignored
	_dm.spawn_material(Vector2(0.9, 3.0), "bogus_shard", 3)
	_check(_dm.shard_count() == 0, "invalid_material_id_ignored")

	# --- heal motes ---
	_fresh()
	_player.position = Vector3(0.0, 0.0, 3.0)
	_player.invuln = 0.0
	_combat.damage_player(40.0, null)
	_check(_near(float(_player.hp), 60.0), "player_damaged_to_60_for_heal_test", "hp=%.1f" % float(_player.hp))
	_events.clear()
	_dm.spawn_heal(Vector2(0.85, 3.05), 12.0, 2)
	_check(_dm.heal_count() == 2 and _near(_dm.heal_on_floor(), 12.0), "spawn_heal_splits_into_2_motes")
	_tick_dm(80)
	_check(_dm.heal_count() == 0 and _near(float(_player.hp), 72.0) and _near(_dm.total_healed, 12.0) and _dm.total_heals_collected == 2, "heal_motes_restore_hp_and_track_total", "hp=%.1f total=%.1f" % [float(_player.hp), _dm.total_healed])
	_check(_named("on_heal_collected").size() == 2 and _near(float(_named("on_heal_collected")[0].payload.healed), 6.0) and _combat.hud._heal_flash > 0.0, "on_heal_collected_events_and_hud_pulse")
	# heal at full hp heals 0, still collected
	var total_healed_before: float = _dm.total_healed
	var heals_before: int = _dm.total_heals_collected
	_player.hp = _player.max_hp
	_dm.spawn_heal(Vector2(0.85, 3.0), 10.0, 1)
	_tick_dm(80)
	_check(_dm.heal_count() == 0 and _near(float(_player.hp), float(_player.max_hp)) and _near(_dm.total_healed, total_healed_before) and _dm.total_heals_collected == heals_before + 1, "heal_at_full_hp_is_collected_but_heals_zero")

	# --- xp gems still preserved ---
	_fresh()
	_player.position = Vector3(0.0, 0.0, 3.0)
	_events.clear()
	_dm.spawn_xp(Vector2(0.9, 3.0), 7)
	_check(_dm.gem_count() == 2 and _dm.total_value() == 7 and _dm.pickup_count() == 0, "xp_gems_still_split_and_not_counted_as_new_pickups", "gems=%d value=%d" % [_dm.gem_count(), _dm.total_value()])
	_tick_dm(80)
	_check(_dm.gem_count() == 0 and _near(float(_um.xp), 7.0) and _named("on_xp_collected").size() == 2, "xp_gems_still_collect_into_xp", "xp=%.2f" % float(_um.xp))
	_check(int(_um.gold) == 0 and _near(float(_combat.materials.ember_shard), 0.0) and _dm.total_gold_collected == 0, "xp_collect_does_not_touch_gold_or_materials")

	# --- caps: overflow merges so value is never lost ---
	_fresh()
	for i in 120:
		_dm.spawn_gold(Vector2(0.0, -9.0), 1, 1)
	_check(_dm.gold_coins.size() == int(Data.DROP_MAX_GOLD) and _dm.gold_on_floor() == 120 and _dm.total_gold_spawned == 120, "gold_cap_merges_overflow", "coins=%d floor=%d" % [_dm.gold_coins.size(), _dm.gold_on_floor()])
	_dm.clear()
	for i in 70:
		_dm.spawn_material(Vector2(0.0, -9.0), "frost_shard", 1)
	_check(_dm.shard_count() == int(Data.DROP_MAX_MATERIALS) and int(_dm.materials_on_floor().frost_shard) == 70, "material_cap_merges_overflow", "shards=%d floor=%d" % [_dm.shard_count(), int(_dm.materials_on_floor().frost_shard)])
	_dm.clear()
	for i in 20:
		_dm.spawn_heal(Vector2(0.0, -9.0), 2.0, 1)
	_check(_dm.heal_count() == int(Data.DROP_MAX_HEALS) and _near(_dm.heal_on_floor(), 40.0), "heal_cap_merges_overflow", "motes=%d floor=%.1f" % [_dm.heal_count(), _dm.heal_on_floor()])
	_dm.clear()
	_check(_dm.gold_count() == 0 and _dm.shard_count() == 0 and _dm.heal_count() == 0 and _dm.gem_count() == 0, "clear_empties_every_pickup_list")


# ===========================================================================
# 7. Enemy deaths spawn table-driven drops in the live scene
# ===========================================================================
func _test_enemy_drops_in_scene() -> void:
	_combat.profile_manager.reset_to_defaults()
	_fresh()
	_player.position = Vector3(0.0, 0.0, 3.0)
	_events.clear()
	_dm.set_drop_seed(Data.DROP_RNG_SEED)
	var gold_total: int = 0
	for i in 4:
		var e = _spawn_high("mireling", -2.0 + float(i) * 1.3, -1.0, 10.0)
		_kill_enemy(e, 500.0)
		gold_total += _dm.gold_on_floor()
	_check(_dm.gem_count() == 4 and _dm.total_value() == 4 * int(Data.xp_for_enemy("mireling")), "four_mireling_kills_drop_their_xp_gems", "gems=%d value=%d" % [_dm.gem_count(), _dm.total_value()])
	_check(_dm.gold_count() >= 4 and _dm.gold_on_floor() >= 4 and _dm.gold_on_floor() <= 8 and _dm.total_gold_spawned == _dm.gold_on_floor(), "mireling_kills_drop_gold_coins_in_table_range", "coins=%d gold=%d" % [_dm.gold_count(), _dm.gold_on_floor()])
	_check(_dm.heal_count() == 0, "no_heal_motes_drop_while_warden_is_at_full_hp")
	_check(_named("on_enemy_killed").size() == 4 and int(_combat.kills) == 4, "kills_still_tracked_with_new_drops")

	# Boss guarantees shards + heal motes (player is hurt first)
	_fresh()
	_player.position = Vector3(0.0, 0.0, 3.0)
	_player.hp = 40.0
	_events.clear()
	_dm.set_drop_seed(555)
	var boss = _spawn_high("gravemaw", 0.0, -2.0, 10.0)
	_check(_combat.boss_enemy == boss, "boss_registered_before_drop_test")
	_kill_enemy(boss, 5000.0)
	_check(_dm.gold_count() == 6 and _dm.gold_on_floor() >= 24 and _dm.gold_on_floor() <= 34, "boss_drops_six_gold_coins_24_to_34", "coins=%d gold=%d" % [_dm.gold_count(), _dm.gold_on_floor()])
	var floor_mats: Dictionary = _dm.materials_on_floor()
	var mat_sum: int = int(floor_mats.ember_shard) + int(floor_mats.frost_shard) + int(floor_mats.void_ash)
	_check(_dm.shard_count() >= 1 and _dm.shard_count() <= mat_sum and mat_sum >= 4 and mat_sum <= 6, "boss_drops_4_to_6_material_shards", "shards=%d sum=%d %s" % [_dm.shard_count(), mat_sum, str(floor_mats)])
	_check(_dm.heal_count() == 2 and _near(_dm.heal_on_floor(), 30.0), "hurt_player_gets_boss_heal_motes_30_total", "motes=%d hp=%.1f" % [_dm.heal_count(), _dm.heal_on_floor()])
	_check(_dm.gem_count() == 5 and _dm.total_value() == 40, "boss_xp_gems_still_split_into_5_for_40xp")
	_check(_combat.boss_enemy == null and int(_combat.kills) == 1, "boss_death_clears_boss_enemy_and_counts_kill")

	# Collect everything by moving the player near the boss drop pile
	_player.position = Vector3(0.0, 0.0, -1.2)
	_tick_dm(160)
	_check(_dm.pickup_count() <= 1 and int(_um.gold) >= 24 and int(_dm.total_gold_collected) >= 24, "boss_gold_pickups_magnet_and_collect", "gold=%d unspent=%d" % [_dm.total_gold_collected, int(_um.gold)])
	_check(_combat.materials.ember_shard + _combat.materials.frost_shard + _combat.materials.void_ash >= 4 or _dm.shard_count() <= 1, "boss_materials_collect_or_merge", str(_combat.materials))
	_check(_player.hp > 40.0, "boss_heal_motes_heal_hurt_player", "hp=%.1f" % float(_player.hp))
	# spawn_enemy_drops(null) safe
	_check(_dm.spawn_enemy_drops(null, Vector2.ZERO).is_empty(), "spawn_enemy_drops_null_safe")


# ===========================================================================
# 8. Meta upgrades in a live run (permanent bonuses, skip gold, xp, gold find)
# ===========================================================================
func _test_meta_in_live_run() -> void:
	_combat.profile_manager.reset_to_defaults()
	_combat.profile_manager.add_currency("ember_shard", 999)
	_combat.profile_manager.add_currency("frost_shard", 999)
	_combat.profile_manager.add_currency("void_ash", 999)
	_combat.profile_manager.add_currency("aether", 999)
	for i in 3:
		_combat.profile_manager.buy_meta("warded_soul")
	for i in 2:
		_combat.profile_manager.buy_meta("ember_edge")
		_combat.profile_manager.buy_meta("magnet_sigil")
		_combat.profile_manager.buy_meta("gilded_pact")
		_combat.profile_manager.buy_meta("fortune_charm")
	_combat.profile_manager.buy_meta("scholar_lamp")
	var bonus: Dictionary = _combat.profile_manager.permanent_bonuses()
	_check(int(_combat.profile_manager.meta_level("warded_soul")) == 3 and int(_combat.profile_manager.meta_level("fortune_charm")) == 2, "live_profile_meta_levels_purchased")
	# start_run applies permanent bonuses
	_fresh("wanderer")
	_check(_near(_combat.stats.max_hp, 130.0) and _near(float(_player.hp), 130.0) and _near(float(_player.max_hp), 130.0), "start_run_applies_meta_max_hp", "hp=%.1f/%.1f" % [float(_player.hp), float(_player.max_hp)])
	_check(_near(_combat.stats.base_damage, 19.44) and _near(_combat.stats.pickup_radius, 2.0), "start_run_applies_meta_damage_and_pickup")
	_check(_combat.stats.reroll_free_add == 2 and _um.rerolls_free_left == int(Data.REROLL_FREE_COUNT) + 2, "start_run_applies_extra_free_rerolls", "free=%d" % _um.rerolls_free_left)

	# XP gain + gold find via real pickups
	_events.clear()
	_dm.spawn_xp(Vector2(0.9, 3.0), 10)
	_tick_dm(90)
	_check(_near(float(_um.xp), 10.8, 0.01), "scholar_lamp_scales_xp_collected", "xp=%.2f" % float(_um.xp))
	_dm.spawn_gold(Vector2(0.9, 3.0), 5, 1)
	_tick_dm(90)
	_check(int(_um.gold) == 6 and _named("on_gold_collected").size() == 1 and int(_named("on_gold_collected")[0].payload.value) == 6 and int(_named("on_gold_collected")[0].payload.base) == 5, "gilded_pact_scales_gold_collected", "gold=%d" % int(_um.gold))

	# Skip grants scaled gold; free rerolls come from fortune_charm
	var xp_need: float = float(_um.xp_to_next) - float(_um.xp) + 0.1
	_um.add_xp(xp_need)
	_check(bool(_um.draft_active) and paused, "draft_opened_for_meta_skip_test")
	var free_before: int = _um.rerolls_free_left
	var reroll_ok: bool = bool(_um.reroll_draft()) and bool(_um.reroll_draft()) and bool(_um.reroll_draft())
	_check(reroll_ok and _um.rerolls_free_left == free_before - 3 and int(_um.gold) == 6, "third_free_reroll_from_fortune_charm", "free=%d gold=%d" % [_um.rerolls_free_left, int(_um.gold)])
	var gold_before_skip: int = int(_um.gold)
	_um.skip_draft()
	_check(int(_um.gold) == gold_before_skip + 12 and not bool(_um.draft_active), "skip_gold_scaled_by_gilded_pact_to_12", "gold=%d" % int(_um.gold))

	# Rapidist + warded/ember meta keeps character traits (live)
	_fresh("rapidist")
	_check(_near(_combat.stats.base_damage, 12.96, 0.005) and _near(_combat.stats.max_hp, 122.0, 0.01) and _near(_combat.stats.fire_interval, 0.29, 0.005), "rapidist_with_meta_keeps_traits", "dmg=%.3f hp=%.1f fi=%.3f" % [_combat.stats.base_damage, _combat.stats.max_hp, _combat.stats.fire_interval])
	_check(_combat.stats.autofire_only and bool(_player.autofire_enabled), "rapidist_meta_autofire_locked")

	# reset profile -> baseline again in next run
	_combat.profile_manager.reset_to_defaults()
	_fresh("wanderer")
	_check(_near(_combat.stats.max_hp, 100.0) and _near(_combat.stats.base_damage, 18.0) and _um.rerolls_free_left == int(Data.REROLL_FREE_COUNT), "reset_profile_restores_baseline_run")


# ===========================================================================
# 9. Settlement (game over + victory), banking, history, double-save guard
# ===========================================================================
func _test_settlement() -> void:
	_combat.profile_manager.reset_to_defaults()
	_events.clear()
	_fresh("wanderer")
	_combat.materials = {"ember_shard": 3, "frost_shard": 2, "void_ash": 1}
	_um.gold = 17
	_um.level = 5
	_um.xp_to_next = Data.xp_to_next(5)
	_dm.total_gold_collected = 31
	_dm.total_collected = 120
	_dm.total_heals_collected = 2
	_dm.total_healed = 14.0
	_fm.fusions_done = 2
	_fm.fissions_done = 1
	_fm.evolutions_done = 1
	_combat.score = 1234
	_combat.kills = 12
	_combat.elapsed = 95.5
	_combat.catches = 7
	_combat.misses = 3
	_combat.stage_director.segment_index = 2  # died in segment 3
	_check(_combat.last_settlement.is_empty() and not bool(_combat._end_saved), "settlement_empty_before_run_end")
	_combat._trigger_game_over()
	var stl: Dictionary = _combat.last_settlement
	_check(str(_combat.state) == "game_over" and bool(_combat._end_saved), "game_over_triggers_settlement_once")
	_check(str(stl.result) == "game_over" and int(stl.segment_reached) == 3 and int(stl.segment_count) == 3 and int(stl.wave_reached) == 3 and int(stl.score) == 1234, "settlement_game_over_fields", "seg=%d score=%d" % [int(stl.segment_reached), int(stl.score)])
	_check(int(stl.gains.ember_shard) == 3 and int(stl.gains.frost_shard) == 2 and int(stl.gains.void_ash) == 1 and int(stl.gains.aether) == 3, "settlement_banks_run_materials_and_unspent_gold_as_aether", str(stl.gains))
	_check(int(stl.currencies.ember_shard) == 3 and int(stl.currencies.frost_shard) == 2 and int(stl.currencies.void_ash) == 1 and int(stl.currencies.aether) == 3, "settlement_profile_currencies_updated", str(stl.currencies))
	_check(int(stl.level) == 5 and int(stl.kills) == 12 and _near(float(stl.time), 95.5) and int(stl.gold_collected) == 31 and int(stl.gold_unspent) == 17, "settlement_carries_run_tally", "lv=%d kills=%d" % [int(stl.level), int(stl.kills)])
	_check(int(stl.fusions) == 2 and int(stl.fissions) == 1 and int(stl.evolutions) == 1 and int(stl.catches) == 7 and int(stl.misses) == 3, "settlement_carries_fusion_and_orb_stats")
	_check(int(stl.materials.ember_shard) == 3 and int(stl.materials.frost_shard) == 2 and int(stl.materials.void_ash) == 1 and int(stl.heals_collected) == 2, "settlement_carries_material_snapshot")
	_check(_pm.lifetime().runs == 1 and _pm.lifetime().kills == 12 and _pm.lifetime().fusions == 2 and _pm.lifetime().fissions == 1 and _pm.lifetime().evolutions == 1 and _pm.history().size() == 1, "profile_lifetime_and_history_updated")
	_check(_pm.best_score() == 1234 and _pm.best_wave() == 3 and _pm.last_character() == "wanderer" and bool(stl.new_best_score), "profile_bests_and_character_updated", "best=%d wave=%d char=%s new=%s" % [_pm.best_score(), _pm.best_wave(), _pm.last_character(), str(stl.new_best_score)])
	_check(_named("on_run_settled").size() == 1, "on_run_settled_emitted_once")
	var hint: Dictionary = stl.meta_hint
	_check(str(hint.get("id", "")) == "warded_soul" and bool(hint.get("affordable", false)) and int(hint.get("next_level", 0)) == 1, "settlement_meta_hint_affordable_warded_soul", str(hint))

	# Double-end guard: calling again must not double-bank
	var cur_before: Dictionary = _pm.currencies()
	_combat._trigger_game_over()
	var again: Dictionary = _combat._settle_run("game_over")
	_check(again == stl and _pm.lifetime().runs == 1 and _pm.currencies() == cur_before and _pm.history().size() == 1 and _named("on_run_settled").size() == 1, "settlement_never_double_banks")
	_check(_combat.damage_player_info(_combat.events.make_damage({"source": "late_hit", "base_damage": 50.0, "tags": ["enemy"]})) == 0.0, "damage_after_game_over_ignored")

	# ---- victory settlement ----
	_combat.profile_manager.reset_to_defaults()
	_events.clear()
	_fresh("piercer")
	_combat.materials = {"ember_shard": 1, "frost_shard": 0, "void_ash": 2}
	_um.gold = 9
	_um.level = 8
	_combat.score = 5000
	_combat.kills = 40
	_combat.elapsed = 180.0
	_combat.stage_director.segment_index = 2
	_combat.catches = 30
	_combat.misses = 10
	_fm.fusions_done = 1
	_fm.evolutions_done = 1
	var hp_at_end: float = float(_player.hp)
	_combat._trigger_victory()
	var vs: Dictionary = _combat.last_settlement
	var expected_score: int = 5000 + 500 + int(round(hp_at_end)) * 3
	_check(str(_combat.state) == "victory" and int(_combat.best_stage) == int(Data.stage_count()) and int(_combat.score) == expected_score, "victory_sets_state_bonus_and_best_stage", "score=%d expected=%d" % [int(_combat.score), expected_score])
	_check(str(vs.result) == "victory" and int(vs.segment_reached) == int(Data.stage_count()) and int(vs.segment_count) == int(Data.stage_count()) and int(vs.wave_reached) == int(Data.stage_count()) and int(vs.score) == expected_score and bool(vs.new_best_score), "victory_settlement_full_segment_and_score", "res=%s seg=%d score=%d new=%s" % [str(vs.result), int(vs.segment_reached), int(vs.score), str(vs.new_best_score)])
	_check(int(vs.gains.ember_shard) == 1 and int(vs.gains.frost_shard) == 0 and int(vs.gains.void_ash) == 2 and int(vs.gains.aether) == 1, "victory_settlement_gains_and_aether", str(vs.gains))
	_check(int(_pm.lifetime().victories) == 1 and int(_pm.lifetime().runs) == 1 and _pm.last_character() == "piercer" and _pm.best_wave() == int(Data.stage_count()), "victory_profile_lifetime_and_best_wave")
	_check(_named("on_run_settled").size() == 1 and int(vs.fusions) == 1 and int(vs.evolutions) == 1, "victory_settlement_event_and_fusion_counts")
	# Profile best is banked at settlement (mid-run _save_best only writes the legacy cfg).
	_check(bool(vs.new_best_score) and _pm.best_score() == expected_score, "settlement_banks_profile_best_score")
	# HUD settlement geometry + required keys for the formal screen
	var sr: Rect2 = _combat.hud._settlement_rect()
	_check(sr.position.x >= 0.0 and sr.position.y >= 0.0 and sr.end.x <= 1280.0 and sr.end.y <= 720.0, "settlement_panel_fits_1280x720", str(sr))
	var required: Array = ["result", "score", "best_score", "new_best_score", "segment_reached", "segment_count", "wave_reached", "wave_count", "kills", "time", "level", "gold_collected", "gold_unspent", "materials", "xp_collected", "heals_collected", "fusions", "fissions", "evolutions", "catches", "misses", "gains", "currencies", "runs", "meta_hint", "character"]
	var missing: Array = []
	for k in required:
		if not vs.has(k):
			missing.append(k)
	_check(missing.is_empty(), "settlement_payload_has_all_screen_fields", str(missing))
	_check(int(vs.gold_collected) == 0 and int(vs.heals_collected) == 0 and int(vs.xp_collected) == 0 and int(vs.catches) == 30 and int(vs.misses) == 10, "settlement_defaults_zero_pickup_counters_when_not_set")


# ===========================================================================
# 10. Workshop overlay + character select profile strip input
# ===========================================================================
func _test_workshop_and_select_input() -> void:
	paused = false
	_combat.enter_character_select()
	_check(str(_combat.state) == "select" and paused, "enter_character_select_paused")
	_combat.hud._workshop_open = false
	var hud = _combat.hud
	# geometry sanity: workshop button below cards, no overlap with character cards
	var wr: Rect2 = hud._workshop_button_rect()
	var overlap: bool = false
	for i in 3:
		if wr.intersects(hud._char_card_rect(i)):
			overlap = true
	_check(not overlap and wr.end.x <= 1280.0 and wr.end.y <= 720.0 and wr.position.y >= hud._char_card_rect(0).end.y, "workshop_button_rect_clear_of_character_cards", str(wr))
	for i in Data.meta_count():
		var cr: Rect2 = hud._workshop_card_rect(i)
		var br2: Rect2 = hud._workshop_buy_rect(i)
		if cr.position.x < 0.0 or cr.end.x > 1280.0 or cr.end.y > 720.0 or not cr.encloses(br2) or (i > 0 and cr.intersects(hud._workshop_card_rect(i - 1))):
			_check(false, "workshop_card_rect_%d_layout" % i, str(cr))
	_check(hud._workshop_card_rect(5).end.y < 566.0 and hud._workshop_close_rect().end.y <= 720.0, "workshop_cards_and_close_button_fit_between_bands")

	# Real T opens the workshop from select; 1..6 buy (not start a run)
	_pm.reset_to_defaults()
	await _tap_key(KEY_T)
	_check(hud.workshop_open() and str(_combat.state) == "select" and paused, "real_T_opens_workshop_on_select")
	await _tap_key(KEY_1)
	_check(_pm.meta_level("warded_soul") == 0 and str(_combat.state) == "select" and hud.workshop_open(), "workshop_key_1_without_shards_denied_no_run_started")
	_check(hud._workshop_message.contains("碎片不足") or hud._workshop_message == "", "workshop_deny_message", hud._workshop_message)
	var meta_events_before: int = _named("on_meta_purchased").size()
	_pm.add_currency("ember_shard", 12)
	await _tap_key(KEY_1)
	_check(_pm.meta_level("warded_soul") == 1 and _pm.currency("ember_shard") == 10 and str(_combat.state) == "select", "real_key_1_in_workshop_buys_warded_soul", "lv=%d ember=%d" % [_pm.meta_level("warded_soul"), _pm.currency("ember_shard")])
	_check(hud._workshop_message.contains("守護之魂") and hud._workshop_flash > 0.0 and _named("on_meta_purchased").size() == meta_events_before + 1 and str(_named("on_meta_purchased")[meta_events_before].payload.id) == "warded_soul", "workshop_purchase_message_flash_and_event")
	# Mouse click buy button for ember_edge (index 1, costs 3 ember)
	var click_buy: InputEventMouseButton = _mouse_click(hud._workshop_buy_rect(1).get_center())
	_check(bool(hud._handle_workshop_input(click_buy)) and _pm.meta_level("ember_edge") == 1 and _pm.currency("ember_shard") == 7 and hud.workshop_open(), "mouse_buy_button_purchases_ember_edge", "ember=%d" % _pm.currency("ember_shard"))
	# Mouse click anywhere on card also buys (index 2 magnet_sigil costs 2 frost -> denied)
	var click_card: InputEventMouseButton = _mouse_click(hud._workshop_card_rect(2).get_center())
	_check(bool(hud._handle_workshop_input(click_card)) and _pm.meta_level("magnet_sigil") == 0 and hud._workshop_message.contains("碎片不足"), "click_card_without_shards_denied")
	# Maxed upgrade denies
	_pm.add_currency("frost_shard", 50)
	_pm.add_currency("void_ash", 50)
	for i in 3:
		_pm.buy_meta("fortune_charm")
	_check(_pm.meta_level("fortune_charm") == 2 and not bool(hud._workshop_buy("fortune_charm")) and hud._workshop_message.contains("最高等級"), "maxed_upgrade_workshop_denies_with_message", hud._workshop_message)
	# Close with T
	await _tap_key(KEY_T)
	_check(not hud.workshop_open() and str(_combat.state) == "select" and paused, "real_T_closes_workshop_back_to_select")
	# Clicking the select-screen panel opens the workshop
	var click_panel: InputEventMouseButton = _mouse_click(hud._workshop_button_rect().get_center())
	_check(bool(hud._handle_character_select_input(click_panel)) and hud.workshop_open(), "click_select_workshop_button_opens_workshop")
	# ESC closes too
	await _tap_key(KEY_ESCAPE)
	_check(not hud.workshop_open() and str(_combat.state) == "select", "ESC_closes_workshop")
	# Character select still starts a run via 2 / 3 and card clicks while the workshop is closed
	await _tap_key(KEY_2)
	_check(str(_combat.state) == "playing" and _combat.character != null and _combat.character.id == "rapidist" and not paused, "select_key_2_still_starts_rapidist")
	_check(_near(_combat.stats.max_hp, 102.0, 0.01) and _near(_combat.stats.base_damage, 12.48, 0.005), "rapidist_run_inherits_forged_warded_and_ember_edge", "hp=%.1f dmg=%.3f" % [_combat.stats.max_hp, _combat.stats.base_damage])
	_check(_pm.disk_enabled == false and _pm.save_count > 0, "purchases_in_memory_only_under_script_sandbox")
	# Enter select again, click a character card while workshop closed
	_combat.enter_character_select()
	var click_card0: InputEventMouseButton = _mouse_click(hud._char_card_rect(0).get_center())
	_check(bool(hud._handle_character_select_input(click_card0)) and str(_combat.state) == "playing" and _combat.character.id == "wanderer", "click_character_card_still_starts_wanderer")
	# [T] mid-run must not open the workshop
	_combat.hud._workshop_open = false
	await _tap_key(KEY_T)
	_check(not hud.workshop_open() and str(_combat.state) == "playing", "T_ignored_mid_run")
	# open_workshop() refuses while playing
	_check(not hud.open_workshop() and not hud.workshop_open(), "open_workshop_refused_mid_run")


# ===========================================================================
# 11. F1-F5 debug actions (real key events)
# ===========================================================================
func _test_debug_actions() -> void:
	_combat.profile_manager.reset_to_defaults()
	paused = false

	# F1 -> level up draft (paused)
	_fresh("wanderer")
	_events.clear()
	await _tap_key(KEY_F1)
	_check(bool(_um.draft_active) and paused and int(_um.level) == 2, "F1_debug_level_up_opens_draft", "lv=%d draft=%s" % [int(_um.level), str(_um.draft_active)])
	_check(_named("on_level_up").size() == 1, "F1_emits_on_level_up")
	# F2 while draft open is ignored (draft owns input)
	await _tap_key(KEY_F2)
	_check(not bool(_fm.reactor_open) and bool(_um.draft_active), "F2_ignored_while_draft_open")
	for _guard in 12:
		if not bool(_um.draft_active):
			break
		_um.choose(0)
	await _frames(2)
	_check(not paused and not bool(_um.draft_active), "draft_closed_for_next_debug_check")

	# F2 -> opens Fusion Reactor (paused) with debug message
	_fresh("wanderer")
	await _tap_key(KEY_F2)
	_check(bool(_fm.reactor_open) and paused and str(_combat.hud._reactor_message).contains("除錯"), "F2_debug_reactor_opens_paused", str(_combat.hud._reactor_message))
	# F4 ignored while reactor modal open
	await _tap_key(KEY_F4)
	_check(not bool(_combat.debug_invincible) and bool(_fm.reactor_open), "F4_ignored_while_reactor_open")
	_fm.close_reactor()
	await _frames(2)
	_check(not bool(_fm.reactor_open) and not paused, "reactor_closed_for_next_debug_check")

	# F3 -> jump to current segment end, then step through warning -> boss -> expand -> next segment
	_fresh("wanderer")
	var sd = _combat.stage_director
	var base_half: float = float(Data.BASE_LANE_HALF_WIDTH)
	_check(sd.state == "segment" and sd.segment_index == 0 and _near(sd.progress, 0.0), "fresh_run_starts_segment1", sd.room_description())
	await _tap_key(KEY_F3)
	_check(sd.state == "boss_warning" and _near(sd.progress, 1.0) and _combat.boss_enemy == null and _near(_combat.lane_half_width, base_half), "F3_jumps_to_segment_end_warning", sd.room_description())
	await _tap_key(KEY_F3)
	_check(sd.state == "miniboss" and _combat.boss_enemy != null and _combat.boss_enemy.kind == "bog_tyrant", "F3_warning_spawns_current_miniboss", sd.room_description())
	await _tap_key(KEY_F3)
	_check(sd.state == "expanding" and sd.reactor_drop_pending and _combat._reactor_drop_node != null, "F3_boss_defeat_drops_reactor_and_expands", sd.room_description())
	await _tap_key(KEY_F3)
	await _frames(2)
	_check(sd.state == "segment" and sd.segment_index == 1 and _near(_combat.lane_half_width, base_half * 1.285714, 0.01) and _near(_combat.arena.scale.x, 1.285714, 0.01), "F3_respite_finishes_into_widened_segment2", "half=%.2f scale=%.3f" % [_combat.lane_half_width, _combat.arena.scale.x])
	_check(bool(_fm.reactor_open) and paused and str(_combat.hud._stage_status_label(sd)) == "狩獵中", "F3_segment2_opens_reactor_and_hud_synced", "reactor=%s paused=%s label=%s" % [str(_fm.reactor_open), str(paused), str(_combat.hud._stage_status_label(sd))])
	_fm.close_reactor()
	await _frames(2)
	_check(not paused and not bool(_fm.reactor_open), "reactor_closed_after_F3_expansion")
	_silence_director()

	# F4 -> invincibility toggle
	_fresh("wanderer")
	_player.invuln = 0.0
	await _tap_key(KEY_F4)
	_check(bool(_combat.debug_invincible) and bool(_player.debug_invincible), "F4_enables_debug_invincible")
	var hp_before_inv: float = float(_player.hp)
	var applied_inv: float = _combat.damage_player(50.0, null)
	_check(applied_inv == 0.0 and _near(float(_player.hp), hp_before_inv), "F4_blocks_all_player_damage", "applied=%.1f hp=%.1f" % [applied_inv, float(_player.hp)])
	await _tap_key(KEY_F4)
	_check(not bool(_combat.debug_invincible) and not bool(_player.debug_invincible), "F4_toggles_invincible_off")
	_player.invuln = 0.0
	var applied_real: float = _combat.damage_player(10.0, null)
	_check(_near(applied_real, 10.0) and _near(float(_player.hp), hp_before_inv - 10.0), "damage_applies_again_after_F4_off", "applied=%.1f hp=%.1f" % [applied_real, float(_player.hp)])
	# invincibility not persisted across runs
	await _tap_key(KEY_F4)
	_check(bool(_combat.debug_invincible), "F4_on_again_before_restart")
	_fresh("wanderer")
	_check(not bool(_combat.debug_invincible) and not bool(_player.debug_invincible), "invincible_resets_on_new_run")

	# F5 -> immediately summons the current segment's boss (mini-boss 1/2, or final boss in 3)
	_fresh("wanderer")
	var enemies_before: int = _combat.enemies.size()
	await _tap_key(KEY_F5)
	var found_mb = _combat.boss_enemy
	_check(found_mb != null and str(found_mb.kind) == "bog_tyrant" and bool(found_mb.is_boss) and sd.state == "miniboss" and _near(sd.progress, 1.0) and _combat.enemies.size() == enemies_before + 1, "F5_spawns_current_segment_miniboss", "boss=%s state=%s enemies=%d" % [str(found_mb.kind) if found_mb != null else "null", sd.state, _combat.enemies.size()])
	if found_mb != null:
		_check(_near(float(found_mb.max_hp), 680.0, 0.01) and _near(float(found_mb.radius), 0.90, 0.001) and _near(float(found_mb.bar_height), 3.15, 0.001) and str(found_mb.display_name) == "BOG TYRANT", "F5_miniboss1_uses_class_hp_and_tuned_body", "hp=%.1f r=%.2f h=%.2f name=%s" % [float(found_mb.max_hp), float(found_mb.radius), float(found_mb.bar_height), str(found_mb.display_name)])
	await _tap_key(KEY_F5)
	_check(_combat.enemies.size() == enemies_before + 1 and sd.state == "miniboss", "F5_does_not_duplicate_active_boss", "enemies=%d state=%s" % [_combat.enemies.size(), sd.state])
	# Segment 3 F5 = final boss GRAVEMAW at widened arena, scaled by segment 3 multipliers.
	_fresh("wanderer")
	_combat.stage_director.debug_force_segment(2, true)
	enemies_before = _combat.enemies.size()
	await _tap_key(KEY_F5)
	var final_b = _combat.boss_enemy
	_check(final_b != null and str(final_b.kind) == "gravemaw" and sd.state == "final_boss" and bool(final_b.push_boss) and _near(float(final_b.max_hp), 408.0 * 2.4, 0.01) and _near(_combat.lane_half_width, base_half * 1.571429, 0.01) and _combat.enemies.size() == enemies_before + 1, "F5_segment3_spawns_final_boss_in_wide_arena", "boss=%s state=%s hp=%.1f half=%.2f" % [str(final_b.kind) if final_b != null else "null", sd.state, float(final_b.max_hp) if final_b != null else 0.0, _combat.lane_half_width])

	# F1/F4 ignored while paused
	_fresh("wanderer")
	paused = true
	await _tap_key(KEY_F4)
	await _tap_key(KEY_F1)
	_check(not bool(_combat.debug_invincible) and not bool(_um.draft_active) and int(_um.level) == 1, "F_keys_ignored_while_game_paused")
	paused = false

	# F keys ignored on character select
	_combat.enter_character_select()
	await _tap_key(KEY_F1)
	await _tap_key(KEY_F5)
	_check(str(_combat.state) == "select" and not bool(_um.draft_active) and _combat.enemies.is_empty(), "F_keys_ignored_on_character_select")

	# F keys ignored on the end-of-run settlement screen
	_combat.start_run("wanderer")
	_silence_director()
	_combat.materials = {"ember_shard": 2, "frost_shard": 0, "void_ash": 0}
	_um.gold = 0
	_combat._trigger_game_over()
	var enemies_at_end: int = _combat.enemies.size()
	await _tap_key(KEY_F1)
	await _tap_key(KEY_F5)
	_check(str(_combat.state) == "game_over" and _combat.enemies.size() == enemies_at_end and not bool(_um.draft_active), "F_keys_ignored_after_game_over")


# ===========================================================================
# 12. [T] on settlement, [R] restart reload, real profile untouched
# ===========================================================================
func _test_restart_from_settlement_and_isolation(real_existed_before: bool, real_mtime_before: int, real_text_before: String) -> void:
	# [T] opens workshop over the settlement and does not disturb the run state
	_check(str(_combat.state) == "game_over" and not _combat.hud.workshop_open(), "starts_on_settlement_with_workshop_closed")
	await _tap_key(KEY_T)
	_check(_combat.hud.workshop_open() and str(_combat.state) == "game_over", "real_T_opens_workshop_over_settlement")
	var pm = _combat.profile_manager
	_check(pm.meta_level("warded_soul") == 0, "profile_reset_before_settlement_workshop_purchase")
	# Settlement banks materials+gold; use earned bank or seed if empty
	_check(pm.currency("ember_shard") > 0, "settlement_banked_ember_shards_available_to_workshop", str(pm.currencies()))
	await _tap_key(KEY_1)
	_check(pm.meta_level("warded_soul") == 1 and _combat.hud.workshop_open() and str(_combat.state) == "game_over", "real_key_1_forges_upgrade_from_settlement_workshop")
	# R is ignored while the workshop modal is open
	await _tap_key(KEY_R)
	_check(current_scene == _combat and _combat.hud.workshop_open(), "R_ignored_while_workshop_open")
	await _tap_key(KEY_ESCAPE)
	_check(not _combat.hud.workshop_open() and str(_combat.state) == "game_over", "ESC_closes_workshop_back_to_settlement")

	# R on the settlement reloads the scene with the same character and bonus active
	var old_combat = _combat
	var char_id: String = old_combat.character.id
	await _tap_key(KEY_R)
	await create_timer(0.5).timeout
	var new_scene = current_scene
	var ok: bool = new_scene != null and new_scene != old_combat and str(new_scene.state) == "playing" and new_scene.stage_director != null and int(new_scene.stage_director.segment_index) == 0 and new_scene.character != null and str(new_scene.character.id) == char_id
	_check(ok, "R_from_settlement_reloads_same_character_segment1", "state=%s segment=%d" % [str(new_scene.state) if new_scene != null else "null", (int(new_scene.stage_director.segment_index) + 1) if new_scene != null and new_scene.stage_director != null else -1])
	if new_scene != null:
		_check(_near(float(new_scene.player.hp), 100.0) and _near(float(new_scene.player.max_hp), 100.0) and new_scene.stage_director != null and int(new_scene.stage_director.segment_index) == 0 and _near(float(new_scene.lane_half_width), float(Data.BASE_LANE_HALF_WIDTH)), "reloaded_run_starts_full_hp_segment1_base_width", "hp=%.1f max=%.1f half=%.2f" % [float(new_scene.player.hp), float(new_scene.player.max_hp), float(new_scene.lane_half_width)])
		_check(new_scene.profile_manager.disk_enabled == false and new_scene.profile_manager.best_score() == 0, "reloaded_scene_still_uses_in_memory_sandbox_profile")
		# Opening the first draft with the sandbox profile has no meta purchases
		_check(new_scene.upgrade_manager.rerolls_free_left == int(Data.REROLL_FREE_COUNT) and _near(float(new_scene.stats.max_hp), 100.0), "reloaded_sandbox_profile_has_no_forged_bonus")

	# The player's real profile file must be untouched by everything above
	var real_existed_after: bool = FileAccess.file_exists(Data.PROFILE_PATH)
	var real_mtime_after: int = FileAccess.get_modified_time(ProjectSettings.globalize_path(Data.PROFILE_PATH)) if real_existed_after else 0
	var real_text_after: String = FileAccess.get_file_as_string(Data.PROFILE_PATH) if real_existed_after else ""
	_check(real_existed_after == real_existed_before and real_mtime_after == real_mtime_before and real_text_after == real_text_before, "real_profile_file_untouched_by_script_run", "existed_before=%s existed_after=%s" % [str(real_existed_before), str(real_existed_after)])
	_check(not FileAccess.file_exists(TEST_PATH), "temp_test_profile_file_deleted_after_suite")
