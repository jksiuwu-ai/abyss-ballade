extends SceneTree
## Phase 5 rendered QA capture: character-select profile strip + workshop button,
## Forge Workshop overlay (before / after purchase), live drops (gold coins, material
## shards, heal motes, XP gems) with pickup feedback, victory & game-over settlement
## screens, workshop opened from settlement, and the F4/F5 debug miniboss.
## Uses an isolated qa_profile.json inside the output folder (never the real profile).

const Data = preload("res://scripts/combat/combat_data.gd")
const PASSIVES = preload("res://scripts/combat/passive_instance.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_phase5"
var _scene
var _combat
var _player
var _pool
var _um
var _fm
var _dm
var _pm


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
	print("CAPTURE ", path, " err=", err)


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


func _spawn_static(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z, {"with_fx": false})
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp
	return e


func _set_slot(i: int, ball_id: String, level: int, evolved: bool = false) -> void:
	var slot: Dictionary = _pool.special_slots[i]
	var inst := BallInstance.new(_combat.next_uid(), Data.ball(ball_id), level)
	inst.evolved = evolved
	if Data.is_fusion_id(ball_id):
		inst.fused = true
	slot["runtime"] = {}
	slot["instance"] = inst
	slot["state"] = "ready"
	slot["timer_left"] = 0.0
	slot["timer_total"] = 0.0
	slot["flash"] = 0.0
	_pool.clock += 0.001
	slot["ready_since"] = float(_pool.clock)


func _run() -> void:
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
	_dm = _combat.drop_manager
	_pm = _combat.profile_manager
	_combat.events.allow_random_crits = false

	# Isolated QA profile (JSON in the output folder) so real saves are untouched.
	_pm.configure_storage(_out_dir.path_join("qa_profile.json"), true)
	_pm.reset_to_defaults()
	for cid in Data.CURRENCY_IDS:
		_pm.add_currency(str(cid), 60)
	# Forge a few upgrades so the workshop shows owned + unowned states.
	for _i in 2:
		_pm.buy_meta("warded_soul")
	for _i in 2:
		_pm.buy_meta("ember_edge")
	_pm.buy_meta("magnet_sigil")
	# Seed a believable account history.
	_pm.record_run({"character": "wanderer", "result": "victory", "score": 14250, "wave_reached": 6, "kills": 96, "time": 312.4, "level": 11, "gold_collected": 88, "gold_unspent": 25, "materials": {"ember_shard": 9, "frost_shard": 6, "void_ash": 4}, "fusions": 2, "fissions": 1, "evolutions": 1})
	_pm.record_run({"character": "rapidist", "result": "game_over", "score": 6210, "wave_reached": 4, "kills": 41, "time": 148.7, "level": 6, "gold_collected": 37, "gold_unspent": 12, "materials": {"ember_shard": 4, "frost_shard": 3, "void_ash": 1}, "fusions": 1, "fissions": 0, "evolutions": 0})
	# Trim to a readable bank so some Workshop cards are affordable and others are locked.
	_pm.profile.currencies = {"ember_shard": 9, "frost_shard": 7, "void_ash": 3, "aether": 2}
	_pm.save_profile()

	# 1) Character select with profile strip + workshop button
	_combat.enter_character_select()
	await create_timer(0.35).timeout
	await _snap("01_character_select_profile")

	# 2) Forge Workshop overlay
	_combat.hud.open_workshop()
	await create_timer(0.35).timeout
	await _snap("02_workshop_overlay")

	# 3) Workshop after buying GILDED PACT (message + flash + updated bank)
	_combat.hud._workshop_buy("gilded_pact")
	await create_timer(0.3).timeout
	await _snap("03_workshop_purchased")
	_combat.hud.close_workshop()
	await create_timer(0.1).timeout

	# 4) Live drops in gameplay (gold coins, shards, heal mote, XP gems) + pickup feedback
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	_silence_director()
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 4.3)
	_player.hp = 58.0
	_pool.enabled = false
	var pids := ["rapid_trigger", "magnet_core", "vitality", "crit_lens"]
	for pi in 4:
		_um.passive_slots[pi] = PASSIVES.new(_combat.next_uid(), Data.passive(str(pids[pi])), 1 + (pi % 3))
	_set_slot(0, "cinderfang", 2, false)
	_set_slot(1, "hoarfang", 1, false)
	_set_slot(2, "serrated", 3, false)
	_set_slot(3, "frost", 2, false)
	_combat.refresh_stats(false)
	_player.hp = 58.0
	_um.level = 5
	_um.xp_to_next = Data.xp_to_next(5)
	_um.xp = 31.0
	_um.gold = 23
	_combat.materials = {"ember_shard": 2, "frost_shard": 1, "void_ash": 1}
	_combat.score = 3180
	_combat.kills = 27
	_combat.elapsed = 71.0
	_combat.best_score = 14250
	_combat.best_stage = 3
	if _combat.stage_director != null:
		_combat.stage_director.segment_index = 1
		_combat.stage_director.definition = Data.run_segment(1)
		_combat.stage_director.progress = 0.42
	_combat.hud._banner = {}
	# Static foes ahead for depth (the 3-segment director is paused)
	var e1 = _spawn_static("brute", -1.55, -3.2)
	var e2 = _spawn_static("thorncast", 1.5, -4.0)
	var e3 = _spawn_static("gloamjelly", 0.15, -5.4)
	if e1 != null:
		e1.hp = e1.max_hp * 0.62
	if e2 != null:
		e2.hp = e2.max_hp * 0.74
	# Showcase drops sitting on the lane (outside magnet range at z <= -0.3)
	_dm.set_drop_seed(2025)
	_dm.spawn_gold(Vector2(-2.35, -0.9), 3, 2)
	_dm.spawn_gold(Vector2(2.25, -1.3), 4, 2)
	_dm.spawn_material(Vector2(-0.95, -0.75), "ember_shard", 1)
	_dm.spawn_material(Vector2(0.35, -1.75), "frost_shard", 1)
	_dm.spawn_material(Vector2(1.55, -0.55), "void_ash", 1)
	_dm.spawn_heal(Vector2(0.95, -0.35), 10.0, 1)
	_dm.spawn_material(Vector2(-2.7, -2.0), "ember_shard", 2)
	_dm.spawn_material(Vector2(2.75, -2.3), "frost_shard", 1)
	_dm.spawn_heal(Vector2(-1.9, -2.75), 12.0, 1)
	_dm.spawn_xp(Vector2(-2.9, -1.6), 5)
	_dm.spawn_xp(Vector2(2.85, -0.9), 6)
	_dm.spawn_xp(Vector2(0.0, -2.6), 12)
	_pool.enabled = true
	_pool.fire_timer = 0.0
	await create_timer(0.42).timeout
	# Near pickups that are magnet-collected right before the shutter for float text + HUD pulses
	_dm.spawn_gold(Vector2(0.85, 4.15), 3, 1)
	_dm.spawn_material(Vector2(-0.85, 4.05), "ember_shard", 1)
	await create_timer(0.2).timeout
	await _snap("04_drops_live")
	_pool.enabled = false
	_player.set_process(false)

	# 5) Formal victory settlement
	_pool.enabled = false
	_dm.clear()
	_silence_director()
	_combat.materials = {"ember_shard": 4, "frost_shard": 2, "void_ash": 1}
	_um.gold = 17
	_um.level = 7
	_combat.score = 15240   # ends above the seeded 14250 best so "NEW BEST!" is shown
	_combat.kills = 57
	_combat.elapsed = 167.4
	_combat.catches = 38
	_combat.misses = 11
	if _combat.stage_director != null:
		_combat.stage_director.segment_index = 2
		_combat.stage_director.definition = Data.run_segment(2)
	_combat.best_stage = 3
	_fm.fusions_done = 1
	_fm.fissions_done = 1
	_fm.evolutions_done = 1
	_dm.total_gold_collected = 46
	_dm.total_collected = 310
	_dm.total_heals_collected = 3
	_dm.total_healed = 22.0
	_combat._trigger_victory()
	await create_timer(1.5).timeout
	await _snap("05_settlement_victory")

	# 6) Workshop opened from the settlement screen (banked rewards visible/spendable)
	_combat.hud.open_workshop()
	await create_timer(0.35).timeout
	await _snap("06_workshop_from_settlement")
	_combat.hud.close_workshop()
	await create_timer(0.15).timeout

	# 7) Game-over settlement on a second warden
	_combat.start_run("rapidist")
	_combat.events.allow_random_crits = false
	_silence_director()
	_player.set_process(false)
	_combat.materials = {"ember_shard": 1, "frost_shard": 0, "void_ash": 2}
	_um.gold = 11
	_um.level = 3
	_combat.score = 2180
	_combat.kills = 19
	_combat.elapsed = 64.2
	_combat.catches = 9
	_combat.misses = 6
	if _combat.stage_director != null:
		_combat.stage_director.segment_index = 1
		_combat.stage_director.definition = Data.run_segment(1)
	_fm.fusions_done = 0
	_fm.fissions_done = 0
	_fm.evolutions_done = 0
	_dm.total_gold_collected = 14
	_dm.total_collected = 96
	_dm.total_heals_collected = 1
	_dm.total_healed = 8.0
	_combat._trigger_game_over()
	await create_timer(1.5).timeout
	await _snap("07_settlement_game_over")

	# 8) F4 invincible + F5 debug mini-boss in a live run
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	_silence_director()
	_player.position = Vector3(0.0, 0.0, 4.0)
	_player.set_process(false)
	_pool.enabled = false
	_combat.refresh_stats(false)
	_combat.hud._banner = {}
	_combat.handle_debug_action("debug_invincible")
	_combat.handle_debug_action("debug_boss")
	await create_timer(0.42).timeout
	_combat.hud._banner = {}
	await _snap("08_debug_boss_invincible")

	print("QA_PHASE5_UI_DONE")
	quit(0)
