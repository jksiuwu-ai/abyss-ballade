extends SceneTree
## Phase 4 gate test: Fusion Reactor, 6 fusion recipes, Fission rollback, APEX Evolution,
## evolved runtime scaling, recipe validation, draft integration and modal input routing.

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _player
var _pool
var _um
var _fm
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


func _near(a: float, b: float, eps: float = 0.02) -> bool:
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


func _silence_waves() -> void:
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.spawn_cursor = 0
	_combat.intermission = 0.0
	_combat.pending_next = -1
	_clear_enemies()


func _fresh(character_id: String = "wanderer") -> void:
	_combat.start_run(character_id)
	_combat.events.allow_random_crits = false
	_silence_waves()
	if _combat.projectiles != null:
		_combat.projectiles.clear()
	_events.clear()
	_pool.enabled = false
	_player.set_process(false)
	_combat.drop_manager.clear()


func _clear_slots() -> void:
	for i in _pool.special_slots.size():
		var slot: Dictionary = _pool.special_slots[i]
		slot["runtime"] = {}
		slot["instance"] = null
		slot["state"] = "empty"
		slot["timer_left"] = 0.0
		slot["timer_total"] = 0.0
		slot["flash"] = 0.0
		slot["ready_since"] = _pool.clock


func _set_slot(slot_index: int, ball_id: String, level: int = 1, state: String = "ready", evolved: bool = false) -> BallInstance:
	var slot: Dictionary = _pool.special_slots[slot_index]
	var inst := BallInstance.new(_combat.next_uid(), Data.ball(ball_id), level)
	inst.evolved = evolved
	if Data.is_fusion_id(ball_id):
		inst.fused = true
	slot["runtime"] = {}
	slot["instance"] = inst
	slot["state"] = state
	slot["timer_left"] = 0.0
	slot["timer_total"] = 0.0
	slot["flash"] = 0.0
	_pool.clock += 0.001
	slot["ready_since"] = float(_pool.clock)
	return inst


