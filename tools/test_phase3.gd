extends SceneTree
## Phase 3 gate test: EnemyDefinition catalog, FormationSpawner layouts, StageDirector
## 6-stage queues, arena growth + camera framing, ranged/projectile enemies, splitter,
## spawner, 3-phase boss, unified DamageInfo for melee/Nova and continuous segment flow.
## Targeted logic tests only (no full-run bot).

const Data = preload("res://scripts/combat/combat_data.gd")
const Formation = preload("res://scripts/combat/formation_spawner.gd")

var _scene
var _combat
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
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _near(a: float, b: float, eps: float = 0.004) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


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
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_combat.drop_manager.clear()


func _free_enemy(e) -> void:
	if e == null:
		return
	_combat.enemies.erase(e)
	e.queue_free()


func _spawn_manual(kind: String, x: float, z: float, opts: Dictionary = {}):
	var e = _combat._spawn_enemy(kind, x, z, opts)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
	return e


func _disable_ai() -> void:
	for e in _combat.enemies:
		if e != null and is_instance_valid(e):
			e.set_process(false)


func _info(base: float, mult: float = 1.0, source: String = "test") -> Dictionary:
	return _combat.events.make_damage({
		"source": source, "base_damage": base, "multiplier": mult,
		"tags": [], "status_effects": [], "aoe_radius": 0.0,
		"knockback": Vector2.ZERO, "origin": Vector2.ZERO,
	})


func _run() -> void:
	Engine.time_scale = 2.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_player = _combat.player
	_combat.events.triggered.connect(func(id, payload): _events.append({"id": id, "payload": payload}))
	_combat.events.allow_random_crits = false
	_fresh()

	_test_enemy_definitions()
	_test_formations()
	_test_stage_framing()
	_test_ranged_and_projectiles()
	_test_splitter()
	_test_spawner()
	_test_boss_phases()
	_test_melee_and_nova_damage_info()
	await _test_live_ai_smoke()
	_test_segment_flow_and_victory()

	_combat.get_tree().paused = false
	_combat.projectiles.clear()
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_combat.queue_free()
	print("PHASE3_RESULT pass=%d fail=%d" % [_pass, _fail])
	Engine.time_scale = 1.0
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. EnemyDefinition catalog
# ===========================================================================
func _test_enemy_definitions() -> void:
	var ids: Array = Data.enemy_ids()
	_check(ids.size() == 9, "enemy_catalog_has_9_definitions", str(ids))
	_check(ids.has("thorncast") and ids.has("gloamjelly") and ids.has("motejelly") and ids.has("sporevent") and ids.has("sporeling") and ids.has("gravemaw"), "enemy_catalog_contains_new_archetypes")
	var all_are_defs: bool = true
	for id in ids:
		var e: EnemyDefinition = Data.enemy(str(id))
		if e == null or e.id != str(id) or e.hp <= 0.0 or e.speed <= 0.0 or e.radius <= 0.0 or e.xp <= 0 or e.score <= 0:
			all_are_defs = false
		if int(Data.xp_for_enemy(str(id))) != e.xp:
			all_are_defs = false
	_check(all_are_defs, "all_enemy_definitions_valid_and_xp_matches")
	_check(Data.enemy("mireling") is EnemyDefinition and Data.has_enemy("nope") == false, "enemy_definition_typed_lookup")
	# Legacy values preserved
	var mir: EnemyDefinition = Data.enemy("mireling")
	var sk: EnemyDefinition = Data.enemy("skitter")
	var br: EnemyDefinition = Data.enemy("brute")
	_check(_near(mir.hp, 34.0) and _near(mir.damage, 6.0) and _near(mir.speed, 1.12) and mir.score == 10 and mir.xp == 4 and mir.ai == "melee", "mireling_definition_legacy_values")
	_check(_near(sk.hp, 34.0) and _near(sk.base_hp, 34.0) and _near(sk.hp_multiplier, 1.0) and _near(sk.damage, 5.0) and sk.xp == 5 and sk.ai == "melee", "skitter_definition_class_hp_values")
	_check(_near(br.hp, 68.0) and _near(br.base_hp, 34.0) and _near(br.hp_multiplier, 2.0) and _near(br.damage, 13.0) and br.xp == 12 and _near(br.kb_resist, 0.5), "brute_definition_class_hp_values")
	# New archetypes
	var th: EnemyDefinition = Data.enemy("thorncast")
	_check(th.ai == "ranged" and th.attack_range > 5.0 and th.ranged.has("pattern") and int(th.ranged.pattern.count) == 1, "thorncast_ranged_definition", "range=%.1f" % th.attack_range)
	var gj: EnemyDefinition = Data.enemy("gloamjelly")
	_check(gj.split.get("kind", "") == "motejelly" and int(gj.split.get("count", 0)) == 2 and _near(float(gj.split.get("hp_mult", 0.0)), 0.70), "gloamjelly_split_definition", str(gj.split))
	_check(Data.enemy("motejelly").split.is_empty(), "motejelly_does_not_resplit")
	var sp: EnemyDefinition = Data.enemy("sporevent")
	_check(sp.ai == "spawner" and sp.spawner.get("kind", "") == "sporeling" and int(sp.spawner.get("cap", 0)) == 4 and int(sp.spawner.get("max_total", 0)) == 10, "sporevent_spawner_definition", str(sp.spawner))
	var sl: EnemyDefinition = Data.enemy("sporeling")
	_check(sl.ai == "melee" and _near(sl.hp, 34.0, 0.01) and sl.xp == 3, "sporeling_melee_minion_definition")
	var gr: EnemyDefinition = Data.enemy("gravemaw")
	_check(gr.boss and gr.ai == "boss" and gr.boss_phases.size() == 3 and gr.boss_title == "巨門之眼", "gravemaw_boss_definition_3_phases")
	_check(_near(float(gr.boss_phases[0].threshold), 1.0) and _near(float(gr.boss_phases[1].threshold), 0.66) and _near(float(gr.boss_phases[2].threshold), 0.33), "boss_phase_thresholds")
	_check(str(gr.boss_phases[0].shot_pattern.pattern) == "fan" and int(gr.boss_phases[0].shot_pattern.count) == 3, "boss_phase1_fan3")
	_check(str(gr.boss_phases[1].shot_pattern.pattern) == "fan" and int(gr.boss_phases[1].shot_pattern.count) == 5 and str(gr.boss_phases[1].enter_summon.kind) == "skitter", "boss_phase2_fan5_and_summon")
	_check(str(gr.boss_phases[2].shot_pattern.pattern) == "ring" and int(gr.boss_phases[2].shot_pattern.count) == 12 and str(gr.boss_phases[2].enter_summon.kind) == "sporeling", "boss_phase3_ring12_and_summon")


