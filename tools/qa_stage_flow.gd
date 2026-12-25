extends SceneTree
## Rendered QA presentation capture for the continuous 3-segment flow.
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_stage_flow.gd -- <output_dir>
## Captures: segment 1, mini-boss 1, reactor drop + mid expansion, reactor modal,
## expanded segment 2, full-mix segment 3, final boss push, final boss pressure.
## This is a staged presentation tool (director driven synchronously); no bot playthrough.

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_stage_flow_qa"
var _scene
var _combat
var _hud
var _player
var _pool
var _um
var _sd
var _captured: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := _out_dir.path_join(tag + ".png")
	var err := img.save_png(path)
	if err == OK:
		_captured.append(path)
	print("CAPTURE ", path, " err=", err, " size=", img.get_width(), "x", img.get_height())


## Remove transient FX nodes left by previous staged shots (keeps the persistent pressure line).
func _clear_transient_fx() -> void:
	if _combat == null or _combat.effects_root == null:
		return
	for c in _combat.effects_root.get_children():
		if c == _combat._pressure_line:
			continue
		c.queue_free()


func _fresh(character_id: String = "wanderer", release_anim: bool = true) -> void:
	if paused:
		paused = false
	if _combat.fusion_manager != null and bool(_combat.fusion_manager.reactor_open):
		_combat.fusion_manager.close_reactor()
	_combat.start_run(character_id)
	_clear_transient_fx()
	_combat.set_process(false)  # stage synchronously for deterministic presentation frames
	_sd = _combat.stage_director
	_sd.set_director_paused(false)
	_sd.spawn_fx_enabled = true
	_player.debug_invincible = true
	_player.invuln = 0.0
	_player.position = Vector3(0.0, 0.0, 4.2)
	_player.aim_dir = Vector2(0.0, -1.0)
	_player.set_process(false)
	if release_anim:
		_player._process(0.05)
		_player._pivot.scale = Vector3.ONE * _player.BASE_PIVOT_SCALE
	_pool.enabled = false
	_hud._banner = {}
	_hud._floats.clear()
	_hud._hit_flash = 0.0
	_hud._heal_flash = 0.0
	_hud._level_flash = 0.0
	_hud._low_hp_smooth = 0.0
	_hud._joystick_enabled = false


func _dress_hud(level: int, xp_frac: float, elapsed: float, score: int, kills: int, gold: int, hp_frac: float = 1.0) -> void:
	_um.level = level
	_um.xp_to_next = Data.xp_to_next(level)
	_um.xp = float(_um.xp_to_next) * clampf(xp_frac, 0.0, 0.95)
	_um.gold = gold
	_um.pending_level_ups = 0
	_um.draft_active = false
	_um.draft_options.clear()
	_combat.score = score
	_combat.kills = kills
	_combat.elapsed = elapsed
	_combat.materials = {"ember_shard": 4, "frost_shard": 3, "void_ash": 2}
	_player.hp = float(_player.max_hp) * clampf(hp_frac, 0.05, 1.0)
	var pool_ids: Array = ["serrated", "frost", "venom", "bomb"]
	for i in 4:
		var slot: Dictionary = _pool.special_slots[i]
		slot["instance"] = BallInstance.new(_combat.next_uid(), Data.ball(str(pool_ids[i])), 1 + (i % 2))
		slot["state"] = "ready"
		slot["runtime"] = {}
	_hud._banner = {}
	_hud._floats.clear()


func _spawn_frozen(kind: String, x: float, z: float, hp_ratio: float = 0.78, opts: Dictionary = {}):
	var o: Dictionary = opts.duplicate()
	if not o.has("with_fx"):
		o["with_fx"] = false
	var e = _combat._spawn_enemy(kind, x, z, o)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e._spawn_pulse = 0.0
		e._anim_t = 0.0
		e._update_visual(0.0, 0.0, 0.0, true)
		e.hp = float(e.max_hp) * clampf(hp_ratio, 0.05, 1.0)
	return e


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null


