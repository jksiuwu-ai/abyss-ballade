extends SceneTree
## Rendered showcase for scrolling combat mode: normal march, obstacles, pre-boss widening
## during warning, mini-boss, final boss, post-boss respire/reactor, debug overlay, F7 A/B.
## Windowed only:
##   godot --path . --fixed-fps 30 --script res://tools/qa_scroll_showcase.gd -- --out=<dir>

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/scroll_ab/final/showcase"
var _scene
var _combat
var _player
var _sd
var _sm


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("SHOWCASE_SNAP_FAIL ", tag)
		return
	var path: String = _out_dir.path_join(tag + ".png")
	var err: int = img.save_png(path)
	print("SHOWCASE_SNAP ", tag, " err=", err, " state=", str(_sd.state), " mode=", str(_combat.get_layout_mode()))


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_combat.ball_pool.enabled = false
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_sm.purge_obstacles(false)
	_sd._clear_formation_queue()


func _spawn_static(kind: String, x: float, z: float, opts: Dictionary = {}) -> void:
	var o: Dictionary = opts.duplicate()
	if not o.has("with_fx"):
		o["with_fx"] = false
	var e = _combat._spawn_enemy(kind, x, z, o)
	if e != null:
		e.set_process(false)


func _kill_active_boss() -> void:
	if _combat.boss_enemy == null or not is_instance_valid(_combat.boss_enemy):
		return
	var info: Dictionary = _combat.events.make_damage({"source": "qa_showcase", "base_damage": 1000000.0, "multiplier": 1.0, "is_critical": false, "tags": ["test"], "status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO})
	_combat.boss_enemy.take_damage_info(info)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_player = _combat.player
	_sd = _combat.stage_director
	_sm = _combat.scroll_manager
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	# 01 natural scrolling gameplay (after start banner fades)
	await _frames(70)
	await _snap("01_scroll_gameplay")

	# 02 obstacles + mixed enemies showcase
	_clear_field()
	_sm.current_speed = float(_sm.scroll_speed)
	_sm.spawn_obstacle(3.05, -5.4)
	_sm.spawn_obstacle(-3.45, -1.4)
	_spawn_static("brute", 0.1, -8.3)
	_spawn_static("mireling", -2.2, -5.6)
	_spawn_static("skitter", 1.4, -3.6)
	_spawn_static("mireling", -1.0, -1.6)
	_spawn_static("thorncast", 2.4, 0.2)
	_spawn_static("gloamjelly", -2.6, -9.0)
	_combat.ball_pool.enabled = true
	await _frames(14)
	await _snap("02_scroll_obstacles")

	# 03 pre-boss tension: boss warning + arena widening in progress (no boss yet)
	_clear_field()
	_sd.debug_force_segment(0, true)
	_combat.set_layout_mode("scroll")
	_combat.ball_pool.enabled = true
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0
	_sd.debug_jump_to_checkpoint()   # segment -> boss_warning (pre-boss expansion starts)
	await _frames(90)                # 0.3X slow-mo: 90 frames = 0.9 game-sec halfway widened
	print("SHOWCASE_NOTE 03 caption=", _combat.hud._speed_caption_text(), " expanding=", bool(_sd._preboss_expanding), " ts=", Engine.time_scale, " elapsed=", float(_sd.transition_elapsed))
	await _snap("03_preboss_warning_widening")

	# 03b slow-mo tail: after 1.2 game-sec the slow window ends; widening continues at selected 1X
	await _frames(30)                # +0.3 game-sec -> slow window closes at 1.2s
	await _frames(8)                 # +0.27 game-sec at 1X, ~1.5s total: still widening
	print("SHOWCASE_NOTE 03b caption=", _combat.hud._speed_caption_text(), " expanding=", bool(_sd._preboss_expanding), " ts=", Engine.time_scale, " elapsed=", float(_sd.transition_elapsed))
	await _snap("03b_preboss_widening_normal_speed_tail")

	# 04 mini-boss appears in the already-widened arena + continued adds (no gate lock; banner faded)
	_sd.debug_jump_to_checkpoint()   # warning -> miniboss spawn in x1.2 arena
	_sd._scroll_spawn_dist_timer = 0.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 4.0
	await _frames(78)
	await _snap("04_miniboss_scrolling")

	# 05 final boss while scrolling + continued adds (no gate lock; banner faded)
	_clear_field()
	_sd.debug_force_segment(2, true)
	_combat.set_layout_mode("scroll")
	_combat.ball_pool.enabled = true
	await _frames(4)
	_sd.debug_summon_boss()
	_sd._scroll_spawn_dist_timer = 0.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 6.0
	await _frames(82)
	await _snap("05_final_boss_scrolling")

	# 06 post-boss respire: reactor drop, no extra widening, short gate-locked respite
	_clear_field()
	_sd.debug_force_segment(0, true)
	_combat.set_layout_mode("scroll")
	_combat.ball_pool.enabled = true
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0
	_sd.debug_jump_to_checkpoint()   # warning / pre-boss expansion
	_sd.debug_jump_to_checkpoint()   # miniboss (snaps pre-boss widening)
	await _frames(4)
	_kill_active_boss()
	await _frames(32)                # ~1.1s into the 2.2s respire; reactor orb + banner visible
	await _snap("06_boss_respite_reactor_drop")

	# 07 debug overlay on fresh scrolling run
	_clear_field()
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	await _frames(75)
	_hud_toggle_overlay()
	await _frames(3)
	await _snap("07_debug_overlay")
	_hud_toggle_overlay()
	await _frames(2)

	# 08 fixed mode via runtime layout switch (F7 path), then 09 back to scroll
	_combat.set_layout_mode("fixed")
	await _frames(20)
	await _snap("08_fixed_mode_f7")
	_combat.set_layout_mode("scroll")
	await _frames(24)
	await _snap("09_back_to_scroll")

	print("SHOWCASE_DONE out=", _out_dir)
	quit(0)


func _hud_toggle_overlay() -> void:
	if _combat.hud != null and _combat.hud.has_method("toggle_scroll_debug_overlay"):
		_combat.hud.toggle_scroll_debug_overlay()