# ===========================================================================
# 2. FormationSpawner
# ===========================================================================
func _test_formations() -> void:
	var half: float = 4.5
	var lim: float = half - 0.82
	var line: Array = Formation.expand_group({"formation": "line", "kind": "mireling", "count": 5, "time": 1.0, "spacing": 1.05}, half)
	var xs: Array = []
	for e in line:
		xs.append(float(e.x))
	_check(line.size() == 5 and str(line[0].formation) == "line" and _near(xs[2], 0.0) and _near(xs[0], -2.10) and _near(xs[4], 2.10), "formation_line_symmetric", str(xs))
	_check(line[0].t <= line[1].t and line[1].t <= line[2].t and str(line[2].type) == "mireling", "formation_line_times_sorted")
	var line_wide: Array = Formation.expand_group({"formation": "line", "kind": "mireling", "count": 9, "spacing": 1.5}, half)
	var clamp_ok: bool = true
	for e in line_wide:
		if absf(float(e.x)) > lim + 0.001:
			clamp_ok = false
	_check(clamp_ok and line_wide.size() == 9, "formation_line_clamped_to_lane", "lim=%.2f" % lim)

	var v: Array = Formation.expand_group({"formation": "v", "kind": "skitter", "count": 5, "time": 2.0, "spacing": 1.0, "step": 0.2}, half)
	_check(v.size() == 5 and str(v[0].formation) == "v" and _near(float(v[0].t), 2.0) and _near(float(v[0].x), 0.0), "formation_v_center_leads")
	_check(_near(float(v[1].x), 1.0) and _near(float(v[2].x), -1.0) and _near(float(v[3].x), 2.0) and _near(float(v[4].x), -2.0), "formation_v_wings_pairs", "x=%s" % str([v[1].x, v[2].x, v[3].x, v[4].x]))
	_check(float(v[1].t) > float(v[0].t) and float(v[4].t) > float(v[3].t), "formation_v_time_wings_later")

	var arc: Array = Formation.expand_group({"formation": "arc", "kind": "skitter", "count": 5, "time": 1.0, "spread": 2.0, "arc_delay": 0.4}, half)
	var arc_xs: Array = []
	var arc_c: Dictionary = {}
	for ae in arc:
		arc_xs.append(snappedf(float(ae.x), 0.001))
		if _near(float(ae.x), 0.0, 0.001):
			arc_c = ae
	_check(arc.size() == 5 and str(arc[0].formation) == "arc" and arc_xs.has(-2.0) and arc_xs.has(2.0) and arc_xs.has(-1.0) and arc_xs.has(1.0) and not arc_c.is_empty(), "formation_arc_spread_positions", str(arc_xs))
	var arc_left_edge_t: float = -1.0
	var arc_left_edge_x: float = -1.0
	for ae2 in arc:
		if float(ae2.x) < -1.9:
			arc_left_edge_t = float(ae2.t)
	for ae3 in arc:
		if float(ae3.x) > 1.9:
			arc_left_edge_x = float(ae3.t)
	_check(_near(float(arc_c.t), 1.0) and arc_left_edge_t > float(arc_c.t) and _near(arc_left_edge_t, arc_left_edge_x), "formation_arc_center_first_edges_symmetric")

	var pincer: Array = Formation.expand_group({"formation": "pincer", "kind": "skitter", "count": 4, "time": 0.5, "spacing": 0.8, "edge_margin": 0.25, "step": 0.16}, half)
	var neg: int = 0
	var pos: int = 0
	var edge_near: bool = true
	for e in pincer:
		if float(e.x) < 0.0:
			neg += 1
			if absf(float(e.x) - (-1.0 * (lim - 0.25))) > 0.01 and absf(float(e.x) - (-1.0 * (lim - 0.25 - 0.8))) > 0.01:
				edge_near = false
		else:
			pos += 1
	_check(pincer.size() == 4 and neg == 2 and pos == 2 and edge_near and str(pincer[0].formation) == "pincer", "formation_pincer_two_sides_edges", "neg=%d pos=%d" % [neg, pos])

	var cols: Array = Formation.expand_group({"formation": "columns", "kind": "brute", "count": 4, "time": 1.0, "spacing": 1.6, "step": 0.5}, half)
	var col_xs: Dictionary = {}
	for e in cols:
		col_xs[snappedf(float(e.x), 0.001)] = true
	_check(cols.size() == 4 and col_xs.size() == 2 and col_xs.has(-0.8) and col_xs.has(0.8) and str(cols[0].formation) == "columns", "formation_columns_two_lanes", str(col_xs.keys()))

	var sc_a: Array = Formation.expand_group({"formation": "scatter", "kind": "mireling", "count": 6, "time": 1.0, "duration": 2.0, "seed": 441}, half)
	var sc_b: Array = Formation.expand_group({"formation": "scatter", "kind": "mireling", "count": 6, "time": 1.0, "duration": 2.0, "seed": 441}, half)
	var same: bool = true
	var sc_bounds: bool = true
	for i in sc_a.size():
		if not _near(float(sc_a[i].x), float(sc_b[i].x), 0.0001) or not _near(float(sc_a[i].t), float(sc_b[i].t), 0.0001):
			same = false
		if absf(float(sc_a[i].x)) > lim + 0.001 or float(sc_a[i].t) < 0.8 or float(sc_a[i].t) > 3.2:
			sc_bounds = false
	_check(sc_a.size() == 6 and same and sc_bounds and str(sc_a[0].formation) == "scatter", "formation_scatter_deterministic_bounded")

	var single: Array = Formation.expand_group({"formation": "single", "kind": "gravemaw", "count": 1, "time": 2.3, "center_x": 0.0}, half)
	_check(single.size() == 1 and _near(float(single[0].x), 0.0) and _near(float(single[0].t), 2.3) and str(single[0].type) == "gravemaw", "formation_single_boss")

	# Continuous three-segment catalog (all tunables live in CombatData.RUN_TUNING / SEGMENT_DEFS)
	_check(Data.stage_count() == 3 and _combat.stage_director.segment_count() == 3, "three_segments_configured")
	var tuning: Dictionary = Data.RUN_TUNING
	var durations: Array = tuning.get("segment_durations", [])
	_check(durations.size() == 3 and _near(float(durations[0]), 180.0) and _near(float(durations[1]), 180.0) and _near(float(durations[2]), 180.0), "segment_durations_180x3", str(durations))
	var arena_mults: Array = tuning.get("arena_width_multipliers", [])
	_check(arena_mults.size() == 3 and _near(float(arena_mults[0]), 1.0) and _near(float(arena_mults[1]), 1.285714) and _near(float(arena_mults[2]), 1.571429), "arena_width_multipliers_7_9_11", str(arena_mults))
	var caps: Array = tuning.get("max_alive_enemies", [])
	_check(caps == [24, 36, 48], "max_alive_enemies_24_36_48", str(caps))
	var hps: Array = tuning.get("enemy_hp_multipliers", [])
	_check(hps.size() == 3 and _near(float(hps[0]), 1.0) and _near(float(hps[1]), 1.6) and _near(float(hps[2]), 2.4), "enemy_hp_multipliers_1_16_24", str(hps))
	var dmgs: Array = tuning.get("enemy_damage_multipliers", [])
	_check(dmgs.size() == 3 and _near(float(dmgs[0]), 1.0) and _near(float(dmgs[1]), 1.25) and _near(float(dmgs[2]), 1.5), "enemy_damage_multipliers_1_125_15", str(dmgs))
	var speeds: Array = tuning.get("enemy_speed_multipliers", [])
	_check(speeds.size() == 3 and _near(float(speeds[0]), 1.0) and _near(float(speeds[1]), 1.08) and _near(float(speeds[2]), 1.16), "enemy_speed_multipliers_1_108_116", str(speeds))
	var elites: Array = tuning.get("elite_chances", [])
	_check(elites.size() == 3 and _near(float(elites[0]), 0.02) and _near(float(elites[1]), 0.05) and _near(float(elites[2]), 0.08), "elite_chances_002_005_008", str(elites))
	var base_half: float = float(Data.BASE_LANE_HALF_WIDTH)
	var exp_mults: Array = [1.0, 1.285714, 1.571429]
	var exp_zooms: Array = [1.0, 1.22, 1.30]
	var pools_ok: bool = true
	var all_pools_union_ok: bool = true
	var seen_in_early: Dictionary = {}
	for si in 3:
		var sdef: StageDefinition = Data.run_segment(si)
		if not _near(sdef.arena_width_multiplier, float(exp_mults[si])) or not _near(base_half * sdef.arena_width_multiplier, 6.6 * float(exp_mults[si])) or not _near(sdef.camera_zoom, float(exp_zooms[si])):
			pools_ok = false
		if si < 2:
			for entry in sdef.enemy_pool:
				seen_in_early[str(entry.get("kind", ""))] = true
		else:
			for k in seen_in_early.keys():
				var found: bool = false
				for entry in sdef.enemy_pool:
					if str(entry.get("kind", "")) == str(k):
						found = true
				if not found:
					all_pools_union_ok = false
		for entry in sdef.enemy_pool:
			if not Data.has_enemy(str(entry.get("kind", ""))):
				pools_ok = false
	_check(pools_ok, "segment_defs_scale_arena_zoom_and_use_existing_enemies")
	_check(all_pools_union_ok, "segment3_pool_includes_all_earlier_enemies")
	# Segment identities: slow start -> fast/ranged/splitter -> all mixed.
	var p0: Array = Data.run_segment(0).enemy_pool
	var p0_ok: bool = p0.size() == 3
	for entry in p0:
		if str(entry.get("kind", "")) == "skitter" or str(entry.get("kind", "")) == "gloamjelly":
			p0_ok = false
	_check(p0_ok and str(Data.run_segment(0).title) != "" and str(Data.run_segment(1).title) != "" and str(Data.run_segment(2).title) != "", "segment1_pool_is_slow_melee_and_light_ranged")
	var p1_kinds: Array = []
	for entry in Data.run_segment(1).enemy_pool:
		p1_kinds.append(str(entry.get("kind", "")))
	_check(p1_kinds.has("skitter") and p1_kinds.has("thorncast") and p1_kinds.has("gloamjelly") and p1_kinds.has("sporevent"), "segment2_adds_fast_ranged_splitter_spawner", str(p1_kinds))
	# Boss references: two reused-model mini-bosses (frozen body sizes) + original GRAVEMAW.
	var mb1: Dictionary = Data.miniboss_def(str(Data.run_segment(0).boss.get("kind", "")))
	var mb2: Dictionary = Data.miniboss_def(str(Data.run_segment(1).boss.get("kind", "")))
	var brute_def: EnemyDefinition = Data.enemy("brute")
	var thorn_def: EnemyDefinition = Data.enemy("thorncast")
	var mbs_ok: bool = not mb1.is_empty() and not mb2.is_empty() and bool(mb1.get("boss", false)) and bool(mb2.get("boss", false))
	mbs_ok = mbs_ok and _near(float(mb1.get("radius", 0.0)), brute_def.radius) and _near(float(mb1.get("height", 0.0)), brute_def.height) and _near(float(mb1.get("scale", 0.0)), brute_def.scale)
	mbs_ok = mbs_ok and _near(float(mb2.get("radius", 0.0)), thorn_def.radius) and _near(float(mb2.get("height", 0.0)), thorn_def.height) and _near(float(mb2.get("scale", 0.0)), thorn_def.scale)
	_check(mbs_ok, "miniboss_defs_reuse_models_with_frozen_body_sizes")
	_check(Data.has_enemy(str(Data.run_segment(2).boss.get("kind", ""))) and bool(Data.enemy("gravemaw").boss) and Data.run_segment(2).boss.get("kind", "") == "gravemaw", "segment3_boss_is_original_gravemaw")


