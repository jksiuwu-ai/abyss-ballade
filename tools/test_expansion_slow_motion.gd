extends SceneTree
## Regression gate: arena-expansion slow motion = selected speed x 0.3, but only for the
## first 60% (1.2s game-time) of the 2.0s pre-boss widening; the last 0.8s runs at the
## selected speed. Restores selected speed on finish/snap/reset/stage transitions.

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _hud
var _sd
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


func _near(a: float, b: float, eps: float = 0.002) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _fresh(character_id: String = "wanderer", layout: String = "scroll") -> void:
	if paused:
		paused = false
	_combat.get_tree().paused = false
	_combat.set_layout_mode(layout)
	_combat.start_run(character_id)
	_combat.set_layout_mode(layout)
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.ball_pool.enabled = false
	_sd.set_director_paused(false)
	_sd.director_paused = false
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0
	Engine.time_scale = 1.0


func _step(seconds: float) -> void:
	var dt: float = 1.0 / 60.0
	var n: int = int(round(seconds / dt))
	for i in n:
		if _combat != null and is_instance_valid(_combat):
			_sd.update(dt)


func _start_warning() -> void:
	var ok: bool = bool(_sd.debug_jump_to_checkpoint())
	if not ok:
		print("WARN start_warning failed state=", str(_sd.state))


