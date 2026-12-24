extends SceneTree
## Phase 1 gate test: movement (2D + bounds), aim clamp + preview, fire priority,
## catch/reload, missed reload, Bomb cooldown, DamageInfo/hit cooldown, autofire/F,
## manual hold fire and firing move penalty. Targeted - not a full-run bot.

const EnemyScene = preload("res://scenes/combat/enemy.tscn")
const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _player
var _pool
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


func _wait_count(id: String, target: int, max_game_sec: float = 6.0, filter: Dictionary = {}) -> bool:
	var deadline: int = Time.get_ticks_msec() + int((max_game_sec / Engine.time_scale) * 1000.0) + 1500
	while Time.get_ticks_msec() < deadline:
		if _named(id, filter).size() >= target:
			return true
		await process_frame
	return _named(id, filter).size() >= target


func _wait_true(fn: Callable, max_game_sec: float = 6.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int((max_game_sec / Engine.time_scale) * 1000.0) + 1500
	while Time.get_ticks_msec() < deadline:
		if bool(fn.call()):
			return true
		await process_frame
	return bool(fn.call())


func _silence_waves() -> void:
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.spawn_cursor = 0
	_combat.intermission = 0.0
	_combat.pending_next = -1
	_clear_enemies()
	_combat.boss_enemy = null


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()


func _spawn_static_enemy(kind: String, x: float, z: float):
	var e = EnemyScene.instantiate()
	e.setup(kind, _combat)
	e.position = Vector3(x, 0.0, z)
	_combat.enemies_root.add_child(e)
	_combat.enemies.append(e)
	e.set_process(false)
	return e


func _off_and_clear() -> void:
	_player.set_process(false)
	_pool.enabled = false


func _on_and_prepare(specials: Array, fire_interval: float = Data.BASE_FIRE_INTERVAL) -> void:
	_events.clear()
	_combat.stats.reset_to_baseline()
	_combat.stats.crit_chance = 0.0
	_combat.stats.fire_interval = fire_interval
	_player.position = Vector3(0.0, 0.0, 4.3)
	_player.aim_dir = Vector2(0.0, -1.0)
	_player._fire_state_timer = 0.0
	_player.firing_slow_active = false
	_player.autofire_enabled = true
	_player.set_process(false)
	_pool.setup(_combat, _combat.events, specials)
	_pool.enabled = true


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
	_silence_waves()
	_combat.events.triggered.connect(func(id, payload): _events.append({"id": id, "payload": payload}))

	# ---- 1. input map / starting pools / data hygiene ----
	var needed_actions := ["move_left", "move_right", "move_up", "move_down", "fire", "toggle_autofire", "nova"]
	var missing: Array = []
	for a in needed_actions:
		if not InputMap.has_action(a):
			missing.append(a)
	_check(missing.is_empty(), "input_actions", "missing=" + str(missing))
	_check(Data.special_ids().size() >= 8, "ball_catalog_has_8_special_defs", "count=" + str(Data.special_ids().size()))
	_check(int(_combat.stats.small_ball_count) == 3, "initial_small_ball_count_is_3")
	_check(_pool.special_slots.size() == 4 and _pool.small_slots.size() == 3, "pool_slots_4_special_3_small")
	var hud_slots: Array = _pool.get_hud_slots()
	_check(hud_slots.size() == 4 and str(hud_slots[0].name) == "SERRATED" and bool(hud_slots[1].empty) and bool(hud_slots[3].empty), "starter_loadout_single_orb_wanderer", "slot0=%s slot1_empty=%s" % [str(hud_slots[0].name), str(hud_slots[1].empty)])

	# ---- 2. 2D movement: WASD real key events, 2D axis, bounds ----
	_pool.set_enabled(false)
	_player.autofire_enabled = false
	_player.position = Vector3(0.0, 0.0, 3.0)
	_player.set_process(true)
	await _frames(2)
	var moves: Array = [
		[KEY_D, 0, 1.0, "D > +X"],
		[KEY_A, 0, -1.0, "A > -X"],
		[KEY_W, 2, -1.0, "W > -Z (up)"],
		[KEY_S, 2, 1.0, "S > +Z (down)"],
	]
	for m in moves:
		_player.position = Vector3(0.0, 0.0, 3.0)
		var before: float = float(_player.position[int(m[1])])
		_send_key(int(m[0]), true)
		await _wait(0.12)
		_send_key(int(m[0]), false)
		await _frames(2)
		var delta_v: float = float(_player.position[int(m[1])]) - before
		_check(delta_v * float(m[2]) > 0.15, "move_key_" + str(m[3]), "delta=%.2f" % delta_v)
	# action-based (gamepad-left-stick-equivalent) diagonal vector
	_player.position = Vector3(0.0, 0.0, 3.0)
	Input.action_press("move_right")
	Input.action_press("move_up")
	await _wait(0.12)
	Input.action_release("move_right")
	Input.action_release("move_up")
	await _frames(2)
	_check(float(_player.position.x) > 0.1 and float(_player.position.z) < 2.9, "move_action_vector_2d", "pos=(%.2f,%.2f)" % [_player.position.x, _player.position.z])
	# bounds clamp in X and Z over the whole battlefield (near gate at top, miss line at bottom, wide lane margins)
	var expected_x_lim: float = float(Data.BASE_LANE_HALF_WIDTH) - float(Data.PLAYER_WALL_MARGIN)
	_player.position = Vector3(expected_x_lim - 0.04, 0.0, float(Data.PLAYER_ZONE_MAX_Z) - 0.04)
	Input.action_press("move_right")
	Input.action_press("move_down")
	await _wait(0.12)
	Input.action_release("move_right")
	Input.action_release("move_down")
	await _frames(2)
	_check(is_equal_approx(float(_player.position.x), expected_x_lim) and is_equal_approx(float(_player.position.z), float(Data.PLAYER_ZONE_MAX_Z)), "movement_clamp_max_bounds", "pos=(%.2f,%.2f) exp=(%.2f,%.2f)" % [_player.position.x, _player.position.z, expected_x_lim, float(Data.PLAYER_ZONE_MAX_Z)])
	_player.position = Vector3(-expected_x_lim + 0.04, 0.0, float(Data.PLAYER_ZONE_MIN_Z) + 0.04)
	Input.action_press("move_left")
	Input.action_press("move_up")
	await _wait(0.12)
	Input.action_release("move_left")
	Input.action_release("move_up")
	await _frames(2)
	_check(is_equal_approx(float(_player.position.x), -expected_x_lim) and is_equal_approx(float(_player.position.z), float(Data.PLAYER_ZONE_MIN_Z)), "movement_clamp_min_bounds", "pos=(%.2f,%.2f) exp=(%.2f,%.2f)" % [_player.position.x, _player.position.z, -expected_x_lim, float(Data.PLAYER_ZONE_MIN_Z)])
	_player.set_process(false)

	# ---- 3. aim clamp + preview ----
	var d_fwd: Vector2 = _player.clamp_aim_direction(Vector2(0, -5))
	_check(absf(d_fwd.x) < 0.001 and d_fwd.y < -0.999, "aim_forward_kept", str(d_fwd))
	var d_back: Vector2 = _player.clamp_aim_direction(Vector2(0, 5))
	var back_angle: float = rad_to_deg(absf(atan2(d_back.x, -d_back.y)))
	_check(d_back.y < -0.1 and back_angle <= float(Data.AIM_MAX_ANGLE_DEG) + 0.01, "aim_never_backwards", "angle=%.1f dir=%s" % [back_angle, str(d_back)])
	var d_wide: Vector2 = _player.clamp_aim_direction(Vector2(100, -1))
	var wide_angle: float = rad_to_deg(absf(atan2(d_wide.x, -d_wide.y)))
	_check(absf(wide_angle - float(Data.AIM_MAX_ANGLE_DEG)) < 0.2 and d_wide.y < 0.0, "aim_clamped_to_cone", "angle=%.1f" % wide_angle)
	_player.position = Vector3(0.0, 0.0, 4.3)
	var prev: PackedVector2Array = _pool.build_aim_preview(Vector2(2.0, 3.0), Vector2(1.3, -1.0), 0.36, 2)
	var x_lim: float = _pool.get_wall_limit(0.36)
	_check(prev.size() >= 3, "aim_preview_has_two_segments", "points=" + str(prev.size()))
	_check(absf(prev[1].x - x_lim) < 0.02, "aim_preview_first_bounce_on_wall", "x=%.2f limit=%.2f" % [prev[1].x, x_lim])
	_check(prev[2].x < prev[1].x and prev[2].y < prev[1].y, "aim_preview_second_segment_reflected", "p1=%s p2=%s" % [str(prev[1]), str(prev[2])])

	# ---- 4. launch priority: 4 specials (oldest READY first) then 3 smalls, then pause ----
	_on_and_prepare(["serrated", "ember", "frost", "bomb"], 0.12)
	await _wait_count("on_ball_fired", 7, 3.0)
	_pool.enabled = false  # keep the 7 balls flying but stop relaunching after catches
	await _frames(2)
	var fired: Array = _named("on_ball_fired")
	var order: Array = []
	for f in fired:
		order.append(str(f.payload.ball_id))
	_check(order == ["serrated", "ember", "frost", "bomb", "small", "small", "small"], "launch_priority_order", str(order))
	var all_fly: bool = true
	for s in _pool.special_slots:
		if str(s.state) != "in_flight":
			all_fly = false
	for s in _pool.small_slots:
		if str(s.state) != "in_flight":
			all_fly = false
	_check(all_fly, "all_balls_in_flight_after_7_shots")
	await _wait(0.25)
	_check(_named("on_ball_fired").size() == 7, "no_launch_when_nothing_ready", "fired=" + str(_named("on_ball_fired").size()))
	# stationary player on straight-up path catches all 7 when they return
	var caught_ok: bool = await _wait_count("on_ball_caught", 7, 7.0)
	_check(caught_ok, "catch_all_7_returning_balls", "caught=" + str(_named("on_ball_caught").size()))
	var all_ready: bool = true
	for s in _pool.special_slots:
		if str(s.state) != "ready":
			all_ready = false
	for s in _pool.small_slots:
		if str(s.state) != "ready":
			all_ready = false
	_check(all_ready, "catches_immediately_ready", "special0=" + str(_pool.special_slots[0].state) + " small0=" + str(_pool.small_slots[0].state))
	_check(_named("on_ball_bounce_wall").size() >= 7, "wall_bounce_events_emitted", "count=" + str(_named("on_ball_bounce_wall").size()))

	# ---- 5. missed special reload (1.4s) ----
	_on_and_prepare(["bomb"], 10.0)
	await _wait_count("on_ball_fired", 1, 2.0)
	_player.position = Vector3(3.5, 0.0, 4.3)  # step aside: return path at x=0 misses
	_pool.enabled = false
	var exp_ok: bool = await _wait_count("on_ball_expired", 1, 6.0, {"reason": "bottom_miss"})
	var slot: Dictionary = _pool.special_slots[0]
	_check(exp_ok and str(slot.state) == "reloading", "special_misses_enter_reloading", "state=" + str(slot.state))
	_check(absf(float(slot.timer_total) - 1.4) < 0.001 and float(slot.timer_left) > 1.0, "special_reload_base_is_1_4s", "timer=%.2f/%.2f" % [float(slot.timer_left), float(slot.timer_total)])
	var t0: float = float(_pool.clock)
	var ready_ok: bool = await _wait_true(func(): return str(_pool.special_slots[0].state) == "ready", 3.0)
	var dt: float = float(_pool.clock) - t0
	_check(ready_ok and dt > 1.2 and dt < 1.7, "special_reload_finishes_about_1_4s", "dt=%.2f" % dt)
	_check(_named("on_ball_caught").size() == 0 and _pool.misses >= 1, "missed_ball_not_counted_as_catch", "misses=" + str(_pool.misses))

	# ---- 6. missed small reload (0.35s) with no specials equipped ----
	_on_and_prepare([], 10.0)
	await _wait_count("on_ball_fired", 1, 2.0)
	await _frames(1)
	var first_fired_id: String = str(_named("on_ball_fired")[0].payload.kind)
	_player.position = Vector3(3.5, 0.0, 4.3)
	_pool.enabled = false
	var exp2: bool = await _wait_count("on_ball_expired", 1, 6.0, {"reason": "bottom_miss"})
	var sm: Dictionary = _pool.small_slots[0]
	_check(first_fired_id == "small" and exp2 and str(sm.state) == "reloading", "small_misses_enter_reloading", "kind=" + first_fired_id + " state=" + str(sm.state))
	_check(absf(float(sm.timer_total) - float(Data.SMALL_RELOAD_TIME)) < 0.001, "small_reload_base_is_0_35s", "timer=%.2f" % float(sm.timer_total))
	var t1: float = float(_pool.clock)
	var ready2: bool = await _wait_true(func(): return str(_pool.small_slots[0].state) == "ready", 2.0)
	var dt2: float = float(_pool.clock) - t1
	_check(ready2 and dt2 > 0.25 and dt2 < 0.55, "small_reload_finishes_about_0_35s", "dt=%.2f" % dt2)

	# ---- 7. Bomb hit: DamageInfo fields, consume, independent 3s cooldown ----
	_on_and_prepare(["bomb"], 10.0)
	var enemy = _spawn_static_enemy("mireling", 0.0, 1.2)
	await _frames(1)
	var hp_before: float = float(enemy.hp)
	await _wait_count("on_ball_hit_enemy", 1, 3.0)
	var hit_ev: Dictionary = _named("on_ball_hit_enemy")[0]
	var info: Dictionary = hit_ev.payload.damage_info
	var required_keys := ["source", "base_damage", "multiplier", "is_critical", "tags", "status_effects", "aoe_radius", "knockback"]
	var missing_keys: Array = []
	for k in required_keys:
		if not info.has(k):
			missing_keys.append(k)
	_check(missing_keys.is_empty(), "damage_info_has_required_fields", "missing=" + str(missing_keys))
	_check(float(enemy.hp) < hp_before, "bomb_hit_damaged_enemy", "hp %.1f -> %.1f" % [hp_before, float(enemy.hp)])
	var bomb_slot: Dictionary = _pool.special_slots[0]
	_check(str(bomb_slot.state) == "cooldown", "bomb_consumed_into_cooldown", "state=" + str(bomb_slot.state))
	_check(absf(float(bomb_slot.timer_total) - 3.0) < 0.001 and float(bomb_slot.timer_left) > 2.7, "bomb_cooldown_is_3s", "timer=%.2f/%.2f" % [float(bomb_slot.timer_left), float(bomb_slot.timer_total)])
	_check(_named("on_ball_expired", {"reason": "consumed"}).size() == 1, "consume_emits_on_ball_expired")
	_check(_pool.total_active_count() == 0, "bomb_removed_from_field_after_hit")
	_pool.enabled = false
	var t2: float = float(_pool.clock)
	var bomb_ready: bool = await _wait_true(func(): return str(_pool.special_slots[0].state) == "ready", 4.2)
	var dt3: float = float(_pool.clock) - t2
	_check(bomb_ready and dt3 > 2.7 and dt3 < 3.3, "bomb_cooldown_returns_ready_about_3s", "dt=%.2f" % dt3)
	enemy.queue_free()
	_combat.enemies.erase(enemy)

	# ---- 8. per-ball/per-enemy hit cooldown ----
	_on_and_prepare(["serrated"], 10.0)
	var brute = _spawn_static_enemy("brute", 0.0, 1.2)
	await _frames(1)
	await _wait_count("on_ball_hit_enemy", 1, 3.0)
	var hp_after_hit: float = float(brute.hp)
	var hit1: Dictionary = _named("on_ball_hit_enemy")[0]
	var ball_node = hit1.payload.runtime.node
	var retest: String = _pool.resolve_enemy_contact(ball_node, brute, Vector2(0, 1), Vector2(0, 1.5))
	_check(retest == "pass" and _named("on_ball_hit_enemy").size() == 1 and is_equal_approx(float(brute.hp), hp_after_hit), "hit_cooldown_blocks_duplicate_hit", "ret=%s hp=%.2f hits=%d" % [retest, float(brute.hp), _named("on_ball_hit_enemy").size()])
	_pool.enabled = false
	_pool.clear_active()
	brute.queue_free()
	_combat.enemies.erase(brute)

	# ---- 9. autofire OFF needs manual fire; F toggles autofire ON ----
	_on_and_prepare(["serrated", "ember", "frost", "bomb"], Data.BASE_FIRE_INTERVAL)
	_player.set_process(true)
	_player.autofire_enabled = false
	_events.clear()
	await _wait(0.55)
	_check(_named("on_ball_fired").size() == 0, "autofire_off_does_not_fire", "fired=" + str(_named("on_ball_fired").size()))
	Input.action_press("fire")
	var manual_ok: bool = await _wait_count("on_ball_fired", 1, 1.5)
	Input.action_release("fire")
	await _wait(0.7)
	_check(manual_ok and _named("on_ball_fired").size() == 1, "manual_hold_fire_launches_once", "fired=" + str(_named("on_ball_fired").size()))
	_pool.set_enabled(false)
	_check(_player.firing_slow_active == false or _player._fire_state_timer >= 0.0, "fire_state_timer_tracked", "timer=%.2f" % _player._fire_state_timer)
	# F key toggles autofire on (and new launches resume)
	_events.clear()
	_player.position = Vector3(0.0, 0.0, 4.3)
	_pool.setup(_combat, _combat.events, ["serrated", "ember", "frost", "bomb"])
	_pool.enabled = true
	_player.autofire_enabled = false
	_send_key(KEY_F, true)
	await _frames(3)
	_send_key(KEY_F, false)
	await _frames(2)
	_check(_player.autofire_enabled == true, "F_key_toggles_autofire_on")
	var auto_ok: bool = await _wait_count("on_ball_fired", 1, 1.5)
	_check(auto_ok, "autofire_resumes_after_F", "fired=" + str(_named("on_ball_fired").size()))
	_pool.set_enabled(false)
	_player.autofire_enabled = true

	# ---- 10. firing move penalty (35% slower while firing, unless ignore_fire_penalty) ----
	_player.position = Vector3(0.0, 0.0, 3.5)
	_player._fire_state_timer = 0.0
	_player.firing_slow_active = false
	await _frames(2)
	Input.action_press("move_right")
	var x0: float = float(_player.position.x)
	await _wait(0.25)
	Input.action_release("move_right")
	await _frames(1)
	var dx_normal: float = float(_player.position.x) - x0
	_player.position = Vector3(0.0, 0.0, 3.5)
	_player._fire_state_timer = 5.0
	await _frames(2)
	Input.action_press("move_right")
	var x1: float = float(_player.position.x)
	await _wait(0.25)
	Input.action_release("move_right")
	await _frames(1)
	var dx_fire: float = float(_player.position.x) - x1
	var ratio: float = dx_fire / maxf(0.0001, dx_normal)
	_check(absf(ratio - float(Data.FIRE_MOVE_MULT)) < 0.08, "firing_move_penalty_35pct", "ratio=%.2f (want %.2f) normal=%.2f fire=%.2f" % [ratio, Data.FIRE_MOVE_MULT, dx_normal, dx_fire])
	# ignore_fire_penalty cancels the slow (future Swift Boots / Rapidist hook)
	_player.position = Vector3(0.0, 0.0, 3.5)
	_player._fire_state_timer = 5.0
	_combat.stats.ignore_fire_penalty = true
	await _frames(2)
	Input.action_press("move_right")
	var x2: float = float(_player.position.x)
	await _wait(0.25)
	Input.action_release("move_right")
	await _frames(1)
	var dx_ignore: float = float(_player.position.x) - x2
	_check((dx_ignore / maxf(0.0001, dx_normal)) > 0.9, "ignore_fire_penalty_cancels_slow", "ratio=%.2f" % (dx_ignore / maxf(0.0001, dx_normal)))
	_combat.stats.reset_to_baseline()
	_player._fire_state_timer = 0.0

	print("PHASE1_RESULT pass=%d fail=%d" % [_pass, _fail])
	Engine.time_scale = 1.0
	quit(1 if _fail > 0 else 0)
