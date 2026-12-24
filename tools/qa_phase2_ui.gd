extends SceneTree
## Temporary QA helper: captures character select, draft overlay, banish mode and live HUD.

const Data = preload("res://scripts/combat/combat_data.gd")
const EnemyScene = preload("res://scenes/combat/enemy.tscn")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_phase2"
var _scene
var _combat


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


func _spawn(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = EnemyScene.instantiate()
	e.setup(kind, _combat)
	e.position = Vector3(x, 0.0, z)
	_combat.enemies_root.add_child(e)
	_combat.enemies.append(e)
	e.died.connect(_combat._on_enemy_died)
	e.set_process(false)
	e.max_hp = hp
	e.hp = hp
	return e


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	await create_timer(0.2).timeout

	# 1) Character select (normal launch state)
	_combat.enter_character_select()
	await create_timer(0.3).timeout
	await _snap("01_character_select")

	# 2) Start Run & draft overlay
	_combat.start_run("wanderer")
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_combat.events.allow_random_crits = false
	await create_timer(0.2).timeout
	_combat.upgrade_manager.add_xp(_combat.upgrade_manager.xp_to_next)
	await create_timer(0.3).timeout
	await _snap("02_draft_level2")
	_combat.hud._draft_action_toggle_banish()
	await create_timer(0.2).timeout
	await _snap("03_draft_banish_mode")
	_combat.hud._banish_mode = false
	_combat.hud._draft_action_choose_or_banish(0)
	await create_timer(0.2).timeout

	# 3) Live gameplay HUD: 4 specials + 4 passives + statuses + damage numbers
	_combat.start_run("wanderer")
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_combat.events.allow_random_crits = false
	var pool = _combat.ball_pool
	var ids := ["serrated", "frost", "venom", "bomb"]
	for i in 4:
		pool.special_slots[i].instance = BallInstance.new(_combat.next_uid(), Data.ball(ids[i]), 1 + (i % 2))
		pool.special_slots[i].state = "ready"
	var pids := ["rapid_trigger", "magnet_core", "plating", "ricochet_rune"]
	for i in 4:
		_combat.upgrade_manager.passive_slots[i] = PassiveInstance.new(_combat.next_uid(), Data.passive(pids[i]), i == 3 and 2 or 1)
	_combat.upgrade_manager.level = 4
	_combat.upgrade_manager.xp_to_next = Data.xp_to_next(4)
	_combat.upgrade_manager.xp = 56.0
	_combat.upgrade_manager.gold = 25
	_combat.score = 1420
	_combat.kills = 23
	_combat.materials = {"ember_shard": 2, "frost_shard": 1, "void_ash": 0}
	_combat.refresh_stats(true)
	var e1 = _spawn("brute", -1.2, 0.4, 108.0)
	e1.hp = 62.0
	var e2 = _spawn("mireling", 1.25, -0.4, 34.0)
	e2.hp = 18.0
	var e3 = _spawn("skitter", 0.0, -2.2, 22.0)
	e3.hp = 11.0
	var e4 = _spawn("mireling", 2.7, 0.9, 34.0)
	e4.hp = 9.0
	# statuses for HUD pips/frozen/frost bar
	e1.add_status("bleed", 6, 5.0, {"per_stack": 0.1})
	e1.add_status("frozen", 0, 8.0, {"bonus": 0.2})
	e2.add_status("burn", 2, 3.0, {"dps_mult": 0.3})
	e2.add_status("venom", 3, 6.0, {"dps_mult": 0.14})
	var drop = _combat.drop_manager
	drop.spawn_xp(Vector2(-3.0, 0.5), 4)
	drop.spawn_xp(Vector2(2.7, 0.3), 5)
	drop.spawn_xp(Vector2(0.6, -0.8), 5)
	_combat.elapsed = 73.0
	var player = _combat.player
	player.position = Vector3(0.0, 0.0, 3.6)
	player._fire_state_timer = 0.0
	player.autofire_enabled = true
	pool.clock = 2.0
	pool.fire_timer = 0.0
	pool.special_slots[0].state = "in_flight"
	pool.special_slots[0].runtime = _combat.ball_pool._spawn_ball("special", Data.ball("serrated"), pool.special_slots[0].instance, pool.special_slots[0], 0, Vector2(0.12, -1.0), Vector2(0.0, 3.6))
	# wait a little so the shot flies and HUD animates
	await create_timer(0.55).timeout
	_combat._float(Vector3(-0.8, 2.2, 0.8), "24", Color("#ff8f70"), 2, 1.2)
	_combat._float(Vector3(1.3, 1.5, 0.2), "12!", Color("#ffe06a"), 3, 1.2)
	await _snap("04_live_hud")
	# Pause overlay still works
	paused = true
	await create_timer(0.15).timeout
	await _snap("05_pause_overlay")
	paused = false
	await create_timer(0.1).timeout
	print("QA_PHASE2_UI_DONE")
	quit(0)

