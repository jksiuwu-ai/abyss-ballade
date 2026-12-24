extends SceneTree
## Rendered QA: redesigned vertical combat HUD.
## Left column  = player vitals (name, vertical HP bar, thin vertical XP bar, LV, HP numbers, AF status).
## Right column = combat progress (SEGMENT header, 3-segment rail with M1/M2/F markers,
##                 big segment counter, stage title, progress bar, status/FOES/CAP,
##                 boss name / phase pips / HP bar / percent, TIME footer).
## Also captures web dual virtual sticks, pause overlay and character select (plus optional draft /
## reactor overlays) to confirm overlays still draw over the new combat HUD.
## Usage: godot --path . --script res://tools/qa_vertical_hud.gd -- <output_dir>

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_vertical_hud_qa"
var _scene
var _combat
var _hud
var _player
var _um
var _pool
var _dm
var _fm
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


## Freeze HUD timers (heal flash, pulses, banner clock) for one deterministic frame, then resume.
func _snap_frozen(tag: String) -> void:
	_hud.set_process(false)
	_hud._process(0.0)  # sync vignette uniforms + queue_redraw without advancing timers
	await _snap(tag)
	_hud.set_process(true)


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
	if _combat.projectiles != null:
		_combat.projectiles.clear()
	if _pool != null:
		_pool.enabled = false
		_pool.clear_active()
	if _dm != null:
		_dm.clear()


func _spawn_static(kind: String, x: float, z: float, hp_ratio: float = 0.72):
	var e = _combat._spawn_enemy(kind, x, z, {"with_fx": false})
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.hp = float(e.max_hp) * clampf(hp_ratio, 0.05, 1.0)
	return e


func _aim_and_face(dir: Vector2) -> void:
	var d: Vector2 = _player.clamp_aim_direction(dir)
	_player.aim_dir = d
	_player.aim_preview_points = _pool.build_aim_preview(_player.get_aim_origin(), d, float(Data.AIM_PREVIEW_RADIUS), int(Data.AIM_PREVIEW_BOUNCES))
	for i in 24:
		_player._update_facing(0.05)


## Fresh run, 3-segment director paused, clean banner, static desktop player, settled camera framing.
func _begin_stage(character_id: String, segment_idx: int, settle_s: float = 0.35) -> void:
	_hud._joystick_enabled = false
	_hud._release_all_joysticks()
	if paused:
		paused = false
	_combat.start_run(character_id)
	# Stop firing / movement before the first awaited frame so no stray starting orb flies
	# into the static QA foes (which would add damage floats / spend the player's first shot).
	_pool.enabled = false
	_pool.clear_active()
	_player.set_process(false)
	await process_frame
	_combat.events.allow_random_crits = false
	_silence_director()
	_hud._banner = {}
	_hud._floats.clear()
	_hud._joystick_enabled = false
	_hud._heal_flash = 0.0
	_hud._hit_flash = 0.0
	_hud._low_hp_smooth = 0.0
	_hud._level_flash = 0.0
	_player.position = Vector3(0.0, 0.0, 3.7)
	_player.aim_dir = Vector2(0.0, -1.0)
	_player.autofire_enabled = true
	_player.invuln = 0.0
	_combat.stage_director.debug_force_segment(clampi(segment_idx, 0, Data.stage_count() - 1), true)
	_silence_director()
	_hud._banner = {}
	await create_timer(settle_s).timeout
	_hud._banner = {}


## Set the run progress the new HUD reads: LV / partial XP, elapsed TIME, and a clean 100 max HP base.
func _set_progress(level: int, xp_frac: float, elapsed: float, score: int, kills: int, gold: int) -> void:
	_um.passive_slots = [null, null, null, null]
	_combat.refresh_stats(false)
	_player.max_hp = 100.0
	_player.hp = 100.0
	_um.level = level
	_um.xp_to_next = Data.xp_to_next(level)
	_um.xp = float(_um.xp_to_next) * clampf(xp_frac, 0.0, 0.98)
	_um.gold = gold
	_um.pending_level_ups = 0
	_um.draft_active = false
	_um.draft_options.clear()
	_combat.score = score
	_combat.kills = kills
	_combat.elapsed = elapsed
	_combat.materials = {"ember_shard": 2, "frost_shard": 1, "void_ash": 1}


