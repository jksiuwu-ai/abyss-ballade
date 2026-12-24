extends SceneTree
## Phase 4 rendered QA capture: Fusion Reactor overlay (locked/eligible recipes, fusion,
## evolved APEX, fission hints) and live HUD/balls with fusion + APEX orbs.

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_phase4"
var _scene
var _combat
var _player
var _pool
var _fm
var _um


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


func _spawn_static(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp
	return e


func _set_slot(i: int, ball_id: String, level: int, evolved: bool = false) -> BallInstance:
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
	return inst


func _clear_slots() -> void:
	for i in _pool.special_slots.size():
		var slot: Dictionary = _pool.special_slots[i]
		slot["runtime"] = {}
		slot["instance"] = null
		slot["state"] = "empty"
		slot["timer_left"] = 0.0
		slot["timer_total"] = 0.0


func _hud_fill() -> void:
	var pids := ["rapid_trigger", "magnet_core", "plating", "ricochet_rune"]
	for i in 4:
		_um.passive_slots[i] = PassiveInstance.new(_combat.next_uid(), Data.passive(pids[i]), 1 + (i % 3))
	_um.level = 6
	_um.xp_to_next = Data.xp_to_next(6)
	_um.xp = 44.0
	_um.gold = 65
	_combat.score = 4210
	_combat.kills = 52
	_combat.elapsed = 132.0
	_combat.materials = {"ember_shard": 4, "frost_shard": 3, "void_ash": 1}
	_combat.refresh_stats(false)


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
	_fm = _combat.fusion_manager
	_um = _combat.upgrade_manager

	_combat.start_run("wanderer")
	await process_frame
	_combat.events.allow_random_crits = false
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.intermission = 0.0
	_combat.pending_next = -1
	for e in _combat.enemies.duplicate():
		e.queue_free()
	_combat.enemies.clear()
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.8)
	_pool.enabled = false
	_clear_slots()
	_set_slot(0, "cinderfang", 3)
	_set_slot(1, "heavy", 3)
	_set_slot(2, "bomb", 3)
	_set_slot(3, "venom", 2)
	_combat.refresh_stats(false)
	_um.level = 6
	_um.xp_to_next = Data.xp_to_next(6)
	_um.xp = 44.0
	_um.gold = 65
	_combat.score = 4210
	_combat.kills = 52
	_combat.elapsed = 132.0
	_combat.materials = {"ember_shard": 4, "frost_shard": 3, "void_ash": 1}
	_combat._start_wave(0)
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.hud._banner = {}
	await create_timer(0.25).timeout

	# 1) Reactor overview (one eligible recipe + one Lv2 partial + fusion slot ready to evolve)
	_fm.open_reactor()
	_fm.selected_slot = 0
	_combat.hud._reactor_message = ""
	await create_timer(0.25).timeout
	await _snap("01_fusion_reactor")

	# 2) Evolve Cinderfang -> APEX
	_fm.evolve(0)
	await create_timer(0.25).timeout
	await _snap("02_reactor_apex_evolved")

	# 3) Fuse Heavy + Bomb -> Siegebreaker via recipe 4 (index 3)
	_fm.fuse(3)
	await create_timer(0.25).timeout
	await _snap("03_reactor_fused_siegebreaker")

	# 4) Fission the Siegebreaker back (shows rollback feedback)
	_fm.fission(1)
	await create_timer(0.25).timeout
	await _snap("04_reactor_fissioned")

	# 5) Close reactor and show fusion + APEX orbs in live HUD / flight
	_fm.close_reactor()
	_clear_slots()
	_set_slot(0, "cinderfang", 3, true)
	_set_slot(1, "siegebreaker", 2)
	_set_slot(2, "sparkhive", 2)
	_set_slot(3, "hoarfang", 2)
	_combat.refresh_stats(false)
	_pool.enabled = true
	_pool.fire_timer = 0.0
	_combat.drop_manager.spawn_xp(Vector2(-2.6, 1.6), 5)
	_combat.drop_manager.spawn_xp(Vector2(2.5, 1.1), 5)
	var e1 = _spawn_static("brute", 0.0, 0.2, 2000.0)
	e1.hp = 1450.0
	e1.add_status("bleed", 5, 5.0, {"per_stack": 0.18})
	e1.add_status("burn", 2, 3.0, {"dps_mult": 0.4})
	var e2 = _spawn_static("skitter", -1.9, 1.0, 2000.0)
	e2.add_status("frozen", 0, 8.0, {"bonus": 0.25})
	var e3 = _spawn_static("sporeling", 2.0, 0.9, 2000.0)
	e3.add_status("venom", 4, 6.0, {"dps_mult": 0.25})
	await create_timer(1.95).timeout
	_combat._float(Vector3(-0.8, 2.1, 1.0), "53", Color("#ffe06a"), 3, 1.2)
	_combat._float(Vector3(1.1, 1.5, 1.2), "97", Color("#ffb06a"), 3, 1.2)
	await _snap("05_fusion_orbs_live")

	print("QA_PHASE4_UI_DONE")
	quit(0)