# ===========================================================================
# 3. Arena expansion + camera framing + stage metadata
# ===========================================================================
func _test_stage_framing() -> void:
	_fresh()
	var base_half: float = float(Data.BASE_LANE_HALF_WIDTH)
	_check(_combat.stage_director != null and _combat.projectiles != null, "stage_director_and_projectile_manager_created")
	_check(_near(_combat.lane_half_width, base_half) and _near(_combat.arena.scale.x, 1.0) and _near(_combat._cam_zoom_target, 1.0), "segment1_default_lane_scale_and_zoom")
	var sd = _combat.stage_director
	# Segment 2 framing: 1.2x arena + gentle camera pull-back.
	_events.clear()
	sd.debug_force_segment(1, true)
	var seg2: StageDefinition = Data.run_segment(1)
	_check(sd.segment_index == 1 and sd.state == "segment" and str(seg2.title) == "裂生之花", "segment2_profile_active", str(seg2.title))
	_check(_near(_combat.lane_half_width, base_half * 1.285714, 0.001) and _near(_combat.arena.scale.x, 1.285714, 0.001) and _near(_combat._cam_zoom_target, float(seg2.camera_zoom)), "segment2_arena_widens_to_9_7_and_zoom_1_22", "half=%.2f zoom=%.2f" % [_combat.lane_half_width, _combat._cam_zoom_target])
	var ss: Array = _named("on_segment_started")
	_check(ss.size() == 1 and int(ss[0].payload.index) == 1 and int(ss[0].payload.segment) == 2 and int(ss[0].payload.count) == 3 and _near(float(ss[0].payload.lane_half_width), base_half * 1.285714) and _near(float(ss[0].payload.arena_width_multiplier), 1.285714) and ss[0].payload.enemy_pool.size() >= 6, "on_segment_started_event_payload", str(ss[0].payload.keys()) if ss.size() > 0 else "none")

	# Segment 3 framing: 1.4x arena + camera zoom 1.30 (keeps the floor edge on-screen under pressure push).
	_events.clear()
	sd.debug_force_segment(2, true)
	_check(sd.segment_index == 2 and _near(_combat.lane_half_width, base_half * 1.571429, 0.001) and _near(_combat.arena.scale.x, 1.571429, 0.001), "segment3_arena_widens_to_11_7", "half=%.2f scale=%.3f" % [_combat.lane_half_width, _combat.arena.scale.x])
	var exp3: Dictionary = _combat._solve_telephoto_pose(1.30, 1.0, 0.0)
	var exp3_pos: Vector3 = exp3["pos"]
	_check(_near(_combat._cam_zoom_target, 1.30, 0.001) and _near(float(_combat.camera.position.y), exp3_pos.y, 0.05) and _near(float(_combat.camera.position.z), exp3_pos.z, 0.05) and float(_combat.camera.position.y) > 30.0, "segment3_camera_pulls_back_with_zoom_1_30", "cam=(%.2f,%.2f)" % [_combat.camera.position.y, _combat.camera.position.z])
	_check(_near(float(_combat.camera.fov), float(_combat.TELEPHOTO_FOV_DEG), 0.05) and float(_combat.camera.fov) < 35.0, "segment3_telephoto_lens_stays_fixed_30deg", "fov=%.2f" % _combat.camera.fov)
	# Smooth camera move (non-snap) from base to segment 3.
	sd.debug_force_segment(0, true)
	var base_y: float = float(_combat.camera.position.y)
	var base_z: float = float(_combat.camera.position.z)
	sd.debug_force_segment(2, false)
	_check(_near(float(_combat.camera.position.y), base_y, 0.01) and _near(_combat._cam_zoom_target, 1.30, 0.001), "camera_eases_toward_wide_segment3_framing")
	for i in 90:
		_combat._update_camera(0.05)
	_check(float(_combat.camera.position.y) > base_y * 1.2 and float(_combat.camera.position.z) > base_z * 1.2, "camera_moves_back_for_wide_stage", "cam=(%.2f,%.2f)" % [_combat.camera.position.y, _combat.camera.position.z])
	_check(_near(float(_combat.camera.fov), float(_combat.TELEPHOTO_FOV_DEG), 0.05), "telephoto_lens_fixed_during_zoom", "fov=%.2f" % _combat.camera.fov)
	# Reset restores base framing (used by start_run too).
	sd.debug_force_segment(0, true)
	var exp1: Vector3 = _combat._solve_telephoto_pose(1.0, 1.0, 0.0)["pos"]
	_check(_near(_combat.lane_half_width, base_half) and _near(_combat.arena.scale.x, 1.0) and _near(_combat._cam_zoom_target, 1.0) and _near(float(_combat.camera.position.y), exp1.y, 0.01) and _near(float(_combat.camera.position.z), exp1.z, 0.01) and _near(float(_combat.camera.fov), float(_combat.TELEPHOTO_FOV_DEG), 0.01), "segment1_restores_base_framing")
	_silence_director()