func _set_slot(i: int, ball_id: String, level: int) -> void:
	var slot: Dictionary = _pool.special_slots[i]
	slot["runtime"] = {}
	slot["instance"] = BallInstance.new(_combat.next_uid(), Data.ball(ball_id), level)
	slot["state"] = "ready"
	slot["timer_left"] = 0.0
	slot["timer_total"] = 0.0
	slot["flash"] = 0.0
	_pool.clock += 0.001
	slot["ready_since"] = float(_pool.clock)


func _report(label: String) -> void:
	var boss_txt: String = "boss=none"
	var boss = _combat.boss_enemy
	if boss != null and is_instance_valid(boss):
		var br: float = float(boss.hp) / maxf(1.0, float(boss.max_hp))
		boss_txt = "boss=%s phase=%d/%d hp=%.1f/%.1f (%.1f%%) color=#%s" % [
			str(boss.display_name), int(boss.boss_phase), int(boss.boss_phase_count),
			float(boss.hp), float(boss.max_hp), br * 100.0, boss.get_phase_color().to_html(false),
		]
	var sd = _combat.stage_director
	var seg_def: StageDefinition = Data.run_segment(int(sd.segment_index)) if sd != null else Data.run_segment(0)
	print("STATE %s | segment=%d/%d state=%s progress=%.2f title='%s' color=#%s | warden=%s hp=%d/%d lv=%d xp=%.1f%% af=%s | foes=%d cap=%d next=%.2f | heal_flash=%.2f | %s" % [
		label, (int(sd.segment_index) + 1) if sd != null else 1, int(Data.stage_count()), str(sd.state) if sd != null else "?",
		float(sd.progress) if sd != null else 0.0, seg_def.title, seg_def.color.to_html(false),
		str(_combat.character.display_name) if _combat.character != null else "?",
		int(ceil(float(_player.hp))), int(float(_player.max_hp)), int(_um.level), _um.xp_ratio() * 100.0,
		"ON" if bool(_player.autofire_enabled) else "OFF",
		int(_combat.enemies_remaining()), (int(sd.get_live_alive_cap()) if sd != null else 0),
		(float(sd.get_transition_time_left()) if sd != null else 0.0),
		float(_hud._heal_flash), boss_txt,
	])


