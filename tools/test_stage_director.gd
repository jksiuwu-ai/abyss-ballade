extends SceneTree
## Acceptance test for the continuous three-segment StageDirector flow.
## Covers: segment start, continuous spawning, progress/pause, mini-bosses + guaranteed
## Fusion Reactor modal, smooth arena expansion, final boss push/pressure, victory,
## defeat, restart reset, elite variants and max-density performance smoke.
## Usage: godot --headless --path . --script res://tools/test_stage_director.gd

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _sd
var _player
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
		print("FAIL ", label, " | ", detail)


func _near(a: float, b: float, eps: float = 0.004) -> bool:
	return absf(a - b) <= eps


func _named(id: String, filter: Dictionary = {}) -> Array:
	var out: Array = []
	for ev in _events:
		if str(ev.id) != id:
			continue
		if not filter.is_empty():
			var ok: bool = true
			for k in filter.keys():
				if ev.payload.get(k, null) != filter[k]:
					ok = false
					break
			if not ok:
				continue
		out.append(ev)
	return out


func _fresh_manual(character_id: String = "wanderer") -> void:
	if _combat.fusion_manager != null and bool(_combat.fusion_manager.reactor_open):
		_combat.fusion_manager.close_reactor()
	_combat.get_tree().paused = false
	_events.clear()
	_combat.start_run(character_id)
	_combat.set_process(false)  # test drives StageDirector.update() deterministically
	_player.set_process(false)
	_combat.ball_pool.enabled = false
	_sd = _combat.stage_director
	_sd.set_director_paused(false)
	_player.debug_invincible = true
	_player.invuln = 0.0


func _clear_enemies_quiet() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null


func _lethal(enemy, base_damage: float = 1000000.0) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	enemy.take_damage_info(_combat.events.make_damage({
		"source": "acceptance_test", "source_uid": -1, "base_damage": base_damage,
		"multiplier": 1.0, "is_critical": false, "tags": ["debug"],
		"status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO,
	}))


