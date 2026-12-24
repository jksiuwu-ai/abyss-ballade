extends SceneTree
## Phase 3 rendered QA capture: Thorncast Ridge, Sporevent Garden, Gloamjelly split,
## boss Phase II and Phase III ring (arena expansion + camera framing + phase HUD).

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_phase3"
var _scene
var _combat
var _player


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


func _setup_base() -> void:
	_combat = _scene
	_player = _combat.player
	_combat.events.allow_random_crits = false
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	for e in _combat.enemies.duplicate():
		e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_combat.projectiles.clear()
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.7)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_player.aim_dir = Vector2(0.0, -1.0)


func _spawn_static(kind: String, x: float, z: float, opts: Dictionary = {}):
	var e = _combat._spawn_enemy(kind, x, z, opts)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
	return e


func _hide_banner() -> void:
	_combat.hud._banner = {}


func _populate_hud() -> void:
	var um = _combat.upgrade_manager
	var pool = _combat.ball_pool
	var ids := ["serrated", "frost", "venom", "bomb"]
	for i in 4:
		pool.special_slots[i].instance = BallInstance.new(_combat.next_uid(), Data.ball(ids[i]), 1 + (i % 2))
		pool.special_slots[i].state = "ready" if i != 0 else "in_flight"
	var pids := ["rapid_trigger", "magnet_core", "plating", "ricochet_rune"]
	for i in 4:
		um.passive_slots[i] = PassiveInstance.new(_combat.next_uid(), Data.passive(pids[i]), 1 + (i % 3))
	um.level = 5
	um.xp_to_next = Data.xp_to_next(5)
	um.xp = 31.0
	um.gold = 45
	_combat.score = 2840
	_combat.kills = 34
	_combat.elapsed = 86.0
	_combat.materials = {"ember_shard": 3, "frost_shard": 2, "void_ash": 1}
	_combat.refresh_stats(true)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_player = _combat.player

	# ---------- 1) THORNCAST RIDGE: ranged archers + projectiles ----------
	_combat.start_run("wanderer")
	await process_frame
	_setup_base()
	_populate_hud()
	_combat.stage_director.debug_force_segment(1, true)
	_combat.stage_director.set_director_paused(true)
	_hide_banner()
	_spawn_static("thorncast", -2.35, -1.2)
	_spawn_static("thorncast", 0.0, -2.2)
	_spawn_static("thorncast", 2.35, -1.2)
	_spawn_static("skitter", -3.15, 0.9)
	_spawn_static("skitter", 3.15, 0.9)
	_spawn_static("mireling", -1.35, 1.1)
	_spawn_static("mireling", 1.45, 1.1)
	_combat.projectiles.fire_pattern(Vector2(-2.35, -1.2), Vector2(0.0, 3.7), {"pattern": "fan", "count": 1, "speed": 5.4, "radius": 0.22, "lifetime": 6.0, "color": Color("#ffcf5c")}, 6.0, "thorncast", 11, Color("#ffb347"))
	_combat.projectiles.fire_pattern(Vector2(0.0, -2.2), Vector2(0.0, 3.7), {"pattern": "fan", "count": 1, "speed": 5.4, "radius": 0.22, "lifetime": 6.0, "color": Color("#ffcf5c")}, 6.0, "thorncast", 12, Color("#ffb347"))
	_combat.projectiles.fire_pattern(Vector2(2.35, -1.2), Vector2(0.0, 3.7), {"pattern": "fan", "count": 1, "speed": 5.4, "radius": 0.22, "lifetime": 6.0, "color": Color("#ffcf5c")}, 6.0, "thorncast", 13, Color("#ffb347"))
	await create_timer(0.32).timeout
	await _snap("01_thorncast_ridge")

	# ---------- 2) SPOREVENT GARDEN: widened arena + camera + spawners ----------
	_combat.start_run("wanderer")
	await process_frame
	_setup_base()
	_populate_hud()
	_combat.stage_director.debug_force_segment(2, true)
	_combat.stage_director.set_director_paused(true)
	_hide_banner()
	await create_timer(0.3).timeout  # let arena/camera settle
	_spawn_static("sporevent", -1.75, -1.35)
	_spawn_static("sporevent", 1.75, -1.35)
	_spawn_static("gloamjelly", -2.9, 0.85)
	_spawn_static("gloamjelly", 2.9, 0.85)
	_spawn_static("sporeling", -2.6, -0.1)
	_spawn_static("sporeling", 2.6, -0.1)
	_spawn_static("sporeling", -0.6, 0.2)
	_spawn_static("sporeling", 0.65, 0.1)
	_spawn_static("mireling", 0.0, 1.25)
	_combat.drop_manager.spawn_xp(Vector2(-3.6, 1.7), 5)
	_combat.drop_manager.spawn_xp(Vector2(3.4, 1.4), 4)
	await create_timer(0.18).timeout
	await _snap("02_sporevent_garden")

	# ---------- 3) GLOAMJELLY split: parent death -> motejellies ----------
	_combat.start_run("wanderer")
	await process_frame
	_setup_base()
	_populate_hud()
	_combat.stage_director.debug_force_segment(1, true)
	_combat.stage_director.set_director_paused(true)
	_hide_banner()
	await create_timer(0.2).timeout
	var gj = _spawn_static("gloamjelly", 0.0, 0.2)
	gj.max_hp = 88.0
	gj.hp = 12.0
	_combat.effect_damage(gj, _combat.events.make_damage({"source": "qa", "base_damage": 40.0, "multiplier": 1.0, "is_critical": false, "tags": [], "status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO}))
	for e in _combat.enemies:
		if e != null and is_instance_valid(e):
			e.set_process(false)
	_spawn_static("thorncast", -2.7, -0.4)
	_spawn_static("thorncast", 2.7, -0.4)
	await create_timer(0.25).timeout
	await _snap("03_gloamjelly_split")

	# ---------- 4) BOSS Phase II ----------
	_combat.start_run("wanderer")
	await process_frame
	_setup_base()
	_populate_hud()
	_combat.stage_director.debug_force_segment(2, true)
	_combat.stage_director.set_director_paused(true)
	_hide_banner()
	await create_timer(0.2).timeout
	var boss = _spawn_static("gravemaw", 0.0, -1.9)
	boss.max_hp = float(Data.enemy("gravemaw").hp)
	boss.hp = boss.max_hp * 0.65
	boss.take_damage_info(_combat.events.make_damage({"source": "qa", "base_damage": 0.1, "multiplier": 1.0, "is_critical": false, "tags": [], "status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO}))
	for e in _combat.enemies:
		if e != null and is_instance_valid(e):
			e.set_process(false)
	# manually fire one phase-2 fan for the screenshot
	boss.special_timer = 0.0
	boss._process(0.05)
	for i in 4:
		_combat.projectiles.update(0.035)
	await create_timer(0.25).timeout
	await _snap("04_boss_phase2")

	# ---------- 5) BOSS Phase III ring ----------
	boss.hp = boss.max_hp * 0.32
	boss.take_damage_info(_combat.events.make_damage({"source": "qa", "base_damage": 0.1, "multiplier": 1.0, "is_critical": false, "tags": [], "status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO}))
	for e in _combat.enemies:
		if e != null and is_instance_valid(e):
			e.set_process(false)
	_combat.projectiles.clear()
	_hide_banner()  # show boss bar phase 3 without banner covering Phase III effects
	# Wait a moment so the phase ring FX appears, then fire the radial pattern.
	boss.special_timer = 0.0
	boss._process(0.05)
	for i in 4:
		_combat.projectiles.update(0.035)
	await create_timer(0.22).timeout
	await _snap("05_boss_phase3_ring")

	# ---------- 6) Stage V Crimson Press teaser (wide arena + brute columns) ----------
	_combat.start_run("wanderer")
	await process_frame
	_setup_base()
	_populate_hud()
	_combat.stage_director.debug_force_segment(2, true)
	_combat.stage_director.set_director_paused(true)
	_hide_banner()
	await create_timer(0.2).timeout
	_spawn_static("brute", -1.5, -2.2)
	_spawn_static("brute", 1.5, -2.2)
	_spawn_static("brute", -1.5, 0.3)
	_spawn_static("brute", 1.5, 0.3)
	_spawn_static("skitter", -2.9, 0.8)
	_spawn_static("skitter", 2.9, 0.8)
	_spawn_static("thorncast", 0.0, -1.3)
	_spawn_static("gloamjelly", 0.0, 0.9)
	await create_timer(0.2).timeout
	await _snap("06_crimson_press")

	print("QA_PHASE3_UI_DONE")
	quit(0)