## Geometry sanity: side columns, inner bars, banner band and web stick footprints must not collide.
func _log_layout() -> void:
	var lr: Rect2 = _hud._player_vital_panel_rect()
	var rr: Rect2 = _hud._combat_progress_panel_rect()
	var hp_r: Rect2 = _hud._player_hp_bar_rect()
	var xp_r: Rect2 = _hud._player_xp_bar_rect()
	var boss_r: Rect2 = _hud._boss_bar_rect()
	var banner_r := Rect2(104.0, 154.0, 1280.0 - 208.0, 98.0)
	var move_r := Rect2(Hud.JOY_CENTER - Vector2(78.0, 78.0), Vector2(156.0, 156.0))
	var aim_r := Rect2(Hud.AIM_JOY_CENTER - Vector2(78.0, 78.0), Vector2(156.0, 156.0))
	print("LAYOUT left_panel=", lr, " right_panel=", rr, " hp_bar=", hp_r, " xp_bar=", xp_r, " boss_bar=", boss_r)
	print("LAYOUT hp_in_left=", lr.encloses(hp_r), " xp_in_left=", lr.encloses(xp_r),
		" cells_in_right=", rr.encloses(_hud._segment_cell_rect(0)) and rr.encloses(_hud._segment_cell_rect(1)) and rr.encloses(_hud._segment_cell_rect(2)),
		" markers_in_right=", rr.has_point(_hud._segment_marker_pos(0)) and rr.has_point(_hud._segment_marker_pos(2)),
		" boss_bar_in_right=", rr.encloses(boss_r))
	print("LAYOUT banner_overlaps_left=", banner_r.intersects(lr), " banner_overlaps_right=", banner_r.intersects(rr),
		" move_stick=", move_r, " move_overlaps_left_panel=", move_r.intersects(lr),
		" aim_stick=", aim_r, " aim_overlaps_right_panel=", aim_r.intersects(rr))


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
	_um = _combat.upgrade_manager
	_pool = _combat.ball_pool
	_dm = _combat.drop_manager
	_fm = _combat.fusion_manager
	_combat.events.allow_random_crits = false
	_log_layout()

	# ---------- 01: desktop gameplay, segment 1/3 THE DROWNED GATE, full HP, clean banner ----------
	await _begin_stage("wanderer", 0, 0.3)
	_set_progress(4, 0.42, 41.0, 1240, 18, 35)
	_player.hp = 100.0
	_spawn_static("mireling", -1.95, -0.4)
	_spawn_static("mireling", 0.25, -1.4)
	_spawn_static("mireling", 1.9, -0.2)
	_spawn_static("mireling", -0.6, -2.7, 0.55)
	_spawn_static("skitter", 2.75, -2.5)
	_aim_and_face(Vector2(0.0, -1.0))
	await create_timer(0.25).timeout
	_hud._banner = {}
	_report("01_segment1_gameplay")
	await _snap_frozen("01_segment1_gameplay")

	# ---------- 02: low HP 28/100 + heal flash, segment 2/3 THE SPLIT BLOOM ----------
	await _begin_stage("wanderer", 1, 0.3)
	_set_progress(5, 0.58, 78.0, 2360, 29, 52)
	_player.hp = 28.0
	_spawn_static("thorncast", -2.35, -1.2)
	_spawn_static("thorncast", 0.0, -2.2)
	_spawn_static("thorncast", 2.35, -1.2)
	_spawn_static("skitter", -3.15, 0.9)
	_spawn_static("skitter", 3.15, 0.9)
	_spawn_static("mireling", -1.35, 1.1)
	_spawn_static("mireling", 1.45, 1.1)
	_aim_and_face(Vector2(0.25, -1.0))
	await create_timer(0.25).timeout
	_hud._banner = {}
	_hud._heal_flash = 0.8
	_hud._low_hp_smooth = clampf((0.36 - 0.28) / 0.36, 0.0, 1.0)
	_report("02_gameplay_low_hp_heal")
	await _snap_frozen("02_gameplay_low_hp_heal")
	_hud._heal_flash = 0.0
	_hud._low_hp_smooth = 0.0

	# ---------- 03: mid-run progress, segment 3/3 THE LAST SEAL, HP 75 ----------
	await _begin_stage("wanderer", 2, 0.3)
	_set_progress(6, 0.55, 142.0, 5120, 64, 88)
	_player.hp = 75.0
	_spawn_static("sporevent", -1.75, -1.35)
	_spawn_static("sporevent", 1.75, -1.35)
	_spawn_static("gloamjelly", -2.9, 0.85)
	_spawn_static("gloamjelly", 2.9, 0.85)
	_spawn_static("sporeling", -2.6, -0.1)
	_spawn_static("sporeling", 2.6, -0.1)
	_spawn_static("sporeling", -0.6, 0.2)
	_spawn_static("sporeling", 0.65, 0.1)
	_spawn_static("mireling", 0.0, 1.25)
	_aim_and_face(Vector2(-0.2, -1.0))
	await create_timer(0.25).timeout
	_hud._banner = {}
	_report("03_gameplay_mid_progress")
	await _snap_frozen("03_gameplay_mid_progress")

	# ---------- 04: expanding respite WIDENING + NEXT IN countdown, segment 2 ----------
	await _begin_stage("wanderer", 1, 0.3)
	_set_progress(4, 0.66, 95.0, 3080, 43, 47)
	_player.hp = 64.0
	_aim_and_face(Vector2(0.0, -1.0))
	await create_timer(0.2).timeout
	# leftover loot on the lane (combat frozen below so nothing is vacuumed up)
	_dm.spawn_xp(Vector2(-1.6, 0.5), 5)
	_dm.spawn_xp(Vector2(1.9, -0.4), 4)
	_dm.spawn_xp(Vector2(0.3, -1.7), 6)
	_dm.spawn_gold(Vector2(-2.6, -0.9), 3, 2)
	_dm.spawn_heal(Vector2(2.7, 0.4), 10.0, 1)
	_combat.stage_director.state = "expanding"
	_combat.stage_director.transition_duration = 4.2
	_combat.stage_director.transition_expand_duration = 2.0
	_combat.stage_director.transition_elapsed = 1.8
	_combat.set_process(false)  # keep the countdown frozen during capture
	await create_timer(0.15).timeout
	_hud._banner = {}
	_report("04_gameplay_expanding")
	await _snap_frozen("04_gameplay_expanding")
	_combat.set_process(true)
	_combat.stage_director.state = "segment"
	_combat.stage_director.transition_elapsed = 0.0

	# ---------- 05: final boss GRAVEMAW, forced to Phase II at ~57% HP ----------
	await _begin_stage("wanderer", 2, 0.3)
	_set_progress(8, 0.47, 268.0, 9640, 88, 112)
	_player.hp = 82.0
	_player.position = Vector3(-1.3, 0.0, 3.7)
	_aim_and_face(Vector2(0.35, -1.0))
	var boss = _combat._spawn_enemy("gravemaw", 0.0, -1.9, {"with_fx": false})
	boss.set_process(false)
	boss._spawn_t = boss._spawn_dur
	boss.max_hp = float(Data.enemy("gravemaw").hp) * 2.4
	boss.hp = boss.max_hp
	# Reflect a real final-boss state so the status/pressure readouts render.
	var sd05 = _combat.stage_director
	sd05.state = "final_boss"
	sd05.boss_enemy = boss
	sd05.boss_is_final = true
	sd05.boss_spawned = true
	sd05.progress = 1.0
	sd05.time_progress = 1.0
	# Cross the 66% threshold through the real damage path so Phase II (visuals + skitter summons) triggers.
	var phase_dmg: float = boss.max_hp * 0.42
	boss.take_damage_info(_combat.events.make_damage({
		"source": "qa", "base_damage": phase_dmg, "multiplier": 1.0, "is_critical": false,
		"tags": [], "status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO,
	}))
	for e in _combat.enemies:
		if e != null and is_instance_valid(e):
			e.set_process(false)
			e._spawn_t = e._spawn_dur
	boss.hp = 279.0  # 279 / 490 = 56.9% -> HUD shows 57%
	await create_timer(0.35).timeout  # let spawn/phase FX + camera shake finish
	_hud._banner = {}
	_report("05_gameplay_boss_phase2")
	await _snap_frozen("05_gameplay_boss_phase2")

	# ---------- 06: web dual virtual sticks (MOVE + AIM/FIRE) with the new side columns ----------
	await _begin_stage("wanderer", 0, 0.3)
	_set_progress(2, 0.35, 22.0, 420, 7, 12)
	_player.hp = 86.0
	_spawn_static("mireling", -2.2, -0.6)
	_spawn_static("mireling", 0.3, -1.5)
	_spawn_static("mireling", 2.0, -0.3)
	_spawn_static("skitter", 1.0, -2.7)
	_aim_and_face(Vector2(0.0, -1.0))
	await create_timer(0.2).timeout
	_hud._banner = {}
	_hud._joystick_enabled = true
	_hud._begin_joystick(0, Hud.JOY_CENTER + Vector2(-26.0, -18.0))
	_hud._begin_aim_joystick(1, Hud.AIM_JOY_CENTER + Vector2(34.0, -8.0))
	_player.set_process(true)
	_pool.enabled = false
	await create_timer(0.4).timeout
	_hud._banner = {}
	print("WEB_STICKS move_vec=", _hud.get_move_vector(), " aim_vec=", _hud.get_aim_vector(), " aim_joystick_active=", _hud.is_aim_joystick_active(), " player_pos=", _player.position, " player_aim=", _player.aim_dir)
	_report("06_web_dual_sticks")
	await _snap_frozen("06_web_dual_sticks")
	_hud._release_all_joysticks()
	_player.set_process(false)
	_hud._joystick_enabled = false

	# ---------- 07: pause overlay over live gameplay ----------
	await _begin_stage("wanderer", 1, 0.3)
	_set_progress(5, 0.44, 84.0, 2940, 36, 58)
	_player.hp = 64.0
	_spawn_static("thorncast", -2.3, -1.0)
	_spawn_static("thorncast", 2.2, -1.3)
	_spawn_static("skitter", -1.2, 0.8)
	_spawn_static("mireling", 1.3, 1.0)
	_aim_and_face(Vector2(0.15, -1.0))
	await create_timer(0.25).timeout
	_hud._banner = {}
	paused = true
	await create_timer(0.15, true).timeout  # process_always: HUD still runs while paused
	_report("07_pause_overlay")
	await _snap_frozen("07_pause_overlay")
	paused = false

	# ---------- 08: character select overlay (unchanged) ----------
	_hud._joystick_enabled = false
	_combat.enter_character_select()
	await create_timer(0.35, true).timeout  # character select pauses the tree
	print("SELECT state=", _combat.state, " paused=", paused)
	await _snap("08_character_select")

	# ---------- 09 (optional): level-up draft overlay over segment 2 ----------
	await _begin_stage("wanderer", 1, 0.3)
	_set_progress(5, 0.92, 96.0, 3200, 41, 46)
	_player.hp = 70.0
	_spawn_static("gloamjelly", -1.6, -0.8)
	_spawn_static("skitter", 1.7, -0.3)
	_spawn_static("mireling", 0.2, 1.0)
	_aim_and_face(Vector2(0.0, -1.0))
	await create_timer(0.25).timeout
	_hud._banner = {}
	_um.add_xp(float(_um.xp_to_next) - float(_um.xp) + 0.01)
	await create_timer(0.35, true).timeout  # draft pauses the tree
	print("DRAFT active=", _um.draft_active, " options=", _um.draft_options.size(), " paused=", paused)
	await _snap("09_draft_overlay")
	_hud._draft_action_skip()
	await process_frame
	print("DRAFT_CLOSED active=", _um.draft_active, " paused=", paused)

	# ---------- 10 (optional): fusion reactor overlay over segment 3 ----------
	await _begin_stage("wanderer", 2, 0.3)
	_set_progress(6, 0.44, 132.0, 4210, 52, 65)
	_set_slot(0, "cinderfang", 3)
	_set_slot(1, "heavy", 3)
	_set_slot(2, "bomb", 3)
	_set_slot(3, "venom", 2)
	_combat.refresh_stats(false)
	_player.hp = 68.0
	_spawn_static("gloamjelly", -2.2, -0.4)
	_spawn_static("gloamjelly", 2.2, -0.4)
	_spawn_static("skitter", 0.0, -1.6)
	_aim_and_face(Vector2(0.0, -1.0))
	await create_timer(0.25).timeout
	_hud._banner = {}
	var reactor_ok: bool = bool(_fm.open_reactor())
	await create_timer(0.35, true).timeout  # reactor modal pauses the tree
	print("REACTOR open=", reactor_ok, " reactor_open=", _fm.reactor_open, " paused=", paused)
	await _snap("10_reactor_overlay")
	_fm.close_reactor()
	await process_frame
	print("REACTOR_CLOSED reactor_open=", _fm.reactor_open, " paused=", paused)

	# ---------- wrap up ----------
	if paused:
		paused = false
	_hud._release_all_joysticks()
	_hud._joystick_enabled = false
	_hud.set_process(true)
	var missing: int = 0
	for p in _captured:
		if not FileAccess.file_exists(p):
			missing += 1
			print("MISSING ", p)
	print("QA_VERTICAL_HUD_DONE captures=", _captured.size(), " missing=", missing)
	quit(0)
