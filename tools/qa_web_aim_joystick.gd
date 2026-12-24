extends SceneTree
## Rendered QA: web-only dual virtual joysticks (left move + bottom-right aim/fire)
## and web HUD layout (right-side panels moved clear of the aim stick).

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_web_aim_joystick"
var _scene
var _combat
var _hud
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


func _spawn_static(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp * 0.72
	return e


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
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.intermission = 0.0
	_combat.pending_next = -1
	for e in _combat.enemies.duplicate():
		e.queue_free()
	_combat.enemies.clear()
	_hud._banner = {}
	_hud._joystick_enabled = true
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.8)
	_player.aim_dir = Vector2(0.0, -1.0)
	# Loadout / HUD dressing
	var pool = _combat.ball_pool
	var sl_ids := ["serrated", "frost", "venom", "bomb"]
	for i in 4:
		var slot: Dictionary = pool.special_slots[i]
		slot["instance"] = BallInstance.new(_combat.next_uid(), Data.ball(sl_ids[i]), 2)
		slot["state"] = "ready"
		slot["ready_since"] = float(pool.clock)
		pool.clock += 0.001
	var um = _combat.upgrade_manager
	var pids := ["rapid_trigger", "magnet_core", "ricochet_rune", "plating"]
	for i in 4:
		um.passive_slots[i] = PassiveInstance.new(_combat.next_uid(), Data.passive(pids[i]), 1 + (i % 3))
	um.level = 4
	um.xp_to_next = Data.xp_to_next(4)
	um.xp = 47.0
	um.gold = 35
	_combat.score = 3180
	_combat.kills = 41
	_combat.elapsed = 95.0
	_combat.materials = {"ember_shard": 2, "frost_shard": 2, "void_ash": 1}
	_combat.refresh_stats(false)
	_spawn_static("brute", -1.4, 0.1)
	_spawn_static("skitter", 1.5, 0.3)
	_spawn_static("mireling", 0.3, -1.3)
	var g1 = _combat.drop_manager
	g1.spawn_xp(Vector2(-2.2, 1.2), 4)
	g1.spawn_xp(Vector2(2.3, 0.9), 5)
	await create_timer(0.3).timeout
	await _snap("01_web_dual_sticks_idle")

	# Simulate both fingers dragging: left stick up-left, right aim stick up-right.
	_hud._begin_joystick(0, Hud.JOY_CENTER + Vector2(-30.0, -18.0))
	_hud._begin_aim_joystick(1, Hud.AIM_JOY_CENTER + Vector2(26.0, -28.0))
	_player._update_aim(0.016)
	_combat._float(Vector3(0.8, 2.0, 1.0), "AIM", Color("#ffb347"), 2, 1.4)
	await create_timer(0.25).timeout
	await _snap("02_web_dual_sticks_active")

	# Aim left while moving right (independent sticks).
	_hud._drag_aim_joystick(Hud.AIM_JOY_CENTER + Vector2(-32.0, -16.0))
	_hud._drag_joystick(Hud.JOY_CENTER + Vector2(30.0, -12.0))
	_player._update_aim(0.016)
	await create_timer(0.2).timeout
	await _snap("03_web_aim_left_move_right")
	_hud._release_all_joysticks()
	print("QA_WEB_AIM_JOYSTICK_DONE")
	quit(0)
