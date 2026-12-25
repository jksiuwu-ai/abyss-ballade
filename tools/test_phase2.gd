extends SceneTree
## Phase 2 gate test: 3 characters + 6 attributes, 8 specials + 10 passives, effect
## components, statuses, XP gems/magnet, level-up drafts, reroll/banish/skip and HUD hooks.
## Targeted logic checks (no full-run bot).

const EnemyScene = preload("res://scenes/combat/enemy.tscn")
const Data = preload("res://scripts/combat/combat_data.gd")
const StatsScript = preload("res://scripts/combat/player_stats.gd")

var _scene
var _combat
var _player
var _pool
var _um
var _dm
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


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _send_key(keycode: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)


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


func _fresh(character_id: String) -> void:
	_combat.start_run(character_id)
	_combat.events.allow_random_crits = false
	_silence_director()
	_events.clear()
	_pool.enabled = false
	_player.set_process(false)


func _spawn_enemy(kind: String, x: float, z: float, hp_override: float = 100000.0):
	var e = EnemyScene.instantiate()
	e.setup(kind, _combat)
	e.position = Vector3(x, 0.0, z)
	_combat.enemies_root.add_child(e)
	_combat.enemies.append(e)
	e.died.connect(_combat._on_enemy_died)
	e.set_process(false)
	if hp_override > 0.0:
		e.max_hp = hp_override
		e.hp = hp_override
	return e


func _free_enemy(e) -> void:
	if e != null:
		_combat.enemies.erase(e)
		e.queue_free()


func _info(base: float, mult: float = 1.0, source: String = "test") -> Dictionary:
	return _combat.events.make_damage({
		"source": source, "base_damage": base, "multiplier": mult,
		"tags": [], "status_effects": [], "aoe_radius": 0.0,
		"knockback": Vector2.ZERO, "origin": Vector2.ZERO,
	})


func _spawn_ball_rt(ball_id: String, slot_index: int = 0) -> Dictionary:
	var slot: Dictionary = _pool.special_slots[slot_index]
	var inst: BallInstance = slot.get("instance", null)
	if inst == null:
		return {}
	return _pool._spawn_ball("special", inst.definition, inst, slot, slot_index, Vector2(0, -1), Vector2(0, 4.3))


func _spawn_small_rt() -> Dictionary:
	return _pool._spawn_ball("small", Data.ball("small"), null, {"state": "ready"}, 0, Vector2(0, -1), Vector2(0, 4.3))


func _hit(enemy, rt: Dictionary) -> String:
	if rt.is_empty():
		return "none"
	var ep := Vector2(float(enemy.position.x), float(enemy.position.z))
	var outcome: String = _pool.resolve_enemy_contact(rt.node, enemy, Vector2(0, 1), ep)
	if not bool(rt.get("finished", false)):
		_pool._free_runtime_node(rt)
	return outcome


func _grant_ball(slot_index: int, id: String, level: int = 1) -> void:
	var slot: Dictionary = _pool.special_slots[slot_index]
	slot["instance"] = BallInstance.new(_combat.next_uid(), Data.ball(id), level)
	slot["state"] = "ready"
	slot["ready_since"] = float(_pool.clock)
	slot["timer_left"] = 0.0
	slot["timer_total"] = 0.0
	slot["runtime"] = {}
	_pool.clock += 0.001
	_combat.refresh_stats(true)


func _grant_passive(slot_index: int, id: String, level: int = 1) -> void:
	_um.passive_slots[slot_index] = PassiveInstance.new(_combat.next_uid(), Data.passive(id), level)
	_combat.refresh_stats(true)


func _open_draft() -> bool:
	_um.add_xp(_um.xp_to_next - _um.xp)
	return bool(_um.draft_active)