# ===========================================================================
# 4. Ranged Thorncast + projectiles + unified player DamageInfo
# ===========================================================================
func _test_ranged_and_projectiles() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, 3.5)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_events.clear()
	var arch = _spawn_manual("thorncast", 0.0, -1.5)
	arch.attack_timer = 0.0
	arch._process(0.05)
	_check(arch.windup_left > 0.0 and arch._ring.visible, "thorncast_starts_aimed_windup", "windup=%.2f" % arch.windup_left)
	for i in 14:
		arch._process(0.05)
	_check(_combat.projectiles.count() == 1 and arch.windup_left <= 0.0, "thorncast_fires_projectile_after_windup", "proj=%d" % _combat.projectiles.count())
	var fired_ev: Array = _named("on_enemy_projectile_fired")
	_check(fired_ev.size() == 1 and str(fired_ev[0].payload.source) == "thorncast" and str(fired_ev[0].payload.pattern) == "fan" and int(fired_ev[0].payload.count) == 1 and _near(float(fired_ev[0].payload.damage), 6.0), "on_enemy_projectile_fired_event_payload", str(fired_ev[0].payload) if fired_ev.size() > 0 else "none")
	var hp_before: float = float(_player.hp)
	for i in 90:
		_combat.projectiles.update(0.03)
		if _player.hp < hp_before:
			break
	_check(_near(hp_before - float(_player.hp), 6.0, 0.01), "projectile_hits_stationary_player_for_6", "hp %.1f -> %.1f" % [hp_before, float(_player.hp)])
	_check(_combat.projectiles.count() == 0, "projectile_removed_after_hit")
	var hit_ev: Array = _named("on_enemy_projectile_hit")
	_check(hit_ev.size() == 1 and str(hit_ev[0].payload.source) == "thorncast", "on_enemy_projectile_hit_event")
	var dmg_ev: Array = _named("on_player_damaged")
	var pd_info: Dictionary = dmg_ev[0].payload.get("damage_info", {}) if dmg_ev.size() > 0 else {}
	_check(dmg_ev.size() == 1 and str(pd_info.get("source", "")) == "thorncast" and _near(float(dmg_ev[0].payload.amount), 6.0, 0.01), "projectile_damage_reports_enemy_source_in_damage_info", str(pd_info.get("source", "none")))
	var tags: Array = pd_info.get("tags", [])
	_check(tags.has("enemy") and tags.has("projectile") and tags.has("ranged"), "projectile_damage_tags_unified", str(tags))

	# Miss test: fire, then sidestep before projectile arrives
	_events.clear()
	_player.invuln = 0.0
	_player.position = Vector3(0.0, 0.0, 3.5)
	arch.position = Vector3(0.0, 0.0, -1.5)
	arch.attack_timer = 0.0
	arch.windup_left = 0.0
	arch._process(0.05)
	for i in 14:
		arch._process(0.05)
	_check(_combat.projectiles.count() == 1, "thorncast_second_shot_spawned")
	var hp_before_miss: float = float(_player.hp)
	_player.position = Vector3(3.2, 0.0, 3.5)  # sidestep outside projectile path
	for i in 120:
		_combat.projectiles.update(0.03)
	_check(_near(float(_player.hp), hp_before_miss, 0.01) and _combat.projectiles.count() == 0, "projectile_misses_if_player_moves", "hp=%.1f proj=%d" % [float(_player.hp), _combat.projectiles.count()])

	# Movement: advance when far, retreat when player gets close
	var arch2 = _spawn_manual("thorncast", 0.0, -11.0)
	_player.position = Vector3(0.0, 0.0, 3.5)
	arch2._process(0.5)
	_check(float(arch2.position.z) > -10.7, "thorncast_advances_into_range", "z=%.2f" % float(arch2.position.z))
	arch2.position = Vector3(0.0, 0.0, 2.4)
	arch2.attack_timer = 1.0
	arch2.windup_left = 0.0
	arch2._process(0.5)
	_check(float(arch2.position.z) < 2.35, "thorncast_retreats_when_player_too_close", "z=%.2f" % float(arch2.position.z))
	_free_enemy(arch)
	_free_enemy(arch2)
	_combat.projectiles.clear()