func _spawn_high(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp
	return e


func _free_enemy(e) -> void:
	if e == null:
		return
	_combat.enemies.erase(e)
	e.queue_free()


func _spawn_ball_rt(slot_index: int) -> Dictionary:
	var slot: Dictionary = _pool.special_slots[slot_index]
	var inst: BallInstance = slot.get("instance", null)
	if inst == null:
		return {}
	return _pool._spawn_ball("special", inst.definition, inst, slot, slot_index, Vector2(0, -1), Vector2(0, 4.3))


func _hit(enemy, rt: Dictionary) -> String:
	if rt.is_empty():
		return "none"
	var ep := Vector2(float(enemy.position.x), float(enemy.position.z))
	var outcome: String = _pool.resolve_enemy_contact(rt.node, enemy, Vector2(0, 1), ep)
	if not bool(rt.get("finished", false)):
		_pool._free_runtime_node(rt)
	return outcome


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
	_fm = _combat.fusion_manager
	_combat.events.triggered.connect(func(id, payload): _events.append({"id": id, "payload": payload}))
	_combat.events.allow_random_crits = false
	_fresh()

	_test_fusion_data()
	_test_reactor_modal()
	_test_all_recipes()
	_test_recipe_and_fission_guards()
	_test_evolution_and_effect_power()
	_test_siegebreaker_runtime()
	_test_draft_and_ballpool_integration()
	await _test_reactor_hud_input()

	_combat.get_tree().paused = false
	_combat.projectiles.clear()
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_combat.queue_free()
	await _frames(2)
	print("PHASE4_RESULT pass=%d fail=%d" % [_pass, _fail])
	Engine.time_scale = 1.0
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. Fusion data catalog
# ===========================================================================
func _test_fusion_data() -> void:
	_check(Data.fusion_recipe_count() == 6 and Data.fusion_ids().size() == 6, "six_fusion_recipes_and_ids", "recipes=%d ids=%d" % [Data.fusion_recipe_count(), Data.fusion_ids().size()])
	var base_ids: Array = Data.special_ids()
	_check(base_ids.size() == 8 and not base_ids.has("cinderfang"), "base_special_pool_remains_8_without_fusion_orbs")
	var results: Dictionary = {}
	var pairs: Dictionary = {}
	var data_ok: bool = true
	for i in 6:
		var rec: Dictionary = Data.fusion_recipe(i)
		var inputs: Array = rec.get("inputs", [])
		if inputs.size() != 2 or str(inputs[0]) == str(inputs[1]):
			data_ok = false
			continue
		for inp in inputs:
			if not base_ids.has(str(inp)):
				data_ok = false
		var res: String = str(rec.result)
		if results.has(res):
			data_ok = false
		results[res] = true
		var pair_key: String = "%s+%s" % [str(inputs[0]), str(inputs[1])]
		if pairs.has(pair_key):
			data_ok = false
		pairs[pair_key] = true
		if not Data.is_fusion_id(res) or Data.recipe_for_result(res).get("id", "") != str(rec.id):
			data_ok = false
		var def: BallDefinition = Data.ball(res)
		if def == null or not def.is_fusion or def.max_level != 3 or def.effects.is_empty() or def.level_notes.size() != 3:
			data_ok = false
		if not def.tags.has("fusion"):
			data_ok = false
		for note in def.level_notes:
			if not str(note).contains("DMG") or not (str(note).contains("x") or str(note).contains("%")):
				data_ok = false
	_check(data_ok, "fusion_recipes_valid_unique_results_base_inputs_and_notes")

	var cf: BallDefinition = Data.ball("cinderfang")
	var hf: BallDefinition = Data.ball("hoarfang")
	var sh: BallDefinition = Data.ball("sparkhive")
	var sb: BallDefinition = Data.ball("siegebreaker")
	var rb: BallDefinition = Data.ball("rimebite")
	var pb: BallDefinition = Data.ball("pyrebloom")
	_check(_near(cf.damage_mult, 1.35) and str(cf.effects[0].id) == "bleed" and str(cf.effects[1].id) == "burn", "cinderfang_bleed_burn_definition")
	_check(_near(hf.damage_mult, 1.15) and str(hf.effects[0].id) == "frost" and str(hf.effects[1].id) == "venom", "hoarfang_frost_venom_definition")
	_check(_near(sh.damage_mult, 1.18) and str(sh.effects[0].id) == "chain" and str(sh.effects[1].id) == "brood", "sparkhive_chain_brood_definition")
	_check(_near(sb.damage_mult, 2.45) and sb.consume_on_hit and _near(sb.special_cooldown, 4.0) and _near(sb.explosion_radius, 2.1) and str(sb.effects[0].id) == "bomb", "siegebreaker_heavy_bomb_definition")
	_check(_near(rb.damage_mult, 1.12) and str(rb.effects[0].id) == "bleed" and str(rb.effects[1].id) == "frost", "rimebite_bleed_frost_definition")
	_check(_near(pb.damage_mult, 1.10) and str(pb.effects[0].id) == "burn" and str(pb.effects[1].id) == "venom", "pyrebloom_burn_venom_definition")
	_check(_near(sb.damage_multiplier_for(3), 2.45 * 1.70, 0.001) and _near(cf.damage_multiplier_for(2), 1.35 * 1.35, 0.001), "fusion_ball_level_damage_growth_35pct")
	_check(_near(float(Data.EVOLVED_DAMAGE_MULT), 1.30) and _near(float(Data.EVOLVED_EFFECT_MULT), 1.25) and int(Data.FUSION_LEVEL) == 3, "phase4_evolution_constants")
	# Textures generated for the 6 fusion palettes
	var tex_ok: bool = true
	for fid in Data.fusion_ids():
		var bd: BallDefinition = Data.ball(str(fid))
		var tex_name: String = "orb_" + str(bd.texture_id)
		# PixelArt caches generated textures by id; requesting one must not be placeholder magenta-only.
		tex_ok = tex_ok and (bd.texture_id != "")
	_check(tex_ok, "fusion_orb_texture_ids_present")


# ===========================================================================
# 2. Reactor modal + geometry
# ===========================================================================
func _test_reactor_modal() -> void:
	_fresh()
	_check(_fm != null and not _fm.reactor_open and not paused and int(_fm.selected_slot) == -1 and int(_fm.fusions_done) == 0, "fresh_run_reactor_closed")
	_check(_fm.can_open() and _fm.open_reactor(), "reactor_opens_during_playing")
	_check(_fm.reactor_open and paused and int(_fm.selected_slot) == -1, "reactor_open_pauses_tree")
	# Cannot open twice / can close
	_check(not _fm.open_reactor(), "reactor_cannot_double_open")
	_check(_fm.close_reactor() and not _fm.reactor_open and not paused, "reactor_closes_unpauses")
	# Cannot open over pause menu
	_combat.get_tree().paused = true
	_check(not _fm.can_open() and not _fm.open_reactor() and not _fm.reactor_open, "reactor_blocked_while_pause_menu_open")
	_combat.get_tree().paused = false
	# Cannot open while draft active
	_um.add_xp(_um.xp_to_next - _um.xp)
	_check(bool(_um.draft_active) and paused, "draft_open_for_block_test")
	_check(not _fm.can_open() and not _fm.open_reactor() and not _fm.reactor_open, "reactor_blocked_during_levelup_draft")
	_um.choose(0)
	_check(not paused and not bool(_um.draft_active), "draft_closed_after_block_test")
	# Geometry hooks
	var rects_ok: bool = true
	for i in 4:
		var sr: Rect2 = _combat.hud._reactor_slot_rect(i)
		if sr.position.x < 0 or sr.position.y < 0 or sr.end.x > 1280 or sr.end.y > 720 or sr.size.x < 100:
			rects_ok = false
		if i > 0 and sr.intersects(_combat.hud._reactor_slot_rect(i - 1)):
			rects_ok = false
	for i in 6:
		var rr: Rect2 = _combat.hud._reactor_recipe_rect(i)
		if rr.position.x < 0 or rr.end.x > 1280 or rr.end.y > 720 or rr.position.y < 0:
			rects_ok = false
		if i > 0 and rr.intersects(_combat.hud._reactor_recipe_rect(i - 1)):
			rects_ok = false
	var evo_r: Rect2 = _combat.hud._reactor_evolve_rect()
	var fis_r: Rect2 = _combat.hud._reactor_fission_rect()
	var close_r: Rect2 = _combat.hud._reactor_close_rect()
	_check(rects_ok and not evo_r.intersects(fis_r) and not fis_r.intersects(close_r) and close_r.end.x <= 1280 and close_r.end.y <= 720, "reactor_hud_rects_disjoint_and_on_screen")
	# start_run resets reactor state/counters
	_fm.open_reactor()
	_fm.fusions_done = 3
	_fm.fissions_done = 2
	_fm.evolutions_done = 1
	_fresh()
	_check(not _fm.reactor_open and not paused and int(_fm.fusions_done) == 0 and int(_fm.fissions_done) == 0 and int(_fm.evolutions_done) == 0, "start_run_resets_reactor_and_counters")


# ===========================================================================
# 3. All 6 recipes: validation -> fusion -> status -> fission
# ===========================================================================
func _test_all_recipes() -> void:
	for ri in 6:
		var rec: Dictionary = Data.fusion_recipe(ri)
		var a: String = str(rec.inputs[0])
		var b: String = str(rec.inputs[1])
		var res: String = str(rec.result)
		var rname: String = str(rec.id)
		_fresh()
		_clear_slots()
		_combat.refresh_stats(false)
		var st0: Dictionary = _fm.recipe_status(ri)
		_check(not bool(st0.eligible) and str(st0.reason).contains(Data.ball(a).display_name) and str(st0.reason).contains("Lv3"), "recipe_%s_missing_inputs_locked" % rname, str(st0.reason))
		# Input A wrong level
		_set_slot(0, a, 2)
		_combat.refresh_stats(false)
		var st1: Dictionary = _fm.recipe_status(ri)
		_check(not bool(st1.eligible) and str(st1.reason).contains(Data.ball(a).display_name) and not _fm.fuse(ri), "recipe_%s_requires_lv3_input_a" % rname, str(st1.reason))
		# Input A lv3, input B wrong level
		_set_slot(0, a, 3)
		_set_slot(1, b, 1)
		_combat.refresh_stats(false)
		var st2: Dictionary = _fm.recipe_status(ri)
		_check(not bool(st2.eligible) and str(st2.reason).contains(Data.ball(b).display_name) and not _fm.fuse(ri), "recipe_%s_requires_lv3_input_b" % rname, str(st2.reason))
		# In-flight gate
		_set_slot(1, b, 3, "in_flight")
		_combat.refresh_stats(false)
		var st3: Dictionary = _fm.recipe_status(ri)
		_check(not bool(st3.eligible) and str(st3.reason).contains("IN FLIGHT") and not _fm.fuse(ri), "recipe_%s_blocks_in_flight_component" % rname, str(st3.reason))
		# Ready -> eligible -> fuse
		_set_slot(1, b, 3, "ready")
		_combat.refresh_stats(false)
		_events.clear()
		var st4: Dictionary = _fm.recipe_status(ri)
		_check(bool(st4.eligible) and str(st4.reason) == "", "recipe_%s_eligible_when_both_lv3_ready" % rname)
		var fused_ok: bool = bool(_fm.fuse(ri))
		var inst: BallInstance = _pool.special_slots[0].get("instance", null)
		var slot_b_inst = _pool.special_slots[1].get("instance", null)
		var comp_ok: bool = fused_ok and inst != null and inst.ball_id() == res and inst.level == 1 and inst.fused and not inst.evolved
		comp_ok = comp_ok and slot_b_inst == null and str(_pool.special_slots[1].state) == "empty" and str(_pool.special_slots[0].state) == "ready"
		comp_ok = comp_ok and int(_fm.fusions_done) == 1
		var fev: Array = _named("on_ball_fused")
		comp_ok = comp_ok and fev.size() == 1 and str(fev[0].payload.result) == res and int(fev[0].payload.slot_index) == 0 and int(fev[0].payload.uid) == inst.uid
		var comps_ok: bool = true
		if inst != null:
			var def_res: BallDefinition = Data.ball(res)
			for fx in def_res.effects:
				var found: bool = false
				for c in _combat.events._components:
					if c != null and str(c.owner_id) == str(fx.id) and int(c.owner_uid) == inst.uid and not c.evolved:
						found = true
				if not found:
					comps_ok = false
		else:
			comps_ok = false
		_check(comp_ok and comps_ok, "recipe_%s_fuses_into_lv1_fusion_with_components" % rname, str(rec.id))
		var st5: Dictionary = _fm.recipe_status(ri)
		_check(bool(st5.result_owned) and not bool(st5.eligible) and str(st5.reason) == "RESULT ALREADY OWNED" and not _fm.fuse(ri), "recipe_%s_result_owned_blocks_repeat" % rname)
		# Fission back to the two Lv3 base components
		_events.clear()
		var can_fis: bool = _fm.can_fission(0)
		var fis_ok: bool = can_fis and bool(_fm.fission(0))
		var slot_a2: BallInstance = _pool.special_slots[0].get("instance", null)
		var slot_b2: BallInstance = _pool.special_slots[1].get("instance", null)
		var back_ok: bool = fis_ok and slot_a2 != null and slot_b2 != null and slot_a2.ball_id() == a and slot_b2.ball_id() == b
		back_ok = back_ok and slot_a2.level == 3 and slot_b2.level == 3 and not slot_a2.is_fusion() and not slot_b2.is_fusion()
		back_ok = back_ok and int(_fm.fissions_done) == 1 and _fm.slot_for_ball(res) < 0
		var fiev: Array = _named("on_ball_fissioned")
		back_ok = back_ok and fiev.size() == 1 and str(fiev[0].payload.result) == res and int(fiev[0].payload.component_level) == 3
		_check(back_ok, "recipe_%s_fission_returns_both_lv3_components" % rname, "a=%s b=%s" % [slot_a2.ball_id() if slot_a2 != null else "null", slot_b2.ball_id() if slot_b2 != null else "null"])


# ===========================================================================
# 4. Recipe / fission / evolution guards
# ===========================================================================
func _test_recipe_and_fission_guards() -> void:
	# Result already owned blocks fusing components again
	_fresh()
	_clear_slots()
	_set_slot(0, "cinderfang", 1)
	_set_slot(1, "serrated", 3)
	_set_slot(2, "ember", 3)
	_combat.refresh_stats(false)
	var st_owned: Dictionary = _fm.recipe_status(0)
	_check(bool(st_owned.result_owned) and not bool(st_owned.eligible) and str(st_owned.reason) == "RESULT ALREADY OWNED" and not _fm.fuse(0), "owned_result_blocks_second_cinderfang")

	# Fission needs two free slots total; 1 fusion + 3 other orbs = no free slot
	_fresh()
	_clear_slots()
	_set_slot(0, "cinderfang", 1)
	_set_slot(1, "frost", 1)
	_set_slot(2, "venom", 1)
	_set_slot(3, "spark", 1)
	_combat.refresh_stats(false)
	_check(not _fm.can_fission(0) and _fm.fission_reason(0) == "NO FREE SLOT" and not _fm.fission(0), "fission_blocked_without_free_slot", _fm.fission_reason(0))

	# Fission blocked when a component is already owned elsewhere
	_fresh()
	_clear_slots()
	_set_slot(0, "cinderfang", 1)
	_set_slot(1, "serrated", 3)
	_combat.refresh_stats(false)
	_check(not _fm.can_fission(0) and _fm.fission_reason(0) == "COMPONENT ALREADY OWNED" and not _fm.fission(0), "fission_blocked_by_duplicate_component", _fm.fission_reason(0))

	# Non-fusion orb / wrong slot guards
	_fresh()
	_clear_slots()
	_set_slot(0, "serrated", 3)
	_combat.refresh_stats(false)
	_check(_fm.fission_reason(0) == "NOT A FUSION ORB" and not _fm.fission(0) and not _fm.can_fission(9), "fission_rejects_non_fusion_and_bad_slots")
	_check(_fm.evolve_reason(0) == "NOT A FUSION ORB" and not _fm.evolve(0), "evolve_rejects_non_fusion")
	_check(not _fm.fuse(-1) and not _fm.fuse(6) and _fm.recipe_status(6).is_empty(), "fuse_rejects_invalid_recipe_index")

	# Evolution level + in-flight gates
	_fresh()
	_clear_slots()
	_set_slot(0, "cinderfang", 1)
	_combat.refresh_stats(false)
	_check(_fm.evolve_reason(0) == "NEEDS Lv3 FUSION" and not _fm.can_evolve(0) and not _fm.evolve(0), "evolve_requires_lv3_fusion", _fm.evolve_reason(0))
	_set_slot(0, "cinderfang", 3, "in_flight")
	_combat.refresh_stats(false)
	_check(_fm.evolve_reason(0) == "IN FLIGHT" and not _fm.can_evolve(0) and not _fm.evolve(0), "evolve_blocks_in_flight_orb", _fm.evolve_reason(0))
	# First-slot helpers skip invalid slots
	_set_slot(0, "cinderfang", 3, "ready")
	_set_slot(1, "hoarfang", 3, "ready")
	_combat.refresh_stats(false)
	_check(_fm.first_evolvable() == 0 and _fm.has_any_action(), "first_evolvable_and_action_hint")
	_check(_fm.evolve_slot_preferred(1) and bool(_pool.special_slots[1].instance.evolved) and not bool(_pool.special_slots[0].instance.evolved), "evolve_slot_preferred_uses_selected_slot")
	_check(_fm.evolve_slot_preferred(-1) and bool(_pool.special_slots[0].instance.evolved), "evolve_slot_preferred_falls_back_to_first")


# ===========================================================================
# 5. Evolution (APEX) + effect power scaling
# ===========================================================================
func _test_evolution_and_effect_power() -> void:
	# Non-evolved baseline Cinderfang Lv3 hit
	_fresh()
	_clear_slots()
	var cf_plain: BallInstance = _set_slot(0, "cinderfang", 3)
	_combat.refresh_stats(false)
	var e_plain = _spawn_high("brute", 0.0, 1.5)
	var hp_plain: float = float(e_plain.hp)
	var rt_plain: Dictionary = _spawn_ball_rt(0)
	_hit(e_plain, rt_plain)
	var base_hit: float = 18.0 * (1.35 * 1.70)
	var plain_dmg: float = hp_plain - float(e_plain.hp)
	_check(_near(plain_dmg, base_hit, 0.05), "cinderfang_lv3_primary_damage_x1_35_x1_7", "dmg=%.3f exp=%.3f" % [plain_dmg, base_hit])
	_check(int(e_plain.get_status("bleed").get("stacks", 0)) == 4, "cinderfang_lv3_applies_4_bleed", "stacks=%d" % int(e_plain.get_status("bleed").get("stacks", 0)))
	_check(_near(float(e_plain.get_status("burn").get("data", {}).get("dps_mult", 0.0)), 0.40), "cinderfang_lv3_burn_dps_40pct")
	_free_enemy(e_plain)

	# Evolved Cinderfang Lv3: APEX stats + amplified effects
	_fresh()
	_clear_slots()
	_set_slot(0, "cinderfang", 3)
	_combat.refresh_stats(false)
	var cf_inst: BallInstance = _pool.special_slots[0].instance
	_check(_fm.can_evolve(0) and _fm.evolve_reason(0) == "", "cinderfang_lv3_can_evolve")
	_check(_fm.evolve_slot_preferred(-1), "cinderfang_evolves_to_apex")
	_check(cf_inst.evolved and _fm.evolutions_done == 1 and cf_inst.display_name() == "CINDERFANG APEX", "apex_state_name_and_counter", cf_inst.display_name())
	_check(_fm.evolve_reason(0) == "ALREADY APEX" and not _fm.can_evolve(0) and not _fm.evolve(0), "evolved_orb_cannot_evolve_again")
	var expected_dmg_mult: float = 1.35 * 1.70 * 1.30
	_check(_near(cf_inst.get_damage_multiplier(), expected_dmg_mult, 0.001), "apex_damage_multiplier_x1_30", "%.4f" % cf_inst.get_damage_multiplier())
	_check(_near(cf_inst.get_speed_multiplier(), 1.04 * 1.08, 0.001) and _near(cf_inst.get_reload_multiplier(), 0.85, 0.001), "apex_speed_x1_08_reload_x0_85", "speed=%.4f reload=%.2f" % [cf_inst.get_speed_multiplier(), cf_inst.get_reload_multiplier()])
	_check(cf_inst.is_max_level(), "apex_counts_as_max_level")
	var ev_ev: Array = _named("on_ball_evolved")
	_check(ev_ev.size() == 1 and str(ev_ev[0].payload.ball_id) == "cinderfang" and str(ev_ev[0].payload.name) == "CINDERFANG APEX", "on_ball_evolved_event")
	var evolved_comps: int = 0
	for c in _combat.events._components:
		if c != null and int(c.owner_uid) == cf_inst.uid and bool(c.evolved):
			evolved_comps += 1
	_check(evolved_comps == 2, "apex_rebuilds_effect_components_as_evolved", "count=%d" % evolved_comps)

	var e_evol = _spawn_high("brute", 0.0, 1.5)
	var hp_evol: float = float(e_evol.hp)
	var rt_evol: Dictionary = _spawn_ball_rt(0)
	_hit(e_evol, rt_evol)
	var evol_dmg: float = hp_evol - float(e_evol.hp)
	_check(_near(evol_dmg, 18.0 * expected_dmg_mult, 0.05), "apex_cinderfang_primary_damage", "dmg=%.3f exp=%.3f" % [evol_dmg, 18.0 * expected_dmg_mult])
	var bleed_ev: Dictionary = e_evol.get_status("bleed")
	_check(int(bleed_ev.get("stacks", 0)) == 5 and _near(float(bleed_ev.get("data", {}).get("per_stack", 0.0)), 0.18 * 1.25, 0.001), "apex_bleed_power_1_25_stacks_per_stack", "stacks=%d per=%.4f" % [int(bleed_ev.get("stacks", 0)), float(bleed_ev.get("data", {}).get("per_stack", 0.0))])
	var burn_ev: Dictionary = e_evol.get_status("burn")
	_check(_near(float(burn_ev.get("data", {}).get("dps_mult", 0.0)), 0.40 * 1.25, 0.001), "apex_burn_dps_power_1_25", "dps=%.4f" % float(burn_ev.get("data", {}).get("dps_mult", 0.0)))
	var hp_before_tick: float = float(e_evol.hp)
	e_evol._update_statuses(1.0)
	_check(_near(hp_before_tick - float(e_evol.hp), 18.0 * 0.40 * 1.25, 0.03), "apex_burn_tick_uses_power_scaled_dps", "tick=%.3f" % (hp_before_tick - float(e_evol.hp)))
	_free_enemy(e_evol)

	# Evolved frost boss bonus grows through power_scale: Rimebite evolved Lv3 freeze chance/bonus check via component data
	# (deterministic formula check: power_scale = 1.25 while non-evolved = 1.0)
	_fresh()
	_clear_slots()
	_set_slot(0, "rimebite", 3, "ready", true)
	_combat.refresh_stats(false)
	var rime_comp = null
	for c in _combat.events._components:
		if c != null and str(c.owner_id) == "frost":
			rime_comp = c
	_check(rime_comp != null and bool(rime_comp.evolved) and _near(float(rime_comp.power_scale()), 1.25, 0.001), "evolved_component_power_scale_1_25")


# ===========================================================================
# 6. Siegebreaker runtime (BombEffect via fusion + evolved scaling)
# ===========================================================================
func _test_siegebreaker_runtime() -> void:
	_fresh()
	_clear_slots()
	_set_slot(0, "siegebreaker", 1)
	_combat.refresh_stats(false)
	var primary = _spawn_high("brute", 0.0, 1.5)
	var near_e = _spawn_high("brute", 0.9, 1.5)
	var far_e = _spawn_high("brute", 3.95, 1.5)
	var hp_p: float = float(primary.hp)
	var hp_n: float = float(near_e.hp)
	var hp_f: float = float(far_e.hp)
	var rt1: Dictionary = _spawn_ball_rt(0)
	var out1: String = _hit(primary, rt1)
	_check(out1 == "consumed", "siegebreaker_consumed_on_hit", out1)
	_check(_near(hp_p - float(primary.hp), 18.0 * 2.45, 0.05), "siegebreaker_lv1_primary_damage", "dmg=%.3f" % (hp_p - float(primary.hp)))
	_check(_near(hp_n - float(near_e.hp), 18.0 * (2.45 * 0.55), 0.05), "siegebreaker_lv1_burst_55pct_hit", "dmg=%.3f" % (hp_n - float(near_e.hp)))
	_check(_near(float(far_e.hp), hp_f, 0.001), "siegebreaker_lv1_far_enemy_untouched")
	var slot0: Dictionary = _pool.special_slots[0]
	_check(str(slot0.state) == "cooldown" and _near(float(slot0.timer_total), 4.0, 0.001), "siegebreaker_4s_cooldown", "timer=%.2f" % float(slot0.timer_total))
	_free_enemy(primary)
	_free_enemy(near_e)
	_free_enemy(far_e)

	# Evolved Lv3 Siegebreaker: huge burst, larger radius, 3.4s cooldown
	_fresh()
	_clear_slots()
	_set_slot(0, "siegebreaker", 3, "ready", true)
	_combat.refresh_stats(false)
	var prim2 = _spawn_high("brute", 0.0, 1.5)
	var near2 = _spawn_high("brute", 0.9, 1.5)
	var far2 = _spawn_high("brute", 3.95, 1.5)
	var hp_p2: float = float(prim2.hp)
	var hp_n2: float = float(near2.hp)
	var hp_f2: float = float(far2.hp)
	var rt2: Dictionary = _spawn_ball_rt(0)
	var out2: String = _hit(prim2, rt2)
	var e_mult: float = 2.45 * 1.70 * 1.30
	var burst_exp: float = 18.0 * e_mult * 0.80 * 1.25
	_check(out2 == "consumed" and _near(hp_p2 - float(prim2.hp), 18.0 * e_mult, 0.08), "siegebreaker_apex_primary_damage", "dmg=%.3f exp=%.3f" % [hp_p2 - float(prim2.hp), 18.0 * e_mult])
	_check(_near(hp_n2 - float(near2.hp), burst_exp, 0.08), "siegebreaker_apex_burst_scaled_80pct_x1_25", "dmg=%.3f exp=%.3f" % [hp_n2 - float(near2.hp), burst_exp])
	_check(_near(float(far2.hp), hp_f2, 0.001), "siegebreaker_apex_far_enemy_still_out_of_range")
	var slot0b: Dictionary = _pool.special_slots[0]
	_check(str(slot0b.state) == "cooldown" and _near(float(slot0b.timer_total), 4.0 * 0.85, 0.001), "siegebreaker_apex_reload_mult_0_85_cooldown_3_4", "timer=%.3f" % float(slot0b.timer_total))
	_free_enemy(prim2)
	_free_enemy(near2)
	_free_enemy(far2)


# ===========================================================================
# 7. Draft + BallPool integration for fusion / evolved orbs
# ===========================================================================
func _test_draft_and_ballpool_integration() -> void:
	_fresh()
	_clear_slots()
	var cfi: BallInstance = _set_slot(0, "cinderfang", 1)
	_combat.refresh_stats(false)
	var cands: Array = _um.build_candidates()
	var new_fusion_card: bool = false
	var upgrade_card: Dictionary = {}
	var new_base_specials: int = 0
	for c in cands:
		if str(c.id) == "cinderfang" and str(c.card_type) == "ball_new":
			new_fusion_card = true
		if str(c.id) == "cinderfang" and str(c.card_type) == "ball_upgrade":
			upgrade_card = c
		if str(c.card_type) == "ball_new":
			new_base_specials += 1
			if Data.is_fusion_id(str(c.id)):
				new_fusion_card = true
	_check(not new_fusion_card and new_base_specials == 8, "draft_never_offers_fusion_orbs_as_new_specials", "baseNew=%d" % new_base_specials)
	_check(not upgrade_card.is_empty() and int(upgrade_card.target_level) == 2 and str(upgrade_card.text).contains("1.82"), "draft_offers_fusion_upgrade_lv1_to_lv2_with_numeric_text", str(upgrade_card.get("text", "")))
	# Upgrade fusion orb via injected draft card
	_um.add_xp(_um.xp_to_next - _um.xp)
	_um.draft_options[0] = _um._make_ball_card("upgrade", Data.ball("cinderfang"), 2, 0)
	var up_ok: bool = bool(_um.choose(0))
	_check(up_ok and cfi.level == 2, "draft_upgrade_fusion_orb_to_lv2", "lv=%d" % cfi.level)
	var lv2_comp_ok: bool = false
	for c in _combat.events._components:
		if c != null and int(c.owner_uid) == cfi.uid and int(c.level) == 2:
			lv2_comp_ok = true
	_check(lv2_comp_ok, "draft_upgrade_rebuilds_fusion_effect_level_2")
	# Lv3 fusion upgrade text
	cfi.level = 3
	_combat.refresh_stats(false)
	var up3_cards: Array = _um.build_candidates()
	var up3_text: String = ""
	for c in up3_cards:
		if str(c.card_type) == "ball_upgrade" and str(c.id) == "cinderfang":
			up3_text = str(c.text)
	_check(up3_text == "", "no_upgrade_offer_at_lv3")
	# Evolve -> no upgrade card even though fused; and BallPool hud slot reports evolved/fusion
	_fm.evolve(0)
	var up_evolved_card: bool = false
	for c in _um.build_candidates():
		if str(c.card_type) == "ball_upgrade" and str(c.id) == "cinderfang":
			up_evolved_card = true
	_check(not up_evolved_card, "evolved_orb_has_no_upgrade_cards")
	var hud_slots: Array = _pool.get_hud_slots()
	_check(str(hud_slots[0].name) == "CINDERFANG" and bool(hud_slots[0].evolved) and bool(hud_slots[0].fusion) and str(hud_slots[0].display_name) == "CINDERFANG APEX", "hud_slot_reports_evolved_fusion_and_apex_name")
	# Evolved special miss reload uses 0.85 multiplier (1.4 * 0.85 = 1.19)
	_pool.enabled = false
	_set_slot(1, "frost", 1)
	_combat.refresh_stats(false)
	_events.clear()
	var slot1: Dictionary = _pool.special_slots[1]
	var frost_inst: BallInstance = slot1.instance
	# Use evolved cinderfang as the special ball in flight and simulate miss through _finish_lost helper
	var slot0: Dictionary = _pool.special_slots[0]
	slot0["state"] = "in_flight"
	var rt_miss: Dictionary = _pool._spawn_ball("special", cfi.definition, cfi, slot0, 0, Vector2(0, -1), Vector2(0, 4.3))
	slot0["runtime"] = rt_miss
	_pool._finish_lost(slot0, "special", rt_miss, Vector2(0, 6.0))
	_check(str(slot0.state) == "reloading" and _near(float(slot0.timer_total), 1.4 * 0.85, 0.001), "evolved_special_miss_reload_x0_85", "timer=%.3f" % float(slot0.timer_total))
	_check(bool(_pool.special_slots[0].instance.evolved), "evolved_orb_retained_after_miss")


# ===========================================================================
# 8. Reactor HUD input (real keys + mouse buttons)
# ===========================================================================
func _test_reactor_hud_input() -> void:
	_fresh()
	_clear_slots()
	_set_slot(0, "serrated", 3)
	_set_slot(1, "ember", 3)
	_combat.refresh_stats(false)
	# Real G opens reactor (paused tree, HUD receives input via ALWAYS process mode)
	_send_key(KEY_G, true)
	await _frames(4)
	_send_key(KEY_G, false)
	await _frames(2)
	_check(_fm.reactor_open and paused and not _um.draft_active, "real_G_key_opens_reactor_and_pauses")
	# Real 1 fuses recipe 1 (cinderfang)
	_send_key(KEY_1, true)
	await _frames(4)
	_send_key(KEY_1, false)
	await _frames(2)
	var fused_inst: BallInstance = _pool.special_slots[0].get("instance", null)
	_check(fused_inst != null and fused_inst.ball_id() == "cinderfang" and int(_fm.fusions_done) == 1, "real_key_1_fuses_recipe_1")
	_check(_fm.reactor_open and paused and str(_combat.hud._reactor_message).contains("CINDERFANG"), "reactor_stays_open_with_action_message", str(_combat.hud._reactor_message))
	# Real X fissions it back
	_send_key(KEY_X, true)
	await _frames(4)
	_send_key(KEY_X, false)
	await _frames(2)
	var back_a: BallInstance = _pool.special_slots[0].get("instance", null)
	var back_b: BallInstance = _pool.special_slots[1].get("instance", null)
	_check(int(_fm.fissions_done) == 1 and back_a != null and back_b != null and back_a.ball_id() == "serrated" and back_b.ball_id() == "ember" and back_a.level == 3 and back_b.level == 3, "real_X_key_fissions_back_to_components")
	# Real G closes reactor and unpauses
	_send_key(KEY_G, true)
	await _frames(4)
	_send_key(KEY_G, false)
	await _frames(2)
	_check(not _fm.reactor_open and not paused, "real_G_key_closes_reactor")
	# Real Escape closes reactor too
	_fm.open_reactor()
	_send_key(KEY_ESCAPE, true)
	await _frames(4)
	_send_key(KEY_ESCAPE, false)
	await _frames(2)
	_check(not _fm.reactor_open and not paused, "real_ESC_key_closes_reactor")

	# Mouse click slot -> select, click evolve button, click close button
	_fresh()
	_clear_slots()
	_set_slot(0, "cinderfang", 3)
	_set_slot(1, "hoarfang", 3)
	_combat.refresh_stats(false)
	_check(_fm.open_reactor() and paused, "reactor_open_for_mouse_test")
	var click_slot := InputEventMouseButton.new()
	click_slot.button_index = MOUSE_BUTTON_LEFT
	click_slot.pressed = true
	click_slot.position = _combat.hud._reactor_slot_rect(1).get_center()
	_combat.hud._handle_reactor_input(click_slot)
	_check(int(_fm.selected_slot) == 1, "mouse_click_slot_selects_it", str(_fm.selected_slot))
	var click_evo := InputEventMouseButton.new()
	click_evo.button_index = MOUSE_BUTTON_LEFT
	click_evo.pressed = true
	click_evo.position = _combat.hud._reactor_evolve_rect().get_center()
	var evolve_ok: bool = bool(_combat.hud._handle_reactor_input(click_evo))
	_check(evolve_ok and bool(_pool.special_slots[1].instance.evolved) and int(_fm.evolutions_done) == 1, "mouse_click_evolve_button_evolves_selected_slot")
	var click_close := InputEventMouseButton.new()
	click_close.button_index = MOUSE_BUTTON_LEFT
	click_close.pressed = true
	click_close.position = _combat.hud._reactor_close_rect().get_center()
	_combat.hud._handle_reactor_input(click_close)
	_check(not _fm.reactor_open and not paused, "mouse_click_close_button_closes_reactor")

	# Mouse click recipe row fuses directly
	_fresh()
	_clear_slots()
	_set_slot(0, "heavy", 3)
	_set_slot(1, "bomb", 3)
	_combat.refresh_stats(false)
	_fm.open_reactor()
	var click_recipe := InputEventMouseButton.new()
	click_recipe.button_index = MOUSE_BUTTON_LEFT
	click_recipe.pressed = true
	click_recipe.position = _combat.hud._reactor_recipe_rect(3).get_center()
	_combat.hud._handle_reactor_input(click_recipe)
	var sb_inst: BallInstance = _pool.special_slots[0].get("instance", null)
	_check(sb_inst != null and sb_inst.ball_id() == "siegebreaker" and int(_fm.fusions_done) == 1, "mouse_click_recipe_row_fuses_siegebreaker")
	_fm.close_reactor()
	_check(not paused and not _fm.reactor_open, "reactor_closed_after_recipe_click")

	# Real G while draft open must not open reactor
	_fresh()
	_um.add_xp(_um.xp_to_next - _um.xp)
	_send_key(KEY_G, true)
	await _frames(4)
	_send_key(KEY_G, false)
	await _frames(2)
	_check(not _fm.reactor_open and bool(_um.draft_active), "real_G_key_ignored_during_draft")
	_um.choose(0)
	await _frames(2)