func _inject_and_choose(card: Dictionary) -> bool:
	if not _um.draft_active or _um.draft_options.is_empty():
		return false
	_um.draft_options[0] = card
	return bool(_um.choose(0))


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
	_pool = _combat.ball_pool
	_um = _combat.upgrade_manager
	_dm = _combat.drop_manager
	_combat.events.triggered.connect(func(id, payload): _events.append({"id": id, "payload": payload}))
	_combat.events.allow_random_crits = false
	_fresh("wanderer")

	# =====================================================================
	# 1. Catalog data: characters, 8 specials + effects, 10 passives
	# =====================================================================
	_check(Data.character_ids() == ["wanderer", "rapidist", "piercer"], "three_characters_catalog", str(Data.character_ids()))
	_check(Data.special_ids().size() == 8, "eight_special_balls_catalog", str(Data.special_ids()))
	_check(Data.passive_ids().size() == 10, "ten_passives_catalog", str(Data.passive_ids().size()))
	var fx_map := {
		"serrated": "bleed", "ember": "burn", "frost": "frost", "venom": "venom",
		"spark": "chain", "brood": "brood", "bomb": "bomb",
	}
	var fx_ok: bool = true
	for bid in fx_map.keys():
		var bdef: BallDefinition = Data.ball(str(bid))
		if bdef.effects.size() != 1 or str(bdef.effects[0].get("id", "")) != str(fx_map[bid]):
			fx_ok = false
			print("  effect mismatch ", bid, " -> ", bdef.effects)
	_check(fx_ok, "ball_effect_ids_mapped", str(fx_map))
	_check(Data.ball("heavy").effects.is_empty(), "heavy_is_stat_only_ball")
	var passives_have_effects: bool = true
	for pid in ["ricochet_rune", "corpse_charge"]:
		var pd: PassiveDefinition = Data.passive(pid)
		if pd == null or pd.effects.is_empty():
			passives_have_effects = false
	_check(passives_have_effects, "passive_effect_components_declared")
	# Every ball has explicit 3-level numeric notes; every passive has 3 numeric upgrade texts.
	var notes_ok: bool = true
	for bid2 in Data.special_ids():
		var bd2: BallDefinition = Data.ball(str(bid2))
		if bd2.level_notes.size() != 3:
			notes_ok = false
		for nt in bd2.level_notes:
			if not str(nt).contains("%") and not str(nt).contains("x"):
				notes_ok = false
	var texts_ok: bool = true
	for pid2 in Data.passive_ids():
		var pd2: PassiveDefinition = Data.passive(str(pid2))
		if pd2.upgrade_texts.size() != 3:
			texts_ok = false
		for lv in [1, 2, 3]:
			var tx: String = pd2.text_for_level(lv)
			if tx == "" or not (tx.contains("+") or tx.contains("x") or tx.contains("%")):
				texts_ok = false
	_check(notes_ok, "ball_level_notes_numeric_for_3_levels")
	_check(texts_ok, "passive_upgrade_texts_numeric_for_3_levels")
	# +35% damage per ball level
	var ser: BallDefinition = Data.ball("serrated")
	_check(_near(ser.damage_multiplier_for(1), 1.0) and _near(ser.damage_multiplier_for(2), 1.35) and _near(ser.damage_multiplier_for(3), 1.70), "ball_level_damage_plus_35pct", "L1=%.2f L2=%.2f L3=%.2f" % [ser.damage_multiplier_for(1), ser.damage_multiplier_for(2), ser.damage_multiplier_for(3)])

	# =====================================================================
	# 2. Six attributes / character stat formulas
	# =====================================================================
	var w_stats: PlayerStats = StatsScript.new()
	var w_ch: CharacterDefinition = Data.character("wanderer")
	w_stats.recalculate(w_ch, [], {})
	_check(_near(w_stats.max_hp, 100.0) and _near(w_stats.base_damage, 18.0), "wanderer_hp_damage_baseline", "hp=%.1f dmg=%.1f" % [w_stats.max_hp, w_stats.base_damage])
	_check(_near(w_stats.move_speed, 7.2) and _near(w_stats.ball_speed, 11.2), "wanderer_speed_baseline")
	_check(_near(w_stats.fire_interval, 0.58) and _near(w_stats.crit_chance, 0.05) and _near(w_stats.catch_radius, 1.32) and _near(w_stats.pickup_radius, 1.5), "wanderer_combat_baseline")
	_check(int(w_stats.small_ball_count) == 3 and _near(w_stats.small_ball_damage_mult, 1.0) and not w_stats.pierce_enemies and not w_stats.autofire_only, "wanderer_small_count_and_flags")
	_check(_near(w_stats.reload_time_mult, 1.0) and _near(w_stats.small_reload_time, 0.35) and _near(w_stats.aoe_radius_mult, 1.0) and _near(w_stats.aoe_damage_mult, 1.0) and _near(w_stats.status_damage_mult, 1.0) and _near(w_stats.passive_damage_mult, 1.0) and _near(w_stats.damage_taken_mult, 1.0), "wanderer_secondary_baselines")

	var r_ch: CharacterDefinition = Data.character("rapidist")
	var r_stats: PlayerStats = StatsScript.new()
	r_stats.recalculate(r_ch, [], {})
	_check(_near(r_stats.max_hp, 92.0), "rapidist_endurance4_hp92", "%.1f" % r_stats.max_hp)
	_check(_near(r_stats.base_damage, 12.0), "rapidist_strength4_damage_x0_75", "%.2f" % r_stats.base_damage)
	_check(_near(r_stats.fire_interval, 0.29), "rapidist_fire_interval_halved", "%.3f" % r_stats.fire_interval)
	_check(_near(r_stats.move_speed, 7.4) and _near(r_stats.ball_speed, 11.6), "rapidist_speed6_movement_ball_speed", "move=%.2f ball=%.2f" % [r_stats.move_speed, r_stats.ball_speed])
	_check(_near(r_stats.crit_chance, 0.05) and _near(r_stats.reload_time_mult, 1.0), "rapidist_dex5_crit_reload")
	_check(r_stats.autofire_only and r_stats.ignore_fire_penalty and _near(r_stats.aim_spread_deg, 5.0) and r_ch.starting_ball_id == "ember", "rapidist_traits_flags_starter")

	var p_ch: CharacterDefinition = Data.character("piercer")
	var p_stats: PlayerStats = StatsScript.new()
	p_stats.recalculate(p_ch, [], {})
	_check(_near(p_stats.base_damage, 17.0), "piercer_strength6_damage_x0_85", "%.2f" % p_stats.base_damage)
	_check(_near(p_stats.fire_interval, 0.725) and _near(p_stats.reload_time_mult, 1.25) and _near(p_stats.small_reload_time, 0.4375) and _near(p_stats.crit_chance, 0.044), "piercer_dex4_fire_reload_crit", "fi=%.3f reload=%.2f crit=%.3f" % [p_stats.fire_interval, p_stats.reload_time_mult, p_stats.crit_chance])
	_check(_near(p_stats.aoe_radius_mult, 1.06) and _near(p_stats.aoe_damage_mult, 1.06) and _near(p_stats.status_damage_mult, 1.08) and _near(p_stats.passive_damage_mult, 1.06), "piercer_intelligence6_aoe_status_passive", "aoeR=%.2f aoeD=%.2f status=%.2f passive=%.2f" % [p_stats.aoe_radius_mult, p_stats.aoe_damage_mult, p_stats.status_damage_mult, p_stats.passive_damage_mult])
	_check(int(p_stats.small_ball_count) == 3 and _near(p_stats.small_ball_damage_mult, 1.04) and p_stats.pierce_enemies and p_ch.starting_ball_id == "venom", "piercer_leadership6_pierce_starter")
	# Leadership breakpoint: 8 Leadership grants +1 small ball; Intelligence 9 raises AoE.
	var lead_ch: CharacterDefinition = CharacterDefinition.from_dict({"id": "test", "leadership": 8, "intelligence": 9})
	var lead_stats: PlayerStats = StatsScript.new()
	lead_stats.recalculate(lead_ch, [], {})
	_check(int(lead_stats.small_ball_count) == 4 and _near(lead_stats.aoe_radius_mult, 1.24) and _near(lead_stats.aoe_damage_mult, 1.24) and _near(lead_stats.status_damage_mult, 1.32) and _near(lead_stats.passive_damage_mult, 1.24), "leadership_intelligence_formulas", "smalls=%d aoeR=%.2f aoeD=%.2f status=%.2f passive=%.2f" % [int(lead_stats.small_ball_count), lead_stats.aoe_radius_mult, lead_stats.aoe_damage_mult, lead_stats.status_damage_mult, lead_stats.passive_damage_mult])
	# Endurance 9 -> 132 HP; Strength 9 -> 26 damage; Speed 9 -> move 8.0 / ball 12.8; Dex 9 -> fire .3222 / crit .074.
	var attr_ch: CharacterDefinition = CharacterDefinition.from_dict({"id": "test2", "endurance": 9, "strength": 9, "speed": 9, "dexterity": 9, "leadership": 5, "intelligence": 5})
	var attr_stats: PlayerStats = StatsScript.new()
	attr_stats.recalculate(attr_ch, [], {})
	_check(_near(attr_stats.max_hp, 132.0) and _near(attr_stats.base_damage, 26.0), "endurance_strength_formulas", "hp=%.1f dmg=%.1f" % [attr_stats.max_hp, attr_stats.base_damage])
	_check(_near(attr_stats.move_speed, 8.0) and _near(attr_stats.ball_speed, 12.8), "speed_formulas", "move=%.2f ball=%.2f" % [attr_stats.move_speed, attr_stats.ball_speed])
	_check(_near(attr_stats.fire_interval, 0.58 * 5.0 / 9.0) and _near(attr_stats.crit_chance, 0.074) and _near(attr_stats.reload_time_mult, 5.0 / 9.0), "dexterity_formulas", "fi=%.4f crit=%.3f" % [attr_stats.fire_interval, attr_stats.crit_chance])

	# =====================================================================
	# 3. Passives: all 10 modifiers / effects
	# =====================================================================
	var pr1: PlayerStats = StatsScript.new()
	pr1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("rapid_trigger"), 1)], {})
	_check(_near(pr1.fire_interval, 0.58 / 1.15), "passive_rapid_trigger_lv1", "fi=%.4f" % pr1.fire_interval)
	var pr3: PlayerStats = StatsScript.new()
	pr3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("rapid_trigger"), 3)], {})
	_check(_near(pr3.fire_interval, 0.58 / 1.52), "passive_rapid_trigger_lv3", "fi=%.4f" % pr3.fire_interval)

	var sb1: PlayerStats = StatsScript.new()
	sb1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("swift_boots"), 1)], {})
	_check(_near(sb1.move_speed, 7.2 * 1.12) and sb1.ignore_fire_penalty, "passive_swift_boots_lv1", "move=%.3f" % sb1.move_speed)
	var sb3: PlayerStats = StatsScript.new()
	sb3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("swift_boots"), 3)], {})
	_check(_near(sb3.move_speed, 7.2 * 1.40) and sb3.ignore_fire_penalty, "passive_swift_boots_lv3", "move=%.3f" % sb3.move_speed)

	var mc1: PlayerStats = StatsScript.new()
	mc1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("magnet_core"), 1)], {})
	_check(_near(mc1.catch_radius, 1.52) and _near(mc1.pickup_radius, 2.0), "passive_magnet_core_lv1", "catch=%.2f pickup=%.2f" % [mc1.catch_radius, mc1.pickup_radius])
	var mc3: PlayerStats = StatsScript.new()
	mc3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("magnet_core"), 3)], {})
	_check(_near(mc3.catch_radius, 2.0) and _near(mc3.pickup_radius, 3.1), "passive_magnet_core_lv3", "catch=%.2f pickup=%.2f" % [mc3.catch_radius, mc3.pickup_radius])

	var cl1: PlayerStats = StatsScript.new()
	cl1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("crit_lens"), 1)], {})
	_check(_near(cl1.crit_chance, 0.11), "passive_crit_lens_lv1", "crit=%.3f" % cl1.crit_chance)
	var cl3: PlayerStats = StatsScript.new()
	cl3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("crit_lens"), 3)], {})
	_check(_near(cl3.crit_chance, 0.27), "passive_crit_lens_lv3", "crit=%.3f" % cl3.crit_chance)

	var ls1: PlayerStats = StatsScript.new()
	ls1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("launch_spring"), 1)], {})
	_check(_near(ls1.ball_speed, 11.2 * 1.12), "passive_launch_spring_lv1", "ball=%.3f" % ls1.ball_speed)
	var ls3: PlayerStats = StatsScript.new()
	ls3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("launch_spring"), 3)], {})
	_check(_near(ls3.ball_speed, 11.2 * 1.42), "passive_launch_spring_lv3", "ball=%.3f" % ls3.ball_speed)

	var bp1: PlayerStats = StatsScript.new()
	bp1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("blast_powder"), 1)], {})
	_check(_near(bp1.aoe_radius_mult, 1.15) and _near(bp1.aoe_damage_mult, 1.15), "passive_blast_powder_lv1", "r=%.2f d=%.2f" % [bp1.aoe_radius_mult, bp1.aoe_damage_mult])
	var bp3: PlayerStats = StatsScript.new()
	bp3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("blast_powder"), 3)], {})
	_check(_near(bp3.aoe_radius_mult, 1.55) and _near(bp3.aoe_damage_mult, 1.55), "passive_blast_powder_lv3")

	var vt1: PlayerStats = StatsScript.new()
	vt1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("vitality"), 1)], {})
	_check(_near(vt1.max_hp, 120.0), "passive_vitality_lv1", "hp=%.1f" % vt1.max_hp)
	var vt3: PlayerStats = StatsScript.new()
	vt3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("vitality"), 3)], {})
	_check(_near(vt3.max_hp, 175.0), "passive_vitality_lv3", "hp=%.1f" % vt3.max_hp)

	var pl1: PlayerStats = StatsScript.new()
	pl1.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("plating"), 1)], {})
	_check(_near(pl1.damage_taken_mult, 0.92), "passive_plating_lv1", "mult=%.2f" % pl1.damage_taken_mult)
	var pl3: PlayerStats = StatsScript.new()
	pl3.recalculate(w_ch, [PassiveInstance.new(1, Data.passive("plating"), 3)], {})
	_check(_near(pl3.damage_taken_mult, 0.75), "passive_plating_lv3", "mult=%.2f" % pl3.damage_taken_mult)

	var effect_passives := ["ricochet_rune", "corpse_charge"]
	var passives_effect_ok: bool = true
	for epid in effect_passives:
		var ppd: PassiveDefinition = Data.passive(epid)
		if ppd == null or ppd.effects.is_empty():
			passives_effect_ok = false
	_check(passives_effect_ok, "ricochet_and_corpse_charge_are_effect_passives")

	# Combined passives + character stacking (Rapidist + Rapid Trigger Lv1 + Plating Lv1).
	var combo: PlayerStats = StatsScript.new()
	combo.recalculate(r_ch, [PassiveInstance.new(1, Data.passive("rapid_trigger"), 1), PassiveInstance.new(2, Data.passive("plating"), 1)], {})
	_check(_near(combo.fire_interval, 0.29 / 1.15) and _near(combo.damage_taken_mult, 0.92) and _near(combo.base_damage, 12.0), "passives_stack_on_character_stats", "fi=%.4f dt=%.2f dmg=%.1f" % [combo.fire_interval, combo.damage_taken_mult, combo.base_damage])

	# =====================================================================
	# 4. Character selection screen + in-scene traits
	# =====================================================================
	_combat.enter_character_select()
	_check(str(_combat.state) == "select" and paused and _combat.character == null, "character_select_enters_paused_state", "state=%s paused=%s" % [str(_combat.state), str(paused)])
	_check(_combat.hud._char_card_rect(0).has_point(Vector2(100, 200)) and _combat.hud._char_card_rect(1).has_point(Vector2(500, 200)) and _combat.hud._char_card_rect(2).has_point(Vector2(900, 200)), "character_select_three_card_rects")
	var p_key := InputEventKey.new()
	p_key.keycode = KEY_P
	p_key.pressed = true
	_check(not _combat.hud._handle_character_select_input(p_key) and str(_combat.state) == "select" and paused, "character_select_ignores_pause_key")
	# Real key event routed through HUD _unhandled_input while the tree is paused on the select screen.
	_send_key(KEY_2, true)
	await _frames(4)
	_send_key(KEY_2, false)
	await _frames(2)
	_check(str(_combat.state) == "playing" and not paused and _combat.character.id == "rapidist" and str(_pool.get_hud_slots()[0].name) == "餘燼球", "character_select_real_key2_starts_rapidist", "char=%s" % str(_combat.character.id))
	_check(_near(_player.max_hp, 92.0) and _near(_combat.stats.fire_interval, 0.29) and _near(_combat.stats.base_damage, 12.0), "rapidist_applied_to_live_run", "hp=%.0f fi=%.3f dmg=%.0f" % [_player.max_hp, _combat.stats.fire_interval, _combat.stats.base_damage])

	# Rapidist: autofire locked ON; F cannot toggle it off; firing slow ignored; 5 deg aim spread.
	_fresh("rapidist")
	_player.autofire_enabled = false
	_check(bool(_player.wants_to_fire()), "rapidist_fires_even_if_flag_false")
	_player.autofire_enabled = true
	_player.set_process(true)
	_send_key(KEY_F, true)
	await _frames(3)
	_send_key(KEY_F, false)
	await _frames(2)
	_check(_player.autofire_enabled == true and _combat.stats.autofire_only, "rapidist_F_key_cannot_disable_autofire")
	_player.set_process(false)
	# movement with fire penalty flag active = same speed as normal (ignore_fire_penalty)
	_player.set_process(true)
	_player.position = Vector3(0.0, 0.0, 3.5)
	_player._fire_state_timer = 0.0
	_player.firing_slow_active = false
	await _frames(2)
	Input.action_press("move_right")
	var rx0: float = float(_player.position.x)
	await _wait(0.25)
	Input.action_release("move_right")
	await _frames(1)
	var rdx_normal: float = float(_player.position.x) - rx0
	_player.position = Vector3(0.0, 0.0, 3.5)
	_player._fire_state_timer = 5.0
	await _frames(2)
	Input.action_press("move_right")
	var rx1: float = float(_player.position.x)
	await _wait(0.25)
	Input.action_release("move_right")
	await _frames(1)
	var rdx_fire: float = float(_player.position.x) - rx1
	_check((rdx_fire / maxf(0.0001, rdx_normal)) > 0.90, "rapidist_ignores_firing_move_slow", "ratio=%.2f" % (rdx_fire / maxf(0.0001, rdx_normal)))
	_player.set_process(false)
	# aim spread: 24 launches all within 5 deg, at least one off-center
	var max_ang: float = 0.0
	var spread_ok: bool = true
	for i in 24:
		var srt: Dictionary = _spawn_ball_rt("ember", 0)
		var ang: float = rad_to_deg(absf(atan2(float(srt.dir.x), -float(srt.dir.y))))
		max_ang = maxf(max_ang, ang)
		if ang > 5.05:
			spread_ok = false
		_pool._free_runtime_node(srt)
	_check(spread_ok and max_ang > 0.02 and max_ang <= 5.05, "rapidist_aim_spread_within_5deg", "max=%.2f" % max_ang)
	_fresh("wanderer")
	var w_max_ang: float = 0.0
	for i in 8:
		var wrt: Dictionary = _spawn_ball_rt("serrated", 0)
		w_max_ang = maxf(w_max_ang, rad_to_deg(absf(atan2(float(wrt.dir.x), -float(wrt.dir.y)))))
		_pool._free_runtime_node(wrt)
	_check(w_max_ang < 0.001, "wanderer_no_aim_spread", "max=%.4f" % w_max_ang)

	# Piercer: Venom starter, all balls pierce enemies until wall, damage x0.85.
	_fresh("piercer")
	_check(str(_pool.get_hud_slots()[0].name) == "劇毒球" and _combat.stats.pierce_enemies and _near(_combat.stats.base_damage, 17.0), "piercer_live_loadout_and_flags")
	var pierce_enemy = _spawn_enemy("brute", 0.0, 1.5)
	var prt: Dictionary = _spawn_ball_rt("venom", 0)
	var p_hp0: float = float(pierce_enemy.hp)
	var outcome: String = _hit(pierce_enemy, prt)
	_check(outcome == "pass", "piercer_ball_passes_through_enemy", "outcome=" + outcome)
	_check(_near(p_hp0 - float(pierce_enemy.hp), 17.0 * 0.75, 0.01), "piercer_primary_damage_uses_x0_85", "dmg=%.2f" % (p_hp0 - float(pierce_enemy.hp)))
	_check(int(pierce_enemy.get_status("venom").get("stacks", 0)) == 1, "piercer_starts_with_venom_effect")
	var prt2: Dictionary = _spawn_ball_rt("venom", 0)
	# direct call again on same enemy: second contact passes too
	var out2: String = _pool.resolve_enemy_contact(prt2.node, pierce_enemy, Vector2(0, 1), Vector2(0, 1.5))
	if not bool(prt2.get("finished", false)):
		_pool._free_runtime_node(prt2)
	_check(out2 == "pass", "piercer_second_contact_still_passes", "outcome=" + out2)
	# Venom DoT: 14% of base per stack per second, scaled by Intelligence 6 status mult 1.08.
	# Two contacts landed above, so 2 stacks tick together.
	var pv_hp0: float = float(pierce_enemy.hp)
	pierce_enemy._update_statuses(1.0)
	_check(int(pierce_enemy.get_status("venom").get("stacks", 0)) == 2 and _near(pv_hp0 - float(pierce_enemy.hp), 17.0 * 0.14 * 1.08 * 2.0, 0.02), "venom_tick_damage_formula", "tick=%.3f" % (pv_hp0 - float(pierce_enemy.hp)))
	# Venom caps at 5 stacks over repeated hits / refreshes.
	for i in 7:
		var vrt: Dictionary = _spawn_ball_rt("venom", 0)
		_hit(pierce_enemy, vrt)
	_check(int(pierce_enemy.get_status("venom").get("stacks", 0)) == 5, "venom_max_5_stacks", "stacks=%d" % int(pierce_enemy.get_status("venom").get("stacks", 0)))
	_free_enemy(pierce_enemy)

	# =====================================================================
	# 5. Effects: Bleed, Burn, Frost, Spark, Brood, Bomb, Ricochet, Corpse Charge
	# =====================================================================
	# ---- Serrated / Bleed (Wanderer) ----
	_fresh("wanderer")
	var b_enemy = _spawn_enemy("brute", 0.0, 1.5)
	var b_hp0: float = float(b_enemy.hp)
	var brt1: Dictionary = _spawn_ball_rt("serrated", 0)
	_hit(b_enemy, brt1)
	_check(_near(b_hp0 - float(b_enemy.hp), 18.0, 0.01), "serrated_primary_damage", "dmg=%.2f" % (b_hp0 - float(b_enemy.hp)))
	_check(int(b_enemy.get_status("bleed").get("stacks", 0)) == 2, "serrated_adds_2_bleed_stacks", "stacks=%d" % int(b_enemy.get_status("bleed").get("stacks", 0)))
	# Any ball direct hit on a bleeding foe triggers +10% base per stack (2 stacks => 3.6) and does not add Serrated stacks.
	var b_hp1: float = float(b_enemy.hp)
	var smrt: Dictionary = _spawn_small_rt()
	_hit(b_enemy, smrt)
	var sm_dmg: float = b_hp1 - float(b_enemy.hp)
	_check(_near(sm_dmg, 18.0 * 0.55 + 18.0 * 0.10 * 2.0, 0.02), "bleed_burst_on_any_ball_hit", "dmg=%.2f" % sm_dmg)
	_check(int(b_enemy.get_status("bleed").get("stacks", 0)) == 2, "small_ball_does_not_add_bleed_stacks")
	# Own hit adds stacks and bursts first: hp loss = 18 + 3.6, stacks 2 -> 4.
	var b_hp2: float = float(b_enemy.hp)
	var brt2: Dictionary = _spawn_ball_rt("serrated", 0)
	_hit(b_enemy, brt2)
	_check(_near(b_hp2 - float(b_enemy.hp), 18.0 + 18.0 * 0.10 * 2.0, 0.02), "serrated_hit_burst_before_adding_stacks", "dmg=%.2f" % (b_hp2 - float(b_enemy.hp)))
	_check(int(b_enemy.get_status("bleed").get("stacks", 0)) == 4, "serrated_stacks_accumulate", "stacks=%d" % int(b_enemy.get_status("bleed").get("stacks", 0)))
	# Level 2 Serrated: damage x1.35, 3 bleed per hit, cap 10, per stack 14%.
	var ser_slot: Dictionary = _pool.special_slots[0]
	ser_slot.instance.level = 2
	_combat.refresh_stats(true)
	_check(Data.EFFECT_PARAMS["bleed"].stacks[1] == 3 and Data.EFFECT_PARAMS["bleed"].max_stacks[1] == 10 and _near(Data.EFFECT_PARAMS["bleed"].per_stack[1], 0.14), "bleed_level2_params")
	# bleed max cap at Lv2 = 10: fresh enemy, hit 4 times -> stacks 3,6,9,10
	_free_enemy(b_enemy)
	var b2_enemy = _spawn_enemy("brute", 0.0, 1.5)
	for i in 4:
		var bx: Dictionary = _spawn_ball_rt("serrated", 0)
		_hit(b2_enemy, bx)
	_check(int(b2_enemy.get_status("bleed").get("stacks", 0)) == 10, "bleed_cap_10_at_level2", "stacks=%d" % int(b2_enemy.get_status("bleed").get("stacks", 0)))
	# Lv2 first hit on fresh enemy check damage 18*1.35 and stacks 3
	_free_enemy(b2_enemy)
	var b3 = _spawn_enemy("brute", 0.0, 1.5)
	var b3hp: float = float(b3.hp)
	var b3rt: Dictionary = _spawn_ball_rt("serrated", 0)
	_hit(b3, b3rt)
	_check(_near(b3hp - float(b3.hp), 18.0 * 1.35, 0.01) and int(b3.get_status("bleed").get("stacks", 0)) == 3, "serrated_level2_damage_and_stacks", "dmg=%.2f stacks=%d" % [b3hp - float(b3.hp), int(b3.get_status("bleed").get("stacks", 0))])
	_free_enemy(b3)

	# ---- Ember / Burn (Rapidist base 12) ----
	_fresh("rapidist")
	var burn_e = _spawn_enemy("brute", 0.0, 1.5)
	for i in 5:
		var ert: Dictionary = _spawn_ball_rt("ember", 0)
		_hit(burn_e, ert)
	var burn_st: Dictionary = burn_e.get_status("burn")
	_check(int(burn_st.get("stacks", 0)) == 3, "burn_caps_at_3_stacks", "stacks=%d" % int(burn_st.get("stacks", 0)))
	_check(_near(float(burn_st.get("timer", 0.0)), 3.0, 0.06), "burn_duration_3s", "timer=%.2f" % float(burn_st.get("timer", 0.0)))
	var burn_hp0: float = float(burn_e.hp)
	burn_e._update_statuses(1.0)
	var burn_tick: float = burn_hp0 - float(burn_e.hp)
	_check(_near(burn_tick, 12.0 * 0.22 * 3.0, 0.03), "burn_tick_3stacks_22pct_base", "tick=%.3f" % burn_tick)
	_free_enemy(burn_e)

	# ---- Frost: chance freeze, frozen damage bonus, frozen halts movement/attacks ----
	_fresh("wanderer")
	_grant_ball(1, "frost", 1)
	var fr_e = _spawn_enemy("brute", 0.0, 1.5)
	var froze: bool = false
	for i in 80:
		var frt: Dictionary = _spawn_ball_rt("frost", 1)
		_hit(fr_e, frt)
		if fr_e.has_status("frozen"):
			froze = true
			break
	_check(froze, "frost_procs_freeze_eventually")
	var fr_st: Dictionary = fr_e.get_status("frozen")
	_check(not fr_st.is_empty() and _near(float(fr_st.get("data", {}).get("bonus", 0.0)), 0.20) and _near(float(fr_st.get("timer", 0.0)), 1.2, 0.15), "frozen_status_bonus_0_20_timer_1_2", "bonus=%.2f timer=%.2f" % [float(fr_st.get("data", {}).get("bonus", 0.0)), float(fr_st.get("timer", 0.0))])
	var fr_hp0: float = float(fr_e.hp)
	var fr_applied: float = float(fr_e.take_damage_info(_info(100.0, 1.0)))
	_check(_near(fr_applied, 120.0, 0.01) and _near(fr_hp0 - float(fr_e.hp), 120.0, 0.01), "frozen_takes_extra_20pct_damage", "applied=%.2f" % fr_applied)
	_free_enemy(fr_e)
	# Movement + windup freeze check on a fresh high-HP enemy
	var fz_e = _spawn_enemy("brute", 0.0, -4.0)
	fz_e.set_process(false)
	fz_e._spawn_t = fz_e._spawn_dur
	fz_e.attack_timer = 0.0
	fz_e.windup_left = 0.3
	fz_e.windup_total = 0.48
	fz_e.kb = Vector2.ZERO
	fz_e.add_status("frozen", 0, 1.8, {"bonus": 0.2})
	var fz_z0: float = float(fz_e.position.z)
	fz_e._process(0.2)
	_check(_near(float(fz_e.position.z), fz_z0, 0.0001) and _near(float(fz_e.windup_left), 0.3, 0.0001), "frozen_halts_movement_and_windup", "z=%.2f windup=%.2f" % [float(fz_e.position.z), float(fz_e.windup_left)])
	_check(float(fz_e.get_status("frozen").get("timer", 0.0)) < 1.8, "frozen_timer_still_ticks", "timer=%.2f" % float(fz_e.get_status("frozen").get("timer", 0.0)))
	fz_e.clear_statuses()
	fz_e.windup_left = 0.0
	fz_e.attack_timer = 0.0
	fz_e._process(0.2)
	_check(float(fz_e.position.z) > fz_z0 + 0.02, "unfrozen_enemy_resumes_movement", "z %.2f -> %.2f" % [fz_z0, float(fz_e.position.z)])
	_free_enemy(fz_e)
	# Frost level 3 params
	_check(_near(Data.EFFECT_PARAMS["frost"].chance[2], 0.50) and _near(Data.EFFECT_PARAMS["frost"].bonus[2], 0.40) and _near(Data.EFFECT_PARAMS["frost"].duration[2], 1.8), "frost_level3_params")

	# ---- Spark / chain ----
	_fresh("wanderer")
	_grant_ball(1, "spark", 1)
	var sp_main = _spawn_enemy("brute", 0.0, -1.0)
	var sp_n1 = _spawn_enemy("brute", 0.9, -1.6)
	var sp_n2 = _spawn_enemy("brute", -1.0, -1.3)
	var sp_far = _spawn_enemy("brute", 3.5, -4.5)
	var sp_main_hp: float = float(sp_main.hp)
	var sp_far_hp: float = float(sp_far.hp)
	var spr: Dictionary = _spawn_ball_rt("spark", 1)
	_hit(sp_main, spr)
	_check(_near(sp_main_hp - float(sp_main.hp), 18.0 * 0.8, 0.01), "spark_primary_damage", "dmg=%.2f" % (sp_main_hp - float(sp_main.hp)))
	var exp_chain_1: float = 18.0 * (0.8 * 0.45)
	var exp_chain_2: float = exp_chain_1 * float(Data.EFFECT_PARAMS["chain"].falloff)
	# n2 is slightly nearer, so it takes the full 45% and n1 takes the 80% falloff jump.
	_check(_near(100000.0 - float(sp_n2.hp), exp_chain_1, 0.03) and _near(100000.0 - float(sp_n1.hp), exp_chain_2, 0.03), "spark_chains_to_2_nearest_45pct_with_falloff", "n1=%.3f n2=%.3f exp=%.3f/%.3f" % [100000.0 - float(sp_n1.hp), 100000.0 - float(sp_n2.hp), exp_chain_2, exp_chain_1])
	_check(_near(float(sp_far.hp), sp_far_hp, 0.001), "spark_out_of_range_untouched")
	_check(_named("on_ball_hit_enemy", {"kind": "special"}).size() >= 3, "spark_emits_chain_hit_events", "hits=%d" % _named("on_ball_hit_enemy").size())
	_free_enemy(sp_main)
	_free_enemy(sp_n1)
	_free_enemy(sp_n2)
	_free_enemy(sp_far)
	_check(Data.EFFECT_PARAMS["chain"].jumps[1] == 3 and _near(Data.EFFECT_PARAMS["chain"].damage[2], 0.65) and _near(Data.EFFECT_PARAMS["chain"].range[2], 4.2), "chain_level_up_params")

	# ---- Brood / temp balls ----
	_fresh("wanderer")
	_grant_ball(1, "brood", 1)
	var bd_e = _spawn_enemy("brute", 0.0, 1.5)
	var brooded: bool = false
	for i in 90:
		var bdrt: Dictionary = _spawn_ball_rt("brood", 1)
		_hit(bd_e, bdrt)
		if _pool.temp_balls.size() > 0:
			brooded = true
			break
	_check(brooded, "brood_procs_temporary_ball")
	_check(_pool.temp_balls.size() <= int(Data.EFFECT_PARAMS["brood"].get("cap", 6)), "brood_temp_ball_cap_respected", "count=%d" % _pool.temp_balls.size())
	# Cap: spawn_temp_ball returns false beyond 6 alive
	_pool.clear_active()
	_pool.enabled = false
	var cap_ok: bool = true
	for i in 6:
		if not _pool.spawn_temp_ball(Vector2(0, 3.5), Vector2(0, -1), 999):
			cap_ok = false
	var seventh: bool = _pool.spawn_temp_ball(Vector2(0, 3.5), Vector2(0, -1), 999)
	_check(cap_ok and not seventh and _pool.temp_balls.size() == 6, "brood_cap_blocks_7th_temp_ball", "count=%d" % _pool.temp_balls.size())
	_pool.clear_active()
	_pool.enabled = false
	_free_enemy(bd_e)
	# temp ball uses small-ball damage (pierce/hit behavior uses normal resolve)
	_grant_ball(1, "serrated", 1)
	var td_e = _spawn_enemy("brute", 0.0, 1.5)
	_pool.spawn_temp_ball(Vector2(0, 3.0), Vector2(0, -1), 999)
	var temp_rt: Dictionary = _pool.temp_balls[0]
	_pool.clear_active()  # free old node, we spawn a fresh temp rt for hit check
	var trt: Dictionary = _pool._spawn_ball("temp", Data.ball("small"), null, {}, -1, Vector2(0, -1), Vector2(0, 4.3))
	var thp0: float = float(td_e.hp)
	_hit(td_e, trt)
	_check(_near(thp0 - float(td_e.hp), 18.0 * 0.55 * 1.0, 0.01), "temp_ball_small_ball_damage", "dmg=%.2f" % (thp0 - float(td_e.hp)))
	_free_enemy(td_e)

	# ---- Bomb: direct hit consumed -> AoE + 3s cooldown; BombEffect owns the burst ----
	_fresh("wanderer")
	_grant_ball(1, "bomb", 1)
	var bm_main = _spawn_enemy("brute", 0.0, 1.5)
	var bm_near = _spawn_enemy("brute", 0.8, 1.7)
	var bm_far = _spawn_enemy("brute", 3.2, 1.7)
	var bm_main_hp: float = float(bm_main.hp)
	var bm_rt: Dictionary = _spawn_ball_rt("bomb", 1)
	var bm_out: String = _hit(bm_main, bm_rt)
	_check(bm_out == "consumed", "bomb_consumed_on_hit", "outcome=" + bm_out)
	_check(_near(bm_main_hp - float(bm_main.hp), 18.0 * 0.9, 0.01), "bomb_primary_damage", "dmg=%.2f" % (bm_main_hp - float(bm_main.hp)))
	var exp_burst: float = 18.0 * (0.9 * 0.55)
	_check(_near(100000.0 - float(bm_near.hp), exp_burst, 0.03), "bomb_effect_burst_hits_nearby_55pct", "dmg=%.3f exp=%.3f" % [100000.0 - float(bm_near.hp), exp_burst])
	_check(_near(100000.0 - float(bm_main.hp), 18.0 * 0.9, 0.01), "bomb_burst_excludes_primary", "dmg=%.2f" % (100000.0 - float(bm_main.hp)))
	_check(_near(float(bm_far.hp), 100000.0, 0.001), "bomb_burst_out_of_range_untouched")
	var bm_slot: Dictionary = _pool.special_slots[1]
	_check(str(bm_slot.state) == "cooldown" and _near(float(bm_slot.timer_total), 3.0, 0.001) and float(bm_slot.timer_left) > 2.8, "bomb_3s_cooldown_after_consumed", "state=%s t=%.2f" % [str(bm_slot.state), float(bm_slot.timer_total)])
	_check(_named("on_ball_expired", {"reason": "consumed"}).size() == 1, "bomb_consume_event_emitted")
	_check(Data.EFFECT_PARAMS["bomb"].radius[1] == 1.15 and _near(Data.EFFECT_PARAMS["bomb"].damage[1], 0.65) and Data.EFFECT_PARAMS["bomb"].radius[2] == 1.30, "bomb_level_up_params")
	_free_enemy(bm_main)
	_free_enemy(bm_near)
	_free_enemy(bm_far)

	# ---- Ricochet Rune: wall bounces stack next-hit damage, consumed on hit ----
	_fresh("wanderer")
	_grant_passive(0, "ricochet_rune", 1)
	var rico_e = _spawn_enemy("brute", 0.0, 1.5)
	var rrt: Dictionary = _spawn_ball_rt("serrated", 0)
	for i in 5:
		_combat.events.trigger("on_ball_bounce_wall", {"runtime": rrt, "position": Vector2(0, 0), "normal": Vector2(0, 1)})
	_check(int(rrt.effect_state.get("ricochet_stacks", 0)) == 3, "ricochet_runes_cap_3_stacks_lv1", "stacks=%d" % int(rrt.effect_state.get("ricochet_stacks", 0)))
	var rico_hp0: float = float(rico_e.hp)
	_hit(rico_e, rrt)
	var rico_dmg: float = rico_hp0 - float(rico_e.hp)
	_check(_near(rico_dmg, 18.0 * 1.0 * (1.0 + 3.0 * 0.12), 0.02), "ricochet_bonus_damage_36pct_at_3_stacks", "dmg=%.2f" % rico_dmg)
	_check(int(rrt.effect_state.get("ricochet_stacks", 0)) == 0, "ricochet_stacks_consumed_on_hit")
	_free_enemy(rico_e)
	# Fresh target: without bounce stacks the ball deals plain Serrated damage (no pre-existing bleed stacks).
	var rico_plain_e = _spawn_enemy("brute", 0.0, 1.5)
	var r2: Dictionary = _spawn_ball_rt("serrated", 0)
	var rico_hp1: float = float(rico_plain_e.hp)
	_hit(rico_plain_e, r2)
	_check(_near(rico_hp1 - float(rico_plain_e.hp), 18.0, 0.01), "ricochet_no_stacks_plain_damage", "dmg=%.2f" % (rico_hp1 - float(rico_plain_e.hp)))
	_free_enemy(rico_plain_e)
	# Lv3 Ricochet params: per stack 20%, max 5 -> up to +100%, scaled by passive_damage_mult (Intelligence 5 = 1.0)
	_grant_passive(0, "ricochet_rune", 3)
	var rico3_e = _spawn_enemy("brute", 0.0, 1.5)
	var r3: Dictionary = _spawn_ball_rt("serrated", 0)
	for i in 9:
		_combat.events.trigger("on_ball_bounce_wall", {"runtime": r3})
	_check(int(r3.effect_state.get("ricochet_stacks", 0)) == 5, "ricochet_lv3_max_5_stacks", "stacks=%d" % int(r3.effect_state.get("ricochet_stacks", 0)))
	var rico3_hp: float = float(rico3_e.hp)
	_hit(rico3_e, r3)
	_check(_near(rico3_hp - float(rico3_e.hp), 18.0 * 2.0, 0.02), "ricochet_lv3_plus_100pct_damage", "dmg=%.2f" % (rico3_hp - float(rico3_e.hp)))
	_free_enemy(rico3_e)

	# ---- Corpse Charge: on-kill explosion deals 90% base to nearby foes ----
	_fresh("wanderer")
	_grant_passive(1, "corpse_charge", 1)
	var cc_a = _spawn_enemy("brute", 0.0, 1.0, 5.0)
	var cc_b = _spawn_enemy("brute", 0.7, 1.2, 100000.0)
	var cc_far = _spawn_enemy("brute", 3.5, 1.2, 100000.0)
	_combat.effect_damage(cc_a, _info(50.0, 1.0, "test_kill"))
	_check(cc_a.is_dead, "corpse_charge_test_kill_lands")
	_check(_near(100000.0 - float(cc_b.hp), 18.0 * 0.90, 0.03), "corpse_charge_death_explosion_90pct", "dmg=%.3f" % (100000.0 - float(cc_b.hp)))
	_check(_near(float(cc_far.hp), 100000.0, 0.001), "corpse_charge_out_of_range_untouched")
	_free_enemy(cc_a)
	_free_enemy(cc_b)
	_free_enemy(cc_far)
	_check(_near(Data.EFFECT_PARAMS["corpse_charge"].damage[1], 1.25) and _near(Data.EFFECT_PARAMS["corpse_charge"].radius[2], 2.9), "corpse_charge_level_up_params")

	# =====================================================================
	# 6. XP gems, magnet radius, level-up draft + card rules
	# =====================================================================
	_fresh("wanderer")
	_check(_um.level == 1 and _near(_um.xp, 0.0) and _near(_um.xp_to_next, 25.0) and _um.gold == 0, "fresh_run_initial_progress", "lv=%d xpNext=%.0f gold=%d" % [_um.level, _um.xp_to_next, _um.gold])
	_check(_um.rerolls_free_left == 2 and _um.banishes_left == 2 and _um.passive_slots.size() == 4 and _um.passive_slots[0] == null, "fresh_run_draft_resources")
	_check(_combat.materials.has("ember_shard") and int(_combat.materials.get("ember_shard", -1)) == 0, "materials_tracker_initialised")
	# Kill in scene -> xp gem drops + on_enemy_killed event
	var drop_e = _spawn_enemy("mireling", 0.0, 2.0, 10.0)
	var kills_before: int = int(_combat.kills)
	_combat.effect_damage(drop_e, _info(50.0, 1.0, "test_kill"))
	_check(_named("on_enemy_killed").size() == 1 and int(_combat.kills) == kills_before + 1, "enemy_death_emits_on_enemy_killed", "events=%d kills=%d" % [_named("on_enemy_killed").size(), int(_combat.kills)])
	_check(_dm.gem_count() == 1 and _dm.total_value() == Data.xp_for_enemy("mireling"), "kill_spawns_xp_gem_with_enemy_xp", "gems=%d value=%d" % [_dm.gem_count(), _dm.total_value()])
	_free_enemy(drop_e)
	# Gem outside magnet radius stays; gem inside magnet radius flies in and grants XP.
	_dm.clear()
	_dm.spawn_xp(Vector2(0.0, -5.0), 5)
	var far_gem_ok: bool = false
	for i in 20:
		_dm.update(0.05)
	far_gem_ok = _dm.gem_count() == 1 and _near(_um.xp, 0.0, 0.001)
	_check(far_gem_ok, "xp_gem_outside_magnet_stays", "gems=%d xp=%.1f" % [_dm.gem_count(), _um.xp])
	_dm.clear()
	_player.position = Vector3(0.0, 0.0, 3.0)
	var before_xp: float = float(_um.xp)
	_dm.spawn_xp(Vector2(1.2, 2.2), 4)  # 1.44u away, inside base pickup*2.5 magnet
	for i in 60:
		_dm.update(0.05)
	_check(_dm.gem_count() == 0 and _near(_um.xp - before_xp, 4.0, 0.001), "xp_gem_in_magnet_flys_to_player_and_collects", "gems=%d gained=%.1f" % [_dm.gem_count(), _um.xp - before_xp])
	_check(_named("on_xp_collected").size() >= 1, "xp_collect_event_emitted")
	# Magnet Core widens pickup radius -> gem collected from farther (base 1.5 vs +0.5).
	_dm.clear()
	_grant_passive(2, "magnet_core", 1)
	_um.passive_slots[2] = null  # remove passive card so draft pool stays clean; keep stat test scalar below
	_combat.refresh_stats(true)
	_check(_near(_combat.stats.pickup_radius, 1.5), "pickup_radius_restored_without_magnet_core")

	# ---- Draft opens on full XP, pauses tree, 3 unique cards, explicit next-level text ----
	_fresh("wanderer")
	var cands: Array = _um.build_candidates()
	var new_special: int = 0
	var new_passive: int = 0
	var up_special: int = 0
	var keys_seen: Dictionary = {}
	var dup_candidate: bool = false
	for c in cands:
		var ck: String = str(c.item_key)
		if keys_seen.has(ck):
			dup_candidate = true
		keys_seen[ck] = true
		match str(c.card_type):
			"ball_new": new_special += 1
			"passive_new": new_passive += 1
			"ball_upgrade": up_special += 1
	_check(new_special == 7 and new_passive == 10 and up_special == 1 and not dup_candidate, "base_loadout_candidates_7_new_orbs_10_passives_serrated_upgrade", "ballNew=%d passiveNew=%d ballUp=%d" % [new_special, new_passive, up_special])
	# Owned specials are not offered as new; full special slots exclude new specials.
	_grant_ball(1, "ember", 3)  # max level
	_grant_ball(2, "frost", 1)
	_grant_ball(3, "bomb", 1)
	_um.passive_slots[0] = PassiveInstance.new(_combat.next_uid(), Data.passive("vitality"), 1)
	_um.passive_slots[1] = PassiveInstance.new(_combat.next_uid(), Data.passive("plating"), 3)  # max level
	_um.passive_slots[2] = PassiveInstance.new(_combat.next_uid(), Data.passive("crit_lens"), 2)
	_um.passive_slots[3] = PassiveInstance.new(_combat.next_uid(), Data.passive("rapid_trigger"), 1)
	_combat.refresh_stats(true)
	var cands2: Array = _um.build_candidates()
	var c2_new_special: int = 0
	var c2_new_passive: int = 0
	var c2_bad: Array = []
	for c in cands2:
		var id2: String = str(c.id)
		match str(c.card_type):
			"ball_new":
				c2_new_special += 1
			"passive_new":
				c2_new_passive += 1
			"ball_upgrade":
				if id2 == "ember" or id2 == "serrated" and int(_pool.special_slots[0].instance.level) >= 3:
					c2_bad.append("up:" + id2)
			"passive_upgrade":
				if id2 == "plating":
					c2_bad.append("up:" + id2)
	_check(c2_new_special == 0 and c2_new_passive == 0, "full_slots_exclude_new_equipment", "newSpecial=%d newPassive=%d" % [c2_new_special, c2_new_passive])
	_check(not c2_bad.has("up:ember") and not c2_bad.has("up:plating"), "max_level_items_excluded_from_draft", str(c2_bad))
	# Banished key never appears again
	_um.banished_keys.append("special:frost")
	_um.banished_keys.append("passive:vitality")
	var ban_ok: bool = true
	for c in _um.build_candidates():
		if str(c.item_key) == "special:frost" or str(c.item_key) == "passive:vitality":
			ban_ok = false
	_check(ban_ok, "banished_items_excluded_from_candidates")

	# ---- Fresh run: XP fill opens draft, pauses, 3 unique numeric cards ----
	_fresh("wanderer")
	_check(_open_draft(), "xp_full_opens_draft")
	_check(paused and bool(_um.draft_active) and _um.pending_level_ups == 1 and _um.level == 2, "draft_pauses_tree_and_levels_up", "paused=%s lv=%d" % [str(paused), _um.level])
	_check(_um.draft_options.size() == 3, "draft_offers_three_cards", "count=%d" % _um.draft_options.size())
	var draft_keys: Dictionary = {}
	var texts_ok2: bool = true
	for c in _um.draft_options:
		draft_keys[str(c.item_key)] = true
		var txt: String = str(c.get("text", ""))
		if txt == "" or not (txt.contains("%") or txt.contains("x") or txt.contains("+")):
			texts_ok2 = false
	_check(draft_keys.size() == 3 and texts_ok2, "draft_cards_unique_and_numeric_text")
	_check(_named("on_level_up").size() >= 1, "level_up_event_emitted")
	# HUD geometry hooks for draft/select overlays
	_check(_combat.hud._draft_card_rect(0).has_point(_combat.hud._draft_card_rect(0).get_center()) and _combat.hud._draft_card_rect(2).has_point(_combat.hud._draft_card_rect(2).get_center()) and _combat.hud._reroll_rect().has_point(_combat.hud._reroll_rect().get_center()) and _combat.hud._banish_rect().has_point(_combat.hud._banish_rect().get_center()) and _combat.hud._skip_rect().has_point(_combat.hud._skip_rect().get_center()), "hud_draft_button_rects")

	# ---- Reroll: 2 free, then gold cost 15 / 30 / 45 increasing ----
	var free_before: int = int(_um.rerolls_free_left)
	var gold_before_r: int = int(_um.gold)
	var rr1: bool = _um.reroll_draft()
	_check(rr1 and _um.rerolls_free_left == free_before - 1 and _um.gold == gold_before_r and _um.draft_options.size() == 3, "reroll_first_free")
	var rr2: bool = _um.reroll_draft()
	_check(rr2 and _um.rerolls_free_left == 0 and _um.gold == gold_before_r, "reroll_second_free")
	_check(_um.reroll_cost() == int(Data.REROLL_BASE_COST) and not _um.can_reroll() and not _um.reroll_draft(), "reroll_without_gold_blocked", "cost=%d gold=%d" % [_um.reroll_cost(), _um.gold])
	_um.gold = 20
	var rr3: bool = _um.reroll_draft()
	_check(rr3 and _um.rerolls_paid == 1 and _um.gold == 5 and _um.reroll_cost() == 30, "reroll_paid_15_then_cost_30", "gold=%d cost=%d" % [_um.gold, _um.reroll_cost()])
	_um.gold = 40
	var rr4: bool = _um.reroll_draft()
	_check(rr4 and _um.rerolls_paid == 2 and _um.gold == 10 and _um.reroll_cost() == 45, "reroll_paid_30_then_cost_45", "gold=%d cost=%d" % [_um.gold, _um.reroll_cost()])

	# ---- Banish: 2 per run, replaces option, never appears again ----
	_fresh("wanderer")
	_open_draft()
	var b_idx_key: String = str(_um.draft_options[0].item_key)
	var b1: bool = _um.banish_card(0)
	_check(b1 and _um.banishes_left == 1 and _um.banished_keys.has(b_idx_key), "banish_first_marks_key_and_uses_charge", "banished=%s" % b_idx_key)
	var after_keys: Dictionary = {}
	for c in _um.draft_options:
		after_keys[str(c.item_key)] = true
	_check(_um.draft_options.size() == 3 and after_keys.size() == 3 and str(_um.draft_options[0].item_key) != b_idx_key and not after_keys.has(b_idx_key), "banish_replaces_with_new_unique_card", str(after_keys.keys()))
	var ban_still_absent: bool = true
	for i in 12:
		_um.rerolls_free_left = 2
		_um.reroll_draft()
		for c in _um.draft_options:
			if str(c.item_key) == b_idx_key:
				ban_still_absent = false
	_check(ban_still_absent, "banished_item_never_reappears_in_drafts")
	var b2: bool = _um.banish_card(1)
	_check(b2 and _um.banishes_left == 0 and not _um.can_banish() and not _um.banish_card(0), "banish_second_uses_last_charge")

	# ---- Skip: +10 gold, +12% max HP heal, closes draft/unpauses ----
	_fresh("wanderer")
	_open_draft()
	_player.hp = 50.0
	var skip_ok: bool = _um.skip_draft()
	_check(skip_ok and _um.gold == int(Data.SKIP_GOLD) and _um.skip_count == 1, "skip_grants_10_gold", "gold=%d" % _um.gold)
	_check(_near(_player.hp, 50.0 + 100.0 * 0.12, 0.001), "skip_heals_12pct_max_hp", "hp=%.2f" % _player.hp)
	_check(not _um.draft_active and not paused and _um.pending_level_ups == 0, "skip_closes_draft_and_unpauses")
	# Two skips bank 20 gold, enough to pay the first paid reroll (15 gold) in the next draft.
	_open_draft()
	var skip2_ok: bool = _um.skip_draft()
	_check(skip2_ok and _um.gold == 20 and _um.skip_count == 2, "second_skip_banks_20_gold", "gold=%d" % _um.gold)
	_open_draft()
	_um.rerolls_free_left = 0
	var paid_with_skip_gold: bool = _um.reroll_draft()
	_check(paid_with_skip_gold and _um.gold == 5 and _um.rerolls_paid == 1, "skip_gold_spends_on_paid_reroll_15", "gold=%d paid=%d" % [_um.gold, _um.rerolls_paid])
	_um.choose(0)
	_check(not _um.draft_active and not paused, "choose_after_paid_reroll_closes_draft")

	# ---- Apply each card type through real draft choose ----
	# 1) new special ball
	_fresh("wanderer")
	_open_draft()
	var card_bnew: Dictionary = _um._make_ball_card("new", Data.ball("frost"), 1, -1)
	var comp_before: int = _combat.events.component_count()
	var ok_bn: bool = _inject_and_choose(card_bnew)
	var new_inst: BallInstance = _pool.special_slots[1].get("instance", null)
	_check(ok_bn and new_inst != null and new_inst.ball_id() == "frost" and new_inst.level == 1, "choose_new_special_installs_frost", "slot1=%s" % (str(new_inst.ball_id()) if new_inst != null else "null"))
	_check(not _um.draft_active and not paused and _um.picked_count == 1 and _pool.special_slots[1].state == "ready", "choose_closes_draft_and_slot_ready")
	_check(_combat.events.component_count() == comp_before + 1, "new_special_registers_effect_component", "components %d -> %d" % [comp_before, _combat.events.component_count()])
	_check(_named("on_upgrade_chosen").size() == 1, "upgrade_chosen_event_emitted")
	# 2) upgrade special ball
	_open_draft()
	var card_bup: Dictionary = _um._make_ball_card("upgrade", Data.ball("frost"), 2, 1)
	var ok_bu: bool = _inject_and_choose(card_bup)
	_check(ok_bu and new_inst.level == 2 and _near(Data.ball("frost").damage_multiplier_for(2), 0.8 * 1.35), "choose_upgrade_special_increases_level", "lv=%d" % new_inst.level)
	# component rebuilt at level 2
	var frost_comp_ok: bool = false
	for c in _combat.events._components:
		if c.owner_id == "frost" and c.level == 2:
			frost_comp_ok = true
	_check(frost_comp_ok, "upgrade_rebuilds_effect_component_at_new_level")
	# 3) new passive
	_open_draft()
	var comp_before2: int = _combat.events.component_count()
	var card_pnew: Dictionary = _um._make_passive_card("new", Data.passive("vitality"), 1, -1)
	var hp_before_v: float = float(_player.hp)
	var max_before_v: float = float(_player.max_hp)
	var ok_pn: bool = _inject_and_choose(card_pnew)
	_check(ok_pn and _um.passive_slots[0] != null and _um.passive_slots[0].passive_id() == "vitality" and _um.passive_slots[0].level == 1, "choose_new_passive_installs_vitality")
	_check(_near(_player.max_hp, max_before_v + 20.0) and _near(_player.hp, hp_before_v + 20.0), "vitality_max_hp_growth_heals_delta", "hp=%.1f/%.1f" % [_player.hp, _player.max_hp])
	_check(_combat.events.component_count() == comp_before2, "passive_without_effect_adds_no_component")
	# 4) upgrade passive to Lv2 -> +25 max HP and heal +25
	_open_draft()
	var card_pup: Dictionary = _um._make_passive_card("upgrade", Data.passive("vitality"), 2, 0)
	var ok_pu: bool = _inject_and_choose(card_pup)
	_check(ok_pu and _um.passive_slots[0].level == 2 and _near(_combat.stats.max_hp, 145.0) and _near(_player.hp, _player.max_hp), "choose_upgrade_passive_vitality_lv2_heals_25", "lv=%d hp=%.1f max=%.1f" % [_um.passive_slots[0].level, _player.hp, _player.max_hp])
	# 5) passive effect components: picking Ricochet Rune / Corpse Charge rebuilds global components
	_open_draft()
	var ok_pr: bool = _inject_and_choose(_um._make_passive_card("new", Data.passive("ricochet_rune"), 1, -1))
	var has_rico_comp: bool = false
	var has_corpse_comp: bool = false
	for c in _combat.events._components:
		if c.owner_id == "ricochet_rune":
			has_rico_comp = true
		if c.owner_id == "corpse_charge":
			has_corpse_comp = true
	_check(ok_pr and has_rico_comp and not has_corpse_comp, "choose_ricochet_rune_registers_global_component")
	_open_draft()
	var ok_pc: bool = _inject_and_choose(_um._make_passive_card("new", Data.passive("corpse_charge"), 1, -1))
	for c in _combat.events._components:
		if c.owner_id == "corpse_charge":
			has_corpse_comp = true
	_check(ok_pc and has_corpse_comp, "choose_corpse_charge_registers_global_component")

	# ---- Multi-level XP opens draft twice sequentially ----
	_fresh("wanderer")
	_um.add_xp(_um.xp_to_next + Data.xp_to_next(2))
	_check(_um.level == 3 and _um.pending_level_ups == 2 and _um.draft_active and paused, "multi_level_xp_queues_two_drafts", "lv=%d pending=%d" % [_um.level, _um.pending_level_ups])
	var first_pick: bool = _um.choose(0)
	_check(first_pick and _um.draft_active and _um.pending_level_ups == 1 and paused, "first_pick_keeps_draft_open_for_second_level")
	var second_pick: bool = _um.choose(0)
	_check(second_pick and not _um.draft_active and _um.pending_level_ups == 0 and not paused, "second_pick_closes_second_draft")

	# ---- HUD input routing: draft keys/mouse hooks ----
	_fresh("wanderer")
	_open_draft()
	_combat.hud._draft_arm_now_for_test()
	var ban_key_before: int = int(_um.banishes_left)
	var bkey := InputEventKey.new()
	bkey.keycode = KEY_B
	bkey.pressed = true
	_combat.hud._handle_draft_input(bkey)
	_check(bool(_combat.hud._banish_mode) and int(_um.banishes_left) == ban_key_before, "hud_B_enters_banish_mode_without_spending")
	var ban_click := InputEventMouseButton.new()
	ban_click.button_index = MOUSE_BUTTON_LEFT
	ban_click.pressed = true
	ban_click.position = _combat.hud._draft_card_rect(0).get_center()
	_combat.hud._handle_draft_input(ban_click)
	_check(int(_um.banishes_left) == ban_key_before - 1 and not bool(_combat.hud._banish_mode), "hud_click_card_in_banish_mode_banishes")
	# reroll button click (free left 2)
	var rr_click := InputEventMouseButton.new()
	rr_click.button_index = MOUSE_BUTTON_LEFT
	rr_click.pressed = true
	rr_click.position = _combat.hud._reroll_rect().get_center()
	var free_before_click: int = int(_um.rerolls_free_left)
	_combat.hud._handle_draft_input(rr_click)
	_check(int(_um.rerolls_free_left) == free_before_click - 1, "hud_click_reroll_button_uses_free_reroll")
	# Reroll re-arms the per-draft guard; deliberate inputs are tested after the guard.
	_combat.hud._draft_arm_now_for_test()
	# skip via real [S] key event routed through HUD while draft pauses the tree
	_send_key(KEY_S, true)
	await _frames(4)
	_send_key(KEY_S, false)
	await _frames(2)
	_check(not _um.draft_active and not paused and _um.skip_count == 1, "hud_real_S_key_skips_draft")
	# key 1 picks a card
	_open_draft()
	_combat.hud._draft_arm_now_for_test()
	var before_picked: int = int(_um.picked_count)
	var k1 := InputEventKey.new()
	k1.keycode = KEY_1
	k1.pressed = true
	_combat.hud._handle_draft_input(k1)
	_check(_um.picked_count == before_picked + 1 and not _um.draft_active and not paused, "hud_1_key_picks_first_card")

	# ---- Player defense: Plating reduces damage taken; on_player_damaged reports applied ----
	_fresh("wanderer")
	_grant_passive(0, "plating", 1)
	_player.alive = true
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_events.clear()
	var pl_applied: float = float(_player.apply_damage(20.0))
	_check(_near(pl_applied, 18.4, 0.01) and _near(float(_player.hp), 100.0 - 18.4, 0.01), "plating_reduces_player_damage_taken", "applied=%.2f hp=%.2f" % [pl_applied, float(_player.hp)])
	var pdmg_ev: Array = _named("on_player_damaged")
	_check(pdmg_ev.size() == 1 and _near(float(pdmg_ev[0].payload.amount), 18.4, 0.01), "on_player_damaged_event_reports_applied", str(pdmg_ev[0].payload.amount) if pdmg_ev.size() > 0 else "none")
	# HUD wrap helper sanity for long card text
	_check(_combat.hud._wrap_text("DMG x1.00 -> x1.35. Bleed 2 -> 3 per hit (cap 8 -> 10), +10% -> +14% per stack.", 25).size() >= 3, "hud_wrap_text_handles_long_numeric_notes")

	# ---- cleanup / report ----
	_combat.get_tree().paused = false
	_pool.clear_active()
	_dm.clear()
	_combat.queue_free()
	await _frames(2)
	print("PHASE2_RESULT pass=%d fail=%d" % [_pass, _fail])
	Engine.time_scale = 1.0
	quit(1 if _fail > 0 else 0)