func _run() -> void:
	Engine.time_scale = 1.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_player = _combat.player
	_sd = _combat.stage_director
	_combat.events.allow_random_crits = false
	_combat.events.triggered.connect(func(id, payload): _events.append({"id": id, "payload": payload}))

	_test_initial_and_continuous_spawns()
	_test_pools_stats_and_elites()
	_test_spawn_ramp_cap_and_formations()
	await _test_pause_freezes_progress_and_spawning()
	await _test_miniboss1_reactor_and_expansion()
	await _test_miniboss2_and_segment3()
	await _test_final_boss_push_pressure_and_defeat()
	_test_victory_and_restart_reset()
	await _test_max_density_performance_smoke()

	_combat.get_tree().paused = false
	_scene.queue_free()
	await process_frame
	print("STAGE_DIRECTOR_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. Opening state, continuous spawning, no old wave fields/UI
# ===========================================================================
func _test_initial_and_continuous_spawns() -> void:
	_fresh_manual("wanderer")
	_check(_sd.state == "segment" and _sd.segment_index == 0 and _near(_sd.progress, 0.0), "opening_enters_segment1_immediately", _sd.room_description())
	_check(_near(_combat.lane_half_width, 6.6, 0.001) and _near(_combat.arena.scale.x, 1.0, 0.001) and _near(_combat._cam_zoom_target, 1.0, 0.001), "opening_arena_width_and_zoom_unchanged")
	var base_pose: Vector3 = _combat._solve_telephoto_pose(1.0, 1.0, 0.0)["pos"]
	_check(_near(float(_combat.camera.position.y), base_pose.y, 0.01) and _near(float(_combat.camera.position.z), base_pose.z, 0.01) and float(_combat.camera.position.y) > 30.0 and _near(float(_combat.camera.rotation.x), deg_to_rad(-52.3), 0.01) and _near(float(_combat.camera.fov), float(_combat.TELEPHOTO_FOV_DEG), 0.01) and float(_combat.camera.fov) < 35.0, "opening_camera_base_pose_telephoto_fov", "cam=(%.2f,%.2f) fov=%.2f" % [_combat.camera.position.y, _combat.camera.position.z, _combat.camera.fov])
	_check(_combat.enemies.is_empty() and _combat.boss_enemy == null, "opening_field_empty_before_first_spawn")
	_check(str(_combat.hud._banner.get("kicker", "")) == "第 1 區段 ／ 共 3 區段" and str(_combat.hud._banner.get("title", "")) == "溺沒之門", "opening_banner_is_segment_not_wave", str(_combat.hud._banner))
	_check(_named("on_segment_started").size() == 1 and int(_named("on_segment_started")[0].payload.index) == 0 and int(_named("on_segment_started")[0].payload.count) == 3, "on_segment_started_event_emitted")
	# Old wave progression state is gone from CombatScene, and old signals never fire.
	var old_fields_gone: bool = _combat.get("wave_active") == null and _combat.get("wave_index") == null and _combat.get("wave_count") == null and _combat.get("spawn_queue") == null and _combat.get("intermission") == null and _combat.get("pending_next") == null
	_check(old_fields_gone, "combat_scene_has_no_old_wave_state_fields")
	_check(_named("on_wave_started").is_empty() and _named("on_wave_cleared").is_empty(), "old_wave_signals_never_emitted")
	_check(str(_combat.hud._stage_status_label(_sd)) == "狩獵中" and _combat.hud._segment_marker_label(0) == "1" and _combat.hud._segment_marker_label(1) == "2" and _combat.hud._segment_marker_label(2) == "終", "hud_reports_segment_hunting_with_m1_m2_f_markers_at_start")
	# Enemies begin spawning continuously from the top, X follows live lane width.
	_events.clear()
	_sd.update(0.95)
	_check(_combat.enemies.size() > 0, "enemies_spawn_without_any_wave_clear", "enemies=%d" % _combat.enemies.size())
	var spawned: Array = _named("on_enemy_spawned")
	var spawn_ok: bool = not spawned.is_empty()
	for ev in spawned:
		var p: Vector2 = ev.payload.get("position", Vector2.ZERO)
		if p.y > -14.0 or absf(p.x) > 6.6 - 0.80:
			spawn_ok = false
	_check(spawn_ok and bool(spawned[0].payload.get("director_spawn", false)), "enemies_spawn_above_field_with_lane_relative_x", "first=%s" % str(spawned[0].payload.get("position", Vector2.ZERO)) if not spawned.is_empty() else "none")
	_check(_near(_sd.progress, 0.95 / 180.0, 0.001), "progress_tracks_battle_time", "progress=%.5f" % _sd.progress)
	# Continuous spawning: ticking more adds more enemies with no clear-all gate.
	var before_n: int = _combat.enemies.size()
	_sd.update(4.0)
	_check(_combat.enemies.size() > before_n and _sd.state == "segment", "spawning_continues_over_time_without_clear", "before=%d after=%d" % [before_n, _combat.enemies.size()])


# ===========================================================================
# 2. Pools, multipliers, elite variants (frozen bodies), mini-boss data
# ===========================================================================
func _sample_pool(seg_idx: int, attempts: int) -> Dictionary:
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	if seg_idx > 0:
		_sd.debug_force_segment(seg_idx, true)
	_sd.set_director_paused(true)  # stop auto progression; call spawn helper directly
	_clear_enemies_quiet()
	var sdef: StageDefinition = Data.run_segment(seg_idx)
	var out := {"ok": true, "detail": "", "kinds": {}, "elites": 0, "elite_affixes": {}, "min_x": 999.0, "max_x": -999.0}
	for i in attempts:
		_sd._spawn_normal(1.0)
		if _combat.enemies.is_empty():
			out.ok = false
			out.detail = "no enemy spawned"
			break
		var e = _combat.enemies[_combat.enemies.size() - 1]
		var base: EnemyDefinition = Data.enemy(str(e.kind))
		out.kinds[str(e.kind)] = int(out.kinds.get(str(e.kind), 0)) + 1
		out.min_x = minf(float(out.min_x), float(e.position.x))
		out.max_x = maxf(float(out.max_x), float(e.position.x))
		if absf(float(e.position.x)) > float(_combat.lane_half_width) - 0.80 + 0.01:
			out.ok = false
			out.detail = "x outside lane: %.2f" % float(e.position.x)
		var exp_hp: float = float(base.hp) * sdef.enemy_hp_multiplier
		var exp_dmg: float = float(base.damage) * sdef.enemy_damage_multiplier
		var exp_spd: float = float(base.speed) * sdef.enemy_speed_multiplier * 0.40  # global enemy speed scale -50%
		if bool(e.is_elite):
			out.elites += 1
			out.elite_affixes[str(e.elite_affix)] = true
			var aff: Dictionary = Data.elite_affix(str(e.elite_affix))
			exp_hp *= sdef.elite_hp_multiplier * float(aff.get("hp_mult", 1.0))
			exp_dmg *= sdef.elite_damage_multiplier * float(aff.get("damage_mult", 1.0))
			exp_spd *= sdef.elite_speed_multiplier * float(aff.get("speed_mult", 1.0))
			if e.bar_color != aff.get("bar_color", e.bar_color):
				out.ok = false
				out.detail = "elite bar colour not applied"
		if not _near(float(e.max_hp), exp_hp, 0.02):
			out.ok = false
			out.detail = "hp %.2f != %.2f kind=%s elite=%s" % [float(e.max_hp), exp_hp, str(e.kind), str(e.is_elite)]
		if not _near(float(e.damage), exp_dmg, 0.02):
			out.ok = false
			out.detail = "damage %.2f != %.2f kind=%s" % [float(e.damage), exp_dmg, str(e.kind)]
		if not _near(float(e.speed), exp_spd, 0.01):
			out.ok = false
			out.detail = "speed %.3f != %.3f kind=%s" % [float(e.speed), exp_spd, str(e.kind)]
		if not _near(float(e.radius), float(base.radius), 0.001) or not _near(float(e.bar_height), float(base.height), 0.001) or not _near(float(e.definition.scale), float(base.scale), 0.001):
			out.ok = false
			out.detail = "body size changed for %s" % str(e.kind)
		_combat.enemies.remove_at(_combat.enemies.size() - 1)
		e.queue_free()
	return out


func _test_pools_stats_and_elites() -> void:
	var s0: Dictionary = _sample_pool(0, 180)
	var s1: Dictionary = _sample_pool(1, 180)
	var s2: Dictionary = _sample_pool(2, 180)
	print("POOL_SAMPLES seg1=%s seg2=%s seg3=%s" % [str(s0.kinds), str(s1.kinds), str(s2.kinds)])
	_check(bool(s0.ok) and bool(s1.ok) and bool(s2.ok), "spawn_stats_multipliers_and_body_sizes_per_segment", "s0=%s s1=%s s2=%s" % [str(s0.detail), str(s1.detail), str(s2.detail)])
	var k0: Dictionary = s0.kinds
	var k1: Dictionary = s1.kinds
	var k2: Dictionary = s2.kinds
	var seg1_ok: bool = k0.size() >= 2 and not k0.has("skitter") and not k0.has("gloamjelly") and not k0.has("sporevent") and not k0.has("brute")
	_check(seg1_ok, "segment1_pool_is_slow_melee_and_light_ranged", str(k0))
	var seg2_ok: bool = k1.has("skitter") and k1.has("thorncast") and k1.has("gloamjelly") and k1.has("sporevent") and k1.has("brute") and k1.has("mireling")
	_check(seg2_ok, "segment2_pool_adds_fast_ranged_splitter_spawner_brute", str(k1))
	var seg3_all: bool = k2.has("mireling") and k2.has("sporeling") and k2.has("skitter") and k2.has("brute") and k2.has("thorncast") and k2.has("gloamjelly") and k2.has("sporevent")
	_check(seg3_all, "segment3_pool_is_full_mix", str(k2))
	_check(int(s1.elites) > 0 and int(s2.elites) > 0 and int(s2.elites) >= int(s0.elites), "elite_variants_spawn_more_in_later_segments", "s0=%d s1=%d s2=%d" % [int(s0.elites), int(s1.elites), int(s2.elites)])
	_check(s0.elite_affixes.keys().size() + s1.elite_affixes.keys().size() + s2.elite_affixes.keys().size() > 0 and (s1.elite_affixes.has("frenzied") or s1.elite_affixes.has("warded")), "elite_affix_variants_use_existing_models", str(s1.elite_affixes))
	# Elite chance values are the requested tunables.
	_check(_near(Data.run_segment(0).elite_chance, 0.02) and _near(Data.run_segment(1).elite_chance, 0.05) and _near(Data.run_segment(2).elite_chance, 0.08), "elite_chance_tunables_002_005_008")
	# Reused-model mini-boss definitions keep exact model body sizes.
	var mb1: Dictionary = Data.miniboss_def("bog_tyrant")
	var mb2: Dictionary = Data.miniboss_def("thorn_oracle")
	var brute_def: EnemyDefinition = Data.enemy("brute")
	var thorn_def: EnemyDefinition = Data.enemy("thorncast")
	_check(_near(float(mb1.radius), float(brute_def.radius)) and _near(float(mb1.height), float(brute_def.height)) and _near(float(mb1.scale), float(brute_def.scale)) and str(mb1.model_id) == "brute", "miniboss1_reuses_brute_model_with_frozen_body")
	_check(_near(float(mb2.radius), float(thorn_def.radius)) and _near(float(mb2.height), float(thorn_def.height)) and _near(float(mb2.scale), float(thorn_def.scale)) and str(mb2.model_id) == "thorncast", "miniboss2_reuses_thorncast_model_with_frozen_body")
	_check(str(mb1.display_name) != str(mb2.display_name) and _near(float(mb1.hp) * float(mb1.hp_multiplier), 680.0) and _near(float(mb2.hp) * float(mb2.hp_multiplier), 816.0) and (mb1.boss_phases[1].shot_pattern.pattern != mb2.boss_phases[1].shot_pattern.pattern), "two_minibosses_have_distinct_names_skills_and_class_hp")


# ===========================================================================
# 3. Spawn ramp, max_alive cap and occasional formations in segment 3
# ===========================================================================
func _test_spawn_ramp_cap_and_formations() -> void:
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_sd.debug_force_segment(2, true)
	_clear_enemies_quiet()
	_sd.formation_timer = 9999.0
	# Early 8s window vs late 8s window (clear enemies so alive cap never limits the sample).
	_events.clear()
	var early: int = 0
	for i in 80:
		_sd.update(0.1)
		early += _named("on_enemy_spawned").size()
		_events.clear()
		for e in _combat.enemies.duplicate():
			e.queue_free()
		_combat.enemies.clear()
	_sd.segment_elapsed = 162.0
	_sd.spawn_timer = 0.0
	_sd.spawn_budget = _sd.definition.spawn_budget_cap
	_sd.formation_timer = 9999.0
	_events.clear()
	var late: int = 0
	for i in 80:
		_sd.update(0.1)
		late += _named("on_enemy_spawned").size()
		_events.clear()
		for e in _combat.enemies.duplicate():
			e.queue_free()
		_combat.enemies.clear()
	_check(early > 0 and late > early + 3, "spawn_intensity_ramps_up_within_segment", "early8s=%d late8s=%d" % [early, late])
	_check(_sd.definition.spawn_interval_end < _sd.definition.spawn_interval_start and _sd.definition.spawn_group_max == 7 and _near(_sd.definition.spawn_budget_per_sec, 4.42), "segment3_spawn_tuning_uses_interval_budget_and_group")
	# max_alive cap at maximum density: no more than 82 normal enemies alive.
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_sd.debug_force_segment(2, true)
	_clear_enemies_quiet()
	_sd.formation_timer = 9999.0
	_sd.segment_elapsed = 100.0
	_sd.spawn_timer = 0.0
	_sd.spawn_budget = _sd.definition.spawn_budget_cap
	_events.clear()
	var peak: int = 0
	var guard: int = 0
	while _sd.state == "segment" and guard < 900:
		guard += 1
		_sd.update(0.1)
		peak = maxi(peak, _combat.get_living_enemy_count())
	_check(peak == 82 and _combat.get_living_enemy_count() <= 82, "segment3_max_alive_cap_is_82", "peak=%d alive=%d steps=%d" % [peak, _combat.get_living_enemy_count(), guard])
	_check(_sd.state == "boss_warning", "segment3_progress_full_enters_final_warning_after_cap_test", _sd.room_description())
	# Occasional line / V / pincer formations.
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_sd.debug_force_segment(2, true)
	_clear_enemies_quiet()
	_sd.spawn_timer = 9999.0
	_sd.spawn_budget = _sd.definition.spawn_budget_cap
	_sd.formation_timer = 0.0
	_events.clear()
	_sd.update(0.05)
	_check(_sd._formation_queue.size() == 9 and _sd.definition.special_formation_interval > 0.0, "segment3_triggers_occasional_special_formation", "queued=%d" % _sd._formation_queue.size())
	_sd.update(1.0)
	var spawned: Array = _named("on_enemy_spawned")
	var forms: Dictionary = {}
	var form_x_ok: bool = true
	for ev in spawned:
		var f: String = str(ev.payload.get("formation", ""))
		if f != "":
			forms[f] = true
		var p: Vector2 = ev.payload.get("position", Vector2.ZERO)
		if absf(p.x) > float(_combat.lane_half_width) - 0.25:
			form_x_ok = false
	_check(spawned.size() == 9 and forms.size() == 1 and (forms.has("line") or forms.has("v") or forms.has("pincer")), "formation_spawns_9_in_line_v_or_pincer", "spawned=%d forms=%s" % [spawned.size(), str(forms.keys())])
	_check(form_x_ok and _sd._formation_queue.is_empty(), "formation_positions_follow_wide_lane_bounds")
	# Segment 1/2 do not schedule special formations.
	_check(_near(Data.run_segment(0).special_formation_interval, 0.0) and _near(Data.run_segment(1).special_formation_interval, 0.0) and _near(Data.run_segment(2).special_formation_interval, 8.5), "special_formations_are_segment3_only")


# ===========================================================================
# 4. Pause / draft / reactor freeze progress and spawn timers
# ===========================================================================
func _test_pause_freezes_progress_and_spawning() -> void:
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_sd.update(2.0)
	var snapshot := func() -> Dictionary:
		return {
			"seg_elapsed": _sd.segment_elapsed, "total_time": _sd.total_run_time,
			"progress": _sd.progress, "time_progress": _sd.time_progress,
			"spawn_timer": _sd.spawn_timer, "spawn_budget": _sd.spawn_budget,
			"formation_timer": _sd.formation_timer, "queue": _sd._formation_queue.size(),
			"enemies": _combat.enemies.size(), "state": _sd.state,
		}
	# --- Level-up draft pauses the tree ---
	var before_draft: Dictionary = snapshot.call()
	var um = _combat.upgrade_manager
	um.add_xp(float(um.xp_to_next) - float(um.xp) + 0.01)
	_check(bool(um.draft_active) and paused, "levelup_opens_draft_and_pauses_tree")
	_sd.update(25.0)
	_sd.update(25.0)
	var during_draft: Dictionary = snapshot.call()
	_check(during_draft == before_draft, "draft_pause_freezes_progress_and_spawn_timers", "%s -> %s" % [str(before_draft), str(during_draft)])
	var close_guard: int = 0
	while bool(um.draft_active) and close_guard < 12:
		close_guard += 1
		um.choose(0)
	await process_frame
	_check(not bool(um.draft_active) and not paused, "draft_closed_and_tree_resumed")
	# --- Fusion Reactor modal pauses the tree ---
	var before_reactor: Dictionary = snapshot.call()
	_check(bool(_combat.fusion_manager.open_reactor()) and paused, "reactor_modal_opens_and_pauses_tree")
	_sd.update(25.0)
	_sd.update(25.0)
	var during_reactor: Dictionary = snapshot.call()
	_check(during_reactor == before_reactor, "reactor_pause_freezes_progress_and_spawn_timers", "%s -> %s" % [str(before_reactor), str(during_reactor)])
	_combat.fusion_manager.close_reactor()
	await process_frame
	_check(not bool(_combat.fusion_manager.reactor_open) and not paused, "reactor_closed_and_tree_resumed")
	# --- Pause menu (ESC/P) pauses the tree ---
	var before_pause: Dictionary = snapshot.call()
	_combat.get_tree().paused = true
	_sd.update(25.0)
	_sd.update(25.0)
	_check(snapshot.call() == before_pause, "pause_menu_freezes_progress_and_spawn_timers")
	_combat.get_tree().paused = false
	# After unpausing, time + spawning continue normally.
	var prog_before: float = _sd.progress
	_sd.update(1.0)
	_check(_sd.progress > prog_before and _sd.total_run_time > float(before_pause.total_time), "director_resumes_after_pause", "progress %.4f -> %.4f" % [prog_before, _sd.progress])


# ===========================================================================
# 5. Segment 1 end -> warning -> BOG TYRANT -> reactor drop -> 2s expansion -> segment 2
# ===========================================================================
func _test_miniboss1_reactor_and_expansion() -> void:
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_clear_enemies_quiet()
	_sd.update(0.95)
	var survivors: int = _combat.enemies.size()
	_check(survivors > 0, "segment1_has_live_enemies_before_boss_warning")
	_sd.segment_elapsed = _sd.definition.segment_duration - 0.05
	_events.clear()
	_sd.update(0.1)
	_check(_sd.state == "boss_warning" and _near(_sd.progress, 1.0) and _combat.boss_enemy == null and _combat.enemies.size() >= survivors, "segment1_end_enters_warning_without_clearing_enemies", _sd.room_description())
	_check(_named("on_segment_completed").size() == 1 and _named("on_boss_warning").size() == 1 and not bool(_named("on_boss_warning")[0].payload.is_final), "segment_completed_and_warning_events")
	_check(_named("on_arena_expand_started").size() == 1 and _named("on_arena_expanded").is_empty(), "preboss_expansion_starts_with_warning", "started=%d" % _named("on_arena_expand_started").size())
	_check(str(_combat.hud._banner.get("kicker", "")).contains("警告") and str(_combat.hud._banner.get("kicker", "")).contains("小首領") and str(_combat.hud._banner.get("title", "")) == "BOG TYRANT", "miniboss1_warning_banner", str(_combat.hud._banner))
	_check(str(_combat.hud._stage_status_label(_sd)) == "首領警報" and _sd.get_warning_time_left() > 2.0, "hud_warning_state_and_countdown", "%.2f" % _sd.get_warning_time_left())
	# Normal spawning stops during warning.
	var n_before_warning: int = _combat.enemies.size()
	_sd.update(1.0)
	_check(_combat.enemies.size() == n_before_warning and _sd.state == "boss_warning", "normal_spawn_paused_during_boss_warning", "before=%d after=%d" % [n_before_warning, _combat.enemies.size()])
	_check(_sd.arena_multiplier > 1.0 and _sd.arena_multiplier < 1.285714 and _sd.arena_half_width > 6.6 and _sd.arena_half_width < 8.485714, "preboss_expansion_is_smooth_midway_at_1s", "mult=%.3f half=%.3f" % [_sd.arena_multiplier, _sd.arena_half_width])
	_check(_near(float(_combat.arena.scale.x), _sd.arena_multiplier, 0.0005) and _near(float(_combat.lane_half_width), _sd.arena_half_width, 0.001) and _combat._cam_zoom_target > 1.01 and _combat._cam_zoom_target < 1.21, "arena_walls_player_range_camera_follow_live_preboss_width", "scale=%.3f half=%.3f zoomT=%.3f" % [_combat.arena.scale.x, _combat.lane_half_width, _combat._cam_zoom_target])
	_check(_named("on_arena_expanded").is_empty(), "arena_not_expanded_before_two_seconds")
	_sd.update(_sd.definition.boss_warning_duration - 1.0 + 0.05)
	_check(_named("on_arena_expanded").size() == 1 and _near(_sd.arena_multiplier, 1.285714, 0.001) and _near(_combat.lane_half_width, 8.485714, 0.001) and _near(float(_combat.arena.scale.x), 1.285714, 0.001) and _near(_combat._cam_zoom_target, 1.22, 0.001), "arena_reaches_9_7_before_miniboss_spawns", "half=%.3f zoomT=%.3f" % [_combat.lane_half_width, _combat._cam_zoom_target])
	var boss = _combat.boss_enemy
	_check(_sd.state == "miniboss" and boss != null and str(boss.kind) == "bog_tyrant" and str(boss.display_name) == "BOG TYRANT" and bool(boss.is_boss), "miniboss1_spawns_at_segment1_end")
	_check(boss != null and int(boss.boss_phase_count) == 2 and boss.definition.model_id == "brute" and _near(float(boss.radius), 0.90) and _near(float(boss.bar_height), 3.15) and _near(float(boss.max_hp), 680.0) and boss.footprint_tiles == Vector2i(3, 2) and boss.size_class == "MINIBOSS", "miniboss1_class_stats_phases_and_footprint")
	_check(boss != null and str(boss.definition.boss_phases[0].shot_pattern.pattern) == "fan" and int(boss.definition.boss_phases[0].shot_pattern.count) == 3 and str(boss.definition.boss_phases[1].enter_summon.kind) == "mireling", "miniboss1_uses_custom_fan_and_summon_skill_params")
	_check(_named("on_miniboss_spawned").size() == 1 and _named("on_boss_spawned").size() == 1 and _combat.boss_enemy == boss and _sd.boss_enemy == boss, "miniboss1_spawn_events_and_boss_refs")
	_check(str(_combat.hud._stage_status_label(_sd)) == "小首領", "hud_shows_miniboss_state")
	# During mini-boss: lower alive cap and roughly half normal spawn rate.
	var normal_interval: float = _sd._spawn_interval(1.0, false)
	var boss_interval: float = _sd._spawn_interval(1.0, true)
	_check(_near(boss_interval, normal_interval * 2.0, 0.001) and _sd.get_live_alive_cap() == 17 and _sd.definition.miniboss_max_alive == 17 and int(_sd.get_live_alive_cap()) < _sd.definition.max_alive_enemies, "miniboss_lowers_spawn_rate_to_half_and_caps_alive_at_17", "normal_int=%.3f boss_int=%.3f cap=%d" % [normal_interval, boss_interval, _sd.get_live_alive_cap()])
	_sd.update(25.0)
	_check(_combat.get_living_enemy_count() <= 10 and _combat.enemies.size() <= 10 and _combat.get_living_enemy_count() >= 6, "miniboss_normal_spawns_respect_reduced_cap", "alive=%d" % _combat.get_living_enemy_count())
	# Mini-boss defeat: reactor drop + respire; the arena already widened before the boss.
	_events.clear()
	var surviving_adds: Array = _combat.enemies.duplicate()
	_lethal(boss)
	_check(_sd.state == "expanding" and _sd.reactor_drop_pending and _combat._reactor_drop_node != null and is_instance_valid(_combat._reactor_drop_node), "miniboss1_death_drops_reactor_and_starts_respite", "state=%s drop=%s" % [_sd.state, str(_combat._reactor_drop_node != null)])
	_check(_named("on_miniboss_defeated").size() == 1 and bool(_named("on_miniboss_defeated")[0].payload.reactor_dropped) and _named("on_boss_respite_started").size() == 1 and _named("on_arena_expand_started").is_empty(), "miniboss1_defeat_reactor_and_respite_events")
	_check(str(_combat.hud._banner.get("kicker", "")) == "小首領倒下", "miniboss1_down_banner", str(_combat.hud._banner))
	_check(_sd.boss_enemy == null and _combat.boss_enemy == null and str(_combat.hud._stage_status_label(_sd)) == "喘息中", "hud_reports_respite_after_miniboss")
	# Respire (2.2s): no extra widening, no normal spawns, player bounds use the widened arena.
	_events.clear()
	_sd.update(1.0)
	_check(_sd.state == "expanding" and _near(_sd.arena_multiplier, 1.285714, 0.001) and _near(_sd.arena_half_width, 8.485714, 0.001), "respite_keeps_preboss_widened_arena", "mult=%.3f half=%.3f" % [_sd.arena_multiplier, _sd.arena_half_width])
	_check(_near(float(_combat.arena.scale.x), 1.285714, 0.0005) and _near(float(_combat.lane_half_width), 8.485714, 0.001) and _near(_combat._cam_zoom_target, 1.22, 0.001), "arena_walls_player_range_camera_hold_widened_values", "scale=%.3f half=%.3f zoomT=%.3f" % [_combat.arena.scale.x, _combat.lane_half_width, _combat._cam_zoom_target])
	_check(_named("on_enemy_spawned").is_empty(), "normal_spawning_suppressed_during_respite")
	_check(_named("on_arena_expand_started").is_empty() and _named("on_arena_expanded").is_empty(), "respite_emits_no_extra_expansion_events")
	# Player cannot leave the widened boundary; old enemies remain inside.
	_player.position = Vector3(99.0, 0.0, 3.0)
	_player.process_input(0.0, _combat.get_lane_half_width())
	_check(_near(float(_player.position.x), _combat.lane_half_width - float(Data.PLAYER_WALL_MARGIN), 0.02), "player_x_clamped_to_live_widened_bound", "x=%.2f half=%.2f" % [_player.position.x, _combat.lane_half_width])
	_player.position = Vector3(0.0, 0.0, 3.0)
	var adds_inside: bool = true
	for e in surviving_adds:
		if e != null and is_instance_valid(e) and absf(float(e.position.x)) > float(_combat.lane_half_width):
			adds_inside = false
	_check(adds_inside, "existing_enemies_inside_preboss_widened_walls")
	_sd.update(_sd.definition.respite_duration - 1.0 - 0.15)
	_check(_sd.state == "expanding" and _named("on_enemy_spawned").is_empty(), "respite_keeps_spawning_suppressed_until_2_2s_total")
	# Finish transition: segment 2 + Fusion Reactor modal from the guaranteed drop.
	_events.clear()
	_sd.update(0.2)
	_check(_sd.state == "segment" and _sd.segment_index == 1 and _sd.definition.title == "裂生之花" and _near(_sd.progress, 0.0), "transition_enters_segment2", _sd.room_description())
	_check(paused and bool(_combat.fusion_manager.reactor_open) and not _sd.reactor_drop_pending and not _sd.reactor_drop_ready_to_collect and _sd.reactor_collect_count == 1 and _combat._reactor_drop_node == null, "guaranteed_reactor_drop_opens_existing_fusion_modal", "paused=%s reactor=%s collected=%d" % [str(paused), str(_combat.fusion_manager.reactor_open), _sd.reactor_collect_count])
	_check(_named("on_reactor_collected").size() == 1 and _named("on_segment_started").size() == 1 and int(_named("on_segment_started")[0].payload.index) == 1 and str(_combat.hud._stage_status_label(_sd)) == "狩獵中", "segment2_start_event_and_hud_resume")
	# Close release modal; controls/spawns resume in widened segment 2.
	_combat.fusion_manager.close_reactor()
	await process_frame
	_check(not paused and not bool(_combat.fusion_manager.reactor_open), "segment2_reactor_modal_closes_cleanly")
	_events.clear()
	_sd.update(0.8)
	_check(_sd.progress > 0.0 and _combat.get_living_enemy_count() >= 1 and _named("on_enemy_spawned").size() >= 1, "segment2_progress_and_spawns_resume_after_modal", "progress=%.4f enemies=%d" % [_sd.progress, _combat.get_living_enemy_count()])


# ===========================================================================
# 6. Mini-boss 2 (THORN ORACLE) -> second expansion -> segment 3
# ===========================================================================
func _test_miniboss2_and_segment3() -> void:
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_sd.debug_force_segment(1, true)
	_clear_enemies_quiet()
	_check(_near(_combat.lane_half_width, 8.485714, 0.001) and _near(float(_combat.arena.scale.x), 1.285714, 0.001) and _near(float(_sd.definition.camera_zoom), 1.22), "segment2_starts_at_9_7_width_and_zoom_1_22")
	_events.clear()
	_check(bool(_sd.debug_summon_boss()) and _sd.state == "miniboss", "segment2_boss_summon_enters_miniboss")
	_check(_near(_sd.arena_multiplier, 1.571429, 0.001) and _near(_combat.lane_half_width, 10.371429, 0.001) and _near(float(_combat.arena.scale.x), 1.571429, 0.001) and _near(float(_combat._cam_zoom_target), 1.30, 0.001), "second_preboss_widening_reaches_11_7_before_boss", "half=%.3f zoomT=%.3f" % [_combat.lane_half_width, _combat._cam_zoom_target])
	var boss = _combat.boss_enemy
	_check(boss != null and str(boss.kind) == "thorn_oracle" and str(boss.display_name) == "THORN ORACLE" and bool(boss.is_boss) and int(boss.boss_phase_count) == 2, "segment2_miniboss_is_thorn_oracle")
	_check(boss != null and _near(float(boss.max_hp), 816.0) and _near(float(boss.radius), 0.64) and _near(float(boss.bar_height), 2.45) and _near(float(boss.definition.scale), 1.16) and boss.definition.model_id == "thorncast" and boss.footprint_tiles == Vector2i(4, 2) and boss.size_class == "MINIBOSS", "thorn_oracle_class_stats_and_footprint")
	_check(boss != null and str(boss.definition.boss_phases[1].shot_pattern.pattern) == "ring" and int(boss.definition.boss_phases[1].shot_pattern.count) == 10 and str(boss.definition.boss_phases[1].enter_summon.kind) == "skitter", "thorn_oracle_custom_ring_and_summon_skills")
	_check(boss != null and boss.bar_color != Color("#7dffb0") and boss.definition.boss_phases[0].shot_pattern.color != Data.miniboss_def("bog_tyrant").boss_phases[0].shot_pattern.color, "second_miniboss_has_distinct_colors")
	_check(_named("on_arena_expand_started").size() == 1 and _near(float(_named("on_arena_expand_started")[0].payload.from_multiplier), 1.285714, 0.001) and _near(float(_named("on_arena_expand_started")[0].payload.to_multiplier), 1.571429, 0.001) and _named("on_arena_expanded").size() == 1, "second_expansion_events_fire_before_boss")
	_events.clear()
	_lethal(boss)
	_check(_sd.state == "expanding" and _sd.reactor_drop_pending and _combat._reactor_drop_node != null and _named("on_miniboss_defeated").size() == 1 and _named("on_boss_respite_started").size() == 1 and _named("on_arena_expand_started").is_empty(), "miniboss2_death_drops_reactor_and_starts_respite")
	_sd.update(_sd.definition.respite_duration + 0.15)
	_check(_sd.state == "segment" and _sd.segment_index == 2 and _near(_sd.arena_multiplier, 1.571429, 0.001) and _near(_combat.lane_half_width, 10.371429, 0.001) and _near(float(_combat.arena.scale.x), 1.571429, 0.001) and _near(float(_combat._cam_zoom_target), 1.30, 0.001), "second_preboss_width_enters_segment3", "half=%.3f zoomT=%.3f" % [_combat.lane_half_width, _combat._cam_zoom_target])
	_check(paused and bool(_combat.fusion_manager.reactor_open) and _sd.reactor_collect_count == 1 and _named("on_reactor_collected").size() == 1 and _named("on_arena_expand_started").is_empty(), "miniboss2_reactor_guaranteed_again_and_events", "paused=%s reactor=%s collected=%d" % [str(paused), str(_combat.fusion_manager.reactor_open), _sd.reactor_collect_count])
	_check(_named("on_arena_expanded").is_empty(), "miniboss2_respite_emits_no_expansion_event")
	_combat.fusion_manager.close_reactor()
	await process_frame
	_check(not paused and not bool(_combat.fusion_manager.reactor_open), "segment3_reactor_modal_closes_cleanly")


# ===========================================================================
# 7. Final boss warning, no normal spawns, push, shrinking space, pressure, defeat
# ===========================================================================
func _test_final_boss_push_pressure_and_defeat() -> void:
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_sd.debug_force_segment(2, true)
	_clear_enemies_quiet()
	_player.debug_invincible = true
	_sd.segment_elapsed = _sd.definition.segment_duration - 0.05
	_events.clear()
	_sd.update(0.1)
	_check(_sd.state == "boss_warning" and _near(_sd.progress, 1.0) and _combat.boss_enemy == null, "segment3_progress_full_enters_final_warning")
	_check(_named("on_boss_warning").size() == 1 and bool(_named("on_boss_warning")[0].payload.is_final) and str(_named("on_boss_warning")[0].payload.boss_name) == "GRAVEMAW", "final_warning_event")
	_check(str(_combat.hud._banner.get("kicker", "")).contains("警告") and str(_combat.hud._banner.get("kicker", "")).contains("最終首領") and str(_combat.hud._banner.get("title", "")) == "GRAVEMAW" and str(_combat.hud._stage_status_label(_sd)) == "首領警報", "final_boss_warning_banner_and_hud", str(_combat.hud._banner))
	var n_warn: int = _combat.enemies.size()
	_sd.update(1.0)
	_check(_combat.enemies.size() == n_warn and _sd.state == "boss_warning", "normal_spawns_stopped_before_final_boss")
	_sd.update(_sd.definition.boss_warning_duration - 1.0 + 0.05)
	var fb = _combat.boss_enemy
	_check(_sd.state == "final_boss" and fb != null and str(fb.kind) == "gravemaw" and bool(fb.is_boss) and bool(fb.push_boss), "final_boss_spawns_with_push_mode")
	_check(fb != null and _near(float(fb.max_hp), 408.0 * 2.4, 0.05) and _near(float(fb.damage), 20.0 * 1.5, 0.05) and _near(float(fb.speed), 0.68 * 1.16 * 0.40, 0.01) and _near(float(fb.radius), 1.18) and _near(float(fb.bar_height), 4.85) and _near(float(fb.definition.scale), 1.05), "final_boss_uses_segment3_multipliers_and_frozen_body")
	_check(fb != null and _near(float(fb.push_speed), 0.22, 0.001) and _near(float(fb.push_track_speed), 0.16, 0.001) and _near(float(fb.push_limit_z), 3.4, 0.001) and _near(float(fb.position.z), _sd.definition.boss_spawn_z, 0.01), "boss_push_speed_and_limit_come_from_stage_definition")
	_check(_named("on_final_boss_spawned").size() == 1 and _combat.boss_enemy == fb and _sd.boss_is_final and _sd.get_live_alive_cap() == 0, "final_boss_event_and_normal_spawn_cap_zero")
	_check(str(_combat.hud._stage_status_label(_sd)) == "最終首領" and _combat._pressure_line.visible and not _sd.pressure_started, "hud_final_boss_and_pressure_line_visible")
	# Boss pushes slowly toward the player; player's usable Z shrinks in sync.
	var base_min_z: float = float(Data.PLAYER_ZONE_MIN_Z)
	_check(_near(float(_combat.get_player_min_z()), base_min_z, 0.001), "player_min_z_starts_at_base_before_push")
	_events.clear()
	var guard: int = 0
	var mid_checked: bool = false
	var monotonic_ok: bool = true
	var prev_min_z: float = base_min_z
	while float(fb.position.z) < float(fb.push_limit_z) - 0.01 and guard < 500:
		guard += 1
		fb._process_push_boss(0.2, fb._phase_def())
		_sd.update(0.2)
		var cur_min: float = float(_combat.get_player_min_z())
		if cur_min < prev_min_z - 0.0001:
			monotonic_ok = false
		prev_min_z = cur_min
		if not mid_checked and float(fb.position.z) > -5.0:
			mid_checked = true
			_check(cur_min > base_min_z and _near(cur_min, clampf(float(fb.position.z) + float(_sd.definition.boss_pressure_clearance), base_min_z, float(Data.PLAYER_ZONE_MAX_Z) - 0.35), 0.001), "player_space_shrinks_with_boss_push", "boss_z=%.2f min_z=%.2f" % [fb.position.z, cur_min])
			_check(_combat._pressure_line.visible and _near(float(_combat._pressure_line.position.z), cur_min, 0.01) and _combat._pressure_ratio > 0.1 and _combat._pressure_ratio < 0.95, "pressure_line_and_camera_feedback_track_boss_push", "ratio=%.2f line_z=%.2f" % [_combat._pressure_ratio, _combat._pressure_line.position.z])
	_check(guard < 500 and float(fb.position.z) >= float(fb.push_limit_z) - 0.05 and mid_checked and monotonic_ok, "boss_pushes_to_lowest_limit_smoothly", "z=%.2f steps=%d" % [fb.position.z, guard])
	_check(_events.filter(func(ev): return ev.id == "on_enemy_spawned" and bool(ev.payload.get("director_spawn", false))).is_empty(), "no_continuous_normal_spawns_during_final_boss")
	_check(not _sd.pressure_started and _near(float(_combat.get_player_min_z()), 5.55, 0.02), "player_space_squeezed_before_pressure_damage", "min_z=%.2f" % _combat.get_player_min_z())
	# Reaching lowest limit: grace warning, then pressure DoT begins.
	_events.clear()
	_sd.update(0.6)
	_check(not _sd.pressure_started and _player.hp == _player.max_hp, "pressure_has_grace_warning_before_damage", "hp=%.1f" % _player.hp)
	_sd.update(0.7)
	_check(_sd.pressure_started and _named("on_final_pressure_started").size() == 1 and str(_combat.hud._stage_status_label(_sd)) == "重壓中！" and str(_combat.hud._banner.get("kicker", "")) == "通道步步進逼", "pressure_starts_with_warning_banner_and_hud", str(_combat.hud._banner))
	_check(str(_combat.hud._banner.get("title", "")) == "壓迫傷害" and float(_sd.definition.boss_pressure_tick_damage) > 0.0, "pressure_warning_names_continuous_damage")
	# Player clamped to squeezed zone.
	_player.position = Vector3(0.0, 0.0, base_min_z)
	_player.process_input(0.0, _combat.get_lane_half_width())
	_check(_near(float(_player.position.z), _combat.get_player_min_z(), 0.02) and float(_player.position.z) > base_min_z, "player_z_clamped_by_pressure_zone", "player_z=%.2f min_z=%.2f" % [_player.position.z, _combat.get_player_min_z()])
	# Camera pushed back/tilted while pressure active.
	_combat._update_camera(0.5)
	var zoom_pose: Vector3 = _combat._solve_telephoto_pose(1.30, 1.0, 0.0)["pos"]
	_check(float(_combat.camera.position.y) > zoom_pose.y + 0.2 and float(_combat.camera.rotation.x) < float(_combat._base_cam_rot.x) - 0.01 and _near(float(_combat.camera.fov), float(_combat.TELEPHOTO_FOV_DEG), 0.05), "camera_pushed_back_and_tilted_under_pressure", "cam_y=%.2f rot_x=%.3f fov=%.2f" % [_combat.camera.position.y, _combat.camera.rotation.x, _combat.camera.fov])
	# Continuous pressure ticks (normal damage path; not instant death).
	_player.debug_invincible = false
	_combat.debug_invincible = false
	_player.hp = 100.0
	_player.invuln = 0.0
	_events.clear()
	_sd.update(0.71)
	var hp_after_one: float = float(_player.hp)
	_check(hp_after_one < 100.0 and hp_after_one > 70.0 and _named("on_player_damaged").size() == 1 and str(_named("on_player_damaged")[0].payload.damage_info.source) == "final_pressure", "pressure_deals_periodic_damage_not_instant_death", "hp=%.1f" % hp_after_one)
	_player.invuln = 0.0
	_sd.update(0.71)
	var hp_after_two: float = float(_player.hp)
	_check(hp_after_two < hp_after_one and hp_after_two > 0.0, "pressure_damage_continues_over_time", "hp %.1f -> %.1f" % [hp_after_one, hp_after_two])
	# Letting pressure kill the player correctly enters defeat settlement.
	_player.hp = 3.0
	_player.invuln = 0.0
	_events.clear()
	_sd.update(0.71)
	_check(str(_combat.state) == "game_over" and _sd.state == "defeat" and not bool(_player.alive), "pressure_kill_triggers_game_over_flow")
	var stl: Dictionary = _combat.last_settlement
	_check(str(stl.get("result", "")) == "game_over" and int(stl.get("segment_reached", -1)) == 3 and int(stl.get("segment_count", -1)) == 3 and int(stl.get("wave_reached", -1)) == 3, "mid_run_or_pressure_death_enters_defeat_settlement", str(stl.get("result", "")))
	_check(str(_combat.hud._stage_status_label(_sd)) == "已敗北" and not _combat._pressure_line.visible and not _sd.pressure_started, "defeat_hides_pressure_and_sets_hud")
	_check(_named("on_run_settled").size() == 1, "defeat_settlement_event_once")
	# No spawning / progression after defeat.
	var prog_before: float = _sd.progress
	var n_before: int = _combat.enemies.size()
	_sd.update(10.0)
	_check(_near(_sd.progress, prog_before, 0.0001) and _combat.enemies.size() == n_before and _sd.state == "defeat", "defeat_stops_progress_and_spawning")


# ===========================================================================
# 8. Final boss death -> victory; restart resets segment/progress/width/strength
# ===========================================================================
func _test_victory_and_restart_reset() -> void:
	_fresh_manual("wanderer")
	_sd.spawn_fx_enabled = false
	_sd.debug_force_segment(2, true)
	_clear_enemies_quiet()
	_player.debug_invincible = true
	_check(bool(_sd.debug_summon_boss()) and _sd.state == "final_boss" and _combat.boss_enemy != null, "segment3_debug_summons_final_boss")
	var fb = _combat.boss_enemy
	var kills_before: int = int(_combat.kills)
	_events.clear()
	_lethal(fb)
	_check(str(_combat.state) == "victory" and _sd.state == "victory" and int(_combat.kills) == kills_before + 1, "final_boss_death_enters_victory")
	var vs: Dictionary = _combat.last_settlement
	_check(str(vs.get("result", "")) == "victory" and int(vs.get("segment_reached", -1)) == 3 and int(vs.get("segment_count", -1)) == 3 and int(_combat.best_stage) == 3, "victory_uses_existing_settlement_with_3_segments", str(vs.get("result", "")))
	_check(_named("on_stage_cleared").size() == 1 and _named("on_run_settled").size() == 1 and int(vs.get("score", 0)) > 0, "stage_cleared_and_run_settled_events")
	_check(_sd.get_live_alive_cap() == 0 and not _combat._pressure_line.visible, "victory_stops_pressure_and_spawns")
	# Restart from victory resets everything (fresh run through start_run).
	_combat.start_run("wanderer")
	_combat.set_process(false)
	_player.set_process(false)
	_sd = _combat.stage_director
	_events.clear()
	_check(_sd.state == "segment" and _sd.segment_index == 0 and _near(_sd.progress, 0.0) and _near(_sd.time_progress, 0.0) and _near(_sd.kill_progress_bonus, 0.0) and _near(_sd.segment_elapsed, 0.0) and _near(_sd.total_run_time, 0.0), "restart_resets_director_state_progress_and_counters")
	_check(_near(_sd.arena_multiplier, 1.0, 0.001) and _near(_sd.arena_half_width, 6.6, 0.001) and _near(_combat.lane_half_width, 6.6, 0.001) and _near(_combat.arena.scale.x, 1.0, 0.001), "restart_restores_segment1_arena_width")
	var base_pose_restart: Vector3 = _combat._solve_telephoto_pose(1.0, 1.0, 0.0)["pos"]
	_check(_near(_combat._cam_zoom_target, 1.0, 0.001) and _near(_combat._cam_zoom, 1.0, 0.001) and _near(float(_combat.camera.position.y), base_pose_restart.y, 0.02) and _near(float(_combat.camera.position.z), base_pose_restart.z, 0.02) and _near(float(_combat.camera.fov), float(_combat.TELEPHOTO_FOV_DEG), 0.02), "restart_restores_camera_framing")
	_check(_combat.enemies.is_empty() and _combat.boss_enemy == null and _sd.boss_enemy == null and not _sd.boss_spawned and _sd.boss_is_final == false, "restart_clears_enemies_and_boss_state")
	_check(_near(float(_combat.get_player_min_z()), float(Data.PLAYER_ZONE_MIN_Z), 0.001) and not _sd.pressure_started and not _combat._pressure_line.visible and not _sd.reactor_drop_pending and not _sd.reactor_drop_ready_to_collect and _sd._formation_queue.is_empty(), "restart_resets_pressure_reactor_and_spawn_queues")
	_check(_combat.score == 0 and _near(_combat.elapsed, 0.0) and _combat.kills == 0 and _combat.last_settlement.is_empty() and not bool(_combat._end_saved) and _near(float(_player.hp), float(_player.max_hp)), "restart_resets_score_run_tally_and_settlement")
	_check(_near(_sd.definition.enemy_hp_multiplier, 1.0) and _near(_sd.definition.enemy_speed_multiplier, 1.0) and _near(_sd.definition.elite_chance, 0.02) and _combat._reactor_drop_node == null, "restart_restores_segment1_enemy_strength_and_clears_drop")
	# Also reset after having expanded (simulating restart mid/late run).
	_sd.debug_force_segment(2, true)
	_check(_near(_combat.lane_half_width, 10.371429, 0.001) and _near(float(_combat.arena.scale.x), 1.571429, 0.001), "debug_force_segment3_sets_width_for_restart_test")
	_combat.start_run("wanderer")
	_sd = _combat.stage_director
	_check(_sd.state == "segment" and _sd.segment_index == 0 and _near(_combat.lane_half_width, 6.6, 0.001) and _near(float(_combat.arena.scale.x), 1.0, 0.001) and _near(_combat._cam_zoom_target, 1.0, 0.001), "restart_from_segment3_restores_width_and_zoom")


# ===========================================================================
# 9. Max-density performance smoke (real frames, 47+ enemies in segment 3)
# ===========================================================================
func _test_max_density_performance_smoke() -> void:
	_fresh_manual("wanderer")
	_combat.set_process(true)
	_player.set_process(true)
	_player.debug_invincible = true
	_combat.ball_pool.enabled = true
	_sd.spawn_fx_enabled = false
	_sd.debug_force_segment(2, true)
	_sd.set_director_paused(false)
	_clear_enemies_quiet()
	for i in 80:
		var x: float = -10.2 + fmod(float(i) * 1.73, 20.4)
		var z: float = -6.0 + fmod(float(i) * 2.37, 11.5)
		_combat._spawn_enemy("mireling", x, z, {"with_fx": false, "hp": 600.0, "damage_mult": 0.0})
	_sd.segment_elapsed = 132.0
	_sd.spawn_timer = 0.0
	_sd.spawn_budget = _sd.definition.spawn_budget_cap
	await process_frame  # warm-up frame (shader/FX caches)
	var prog_before: float = _sd.progress
	var times: Array[float] = []
	for i in 240:
		var t0: int = Time.get_ticks_usec()
		await process_frame
		times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	var total_ms: float = 0.0
	var max_ms: float = 0.0
	for ms in times:
		total_ms += ms
		max_ms = maxf(max_ms, ms)
	var avg_ms: float = total_ms / float(maxi(1, times.size()))
	var alive_now: int = _combat.get_living_enemy_count()
	var director_spawned: int = 0
	for e in _combat.enemies:
		if e != null and is_instance_valid(e) and bool(e.get_meta("director_spawn", false)):
			director_spawned += 1
	print("PERF_SMOKE frames=%d avg_cpu_frame_ms=%.2f max_frame_ms=%.2f alive=%d director_spawned=%d progress=%.3f->%.3f state=%s" % [times.size(), avg_ms, max_ms, alive_now, director_spawned, prog_before, _sd.progress, _sd.state])
	_check(alive_now >= 68 and alive_now <= 96 and director_spawned <= 82, "segment3_max_density_holds_near_82_cap", "alive=%d director=%d" % [alive_now, director_spawned])
	_check(float(_sd.progress) > prog_before + 0.005 and _sd.state == "segment", "segment3_progress_advances_under_load", "progress=%.4f" % _sd.progress)
	_check(avg_ms < 40.0 and max_ms < 400.0, "segment3_max_density_frame_time_playable", "avg=%.2fms max=%.2fms" % [avg_ms, max_ms])
	_combat.set_process(false)
