extends SceneTree
## Acceptance test for top-right 2X / 3X speed buttons (mouse + touch, toggles, resets).
## Usage: godot --headless --path . --script res://tools/test_speed_controls.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

var _scene
var _combat
var _hud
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


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _named(id: String) -> Array:
	var out: Array = []
	for ev in _events:
		if str(ev.id) == id:
			out.append(ev)
	return out


func _click_mouse(pos: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	# Dispatch through HUD's real unhandled-input entry (headless does not route parsed mouse events
	# through the viewport; real rendered input routing is verified separately by QA).
	var down := InputEventMouseButton.new()
	down.button_index = button
	down.pressed = true
	down.position = pos
	down.global_position = pos
	_hud._unhandled_input(down)
	await _frames(2)
	var up := InputEventMouseButton.new()
	up.button_index = button
	up.pressed = false
	up.position = pos
	up.global_position = pos
	_hud._unhandled_input(up)
	await _frames(2)


func _tap_touch(pos: Vector2, index: int = 0) -> void:
	var down := InputEventScreenTouch.new()
	down.index = index
	down.position = pos
	down.pressed = true
	_hud._unhandled_input(down)
	await _frames(2)
	var up := InputEventScreenTouch.new()
	up.index = index
	up.position = pos
	up.pressed = false
	_hud._unhandled_input(up)
	await _frames(2)


func _fresh(character_id: String = "wanderer") -> void:
	if paused:
		paused = false
	if _combat.fusion_manager != null and bool(_combat.fusion_manager.reactor_open):
		_combat.fusion_manager.close_reactor()
	_combat.get_tree().paused = false
	_combat.start_run(character_id)
	_combat.stage_director.set_director_paused(true)
	_player.set_process(false)
	_combat.ball_pool.enabled = false
	_combat.set_process(false)
	_events.clear()


func _run() -> void:
	Engine.time_scale = 1.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_combat.events.triggered.connect(func(id, payload): _events.append({"id": id, "payload": payload}))
	_combat.events.allow_random_crits = false

	# ------------------------------------------------------------------
	# 1. Geometry: top-right, clear of HUD panels / sticks / banner
	# ------------------------------------------------------------------
	var r2: Rect2 = _hud._speed_button_rect(2)
	var r3: Rect2 = _hud._speed_button_rect(3)
	var rc: Rect2 = _hud._speed_controls_rect()
	var screen := Rect2(0.0, 0.0, 1280.0, 720.0)
	_check(r2 == Rect2(1146.0, 26.0, 56.0, 34.0) and r3 == Rect2(1208.0, 26.0, 56.0, 34.0), "speed_buttons_exact_top_right_rects", "2X=%s 3X=%s" % [str(r2), str(r3)])
	_check(rc == Rect2(1146.0, 8.0, 118.0, 52.0) and screen.encloses(rc), "speed_controls_cluster_inside_screen", str(rc))
	_check(r2.position.x > 1000.0 and r2.position.y < 60.0 and r2.end.x < r3.position.x and r3.end.x <= 1264.0, "speed_buttons_sit_in_top_right_corner")
	_check(not r2.intersects(r3) and rc.encloses(r2) and rc.encloses(r3), "speed_buttons_disjoint_and_inside_cluster")
	var rp: Rect2 = _hud._combat_progress_panel_rect()
	var lp: Rect2 = _hud._player_vital_panel_rect()
	var banner_band := Rect2(104.0, 154.0, 1072.0, 98.0)
	var left_stick := Rect2(Hud.JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	var aim_stick := Rect2(Hud.AIM_JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	_check(not rc.intersects(rp) and not rc.intersects(lp) and not rc.intersects(banner_band) and not rc.intersects(left_stick) and not rc.intersects(aim_stick), "speed_controls_clear_of_hud_panels_banner_and_sticks")
	var helpers_ok: bool = _hud.has_method("_draw_speed_controls") and _hud.has_method("_handle_speed_input") and _hud.has_method("_speed_controls_available") and _hud.has_method("_speed_caption_text")
	_check(helpers_ok, "speed_control_helpers_exist")
	_check(_combat.has_method("get_game_speed") and _combat.has_method("set_game_speed") and _combat.has_method("toggle_game_speed"), "combat_speed_api_exists")

	# ------------------------------------------------------------------
	# 2. Mouse clicks: 2X / 3X selection + toggle back to 1X + event payloads
	# ------------------------------------------------------------------
	_fresh()
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0) and _hud._speed_caption_text() == "速度 1X", "default_speed_is_1x", str(_hud._speed_caption_text()))
	_check(bool(_hud._speed_controls_available()), "speed_controls_available_while_playing_unpaused")
	_events.clear()
	await _click_mouse(r2.get_center())
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 2.0) and _hud._speed_caption_text() == "速度 2X", "click_2x_sets_2x", "speed=%d ts=%.1f cap=%s" % [int(_combat.get_game_speed()), Engine.time_scale, _hud._speed_caption_text()])
	_check(_named("on_game_speed_changed").size() == 1 and int(_named("on_game_speed_changed")[0].payload.multiplier) == 2, "click_2x_emits_speed_event")
	_check(_hud._speed_flash > 0.0 and int(_hud._speed_flash_mult) == 2 and not bool(_hud._joy_active) and not bool(_hud._aim_joy_active), "click_2x_feedback_and_no_stick_capture")
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 3 and _near(Engine.time_scale, 3.0) and _hud._speed_caption_text() == "速度 3X", "click_3x_switches_to_3x", "speed=%d ts=%.1f" % [int(_combat.get_game_speed()), Engine.time_scale])
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0) and _hud._speed_caption_text() == "速度 1X", "click_active_3x_toggles_back_to_1x", "speed=%d ts=%.1f" % [int(_combat.get_game_speed()), Engine.time_scale])
	await _click_mouse(r2.get_center())
	await _click_mouse(r2.get_center())
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "click_active_2x_toggles_back_to_1x")
	await _click_mouse(r2.get_center(), MOUSE_BUTTON_RIGHT)
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "right_click_speed_button_ignored")
	await _click_mouse(Vector2(640.0, 360.0))
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "click_outside_speed_buttons_does_not_change_speed")
	# HUD text / render helper safe at 2x and 3x.
	_check(_hud._speed_caption_text() == "速度 1X", "caption_reflects_1x_after_toggles")

	# ------------------------------------------------------------------
	# 3. Touch taps (including Web stick mode) don't trigger sticks
	# ------------------------------------------------------------------
	_fresh()
	_hud._joystick_enabled = true
	_hud._joy_touch_mode = false
	_hud._cursor_aim_blocked = false
	await _tap_touch(r3.get_center(), 0)
	_check(int(_combat.get_game_speed()) == 3 and _near(Engine.time_scale, 3.0), "touch_tap_3x_sets_3x", "speed=%d ts=%.1f" % [int(_combat.get_game_speed()), Engine.time_scale])
	_check(not bool(_hud._joy_active) and not bool(_hud._aim_joy_active) and not bool(_hud._aim_touch_mode), "touch_speed_tap_does_not_engage_joysticks")
	await _tap_touch(r3.get_center(), 1)
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "touch_tap_active_3x_toggles_back_to_1x")
	await _tap_touch(r2.get_center(), 2)
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 2.0), "touch_tap_2x_sets_2x")
	_hud._joystick_enabled = false
	_hud._joy_touch_mode = false
	_hud._cursor_aim_blocked = false
	_hud._release_all_joysticks()

	# ------------------------------------------------------------------
	# 4. Frozen while pause menu / draft / reactor modal are open
	# ------------------------------------------------------------------
	_fresh()
	await _click_mouse(r2.get_center())
	_check(int(_combat.get_game_speed()) == 2, "setup_2x_before_pause_test")
	_combat.get_tree().paused = true
	_check(not bool(_hud._speed_controls_available()), "speed_controls_disabled_while_tree_paused")
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 2.0), "pause_menu_blocks_speed_clicks", "speed=%d ts=%.1f" % [int(_combat.get_game_speed()), Engine.time_scale])
	_combat.get_tree().paused = false
	# Level-up draft modal
	_events.clear()
	var um = _combat.upgrade_manager
	um.add_xp(float(um.xp_to_next) - float(um.xp) + 0.01)
	_check(bool(um.draft_active) and paused, "draft_opened_and_paused")
	_check(not bool(_hud._speed_controls_available()), "speed_controls_disabled_while_draft_open")
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 2.0), "draft_modal_blocks_speed_clicks")
	var guard: int = 0
	while bool(um.draft_active) and guard < 12:
		guard += 1
		um.choose(0)
	await _frames(3)
	_check(not paused and not bool(um.draft_active), "draft_closed_after_test")
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 2.0), "selected_speed_survives_draft_close")
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 3, "speed_buttons_work_again_after_draft")
	# Fusion Reactor modal
	var fm = _combat.fusion_manager
	_check(bool(fm.open_reactor()) and paused, "reactor_opened_and_paused")
	_check(not bool(_hud._speed_controls_available()), "speed_controls_disabled_while_reactor_open")
	await _click_mouse(r2.get_center())
	_check(int(_combat.get_game_speed()) == 3 and _near(Engine.time_scale, 3.0), "reactor_modal_blocks_speed_clicks")
	fm.close_reactor()
	await _frames(3)
	_check(not paused and int(_combat.get_game_speed()) == 3 and _near(Engine.time_scale, 3.0), "selected_speed_survives_reactor_close")

	# ------------------------------------------------------------------
	# 5. Reset on new run / character select / victory / game over
	# ------------------------------------------------------------------
	_fresh()
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 3, "setup_3x_before_start_run_reset")
	_combat.start_run("wanderer")
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0) and _hud._speed_caption_text() == "速度 1X", "start_run_resets_speed_to_1x", "speed=%d ts=%.1f" % [int(_combat.get_game_speed()), Engine.time_scale])
	_combat.stage_director.set_director_paused(true)
	_player.set_process(false)
	_combat.ball_pool.enabled = false
	_combat.set_process(false)
	await _click_mouse(r2.get_center())
	_check(int(_combat.get_game_speed()) == 2, "setup_2x_before_select_reset")
	_combat.enter_character_select()
	_check(str(_combat.state) == "select" and int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "enter_character_select_resets_speed_to_1x")
	_check(not bool(_hud._speed_controls_available()), "speed_controls_disabled_in_character_select")
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "character_select_blocks_speed_clicks")
	paused = false
	# Victory reset
	_fresh()
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 3, "setup_3x_before_victory")
	_combat._trigger_victory()
	_check(str(_combat.state) == "victory" and int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "victory_resets_speed_to_1x", "speed=%d ts=%.1f" % [int(_combat.get_game_speed()), Engine.time_scale])
	_check(not bool(_hud._speed_controls_available()), "speed_controls_disabled_on_victory")
	await _click_mouse(r2.get_center())
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "victory_screen_blocks_speed_clicks")
	# Game over reset
	_fresh()
	await _click_mouse(r2.get_center())
	_check(int(_combat.get_game_speed()) == 2, "setup_2x_before_game_over")
	_combat._trigger_game_over()
	_check(str(_combat.state) == "game_over" and int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "game_over_resets_speed_to_1x", "speed=%d ts=%.1f" % [int(_combat.get_game_speed()), Engine.time_scale])
	_check(not bool(_hud._speed_controls_available()), "speed_controls_disabled_on_game_over")
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "game_over_screen_blocks_speed_clicks")
	# Direct API clamps invalid multipliers and toggle helper works.
	_fresh()
	_check(int(_combat.set_game_speed(99)) == 1 and _near(Engine.time_scale, 1.0), "set_game_speed_invalid_clamps_to_1x")
	_check(int(_combat.toggle_game_speed(2)) == 2 and int(_combat.toggle_game_speed(2)) == 1, "toggle_game_speed_api_works")
	_check(int(_combat.set_game_speed(3)) == 3 and _near(Engine.time_scale, 3.0), "set_game_speed_valid_3x")
	_combat.start_run("rapidist")
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "start_run_new_character_also_resets_speed")

	# ------------------------------------------------------------------
	# 5b. Real-time acceleration smoke: elapsed game time advances faster at 2x / 3x
	# ------------------------------------------------------------------
	_fresh("wanderer")
	_combat.set_process(true)  # let CombatScene._process accumulate delta
	var t0: int = Time.get_ticks_msec()
	var e0: float = float(_combat.elapsed)
	while Time.get_ticks_msec() - t0 < 250:
		await process_frame
	var gain_1x: float = float(_combat.elapsed) - e0
	await _click_mouse(r2.get_center())
	t0 = Time.get_ticks_msec()
	e0 = float(_combat.elapsed)
	while Time.get_ticks_msec() - t0 < 250:
		await process_frame
	var gain_2x: float = float(_combat.elapsed) - e0
	await _click_mouse(r3.get_center())
	t0 = Time.get_ticks_msec()
	e0 = float(_combat.elapsed)
	while Time.get_ticks_msec() - t0 < 250:
		await process_frame
	var gain_3x: float = float(_combat.elapsed) - e0
	_check(gain_1x > 0.12 and gain_2x > gain_1x * 1.45, "2x_button_speeds_up_game_time", "1x=%.3fs 2x=%.3fs" % [gain_1x, gain_2x])
	_check(gain_3x > gain_1x * 2.1 and gain_3x > gain_2x * 1.2, "3x_button_speeds_up_game_time", "1x=%.3fs 2x=%.3fs 3x=%.3fs" % [gain_1x, gain_2x, gain_3x])
	_combat.set_process(false)
	_combat.start_run("wanderer")
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0), "run_start_after_speed_smoke_restores_1x")

	# ------------------------------------------------------------------
	# 6. Restart (R path) resets speed before scene reload
	# ------------------------------------------------------------------
	_fresh("rapidist")
	await _click_mouse(r3.get_center())
	_check(int(_combat.get_game_speed()) == 3 and _near(Engine.time_scale, 3.0), "setup_3x_before_restart_run")
	var old_scene = _combat
	_combat.restart_run()
	await _frames(6)
	var new_scene = current_scene
	_check(new_scene != null and new_scene != old_scene, "restart_run_reloads_scene")
	_check(_near(Engine.time_scale, 1.0) and new_scene != null and new_scene.has_method("get_game_speed") and int(new_scene.get_game_speed()) == 1, "restart_run_resets_speed_to_1x_before_reload", "ts=%.1f" % Engine.time_scale)
	if new_scene != null:
		_check(new_scene.stage_director != null and int(new_scene.stage_director.segment_index) == 0 and new_scene.hud != null, "restarted_scene_is_clean_new_run")
		new_scene.get_tree().paused = false
		new_scene.queue_free()
		await _frames(2)

	Engine.time_scale = 1.0
	paused = false
	print("SPEED_CONTROLS_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
