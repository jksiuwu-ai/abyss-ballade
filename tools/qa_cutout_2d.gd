extends SceneTree
## Rendered QA for the v2 2D cutout VESPER replacement (single-view switching, cutout legs).
## Captures in-combat five aim directions, idle/run (two step phases)/cast/hit, close-ups and F6 A/B.
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_cutout_2d.gd -- <output_dir>

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_cutout_qa_v2"
var _scene
var _combat
var _hud
var _player
var _rig
var _close_cam: Camera3D
var _captured: Array[String] = []
var _perf: Dictionary = {}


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


func _spawn_static(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp * 0.72
	return e


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.projectiles.clear()
	_combat.boss_enemy = null


func _loadout() -> void:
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


func _clear_player_flash() -> void:
	_player._flash_left = 0.0
	_player._flash_on = false
	_player.invuln = 0.0
	for mi in _player._flash_parts:
		if is_instance_valid(mi):
			mi.material_override = mi.get_meta("base_mat")


func _prepare_aim(dir: Vector2, reset_rig: bool = true) -> void:
	if reset_rig and _rig != null:
		_rig.reset_state()
	_player.aim_dir = _player.clamp_aim_direction(dir)
	for i in 24:
		_player._update_facing(0.05)
	_player.moving_amount = 0.0
	_player.auto_run_ratio = 0.0
	_player.move_input = Vector2.ZERO
	_player._update_cutout_visual()


func _dir_for_deg(deg: float) -> Vector2:
	var r: float = deg_to_rad(deg)
	return Vector2(sin(r), -cos(r))


func _look_close(from: Vector3, target: Vector3) -> void:
	_close_cam.look_at_from_position(from, target, Vector3.UP)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _measure_frames(n: int) -> float:
	var t0: int = Time.get_ticks_usec()
	for i in n:
		await process_frame
	return float(Time.get_ticks_usec() - t0) / 1000000.0


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_rig = _player.get_cutout_rig()

	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_hud._joystick_enabled = false
	_hud._banner = {}
	_clear_enemies()
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.3)
	_combat.camera.position = _combat._base_cam_pos
	_loadout()
	_spawn_static("brute", -2.4, 0.9)
	_spawn_static("skitter", 2.2, 0.6)
	_spawn_static("thorncast", 1.2, -2.0)
	await create_timer(0.4).timeout

	# ---- In-combat gameplay aim poses (single visible view, clear left/right) ----
	_prepare_aim(Vector2(-1.0, -0.001), true)
	await create_timer(0.22).timeout
	await _snap("01_gameplay_aim_left_extreme")

	_prepare_aim(_dir_for_deg(-40.0), true)
	await create_timer(0.22).timeout
	await _snap("02_gameplay_aim_left_front")

	_prepare_aim(Vector2(0.0, -1.0), true)
	await create_timer(0.28).timeout
	await _snap("03_gameplay_aim_forward_idle")

	_prepare_aim(_dir_for_deg(40.0), true)
	await create_timer(0.22).timeout
	await _snap("04_gameplay_aim_right_front")

	_prepare_aim(Vector2(1.0, -0.001), true)
	await create_timer(0.22).timeout
	await _snap("05_gameplay_aim_right_extreme")

	# ---- In-combat idle / run (two step phases) / cast / hit ----
	_prepare_aim(Vector2(0.0, -1.0), true)
	_rig.set_motion(false, 0.0)
	await create_timer(0.28).timeout
	await _snap("06_gameplay_idle")

	_rig.set_motion(true, 0.6)
	await create_timer(0.155).timeout
	await _snap("07_gameplay_run_stepA")
	await create_timer(0.155).timeout
	await _snap("08_gameplay_run_stepB")

	_prepare_aim(Vector2(0.0, -1.0), true)
	_rig.set_motion(false, 0.0)
	await create_timer(0.05).timeout
	_player.nova_cd = 0.0
	_player.cast_nova()
	await create_timer(0.36).timeout
	await _snap("09_gameplay_cast")

	await create_timer(0.65).timeout
	_clear_player_flash()
	_prepare_aim(Vector2(0.0, -1.0), true)
	await create_timer(0.05).timeout
	_player.invuln = 0.0
	_player.apply_damage(1.0)
	await create_timer(0.06).timeout
	await _snap("10_gameplay_hit")
	_clear_player_flash()

	# ---- Close-up inspection shots ----
	_hud.visible = false
	_clear_enemies()
	_player.position = Vector3(0.0, 0.0, 3.3)
	_close_cam = Camera3D.new()
	_close_cam.fov = 34.0
	_close_cam.near = 0.1
	_close_cam.far = 80.0
	_scene.add_child(_close_cam)
	_close_cam.current = true
	_look_close(Vector3(0.0, 3.6, 10.4), Vector3(0.0, 2.0, 3.3))
	await create_timer(0.3).timeout

	_prepare_aim(Vector2(0.0, -1.0), true)
	_rig.set_motion(false, 0.0)
	await create_timer(0.55).timeout
	await _snap("11_closeup_idle_forward")

	_prepare_aim(Vector2(-1.0, -0.001), true)
	await create_timer(0.25).timeout
	await _snap("12_closeup_aim_left_extreme")

	_prepare_aim(_dir_for_deg(-40.0), true)
	await create_timer(0.25).timeout
	await _snap("13_closeup_aim_left_front")

	_prepare_aim(_dir_for_deg(40.0), true)
	await create_timer(0.25).timeout
	await _snap("14_closeup_aim_right_front")

	_prepare_aim(Vector2(1.0, -0.001), true)
	await create_timer(0.25).timeout
	await _snap("15_closeup_aim_right_extreme")

	_prepare_aim(Vector2(0.0, -1.0), true)
	_rig.set_motion(true, 0.5)
	await create_timer(0.155).timeout
	await _snap("16_closeup_run_stepA")
	await create_timer(0.155).timeout
	await _snap("17_closeup_run_stepB")

	_prepare_aim(Vector2(0.0, -1.0), true)
	_rig.set_motion(false, 0.0)
	await create_timer(0.06).timeout
	_player.nova_cd = 0.0
	_player.cast_nova()
	await create_timer(0.37).timeout
	await _snap("18_closeup_cast")

	await create_timer(0.65).timeout
	_clear_player_flash()
	_prepare_aim(Vector2(0.0, -1.0), true)
	await create_timer(0.06).timeout
	_player.invuln = 0.0
	_player.apply_damage(1.0)
	await create_timer(0.06).timeout
	await _snap("19_closeup_hit")
	await create_timer(0.65).timeout
	_clear_player_flash()

	# ---- F6 A/B at identical close camera ----
	_prepare_aim(Vector2(0.0, -1.0), true)
	_rig.set_motion(false, 0.0)
	await create_timer(0.25).timeout
	await _snap("20_ab_closeup_2d_current")

	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.30).timeout
	await _snap("21_ab_closeup_3d_backup")

	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.30).timeout
	await _snap("22_ab_closeup_2d_restored")

	# ---- F6 A/B in gameplay camera with HUD ----
	_close_cam.current = false
	_combat.camera.current = true
	_hud.visible = true
	_player.position = Vector3(0.0, 0.0, 3.3)
	_spawn_static("brute", -2.4, 0.9)
	_spawn_static("skitter", 2.2, 0.6)
	_prepare_aim(Vector2(0.0, -1.0), true)
	_rig.set_motion(false, 0.0)
	await create_timer(0.30).timeout
	await _snap("23_ab_gameplay_2d_current")

	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.35).timeout
	await _snap("24_ab_gameplay_3d_backup")

	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.35).timeout
	await _snap("25_ab_gameplay_2d_restored")

	# ---- Frame-time comparison (2D vs 3D, 150 frames each, real runtime state) ----
	await _frames(10)
	var t2d: float = await _measure_frames(150)
	_combat.handle_debug_action("cutout_toggle")
	await _frames(10)
	var t3d: float = await _measure_frames(150)
	_combat.handle_debug_action("cutout_toggle")
	await _frames(3)
	_perf = {"frames": 150, "avg_ms_2d": snappedf(t2d / 150.0 * 1000.0, 0.01), "avg_ms_3d": snappedf(t3d / 150.0 * 1000.0, 0.01), "fps_2d": snappedf(150.0 / maxf(t2d, 0.0001), 0.1), "fps_3d": snappedf(150.0 / maxf(t3d, 0.0001), 0.1)}
	print("PERF ", JSON.stringify(_perf))
	var meta := {"captured": _captured, "perf": _perf, "output_dir": _out_dir, "rig_version": "v2"}
	var f := FileAccess.open(_out_dir.path_join("qa_meta.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(meta, "  "))
		f.close()

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("CUTOUT_QA_DONE captured=%d" % _captured.size())
	quit(0)