# ===========================================================================
# 5. Splitter
# ===========================================================================
func _test_splitter() -> void:
	_fresh()
	_events.clear()
	var gj = _spawn_manual("gloamjelly", 0.0, 0.6)
	gj.max_hp = 88.0
	gj.hp = 24.0
	var before_kills: int = int(_combat.kills)
	_combat.effect_damage(gj, _info(60.0, 1.0, "test_kill"))
	_check(gj.is_dead and int(_combat.kills) == before_kills + 1, "gloamjelly_dies_normally")
	var motes: Array = []
	for e in _combat.enemies:
		if e != null and is_instance_valid(e) and str(e.kind) == "motejelly":
			motes.append(e)
	_disable_ai()
	_check(motes.size() == 2, "gloamjelly_splits_into_two_motejellies", "count=%d" % motes.size())
	var child_ok: bool = motes.size() == 2
	for m in motes:
		if not _near(float(m.max_hp), 34.0 * 0.70, 0.01) or not _near(float(m.damage), 6.0 * 0.65, 0.01):
			child_ok = false
	_check(child_ok, "split_children_use_hp_and_damage_multipliers", "hp=%.2f dmg=%.2f" % [float(motes[0].max_hp) if motes.size() > 0 else 0.0, float(motes[0].damage) if motes.size() > 0 else 0.0])
	_check(motes.size() == 2 and absf(float(motes[0].position.x) - float(motes[1].position.x)) > 0.3, "split_children_spread_apart")
	var split_ev: Array = _named("on_enemy_split")
	var spawn_ev: Array = _named("on_enemy_spawned", {"summoned": true})
	_check(split_ev.size() == 1 and int(split_ev[0].payload.count) == 2 and str(split_ev[0].payload.child_kind) == "motejelly", "on_enemy_split_event_payload")
	_check(spawn_ev.size() == 2, "split_children_emit_summoned_spawn_events", "count=%d" % spawn_ev.size())
	_check(_combat.drop_manager.total_value() == Data.xp_for_enemy("gloamjelly"), "splitter_parent_drops_its_xp_gems", "value=%d" % _combat.drop_manager.total_value())
	# Child does not split again
	if motes.size() > 0:
		_events.clear()
		var m0 = motes[0]
		m0.hp = 5.0
		_combat.effect_damage(m0, _info(50.0, 1.0, "test_kill"))
		var remaining_motes: int = 0
		for e in _combat.enemies:
			if e != null and is_instance_valid(e) and not e.is_dead and str(e.kind) == "motejelly":
				remaining_motes += 1
		_check(remaining_motes == 1 and _named("on_enemy_split").is_empty(), "motejelly_child_does_not_resplit", "remaining=%d" % remaining_motes)
	for e in _combat.enemies.duplicate():
		_free_enemy(e)


# ===========================================================================
# 6. Spawner
# ===========================================================================
func _test_spawner() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, 4.3)
	_events.clear()
	var sp = _spawn_manual("sporevent", 0.0, -1.0)
	sp.spawn_timer = 0.0
	sp._process(0.05)
	var sporelings: Array = _collect_kind("sporeling")
	_disable_ai()
	_check(sporelings.size() == 1 and sp.spawned_total == 1, "sporevent_spawns_first_sporeling", "count=%d total=%d" % [sporelings.size(), sp.spawned_total])
	var sp_dx: float = absf(float(sporelings[0].position.x) - float(sp.position.x)) if sporelings.size() > 0 else 0.0
	var sp_dz: float = absf(float(sporelings[0].position.z) - float(sp.position.z)) if sporelings.size() > 0 else 0.0
	var sp_hx: float = float(sp.hit_half_extents.x) + (float(sporelings[0].hit_half_extents.x) if sporelings.size() > 0 else 0.0)
	var sp_hz: float = float(sp.hit_half_extents.y) + (float(sporelings[0].hit_half_extents.y) if sporelings.size() > 0 else 0.0)
	_check(sporelings.size() == 1 and (sp_dx >= sp_hx - 0.02 or sp_dz >= sp_hz - 0.02), "sporevent_spawns_on_free_grid_cell", "dx=%.2f dz=%.2f need=(%.2f,%.2f)" % [sp_dx, sp_dz, sp_hx, sp_hz])
	_check(_near(float(sp.spawn_timer), 2.9, 0.02), "sporevent_resets_spawn_interval_2_9", "timer=%.2f" % float(sp.spawn_timer))
	var sum_ev: Array = _named("on_enemy_summon")
	_check(sum_ev.size() == 1 and str(sum_ev[0].payload.kind) == "sporeling" and int(sum_ev[0].payload.total) == 1, "on_enemy_summon_event_sporevent")
	# Frozen spawner does not advance its spawn timer or spawn
	sp.spawn_timer = 0.0
	sp.add_status("frozen", 0, 5.0, {"bonus": 0.2})
	var before_frozen_spawn: int = int(sp.spawned_total)
	sp._process(0.05)
	var after_frozen_spawn: int = int(sp.spawned_total)
	sp.clear_statuses()
	_check(after_frozen_spawn == before_frozen_spawn and _near(float(sp.spawn_timer), 0.0, 0.001), "frozen_sporevent_does_not_spawn", "total=%d timer=%.2f" % [after_frozen_spawn, float(sp.spawn_timer)])
	# Cap check: spawn 3 extra sporelings -> 4 alive = cap; next spawn attempt waits
	for i in 3:
		var extra = _combat.spawn_enemy_at("sporeling", Vector2(0.0, -0.5), {"summoned": true, "with_fx": false})
		if extra != null:
			extra.set_process(false)
	sp.spawn_timer = 0.0
	sp._process(0.05)
	_check(sp.spawned_total == 1 and _collect_kind("sporeling").size() == 4 and float(sp.spawn_timer) > 0.5, "sporevent_respects_living_cap_4", "total=%d alive=%d timer=%.2f" % [int(sp.spawned_total), _collect_kind("sporeling").size(), float(sp.spawn_timer)])
	# Clear all living adds; spawner continues until max_total 10 then stops forever
	for e in _collect_kind("sporeling"):
		_free_enemy(e)
	for i in 14:
		sp.spawn_timer = 0.0
		sp._process(0.05)
		for e in _collect_kind("sporeling"):
			e.set_process(false)
			_free_enemy(e)
	_disable_ai()
	_check(sp.spawned_total == 10 and _near(float(sp.spawn_timer), 9999.0, 0.001), "sporevent_stops_at_max_total_10", "total=%d timer=%.1f" % [int(sp.spawned_total), float(sp.spawn_timer)])
	_check(_named("on_enemy_summon").size() == 10, "sporevent_emits_10_summon_events", "events=%d" % _named("on_enemy_summon").size())
	_free_enemy(sp)


