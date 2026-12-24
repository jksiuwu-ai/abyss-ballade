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


func _silence_waves() -> void:
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.spawn_cursor = 0
	_combat.intermission = 0.0
	_combat.pending_next = -1
	_clear_enemies()


func _reset_sticks() -> void:
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO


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
	_silence_waves()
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
	# Web-only layout: controls panel moves under the score panel, relic panel above the aim stick.
	var pr: Rect2 = _hud._passive_panel_rect()
	var cr: Rect2 = _hud._controls_panel_rect()
	_check(pr == Rect2(1024.0, 300.0, 232.0, 156.0) and cr == Rect2(1024.0, 110.0, 232.0, 92.0), "web_right_panels_repositioned", str(pr) + " / " + str(cr))
	var aim_hit := Rect2(Hud.AIM_JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	_check(not pr.intersects(aim_hit) and not cr.intersects(aim_hit) and pr.position.y > cr.end.y, "web_panels_clear_of_aim_stick_hit_area", "passiveBottom=%.0f aimTop=%.0f" % [pr.end.y, aim_hit.position.y])
	_check(aim_hit.position.x >= 0.0 and aim_hit.end.x <= 1280.0 and aim_hit.end.y <= 720.0, "aim_stick_hit_area_on_screen")
	# Desktop keeps the old right-side layout and disables both sticks.
	_hud._joystick_enabled = false
	_check(_hud._passive_panel_rect() == Rect2(1024.0, 456.0, 232.0, 156.0) and _hud._controls_panel_rect() == Rect2(1024.0, 616.0, 232.0, 92.0), "desktop_panels_unchanged")
	_check(_hud.get_move_vector() == Vector2.ZERO and _hud.get_aim_vector() == Vector2.ZERO and not _hud.is_aim_joystick_active(), "sticks_disabled_on_desktop")
	_hud._joystick_enabled = true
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
	_silence_waves()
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
