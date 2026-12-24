extends SceneTree
## Web dual virtual joystick gate test: bottom-right aim/fire stick, multi-touch with
## the movement stick, touch aim lock, mouse drag, aim preview/clamp, web HUD layout.

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

var _scene
var _combat
var _hud
var _player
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


func _near(a: float, b: float, eps: float = 0.03) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e


func _drag(index: int, pos: Vector2, rel: Vector2 = Vector2.ZERO) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = rel
	return e


func _mouse_button(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	return e


func _mouse_motion(pos: Vector2, rel: Vector2 = Vector2.ZERO) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	return e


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


func _reset_sticks() -> void:
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO
	_hud._joy_touch_mode = false
	_hud._cursor_aim_blocked = false


func _run() -> void:
	Engine.time_scale = 2.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	_silence_director()
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.8)
	_player.aim_dir = Vector2(0.0, -1.0)
	# Simulate the web build on desktop Godot.
	_hud._joystick_enabled = true
	_reset_sticks()

	_test_layout_and_defaults()
	_test_multitouch_sticks()
	_test_aim_lock_and_projection()
	_test_move_stick_does_not_steer_aim()
	_test_touch_card_start_blocks_cursor_aim()
	_test_mouse_drag_stick()
	_test_autofire_off_and_deadzone_and_clamp()
	_test_pause_and_reset_release()
	_test_directional_mapping()

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("WEB_AIM_JOYSTICK_RESULT pass=%d fail=%d" % [_pass, _fail])
	Engine.time_scale = 1.0
	quit(1 if _fail > 0 else 0)