func _collect_kind(kind: String) -> Array:
	var out: Array = []
	for e in _combat.enemies:
		if e != null and is_instance_valid(e) and not e.is_dead and str(e.kind) == kind:
			out.append(e)
	return out


# ===========================================================================
# 7. Boss 3 phases
# ===========================================================================
func _test_boss_phases() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, 4.3)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_events.clear()
	_combat.projectiles.clear()
	var boss = _spawn_manual("gravemaw", 0.0, -1.0)
	_check(boss.is_boss and int(boss.boss_phase) == 1 and int(boss.boss_phase_count) == 3 and _combat.boss_enemy == boss, "boss_spawned_phase1_of_3")
	_check(str(boss.display_name) == "GRAVEMAW" and str(boss.definition.boss_title) == "巨門之眼", "boss_name_title_data_driven")
	var col_p1: Color = boss.get_phase_color()
	_check(col_p1 == Color("#ff5ce0"), "boss_phase1_bar_color")

	# Phase 1 special: 3-bolt fan
	boss.special_timer = 0.0
	boss._process(0.05)
	_check(_combat.projectiles.count() == 3, "boss_phase1_fires_fan3", "proj=%d" % _combat.projectiles.count())
	var bf1: Array = _named("on_enemy_projectile_fired")
	_check(bf1.size() == 1 and str(bf1[0].payload.pattern) == "fan" and int(bf1[0].payload.count) == 3 and str(bf1[0].payload.source) == "gravemaw", "boss_phase1_fan3_event_payload")
	_check(_near(float(boss.special_timer), 4.2, 0.02), "boss_phase1_shot_interval_4_2", "timer=%.2f" % float(boss.special_timer))
	_combat.projectiles.clear()
	_events.clear()

	# Cross 66% -> Phase 2 with 2 skitter summons
	boss.hp = boss.max_hp * 0.65
	boss.take_damage_info(_info(0.1))
	_disable_ai()
	_check(int(boss.boss_phase) == 2, "boss_enters_phase2_below_66pct", "phase=%d hp=%.0f" % [int(boss.boss_phase), float(boss.hp)])
	var pc2: Array = _named("on_boss_phase_changed")
	_check(pc2.size() == 1 and int(pc2[0].payload.phase) == 2 and int(pc2[0].payload.max_phase) == 3 and str(pc2[0].payload.name) == "第二階段", "boss_phase2_changed_event", str(pc2[0].payload) if pc2.size() > 0 else "none")
	var skitters: Array = _collect_kind("skitter")
	_check(skitters.size() == 2, "boss_phase2_enter_summon_2_skitters", "count=%d" % skitters.size())
	var p2def: Dictionary = boss.definition.boss_phases[1]
	_check(boss.get_phase_color() == p2def.bar_color and _near(float(boss.speed), 0.68 * 0.80, 0.001), "boss_phase2_colour_and_timers", "bar=%s speed=%.3f" % [str(boss.get_phase_color()), float(boss.speed)])
	_check(boss._core_mat != null and boss._core_mat.emission == p2def.core_color, "boss_phase2_core_recolour")
	_check(boss.special_timer <= 3.3 and float(boss.attack_timer) >= 0.35, "boss_phase2_resets_attack_and_special_timers", "special=%.2f attack=%.2f" % [float(boss.special_timer), float(boss.attack_timer)])

	# Phase 2 special: 5-bolt fan
	_events.clear()
	boss.special_timer = 0.0
	boss._process(0.05)
	_check(_combat.projectiles.count() == 5, "boss_phase2_fires_fan5", "proj=%d" % _combat.projectiles.count())
	var bf2: Array = _named("on_enemy_projectile_fired")
	_check(bf2.size() == 1 and str(bf2[0].payload.pattern) == "fan" and int(bf2[0].payload.count) == 5, "boss_phase2_fan5_event_payload")
	_check(_near(float(boss.damage) * float(p2def.damage_mult), 22.0, 0.01), "boss_phase2_damage_mult_1_1", "dmg=%.2f" % (float(boss.damage) * float(p2def.damage_mult)))
	_combat.projectiles.clear()
	_events.clear()

	# Cross 33% -> Phase 3 with 3 sporeling summons
	boss.hp = boss.max_hp * 0.32
	boss.take_damage_info(_info(0.1))
	_disable_ai()
	_check(int(boss.boss_phase) == 3, "boss_enters_phase3_below_33pct", "phase=%d" % int(boss.boss_phase))
	var pc3: Array = _named("on_boss_phase_changed")
	_check(pc3.size() == 1 and int(pc3[0].payload.phase) == 3 and str(pc3[0].payload.name) == "第三階段", "boss_phase3_changed_event")
	var sporelings: Array = _collect_kind("sporeling")
	_check(sporelings.size() == 3, "boss_phase3_enter_summon_3_sporelings", "count=%d" % sporelings.size())
	var p3def: Dictionary = boss.definition.boss_phases[2]
	_check(boss.get_phase_color() == p3def.bar_color and boss._core_mat.emission == p3def.core_color, "boss_phase3_colour_and_core")
	_check(_near(float(boss.damage) * float(p3def.damage_mult), 24.0, 0.01), "boss_phase3_damage_mult_1_2", "dmg=%.2f" % (float(boss.damage) * float(p3def.damage_mult)))
	_events.clear()
	boss.special_timer = 0.0
	boss._process(0.05)
	_check(_combat.projectiles.count() == 12, "boss_phase3_fires_ring12", "proj=%d" % _combat.projectiles.count())
	var bf3: Array = _named("on_enemy_projectile_fired")
	_check(bf3.size() == 1 and str(bf3[0].payload.pattern) == "ring" and int(bf3[0].payload.count) == 12, "boss_phase3_ring12_event_payload")
	_combat.projectiles.clear()

	# Phase 3 periodic summons (summon_timer)
	var before_adds: int = _collect_kind("sporeling").size()
	_events.clear()
	boss.summon_timer = 0.0
	boss.special_timer = 99.0
	boss.windup_left = 0.0
	boss.attack_timer = 99.0
	boss._process(0.05)
	_disable_ai()
	_check(_collect_kind("sporeling").size() == before_adds + 3, "boss_phase3_periodic_summon_3_sporelings", "before=%d after=%d" % [before_adds, _collect_kind("sporeling").size()])
	_check(_near(float(boss.summon_timer), 7.5, 0.02), "boss_phase3_summon_interval_7_5", "timer=%.2f" % float(boss.summon_timer))

	# Boss death clears projectiles and boss_enemy reference
	_combat.projectiles.fire_pattern(Vector2(0, 0), Vector2(0, 4), {"pattern": "fan", "count": 1, "speed": 4.0, "lifetime": 5.0, "radius": 0.2}, 5.0, "test", 1, Color.RED)
	var had_proj: bool = _combat.projectiles.count() > 0
	boss.hp = 1.0
	boss.take_damage_info(_info(50.0))
	_check(boss.is_dead and _combat.boss_enemy == null and _combat.projectiles.count() == 0 and had_proj, "boss_death_clears_projectiles_and_boss_ref")
	for e in _combat.enemies.duplicate():
		_free_enemy(e)
	_combat.projectiles.clear()