func _run() -> void:
	Engine.time_scale = 1.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_sd = _combat.stage_director
	_combat.events.allow_random_crits = false

	# ---- 1X scroll: slow only first 1.2s; last 0.8s expansion + boss tail run at 1X.
	_fresh("wanderer", "scroll")
	_combat.set_game_speed(1)
	_start_warning()
	_check(str(_sd.state) == "boss_warning" and bool(_sd.is_preboss_expanding()), "warning_starts_expansion")
	_check(_near(float(_sd.PREBOSS_SLOW_PORTION), 0.6, 0.0001) and _near(float(_sd.transition_expand_duration) * float(_sd.PREBOSS_SLOW_PORTION), 1.2, 0.001), "slow_window_is_60_percent_of_2s_expansion", "dur=%.2f win=%.2f" % [float(_sd.transition_expand_duration), float(_sd.transition_expand_duration) * float(_sd.PREBOSS_SLOW_PORTION)])
	_check(_combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 0.3) and _near(float(_combat.get_effective_game_speed()), 0.3), "1x_expansion_engine_time_scale_0_3", "ts=%.3f" % Engine.time_scale)
	_check(int(_combat.get_game_speed()) == 1 and _hud._speed_caption_text() == "擴闊中 0.3X", "1x_expansion_caption_shows_effective_0_3", _hud._speed_caption_text())
	_step(1.0)
	_step(0.18)  # total 1.183s: still inside slow window
	_check(bool(_sd._preboss_expanding) and _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 0.3), "1x_before_1_2s_still_slow", "elapsed=%.3f ts=%.3f" % [float(_sd.transition_elapsed), Engine.time_scale])
	_step(0.034)  # total ~1.217s: slow window ended, expansion still running 0.8s at normal speed
	_check(bool(_sd._preboss_expanding) and not _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 1.0) and _hud._speed_caption_text() == "速度 1X", "1x_after_1_2s_slow_ends_while_expansion_continues", "elapsed=%.3f ts=%.3f cap=%s" % [float(_sd.transition_elapsed), Engine.time_scale, _hud._speed_caption_text()])
	_step(0.8)  # completes the 2.0s expansion
	_check(not bool(_sd._preboss_expanding) and not _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 1.0), "1x_expansion_finish_restores_1x", "ts=%.3f" % Engine.time_scale)
	_check(str(_sd.state) == "boss_warning" and _hud._speed_caption_text() == "速度 1X", "1x_warning_tail_normal_speed_before_boss", "state=%s cap=%s" % [str(_sd.state), _hud._speed_caption_text()])
	_step(0.25)
	_check(_near(Engine.time_scale, 1.0) and not _combat.is_arena_expansion_slow_active(), "1x_after_boss_spawn_still_normal")

	# ---- 2X selected: 0.3 multiplier during 1.2s window; mid-expansion speed changes; last 0.8s normal.
	_fresh("wanderer", "scroll")
	_combat.set_game_speed(2)
	_start_warning()
	_check(_near(Engine.time_scale, 0.6) and int(_combat.get_game_speed()) == 2 and _hud._speed_caption_text() == "擴闊中 0.6X", "2x_expansion_effective_0_6", "ts=%.3f cap=%s" % [Engine.time_scale, _hud._speed_caption_text()])
	_step(0.5)
	_hud._press_speed_button(3)
	_check(int(_combat.get_game_speed()) == 3 and bool(_combat.is_arena_expansion_slow_active()) and _near(Engine.time_scale, 0.9) and _hud._speed_caption_text() == "擴闊中 0.9X", "mid_expansion_switch_to_3x_gives_0_9", "ts=%.3f cap=%s" % [Engine.time_scale, _hud._speed_caption_text()])
	_step(0.5)
	_hud._press_speed_button(3)  # toggles selected 3X -> 1X while still expanding
	_check(int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 0.3), "mid_expansion_toggle_back_to_1x_gives_0_3", "ts=%.3f" % Engine.time_scale)
	_hud._press_speed_button(2)
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 0.6), "mid_expansion_switch_to_2x_gives_0_6", "ts=%.3f" % Engine.time_scale)
	_step(0.22)  # ~1.22s elapsed: slow ends, expansion still running
	_check(bool(_sd._preboss_expanding) and not _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 2.0) and _hud._speed_caption_text() == "速度 2X", "2x_after_1_2s_restores_selected_2x_during_tail", "elapsed=%.3f ts=%.3f cap=%s" % [float(_sd.transition_elapsed), Engine.time_scale, _hud._speed_caption_text()])
	_step(0.8)
	_check(not bool(_sd._preboss_expanding) and _near(Engine.time_scale, 2.0) and _hud._speed_caption_text() == "速度 2X", "2x_expansion_finish_keeps_selected_2x", "ts=%.3f cap=%s" % [Engine.time_scale, _hud._speed_caption_text()])

	# ---- 3X selected + debug snap completes expansion immediately.
	_fresh("wanderer", "scroll")
	_combat.set_game_speed(3)
	_start_warning()
	_check(_near(Engine.time_scale, 0.9), "3x_expansion_effective_0_9", "ts=%.3f" % Engine.time_scale)
	var snapped: bool = bool(_sd.debug_jump_to_checkpoint())
	_check(snapped and not bool(_sd._preboss_expanding) and not _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 3.0), "debug_snap_restores_selected_3x", "ts=%.3f" % Engine.time_scale)

	# ---- Direct start_run during slow motion must clear the flag and reset speed.
	_fresh("wanderer", "scroll")
	_combat.set_game_speed(2)
	_start_warning()
	_check(_near(Engine.time_scale, 0.6) and _combat.is_arena_expansion_slow_active(), "pre_reset_slow_active")
	_combat.start_run("wanderer")
	_check(not _combat.is_arena_expansion_slow_active() and int(_combat.get_game_speed()) == 1 and _near(Engine.time_scale, 1.0) and not bool(_sd._preboss_expanding), "start_run_during_slow_clears_and_resets_to_1x", "ts=%.3f" % Engine.time_scale)

	# ---- Fixed legacy mode uses the same 1.2s slow window / 0.8s normal tail.
	_fresh("wanderer", "fixed")
	_combat.set_game_speed(2)
	_start_warning()
	_check(_near(Engine.time_scale, 0.6) and _combat.is_arena_expansion_slow_active(), "fixed_mode_expansion_slow_0_6", "ts=%.3f" % Engine.time_scale)
	_step(1.22)
	_check(bool(_sd._preboss_expanding) and not _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 2.0), "fixed_mode_after_1_2s_restores_2x_during_tail", "elapsed=%.3f ts=%.3f" % [float(_sd.transition_elapsed), Engine.time_scale])
	_step(0.8)
	_check(not bool(_sd._preboss_expanding) and not _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 2.0), "fixed_mode_expansion_finish_restores_2x", "ts=%.3f" % Engine.time_scale)

	# ---- Stage 2 -> Stage 3 expansion also slows for the first 1.2s only.
	_fresh("wanderer", "scroll")
	_sd.debug_force_segment(1, true)
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0
	_combat.set_game_speed(3)
	_start_warning()
	_check(str(_sd.state) == "boss_warning" and _near(Engine.time_scale, 0.9), "stage2_warning_expansion_slow_0_9", "state=%s ts=%.3f" % [str(_sd.state), Engine.time_scale])
	_step(1.22)
	_check(bool(_sd._preboss_expanding) and not _combat.is_arena_expansion_slow_active() and _near(Engine.time_scale, 3.0), "stage2_after_1_2s_restores_3x_during_tail", "elapsed=%.3f ts=%.3f" % [float(_sd.transition_elapsed), Engine.time_scale])
	_step(0.8)
	_check(not bool(_sd._preboss_expanding) and _near(Engine.time_scale, 3.0), "stage2_expansion_finish_keeps_3x", "ts=%.3f" % Engine.time_scale)

	_combat._reset_game_speed()
	Engine.time_scale = 1.0
	print("EXPANSION_SLOW_MOTION_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await process_frame
	quit(1 if _fail > 0 else 0)