func _set_stage_time(seconds: float) -> void:
	var d: float = maxf(1.0, float(_sd.definition.segment_duration))
	_sd.segment_elapsed = clampf(seconds, 0.0, d)
	_sd.time_progress = clampf(seconds / d, 0.0, 1.0)
	_sd.progress = minf(1.0, _sd.time_progress + _sd.kill_progress_bonus)


func _settle_camera(steps: int = 70, dt: float = 0.05) -> void:
	for i in steps:
		_combat._update_camera(dt)
		_combat._update_pressure_visual(dt)


func _finish_visual_frame() -> void:
	_hud._banner = {}
	_hud._floats.clear()
	_hud._hit_flash = 0.0
	_hud.queue_redraw()


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_pool = _combat.ball_pool
	_um = _combat.upgrade_manager
	_combat.events.allow_random_crits = false
	print("QA_STAGE_FLOW output=", _out_dir, " viewport=", root.get_visible_rect().size)

	# =====================================================================
	# 01 — Segment 1: narrow lane, HUD 1/3, M1 / M2 / F markers
	# =====================================================================
	_fresh("wanderer")
	_hud._banner = {}  # hide the entry banner so the new HUD rail is fully visible
	_dress_hud(4, 0.42, 38.0, 1240, 18, 35, 0.92)
	_set_stage_time(20.0)
	_sd.time_progress = 20.0 / 180.0
	_sd.progress = _sd.time_progress
	_spawn_frozen("mireling", -4.6, -4.2, 0.82)
	_spawn_frozen("mireling", -2.8, -6.9, 0.64)
	_spawn_frozen("mireling", 0.9, -6.3, 0.78)
	_spawn_frozen("mireling", 4.5, -4.5, 0.55)
	_spawn_frozen("sporeling", -1.9, -2.1, 0.85)
	_spawn_frozen("sporeling", 3.4, -7.5, 0.70)
	_spawn_frozen("thorncast", 2.4, -9.4, 0.90)
	_settle_camera(20, 0.05)
	await create_timer(0.12).timeout
	_finish_visual_frame()
	print("STAGE 01 seg=", _sd.segment_number(), " state=", _sd.state, " half=", _combat.lane_half_width, " foes=", _combat.get_living_enemy_count())
	await _snap("01_segment1_narrow_lane")

	# =====================================================================
	# 02 — Segment 1 end: BOG TYRANT (mini-boss 1) with boss HP bar
	# =====================================================================
	_fresh("wanderer")
	_dress_hud(5, 0.68, 168.0, 3180, 42, 58, 0.76)
	_set_stage_time(180.0)
	_sd.time_progress = 1.0
	_sd.progress = 1.0
	_sd.debug_summon_boss()
	var boss1 = _combat.boss_enemy
	if boss1 != null:
		boss1.set_process(false)
		boss1._spawn_t = boss1._spawn_dur
		boss1.position = Vector3(0.0, 0.0, -2.9)
		boss1.hp = float(boss1.max_hp) * 0.82
		boss1._update_visual(0.0, 0.0, 0.0, true)
	_spawn_frozen("mireling", -4.4, -5.8, 0.72)
	_spawn_frozen("mireling", 4.2, -5.4, 0.65)
	_spawn_frozen("mireling", 2.9, -0.3, 0.80)
	_spawn_frozen("sporeling", -3.0, -0.8, 0.78)
	_settle_camera(20, 0.05)
	await create_timer(0.12).timeout
	_finish_visual_frame()
	print("STAGE 02 mini=", _sd.get_boss_name(), " state=", _sd.state, " boss_hp=", boss1.hp if boss1 != null else -1.0)
	await _snap("02_miniboss1_bog_tyrant")

	# =====================================================================
	# 03 — Mini-boss down: guaranteed reactor drop + arena mid-expansion
	# =====================================================================
	if boss1 != null:
		boss1.take_damage_info(_combat.events.make_damage({"source": "qa", "base_damage": 999999.0, "tags": ["debug"]}))
	_sd.update(1.0)  # 2s expansion halfway: ~1.175x width, camera easing
	_combat._update_reactor_drop_visual(0.35)
	_settle_camera(30, 0.05)
	await create_timer(0.12).timeout
	_finish_visual_frame()
	print("STAGE 03 state=", _sd.state, " mult=%.3f half=%.3f drop=%s" % [_sd.arena_multiplier, _combat.lane_half_width, str(_combat._reactor_drop_node != null)])
	await _snap("03_arena_expanding_reactor_drop")

	# =====================================================================
	# 04 — Expansion finishes -> Segment 2 + guaranteed Fusion Reactor modal
	# =====================================================================
	_clear_enemies()
	_sd.update(1.0)   # finish the 2s expansion animation
	_sd.update(2.3)   # finish 2.2s respite -> enters segment 2, collects drop, opens modal
	_settle_camera(60, 0.05)
	await process_frame
	await _snap("04_segment2_reactor_modal")
	print("STAGE 04 state=", _sd.state, " seg=", _sd.segment_number(), " reactor_open=", _combat.fusion_manager.reactor_open, " paused=", paused, " half=%.3f" % _combat.lane_half_width)
	_combat.fusion_manager.close_reactor()
	paused = false
	await process_frame
	_clear_transient_fx()

	# =====================================================================
	# 05 — Segment 2 gameplay: 1.35x arena, expanded enemy pool, HUD 2/3
	# =====================================================================
	_clear_enemies()
	_dress_hud(6, 0.48, 232.0, 5480, 67, 84, 0.86)
	_set_stage_time(38.0)
	_hud._banner = {}
	_spawn_frozen("skitter", -6.6, -3.2, 0.8)
	_spawn_frozen("skitter", 5.8, -4.9, 0.7)
	_spawn_frozen("skitter", -4.2, -1.4, 0.85)
	_spawn_frozen("skitter", 3.8, -6.4, 0.65)
	_spawn_frozen("gloamjelly", -1.2, -6.8, 0.8)
	_spawn_frozen("gloamjelly", 6.9, -2.1, 0.72)
	_spawn_frozen("thorncast", 1.5, -8.7, 0.9)
	_spawn_frozen("thorncast", -6.9, -8.0, 0.8)
	_spawn_frozen("sporevent", 4.8, -9.7, 0.85)
	_spawn_frozen("brute", -4.1, -8.3, 0.82)
	_spawn_frozen("mireling", 0.3, -2.8, 0.75)
	_settle_camera(40, 0.05)
	await create_timer(0.12).timeout
	_finish_visual_frame()
	print("STAGE 05 seg=", _sd.segment_number(), " half=%.3f scale=%.3f zoomT=%.3f foes=%d" % [_combat.lane_half_width, _combat.arena.scale.x, _combat._cam_zoom_target, _combat.get_living_enemy_count()])
	await _snap("05_segment2_expanded_lane")

	# =====================================================================
	# 06 — Segment 3: 1.7x widest arena, full mix of all earlier enemies
	# =====================================================================
	_fresh("wanderer")
	_sd.debug_force_segment(2, true)
	_dress_hud(8, 0.57, 468.0, 9640, 118, 139, 0.74)
	_set_stage_time(108.0)
	_spawn_frozen("sporevent", -8.8, -10.0, 0.82)
	_spawn_frozen("sporevent", 0.0, -10.4, 0.88)
	_spawn_frozen("sporevent", 8.7, -9.9, 0.78)
	_spawn_frozen("thorncast", -6.5, -9.2, 0.86)
	_spawn_frozen("thorncast", 6.4, -9.0, 0.8)
	_spawn_frozen("gloamjelly", -9.3, -7.3, 0.76)
	_spawn_frozen("gloamjelly", -3.9, -7.5, 0.8)
	_spawn_frozen("gloamjelly", 4.9, -7.4, 0.84)
	_spawn_frozen("gloamjelly", 9.1, -7.0, 0.74)
	_spawn_frozen("brute", -6.4, -7.8, 0.88)
	_spawn_frozen("brute", 0.0, -8.0, 0.7)
	_spawn_frozen("brute", 6.2, -7.6, 0.82)
	var sk_x: Array = [-8.6, -5.9, -3.1, -0.8, 1.5, 3.9, 6.1, 8.6]
	for i in sk_x.size():
		_spawn_frozen("skitter", float(sk_x[i]), -4.8 - float(i % 3) * 0.45, 0.72 + 0.04 * float(i % 4))
	var mi_x: Array = [-7.2, -4.8, -2.2, 0.0, 2.2, 4.8, 7.2]
	for i in mi_x.size():
		_spawn_frozen("mireling", float(mi_x[i]), -2.9 - float(i % 2) * 0.5, 0.66 + 0.05 * float(i % 3))
	_spawn_frozen("sporeling", -8.2, -2.1, 0.8)
	_spawn_frozen("sporeling", 8.2, -2.2, 0.75)
	_settle_camera(30, 0.05)
	await create_timer(0.12).timeout
	_finish_visual_frame()
	print("STAGE 06 seg=", _sd.segment_number(), " half=%.3f scale=%.3f zoomT=%.3f foes=%d cap=%d" % [_combat.lane_half_width, _combat.arena.scale.x, _combat._cam_zoom_target, _combat.get_living_enemy_count(), _sd.get_live_alive_cap()])
	await _snap("06_segment3_widest_full_mix")

	# =====================================================================
	# 07 — Segment 3 end: GRAVEMAW push (mid push, pressure line visible)
	# =====================================================================
	_fresh("wanderer")
	_sd.debug_force_segment(2, true)
	_dress_hud(9, 0.72, 560.0, 13820, 166, 187, 0.64)
	_set_stage_time(180.0)
	_sd.time_progress = 1.0
	_sd.progress = 1.0
	_sd.debug_summon_boss()
	var final_b = _combat.boss_enemy
	var phase: Dictionary = final_b._phase_def() if final_b != null else {}
	if final_b != null:
		final_b._spawn_t = final_b._spawn_dur
		final_b.set_process(false)
		var guard: int = 0
		while float(final_b.position.z) < -4.6 and guard < 120:
			guard += 1
			final_b._process_push_boss(0.2, phase)
			_sd.update(0.2)
		final_b._update_visual(0.0, 0.0, 0.0, true)
	_spawn_frozen("skitter", -8.2, -7.8, 0.7)
	_spawn_frozen("skitter", 8.2, -7.6, 0.65)
	_settle_camera(30, 0.05)
	await create_timer(0.12).timeout
	_finish_visual_frame()
	print("STAGE 07 final state=", _sd.state, " boss_z=%.2f push=%.2f min_z=%.2f line_z=%.2f" % [final_b.position.z if final_b != null else 0.0, _sd.get_boss_push_ratio(), _combat.get_player_min_z(), _combat._pressure_line.position.z])
	await _snap("07_final_boss_push")

	# =====================================================================
	# 08 — Segment 3 end: boss at lowest limit -> pressure line/DPS + pushed camera
	# =====================================================================
	if final_b != null:
		var guard2: int = 0
		while float(final_b.position.z) < float(final_b.push_limit_z) - 0.01 and guard2 < 200:
			guard2 += 1
			final_b._process_push_boss(0.2, phase)
			_sd.update(0.2)
		_sd.update(0.35)
		_sd.update(1.0)
		final_b.hp = float(final_b.max_hp) * 0.58
		final_b._update_boss_phase_from_ratio()
		final_b.set_process(false)
		final_b._update_visual(0.0, 0.0, 0.0, true)
	_player.position = Vector3(0.0, 0.0, 5.70)
	_player.hp = float(_player.max_hp) * 0.58
	_combat._update_pressure_visual(0.15)
	_settle_camera(30, 0.05)
	await create_timer(0.15).timeout
	_finish_visual_frame()
	print("STAGE 08 final state=", _sd.state, " pressure_started=", _sd.pressure_started, " boss_z=%.2f min_z=%.2f line_z=%.2f cam_y=%.2f" % [final_b.position.z if final_b != null else 0.0, _combat.get_player_min_z(), _combat._pressure_line.position.z, _combat.camera.position.y])
	await _snap("08_final_boss_pressure")

	paused = false
	_scene.queue_free()
	await process_frame
	var missing: int = 0
	for p in _captured:
		if not FileAccess.file_exists(p):
			missing += 1
	print("QA_STAGE_FLOW_DONE captures=", _captured.size(), " missing=", missing)
	quit(0 if missing == 0 else 1)