# ===========================================================================
# 8. Unified DamageInfo: enemy melee + Nova Ward
# ===========================================================================
func _test_melee_and_nova_damage_info() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, 4.3)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_events.clear()
	var brute = _spawn_manual("brute", 0.0, 3.0)
	brute.attack_timer = 0.0
	brute._process(0.05)
	_check(brute.windup_left > 0.0, "brute_melee_windup_starts")
	for i in 14:
		brute._process(0.05)
	_check(_near(float(_player.hp), 87.0, 0.01), "brute_melee_deals_13_via_damage_info", "hp=%.2f" % float(_player.hp))
	var atk_ev: Array = _named("on_enemy_attack")
	_check(atk_ev.size() == 1 and str(atk_ev[0].payload.attack) == "melee" and str(atk_ev[0].payload.kind) == "brute", "on_enemy_attack_event_emitted")
	var atk_info: Dictionary = atk_ev[0].payload.get("damage_info", {}) if atk_ev.size() > 0 else {}
	var req_keys := ["source", "base_damage", "multiplier", "is_critical", "tags", "status_effects", "aoe_radius", "knockback"]
	var missing_keys: Array = []
	for k in req_keys:
		if not atk_info.has(k):
			missing_keys.append(k)
	_check(missing_keys.is_empty() and str(atk_info.get("source", "")) == "brute" and _near(float(atk_info.get("base_damage", 0.0)), 13.0), "enemy_melee_uses_complete_damage_info", "missing=%s base=%.1f" % [str(missing_keys), float(atk_info.get("base_damage", 0.0))])
	var atk_tags: Array = atk_info.get("tags", [])
	_check(atk_tags.has("enemy") and atk_tags.has("melee"), "enemy_melee_damage_info_tags", str(atk_tags))
	var pd_ev: Array = _named("on_player_damaged")
	var pd_info: Dictionary = pd_ev[0].payload.get("damage_info", {}) if pd_ev.size() > 0 else {}
	_check(pd_ev.size() == 1 and str(pd_info.get("source", "")) == "brute" and _near(float(pd_ev[0].payload.amount), 13.0, 0.01), "player_damaged_event_carries_damage_info", str(pd_info.get("source", "none")))
	_free_enemy(brute)

	# Nova uses unified DamageInfo now (source nova_ward, tags player/nova/aoe)
	_fresh()
	_player.position = Vector3(0.0, 0.0, 4.3)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	var ne = _spawn_manual("brute", 0.0, 2.4)
	var ne_hp0: float = float(ne.hp)
	_combat.do_nova(Vector3(0.0, 0.0, 4.3))
	_check(_near(ne_hp0 - float(ne.hp), 26.0, 0.01), "nova_ward_deals_26", "dmg=%.2f" % (ne_hp0 - float(ne.hp)))
	_check(str(ne.last_damage_info.get("source", "")) == "nova_ward" and _near(float(ne.last_damage_info.get("base_damage", 0.0)), 26.0), "nova_ward_uses_damage_info_not_legacy_source", str(ne.last_damage_info.get("source", "")))
	var ntags: Array = ne.last_damage_info.get("tags", [])
	_check(ntags.has("player") and ntags.has("nova") and ntags.has("aoe") and _near(float(ne.last_damage_info.get("aoe_radius", 0.0)), 4.8), "nova_ward_damage_info_tags_and_radius", str(ntags))
	_free_enemy(ne)


# ===========================================================================
# 9. Live AI smoke: let every new archetype run under real _process frames
# ===========================================================================
func _test_live_ai_smoke() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, 4.3)
	_player.invuln = 99.0
	_events.clear()
	_combat.projectiles.clear()
	var kinds := ["thorncast", "sporevent", "gloamjelly", "motejelly", "sporeling", "gravemaw"]
	var seat_x := [-1.2, -2.2, 1.6, 2.4, 0.9, 0.0]
	for i in kinds.size():
		var e = _combat._spawn_enemy(str(kinds[i]), float(seat_x[i]), -1.5 - float(i) * 0.55 if str(kinds[i]) != "gravemaw" else -4.2)
		if e != null:
			e._spawn_t = e._spawn_dur
			e.set_process(true)
	# create_timer counts game seconds; at time_scale=2 this is ~1.7s wall time -> 3.4s game.
	await create_timer(3.4).timeout
	var fired: Array = _named("on_enemy_projectile_fired")
	var sources: Dictionary = {}
	for fe in fired:
		sources[str(fe.payload.source)] = true
	var has_sporeling: bool = _collect_kind("sporeling").size() >= 2
	var boss_alive: bool = false
	for e in _combat.enemies:
		if e != null and is_instance_valid(e) and str(e.kind) == "gravemaw":
			boss_alive = true
	_check(fired.size() >= 2 and sources.has("thorncast") and has_sporeling and boss_alive, "live_ai_all_new_archetypes_run_and_fire", "fired=%d sources=%s sporelings=%d" % [fired.size(), str(sources.keys()), _collect_kind("sporeling").size()])
	_fresh()


