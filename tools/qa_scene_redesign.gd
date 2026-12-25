extends SceneTree
## Windowed QA renders for the 3D scene rework + progressive run atmosphere / VFX.
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_scene_redesign.gd -- <out_dir>

const Data = preload("res://scripts/combat/combat_data.gd")

var _out: String = "C:/Users/user/abyss-ballade/docs/renders/scene_redesign"
var _scene
var _combat
var _player
var _hud
var _sd
var _sm
var _arena
var _captured: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = _out.path_join(tag + ".png")
	img.save_png(path)
	_captured.append(path)
	print("CAPTURE ", path)


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_combat.ball_pool.enabled = false
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_combat.projectiles.clear()
	_sm.purge_obstacles(false)
	_sd._clear_formation_queue()


func _quiet_spawns() -> void:
	_sd.set_director_paused(true)
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0


func _spawn_frozen(kind: String, x: float, z: float):
	var e = _combat._spawn_enemy(kind, x, z, {"with_fx": false, "director_spawn": false})
	if e == null:
		return null
	e.set_process(false)
	e.position = Vector3(x, 0.0, z)
	e._spawn_t = e._spawn_dur
	e._spawn_pulse = 0.0
	e.windup_left = 0.0
	e.hit_flash_left = 0.0
	e._hit_punch = 0.0
	if e._ring != null:
		e._ring.visible = false
	e._update_visual(0.0, 0.0, 1.0, true)
	return e


func _set_time_seconds(sec: float) -> void:
	_combat.atmosphere.debug_apply_time(sec)
	_combat.get_node("HUD").get_node("Vignette").material.set_shader_parameter("depth", _combat.atmosphere.get_darkness())


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(4)
	_combat = _scene
	_player = _combat.player
	_hud = _combat.hud
	_sd = _combat.stage_director
	_sm = _combat.scroll_manager
	_arena = _combat.arena
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	await _frames(70)
	_quiet_spawns()
	_clear_field()
	_sm.tick(0.5)
	_sm.segment_distance = 0.0
	_hud._banner = {}
	_hud.visible = false
	# 01: bright dawn default scroll view (no HUD).
	_set_time_seconds(0.0)
	await _snap("01_dawn_scroll_overview")

	# 02..08: the 7 scroll side variants at dawn.
	for k in 6:
		await _frames(2)
		_arena.advance_scroll(-9.2, 0.0)
		_clear_field()
		await _frames(3)
		await _snap("%02d_dawn_scroll_variant_%d" % [k + 2, k + 1])

	# 09: fixed arena at dawn (backup layout also upgraded).
	_combat.set_layout_mode("fixed")
	_set_time_seconds(0.0)
	await _frames(4)
	await _snap("09_dawn_fixed_arena")
	_combat.set_layout_mode("scroll")
	_sm.tick(0.5)
	_sm.segment_distance = 0.0
	await _frames(3)

	# 10..15: progression timeline at t = 0 / 100 / 220 / 320 / 430 / 540s.
	var secs := [0.0, 100.0, 220.0, 320.0, 430.0, 540.0]
	for i in secs.size():
		_set_time_seconds(float(secs[i]))
		await _frames(4)
		await _snap("%02d_timeline_t%03d" % [10 + i, int(secs[i])])

	# 16: gameplay readability at depth (enemies, bases, aim preview, HUD).
	_set_time_seconds(500.0)
	_hud.visible = true
	_clear_field()
	_spawn_frozen("mireling", -2.7, -3.6)
	_spawn_frozen("skitter", 2.4, -3.4)
	_spawn_frozen("brute", 0.0, -5.8)
	_player.position = Vector3(0.0, 0.0, 1.8)
	_player.aim_dir = Vector2(0.24, -0.97).normalized()
	var aim_origin: Vector2 = _player.get_aim_origin()
	_player.aim_preview_points = _combat.ball_pool.build_aim_preview(aim_origin, _player.aim_dir, float(Data.AIM_PREVIEW_RADIUS), int(Data.AIM_PREVIEW_BOUNCES))
	_player._update_facing(0.016)
	_hud._banner = {}
	_hud.queue_redraw()
	_combat._update_camera(0.016)
	await _frames(5)
	await _snap("16_gameplay_readability_abyss")

	print("SCENE_REDESIGN_QA_DONE captured=%d" % _captured.size())
	quit(0)