func _test_layout_and_defaults() -> void:
	# Right stick mirrors the left stick in the bottom-right corner.
	_check(_near(Hud.AIM_JOY_CENTER.x, 1280.0 - Hud.JOY_CENTER.x, 0.01) and _near(Hud.AIM_JOY_CENTER.y, Hud.JOY_CENTER.y, 0.01), "aim_stick_mirrors_left_in_bottom_right", str(Hud.AIM_JOY_CENTER))
	_check(Hud.AIM_JOY_CENTER.distance_to(Hud.JOY_CENTER) > Hud.JOY_HIT_R * 2.0 + 200.0, "stick_hit_areas_far_apart")
	# Combat HUD is two vertical side columns; the old bottom row and top-right panels are gone.
	var lp: Rect2 = _hud._player_vital_panel_rect()
	var rp: Rect2 = _hud._combat_progress_panel_rect()
	var hp_r: Rect2 = _hud._player_hp_bar_rect()
	var xp_r: Rect2 = _hud._player_xp_bar_rect()
	var boss_r: Rect2 = _hud._boss_bar_rect()
	_check(lp == Rect2(16.0, 116.0, 82.0, 350.0) and rp == Rect2(1182.0, 116.0, 82.0, 350.0), "side_hud_panels_exact_rects", "left=%s right=%s" % [str(lp), str(rp)])
	_check(hp_r == Rect2(35.0, 146.0, 30.0, 224.0) and xp_r == Rect2(71.0, 146.0, 8.0, 224.0) and boss_r == Rect2(1194.0, 398.0, 58.0, 14.0), "side_hud_bars_exact_rects", "hp=%s xp=%s boss=%s" % [str(hp_r), str(xp_r), str(boss_r)])
	var cells_ok: bool = _hud._segment_rail_rect() == Rect2(1194.0, 188.0, 58.0, 16.0) and _hud._segment_progress_rect() == Rect2(1194.0, 216.0, 58.0, 8.0)
	var cells_detail: String = "3 segment cells x=1194+20*i y=190 w=18 h=12"
	for i in 3:
		var sr: Rect2 = _hud._segment_cell_rect(i)
		if sr != Rect2(1194.0 + float(i) * 20.0, 190.0, 18.0, 12.0) or not rp.encloses(sr) or not rp.has_point(_hud._segment_marker_pos(i)):
			cells_ok = false
			cells_detail = "i=%d %s marker=%s" % [i, str(sr), str(_hud._segment_marker_pos(i))]
	_check(cells_ok, "side_hud_segment_cells_rail_progress_and_markers_exact_rects", cells_detail)
	_check(lp.size.y > lp.size.x and rp.size.y > rp.size.x, "side_hud_columns_vertical", "left=%s right=%s" % [str(lp.size), str(rp.size)])
	_check(_near(lp.position.x, 1280.0 - rp.end.x) and _near(lp.position.y, rp.position.y) and _near(lp.size.y, rp.size.y) and _near(lp.size.x, rp.size.x), "side_hud_columns_symmetric", "leftMargin=%.0f rightMargin=%.0f top=%.0f" % [lp.position.x, 1280.0 - rp.end.x, lp.position.y])
	var screen := Rect2(0.0, 0.0, 1280.0, 720.0)
	_check(screen.encloses(lp) and screen.encloses(rp), "side_hud_columns_on_screen")
	_check(not lp.intersects(rp), "side_hud_columns_do_not_overlap", "gap=%.0f" % (rp.position.x - lp.end.x))
	var left_hit := Rect2(Hud.JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	var aim_hit := Rect2(Hud.AIM_JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	_check(not lp.intersects(left_hit) and not lp.intersects(aim_hit) and not rp.intersects(left_hit) and not rp.intersects(aim_hit), "side_hud_columns_clear_of_stick_hit_areas", "leftEnd=%.0f rightEnd=%.0f stickTop=%.0f" % [lp.end.y, rp.end.y, left_hit.position.y])
	_check(lp.end.y < left_hit.position.y and rp.end.y < aim_hit.position.y, "side_hud_columns_end_above_stick_hit_areas", "gap=%.0f" % (left_hit.position.y - lp.end.y))
	_check(not _hud.has_method("_passive_panel_rect") and not _hud.has_method("_controls_panel_rect"), "legacy_panel_rect_helpers_removed")
	_check(_hud.has_method("_draw_side_hud") and _hud.has_method("_draw_player_vital_hud") and _hud.has_method("_draw_combat_progress_hud") and _hud.has_method("_vbar"), "side_hud_draw_helpers_exist")
	_check(not _hud.has_method("_draw_top_hud") and not _hud.has_method("_draw_bottom_hud") and not _hud.has_method("_draw_passive_panel") and not _hud.has_method("_control_row"), "legacy_hud_draw_helpers_removed")
	_check(aim_hit.position.x >= 0.0 and aim_hit.end.x <= 1280.0 and aim_hit.end.y <= 720.0, "aim_stick_hit_area_on_screen")
	_check(left_hit.position.x >= 0.0 and left_hit.position.y >= 0.0 and left_hit.end.x <= 1280.0 and left_hit.end.y <= 720.0, "move_stick_hit_area_on_screen")
	# Desktop uses the same fixed side columns and disables both sticks.
	_hud._joystick_enabled = false
	_check(_hud._player_vital_panel_rect() == lp and _hud._combat_progress_panel_rect() == rp and _hud._player_hp_bar_rect() == hp_r and _hud._player_xp_bar_rect() == xp_r and _hud._boss_bar_rect() == boss_r, "desktop_side_hud_layout_unchanged")
	_check(_hud.get_move_vector() == Vector2.ZERO and _hud.get_aim_vector() == Vector2.ZERO and not _hud.is_aim_joystick_active(), "sticks_disabled_on_desktop")
	_hud._joystick_enabled = true
	_check(_hud._player_vital_panel_rect() == lp and _hud._combat_progress_panel_rect() == rp, "web_side_hud_layout_unchanged")
	_check(_hud.get_move_vector() == Vector2.ZERO and _hud.get_aim_vector() == Vector2.ZERO and not _hud.is_aim_joystick_active(), "web_sticks_idle_by_default")


func _test_multitouch_sticks() -> void:
	_reset_sticks()
	# First touch drags the left move stick up.
	var lt := _touch(0, Hud.JOY_CENTER + Vector2(0.0, -20.0), true)
	var l_ok: bool = bool(_hud._handle_joystick_pointer(lt))
	_check(l_ok and _hud._joy_active and _hud.get_move_vector().y < -0.2 and _hud.get_aim_vector() == Vector2.ZERO, "left_touch_moves_only", "move=%s" % str(_hud.get_move_vector()))
	# Second finger simultaneously presses and drags the right aim stick up-right.
	var at := _touch(1, Hud.AIM_JOY_CENTER + Vector2(20.0, -30.0), true)
	var a_ok: bool = bool(_hud._handle_joystick_pointer(at))
	_check(a_ok and _hud._aim_joy_active and _hud._joy_active, "second_touch_activates_aim_stick_simultaneously")
	var av: Vector2 = _hud.get_aim_vector()
	var mv: Vector2 = _hud.get_move_vector()
	_check(av.x > 0.15 and av.y < -0.25 and mv.y < -0.2, "aim_stick_returns_direction_while_move_stays", "aim=%s move=%s" % [str(av), str(mv)])
	_check(_hud.is_aim_joystick_active(), "aim_stick_reports_active")
	# Drag aim left while continuing left move; independent pointers.
	var ad := _drag(1, Hud.AIM_JOY_CENTER + Vector2(-38.0, 0.0), Vector2(-58.0, 30.0))
	var d_ok: bool = bool(_hud._handle_joystick_pointer(ad))
	var av2: Vector2 = _hud.get_aim_vector()
	var mv2: Vector2 = _hud.get_move_vector()
	_check(d_ok and av2.x < -0.9 and absf(av2.y) < 0.1 and mv2.y < -0.2 and _hud._aim_touch_mode, "aim_drag_left_does_not_move_character", "aim=%s move=%s" % [str(av2), str(mv2)])
	var ld := _drag(0, Hud.JOY_CENTER + Vector2(28.0, 12.0), Vector2(28.0, 32.0))
	var ld_ok: bool = bool(_hud._handle_joystick_pointer(ld))
	var mv3: Vector2 = _hud.get_move_vector()
	var av3: Vector2 = _hud.get_aim_vector()
	_check(ld_ok and mv3.x > 0.4 and mv3.y > 0.15 and av3.x < -0.9, "left_drag_independent_of_aim", "move=%s aim=%s" % [str(mv3), str(av3)])
	# Release aim pointer -> movement stays active.
	var ar := _touch(1, Hud.AIM_JOY_CENTER + Vector2(-38.0, 0.0), false)
	var ar_ok: bool = bool(_hud._handle_joystick_pointer(ar))
	_check(ar_ok and not _hud._aim_joy_active and _hud._joy_active and _hud.get_move_vector().length() > 0.3, "release_aim_keeps_move_active")
	# Release move pointer -> both released.
	var lr := _touch(0, Hud.JOY_CENTER + Vector2(28.0, 12.0), false)
	var lr_ok: bool = bool(_hud._handle_joystick_pointer(lr))
	_check(lr_ok and not _hud._joy_active and _hud.get_move_vector() == Vector2.ZERO, "release_move_stops_movement")
	_check(not _hud.is_aim_joystick_active() and _hud._aim_touch_mode and _hud.get_aim_vector().x < -0.9, "touch_aim_holds_last_direction_after_release")
	_check(_hud._aim_joy_offset == Vector2.ZERO, "aim_knob_returns_to_center_after_release")


func _test_move_stick_does_not_steer_aim() -> void:
	_reset_sticks()
	_player.position = Vector3(0.0, 0.0, 3.8)
	_player.aim_dir = Vector2(0.0, -1.0)
	_hud._joystick_enabled = true
	_check(_hud.is_cursor_aim_allowed(), "web_cursor_aim_allowed_by_default")
	# Sanity: the bottom-left MOVE stick screen point projects left if treated as a mouse cursor
	# (the root cause of aim snapping left when moving starts on touch / mouse-dragged MOVE).
	var stick_screen: Vector2 = Hud.JOY_CENTER + Vector2(20.0, -25.0)
	var left_proj: Vector2 = _player.clamp_aim_direction(_player._aim_from_screen_point(stick_screen))
	_check(left_proj.x < -0.4, "bottom_left_stick_would_project_left_as_mouse", str(left_proj))
	# First touch is the left MOVE stick: cursor aim is blocked, aim stays forward.
	var lt := _touch(9, Hud.JOY_CENTER + Vector2(0.0, -26.0), true)
	_hud._handle_joystick_pointer(lt)
	_check(_hud._joy_active and _hud._joy_touch_mode and not _hud.is_cursor_aim_allowed(), "touch_move_stick_blocks_cursor_aim")
	_check(_hud.get_aim_vector() == Vector2.ZERO and _player._read_aim_vector() == Vector2.ZERO, "move_stick_touch_reads_zero_aim")
	_player._update_aim(0.016)
	_check(_player.aim_dir.distance_to(Vector2(0.0, -1.0)) < 0.001, "aim_stays_forward_on_first_move_touch", str(_player.aim_dir))
	# Emulated mouse motion from a phone browser must not re-enable cursor aim.
	var fake_mm := _mouse_motion(Hud.JOY_CENTER + Vector2(18.0, -20.0), Vector2(18.0, -20.0))
	_hud._unhandled_input(fake_mm)
	_check(not _hud.is_cursor_aim_allowed() and _player._read_aim_vector() == Vector2.ZERO, "emulated_mouse_motion_does_not_reenable_cursor_aim")
	_player._update_aim(0.016)
	_check(_player.aim_dir.distance_to(Vector2(0.0, -1.0)) < 0.001, "aim_stays_forward_while_moving_with_left_stick", str(_player.aim_dir))
	# Releasing the MOVE stick keeps cursor aim blocked on touch (emulated mouse stays parked).
	_hud._handle_joystick_pointer(_touch(9, Hud.JOY_CENTER + Vector2(0.0, -26.0), false))
	_check(not _hud._joy_active and not _hud.is_cursor_aim_allowed() and _hud._joy_touch_mode, "touch_move_release_keeps_cursor_aim_blocked")
	_check(_player._read_aim_vector() == Vector2.ZERO, "released_move_stick_still_ignores_emulated_mouse")
	# Right AIM stick still overrides aim normally and locks after release.
	_hud._handle_joystick_pointer(_touch(10, Hud.AIM_JOY_CENTER + Vector2(26.0, -26.0), true))
	_player._update_aim(0.016)
	_check(_player.aim_dir.x > 0.4 and _player.aim_dir.y < -0.3, "touch_aim_stick_still_aims_after_move_lock", str(_player.aim_dir))
	_hud._handle_joystick_pointer(_touch(10, Hud.AIM_JOY_CENTER + Vector2(26.0, -26.0), false))
	_player._update_aim(0.016)
	_check(_player.aim_dir.x > 0.4 and _player.aim_dir.y < -0.3 and not _hud.is_cursor_aim_allowed(), "touch_aim_lock_holds_after_release", str(_player.aim_dir))
	# Desktop Web: mouse-dragging the MOVE stick blocks cursor aim while dragging and after release.
	_reset_sticks()
	_hud._joystick_enabled = true
	_player.aim_dir = Vector2(0.0, -1.0)
	_check(_hud.is_cursor_aim_allowed(), "desktop_web_cursor_aim_allowed_before_mouse_stick")
	var md_ok: bool = bool(_hud._handle_joystick_pointer(_mouse_button(Hud.JOY_CENTER, true)))
	_check(md_ok and _hud._joy_active and _hud._joy_pointer == -2 and not _hud.is_cursor_aim_allowed(), "mouse_drag_move_stick_blocks_cursor_aim")
	_hud._handle_joystick_pointer(_mouse_motion(Hud.JOY_CENTER + Vector2(0.0, -24.0), Vector2(0.0, -24.0)))
	_check(_hud._joy_active and not _hud.is_cursor_aim_allowed(), "mouse_drag_move_stick_stays_blocked_while_dragging")
	_hud._handle_joystick_pointer(_mouse_button(Hud.JOY_CENTER + Vector2(0.0, -24.0), false))
	_check(not _hud._joy_active and not _hud.is_cursor_aim_allowed(), "mouse_move_stick_release_keeps_aim_off_stick")
	# A real mouse motion (not consumed by an active stick) resumes cursor aim.
	_hud._unhandled_input(_mouse_motion(Vector2(900.0, 300.0), Vector2(10.0, 2.0)))
	_check(_hud.is_cursor_aim_allowed(), "real_mouse_motion_resumes_cursor_aim")
	# Mouse-dragged AIM stick still supplies its own direction and returns to cursor aim after release.
	_hud._handle_joystick_pointer(_mouse_button(Hud.AIM_JOY_CENTER + Vector2(0.0, -36.0), true))
	_player._update_aim(0.016)
	_check(_player.aim_dir.y < -0.9 and absf(_player.aim_dir.x) < 0.05 and _hud.is_cursor_aim_allowed(), "mouse_aim_stick_still_aims_and_allows_cursor_after_release", str(_player.aim_dir))
	_hud._handle_joystick_pointer(_mouse_button(Hud.AIM_JOY_CENTER + Vector2(0.0, -36.0), false))
	# start_run resets the cursor aim gate and touch flags for the next run.
	_hud._begin_joystick(11, Hud.JOY_CENTER + Vector2(0.0, -20.0))
	_check(not _hud.is_cursor_aim_allowed(), "pre_reset_cursor_aim_blocked")
	_combat.start_run("wanderer")
	_silence_director()
	_player.set_process(false)
	_hud._joystick_enabled = true
	_check(_hud.is_cursor_aim_allowed() and not _hud._joy_touch_mode and not _hud._cursor_aim_blocked and not _hud._aim_touch_mode, "start_run_resets_cursor_aim_gate")
	_reset_sticks()


func _test_aim_lock_and_projection() -> void:
	_reset_sticks()
	_player.position = Vector3(0.0, 0.0, 3.8)
	_player.aim_dir = Vector2(0.0, -1.0)
	# Touch aim left-up and release; aim stays locked there.
	_hud._handle_joystick_pointer(_touch(2, Hud.AIM_JOY_CENTER + Vector2(-30.0, -24.0), true))
	var held: Vector2 = _hud.get_aim_vector()
	_hud._handle_joystick_pointer(_touch(2, Hud.AIM_JOY_CENTER + Vector2(-30.0, -24.0), false))
	_player._update_aim(0.016)
	_check(_near(_player.aim_dir.x, _player.clamp_aim_direction(held).x) and _near(_player.aim_dir.y, _player.clamp_aim_direction(held).y), "player_aims_with_right_stick_and_holds_after_release", "aim_dir=%s" % str(_player.aim_dir))
	_check(_player.aim_dir.x < -0.5 and _player.aim_dir.y < 0.0 and _player.get_aim_preview_points().size() >= 2, "aim_preview_follows_right_stick", "points=%d" % _player.get_aim_preview_points().size())
	# Rotating the stick changes aim immediately.
	_hud._handle_joystick_pointer(_touch(2, Hud.AIM_JOY_CENTER + Vector2(30.0, -24.0), true))
	_player._update_aim(0.016)
	_check(_player.aim_dir.x > 0.4 and _player.aim_dir.y < 0.0, "player_reaims_right_when_stick_moves_right", str(_player.aim_dir))
	_hud._handle_joystick_pointer(_touch(2, Hud.AIM_JOY_CENTER + Vector2(30.0, -24.0), false))
	_hud._release_all_joysticks()


func _test_touch_card_start_blocks_cursor_aim() -> void:
	_reset_sticks()
	# Phone flow: tap VESPER card with touch -> run starts in touch aim mode, aim stays forward.
	_combat.enter_character_select()
	_hud._joystick_enabled = true
	_reset_sticks()
	var card_touch := _touch(20, _hud._char_card_rect(0).get_center(), true)
	var handled: bool = bool(_hud._handle_character_select_input(card_touch))
	_check(handled and str(_combat.state) == "playing" and _combat.character.id == "wanderer", "touch_card_tap_starts_vesper_run")
	_silence_director()
	_player.set_process(false)
	_combat.ball_pool.enabled = false
	_hud._joystick_enabled = true
	_check(_hud._joy_touch_mode and _hud._cursor_aim_blocked and not _hud.is_cursor_aim_allowed(), "touch_card_start_blocks_cursor_aim")
	_check(_player.aim_dir.distance_to(Vector2(0.0, -1.0)) < 0.001 and _player._read_aim_vector() == Vector2.ZERO, "touch_start_aim_stays_forward_before_move")
	# First MOVE stick drag after that touch start: aim must stay forward.
	_hud._handle_joystick_pointer(_touch(21, Hud.JOY_CENTER + Vector2(0.0, -26.0), true))
	_player._update_aim(0.016)
	_check(_player.aim_dir.distance_to(Vector2(0.0, -1.0)) < 0.001, "aim_stays_forward_after_touch_start_and_move", str(_player.aim_dir))
	_hud._handle_joystick_pointer(_touch(21, Hud.JOY_CENTER + Vector2(0.0, -26.0), false))
	_reset_sticks()
	# Desktop Web: clicking a card with the mouse holds the stale cursor position off aim until
	# the mouse actually moves, instead of starting the run aimed at the left card.
	_combat.enter_character_select()
	_hud._joystick_enabled = true
	_reset_sticks()
	_hud._handle_character_select_input(_mouse_button(_hud._char_card_rect(2).get_center(), true))
	_check(str(_combat.state) == "playing" and _combat.character.id == "piercer", "mouse_card_click_starts_piercer_run")
	_silence_director()
	_player.set_process(false)
	_combat.ball_pool.enabled = false
	_hud._joystick_enabled = true
	_check(not _hud._joy_touch_mode and _hud._cursor_aim_blocked and not _hud.is_cursor_aim_allowed(), "mouse_card_click_holds_stale_cursor_off_aim")
	_check(_player.aim_dir.distance_to(Vector2(0.0, -1.0)) < 0.001 and _player._read_aim_vector() == Vector2.ZERO, "mouse_card_start_aim_stays_forward")
	_hud._unhandled_input(_mouse_motion(Vector2(900.0, 300.0), Vector2(12.0, 0.0)))
	_check(_hud.is_cursor_aim_allowed(), "mouse_move_after_card_click_restores_cursor_aim")
	_reset_sticks()


func _test_mouse_drag_stick() -> void:
	_reset_sticks()
	_player.position = Vector3(0.0, 0.0, 3.8)
	_player.aim_dir = Vector2(0.0, -1.0)
	# Web desktop mouse can drag the right stick too; after release it returns to cursor aim.
	var down := _mouse_button(Hud.AIM_JOY_CENTER + Vector2(0.0, -36.0), true)
	var ok_down: bool = bool(_hud._handle_joystick_pointer(down))
	_check(ok_down and _hud._aim_joy_active and not _hud._aim_touch_mode, "mouse_press_grabs_right_stick")
	_check(_hud.get_aim_vector().y < -0.9 and absf(_hud.get_aim_vector().x) < 0.1, "mouse_stick_up_aims_forward", str(_hud.get_aim_vector()))
	_player._update_aim(0.016)
	_check(absf(_player.aim_dir.x) < 0.02 and _player.aim_dir.y < -0.99, "forward_on_stick_up", str(_player.aim_dir))
	var mm := _mouse_motion(Hud.AIM_JOY_CENTER + Vector2(32.0, 0.0), Vector2(32.0, 36.0))
	var ok_move: bool = bool(_hud._handle_joystick_pointer(mm))
	_check(ok_move and _hud.get_aim_vector().x > 0.7, "mouse_motion_drags_right_stick", str(_hud.get_aim_vector()))
	_player._update_aim(0.016)
	_check(_player.aim_dir.x > 0.85 and _player.aim_dir.y < -0.25, "mouse_stick_right_clamps_to_aim_cone", str(_player.aim_dir))
	var up := _mouse_button(Hud.AIM_JOY_CENTER + Vector2(32.0, 0.0), false)
	var ok_up: bool = bool(_hud._handle_joystick_pointer(up))
	_check(ok_up and not _hud._aim_joy_active and not _hud._aim_touch_mode and _hud.get_aim_vector() == Vector2.ZERO, "mouse_stick_release_clears_aim_vector")
	# Mouse press away from both sticks is not swallowed by joystick handler.
	_check(not _hud._handle_joystick_pointer(_mouse_button(Vector2(640.0, 360.0), true)), "mouse_press_outside_sticks_ignored")
	_check(not _hud._handle_joystick_pointer(_mouse_button(Vector2(640.0, 360.0), false)), "mouse_release_outside_sticks_ignored")


func _test_autofire_off_and_deadzone_and_clamp() -> void:
	_reset_sticks()
	_player.autofire_enabled = false
	_combat.stats.autofire_only = false
	_check(not _player.wants_to_fire(), "autofire_off_does_not_fire_without_input")
	_hud._handle_joystick_pointer(_touch(3, Hud.AIM_JOY_CENTER + Vector2(20.0, -25.0), true))
	_check(_hud.is_aim_joystick_active() and _player.wants_to_fire(), "holding_aim_stick_fires_even_with_autofire_off")
	_hud._handle_joystick_pointer(_touch(3, Hud.AIM_JOY_CENTER + Vector2(20.0, -25.0), false))
	_check(not _hud.is_aim_joystick_active() and not _player.wants_to_fire(), "released_aim_stick_stops_forced_fire")
	_player.autofire_enabled = true
	_combat.stats.autofire_only = false
	_reset_sticks()
	# Inside the deadzone the aim vector is zero for a fresh touch.
	var dz := _touch(4, Hud.AIM_JOY_CENTER + Vector2(2.0, 2.0), true)
	_hud._handle_joystick_pointer(dz)
	_check(_hud._aim_joy_active and _hud._aim_joy_vec == Vector2.ZERO and _hud.get_aim_vector() == Vector2.ZERO and not _hud.is_aim_joystick_active(), "aim_stick_deadzone_is_neutral")
	_hud._handle_joystick_pointer(_touch(4, Hud.AIM_JOY_CENTER + Vector2(2.0, 2.0), false))
	_reset_sticks()
	# Dragging the stick straight down folds into the forward aim cone (+/-72 deg).
	_hud._handle_joystick_pointer(_touch(5, Hud.AIM_JOY_CENTER + Vector2(0.0, 38.0), true))
	_player._update_aim(0.016)
	_check(absf(_player.aim_dir.x) > 0.9 and _near(_player.aim_dir.y, -0.309, 0.03), "down_drag_clamps_to_forward_cone", str(_player.aim_dir))
	_hud._handle_joystick_pointer(_touch(5, Hud.AIM_JOY_CENTER + Vector2(0.0, 38.0), false))
	_reset_sticks()


func _test_pause_and_reset_release() -> void:
	_reset_sticks()
	_hud._handle_joystick_pointer(_touch(0, Hud.JOY_CENTER + Vector2(20.0, -20.0), true))
	_hud._handle_joystick_pointer(_touch(6, Hud.AIM_JOY_CENTER + Vector2(20.0, -20.0), true))
	_check(_hud._joy_active and _hud._aim_joy_active, "both_sticks_active_before_pause")
	_combat.get_tree().paused = true
	_hud._process(0.016)
	_check(not _hud._joy_active and not _hud._aim_joy_active, "pause_releases_both_sticks")
	_check(_hud.get_aim_vector() == Vector2.ZERO and _hud.get_move_vector() == Vector2.ZERO, "paused_sticks_return_zero_vectors")
	_combat.get_tree().paused = false
	_hud._handle_joystick_pointer(_touch(6, Hud.AIM_JOY_CENTER + Vector2(20.0, -20.0), false))
	_hud._handle_joystick_pointer(_touch(0, Hud.JOY_CENTER + Vector2(20.0, -20.0), false))
	# start_run -> hud.reset_for_run releases sticks and clears touch aim lock.
	_hud._handle_joystick_pointer(_touch(7, Hud.AIM_JOY_CENTER + Vector2(-30.0, -20.0), true))
	_hud._handle_joystick_pointer(_touch(7, Hud.AIM_JOY_CENTER + Vector2(-30.0, -20.0), false))
	_check(_hud._aim_touch_mode and _hud.get_aim_vector().length() > 0.3, "touch_lock_set_before_reset")
	_combat.start_run("wanderer")
	_silence_director()
	_player.set_process(false)
	_hud._joystick_enabled = true
	_check(not _hud._joy_active and not _hud._aim_joy_active and not _hud._aim_touch_mode and _hud._aim_last_dir == Vector2.ZERO and _hud.get_aim_vector() == Vector2.ZERO, "start_run_resets_both_sticks_and_touch_lock")
	_reset_sticks()


func _test_directional_mapping() -> void:
	_reset_sticks()
	_player.position = Vector3(0.0, 0.0, 3.8)
	# Four cardinal drags on the right stick map to screen/aim-space directions.
	var cases: Array = [
		[Vector2(0.0, -38.0), "up_forward", Vector2(0.0, -1.0)],
		[Vector2(38.0, 0.0), "right_clamped", Vector2(0.951, -0.309)],
		[Vector2(-38.0, 0.0), "left_clamped", Vector2(-0.951, -0.309)],
		[Vector2(0.0, -26.0) + Vector2(26.0, 0.0), "up_right_diagonal", Vector2(0.707, -0.707)],
	]
	for c in cases:
		_hud._handle_joystick_pointer(_touch(8, Hud.AIM_JOY_CENTER + c[0], true))
		_player._update_aim(0.016)
		var exp: Vector2 = c[2]
		_check(_near(_player.aim_dir.x, exp.x, 0.04) and _near(_player.aim_dir.y, exp.y, 0.04), "aim_mapping_" + str(c[1]), "got=%s exp=%s" % [str(_player.aim_dir), str(exp)])
		_hud._handle_joystick_pointer(_touch(8, Hud.AIM_JOY_CENTER + c[0], false))
		_reset_sticks()