# ===========================================================================
# 10. Continuous three-segment flow: progress -> mini-boss -> reactor -> expand -> final boss -> victory
# ===========================================================================
func _test_segment_flow_and_victory() -> void:
	_fresh()
	var sd = _combat.stage_director
	sd.set_director_paused(false)
	_combat.set_process(false)  # deterministic manual StageDirector ticks
	_player.hp = 50.0
	_events.clear()
	# 1) A run enters segment 1 immediately and spawns continuously (no wave queue / clear wait).
	sd.update(0.95)
	_check(sd.state == "segment" and sd.segment_index == 0 and _combat.enemies.size() > 0, "run_starts_segment1_with_continuous_spawns", "state=%s enemies=%d" % [sd.state, _combat.enemies.size()])
	_check(_named("on_wave_started").is_empty() and _named("on_wave_cleared").is_empty() and _combat.get("wave_active") == null, "old_wave_queue_fields_and_signals_removed")
	# 2) Segment time reaching 1 enters boss warning even while normal enemies stay alive.
	var alive_before: int = _combat.enemies.size()
	sd.update(sd.definition.segment_duration)
	_check(sd.state == "boss_warning" and _near(sd.progress, 1.0) and _combat.enemies.size() >= alive_before, "segment_end_triggers_boss_without_clearing_field", "state=%s progress=%.2f enemies=%d" % [sd.state, sd.progress, _combat.enemies.size()])
	_check(_named("on_arena_expand_started").size() == 1 and _combat.lane_half_width >= 6.6, "preboss_expansion_starts_with_boss_warning", "half=%.2f" % _combat.lane_half_width)
	sd.update(1.0)
	_check(sd.state == "boss_warning" and sd.arena_multiplier > 1.0 and sd.arena_multiplier < 1.285714 and _combat.lane_half_width > 6.6 and _combat.lane_half_width < 8.485714, "arena_expands_midway_through_boss_warning", "mult=%.3f half=%.3f" % [sd.arena_multiplier, _combat.lane_half_width])
	sd.update(sd.definition.boss_warning_duration - 1.0 + 0.01)
	_check(sd.state == "miniboss" and _combat.boss_enemy != null and str(_combat.boss_enemy.kind) == "bog_tyrant" and bool(_combat.boss_enemy.is_boss), "segment1_end_spawns_miniboss1")
	_check(_near(sd.arena_multiplier, 1.285714, 0.001) and _near(_combat.lane_half_width, 6.6 * 1.285714, 0.001) and _near(float(_combat.arena.scale.x), 1.285714, 0.001) and _named("on_arena_expanded").size() == 1, "arena_reaches_9_7_before_miniboss_spawns", "mult=%.3f scale=%.3f" % [sd.arena_multiplier, _combat.arena.scale.x])
	_check(_named("on_boss_warning").size() == 1 and _named("on_miniboss_spawned").size() == 1 and int(_named("on_miniboss_spawned")[0].payload.enemy.boss_phase_count) >= 2, "boss_warning_and_miniboss_events_with_health_bar_phase_data")
	_check(str(_combat.hud._stage_status_label(sd)) == "小首領" and _combat.hud._stage_status_label(sd) != "狩獵中", "hud_reports_miniboss_state")
	# 3) Mini-boss defeat -> guaranteed reactor drop + short respire (arena already widened pre-boss) -> segment 2.
	_events.clear()
	_check(bool(sd.debug_jump_to_checkpoint()) and sd.state == "expanding" and sd.reactor_drop_pending and _combat._reactor_drop_node != null, "miniboss_death_drops_reactor_and_starts_respite")
	_check(_named("on_miniboss_defeated").size() == 1 and bool(_named("on_miniboss_defeated")[0].payload.reactor_dropped) and _named("on_arena_expand_started").is_empty(), "miniboss_defeated_event_marks_reactor_drop_without_new_expansion")
	sd.update(1.0)
	_check(sd.state == "expanding" and _near(sd.arena_multiplier, 1.285714, 0.001) and _near(_combat.lane_half_width, 6.6 * 1.285714, 0.001), "respite_keeps_preboss_widened_arena", "mult=%.3f half=%.3f" % [sd.arena_multiplier, _combat.lane_half_width])
	sd.update(sd.definition.respite_duration - 1.0 + 0.06)
	_check(sd.state == "segment" and sd.segment_index == 1 and _near(_combat.lane_half_width, 6.6 * 1.285714, 0.001), "respite_ends_into_segment2", sd.room_description())
	_check(bool(_combat.fusion_manager.reactor_open) and paused and not sd.reactor_drop_ready_to_collect and _named("on_reactor_collected").size() == 1, "reactor_drop_opens_existing_fusion_modal", "open=%s paused=%s" % [str(_combat.fusion_manager.reactor_open), str(paused)])
	_combat.fusion_manager.close_reactor()
	paused = false
	_combat.fusion_manager.reactor_open = false
	# 4) Final segment -> final boss -> victory settlement only on final boss death.
	sd.debug_force_segment(2, true)
	_check(_near(_combat.lane_half_width, 6.6 * 1.571429, 0.001) and _near(_combat.arena.scale.x, 1.571429, 0.001), "debug_force_segment3_sets_11_7_width")
	_check(bool(sd.debug_summon_boss()) and sd.state == "final_boss" and _combat.boss_enemy != null and str(_combat.boss_enemy.kind) == "gravemaw" and bool(_combat.boss_enemy.push_boss), "segment3_boss_is_pushing_final_boss")
	_check(_near(float(_combat.boss_enemy.max_hp), 408.0 * 2.4, 0.01), "final_boss_uses_segment3_hp_multiplier")
	_check(bool(sd.debug_jump_to_checkpoint()) and str(_combat.state) == "victory" and sd.state == "victory", "final_boss_death_triggers_victory")
	var stl: Dictionary = _combat.last_settlement
	_check(str(stl.get("result", "")) == "victory" and int(stl.get("segment_reached", -1)) == 3 and int(stl.get("segment_count", -1)) == 3 and int(_combat.best_stage) == 3, "victory_uses_existing_settlement_with_three_segments", str(stl.get("segment_reached", -1)))
	_combat.set_process(true)
