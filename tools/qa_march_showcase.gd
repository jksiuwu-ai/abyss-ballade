extends SceneTree
## Rendered showcase for the straight-down march / bottom leak / boss no-lock pass.
## Windowed: godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_march_showcase.gd -- --out=<dir>

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/scroll_ab/march/showcase"
var _scene
var _combat
var _player
var _sd
var _sm
var _dm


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
		print("MARCH_SNAP_FAIL ", tag)
		return
	var path: String = _out_dir.path_join(tag + ".png")
	var err: int = img.save_png(path)
	print("MARCH_SNAP ", tag, " err=", err, " state=", str(_sd.state), " hp=", float(_player.hp), " foes=", _combat.get_living_enemy_count())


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
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0


func _spawn_live(kind: String, x: float, z: float):
	var o: Dictionary = {"with_fx": false, "director_spawn": false}
	var e = _combat._spawn_enemy(kind, x, z, o)
	if e != null and is_instance_valid(e):
		e._spawn_t = e._spawn_dur
		e.attack_timer = 99.0
		e.spawn_timer = 99.0
	return e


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
	_dm = _combat.drop_manager
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	await _frames(72)
	await _snap("01_no_top_line_natural_scroll")

	# 02: straight-down columns across all non-boss silhouettes.
	_clear_field()
	_quiet_spawns()
	_sm.current_speed = float(_sm.scroll_speed)
	var kinds: Array = ["mireling", "sporeling", "skitter", "brute", "gloamjelly", "thorncast", "sporevent"]
	for ki in kinds.size():
		var x: float = -4.5 + float(ki) * 1.5
		_spawn_live(str(kinds[ki]), x, -16.2 - float(ki % 2) * 1.4)
	_combat.ball_pool.enabled = true
	await _frames(42)
	await _snap("02_straight_down_columns")

	# 03: bottom exit: three monsters walk off the bottom edge, each costs 3 HP (no i-frame lock).
	_clear_field()
	_quiet_spawns()
	_player.position = Vector3(0, 0, 4.3)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_combat.debug_invincible = false
	_player.debug_invincible = false
	_sm.current_speed = float(_sm.scroll_speed)
	await _frames(4)
	for xi in [-2.4, 0.0, 2.4]:
		_spawn_live("mireling", float(xi), float(_sm.escape_z) - 0.9)
	await _frames(16)
	await _snap("03_bottom_exit_each_damages")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0

	# 04: pre-boss tension: warning banner while arena widens (midway) before boss appears.
	_clear_field()
	_sd.debug_force_segment(0, true)
	_combat.set_layout_mode("scroll")
	_quiet_spawns()
	_combat.ball_pool.enabled = true
	_sd.debug_jump_to_checkpoint()
	await _frames(90)  # 0.3X expansion slow-mo: 90 frames = 0.9 game-sec halfway widened
	await _snap("04_preboss_warning_widening")

	# 05: mini-boss appears in the already-widened (x1.2) arena + continued adds.
	_sd.debug_jump_to_checkpoint()
	_sd._scroll_spawn_dist_timer = 0.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 4.0
	await _frames(76)
	await _snap("05_miniboss_after_preboss_expansion")

	# 06: final boss appears while scrolling continues, normal adds + pressure.
	_clear_field()
	_sd.debug_force_segment(2, true)
	_combat.set_layout_mode("scroll")
	_quiet_spawns()
	_sd.debug_summon_boss()
	_sd._scroll_spawn_dist_timer = 0.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 6.0
	_combat.ball_pool.enabled = true
	await _frames(78)
	await _snap("06_final_boss_no_lock_with_adds")

	# 07-09: fresh field — full-battlefield player movement extremes + low-HP warning.
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	_quiet_spawns()
	await _frames(75)
	_clear_field()
	_quiet_spawns()
	_player.position = Vector3(0.0, 0.0, float(_combat.get_scroll_player_min_z()))
	await _frames(8)
	await _snap("07_player_far_top_battlefield")
	_player.position = Vector3(0.0, 0.0, float(_combat.get_scroll_player_max_z()))
	await _frames(8)
	await _snap("08_player_bottom_battlefield")
	_player.position = Vector3(0.0, 0.0, 4.3)
	_player.hp = float(_player.max_hp) * 0.20
	_player.invuln = 0.0
	await _frames(36)
	await _snap("09_low_hp_warning_effect")

	# 10: random heal orbs (pity trigger) dropped on the battlefield while hurt.
	_player.hp = float(_player.max_hp) * 0.5
	_player.invuln = 0.0
	await _frames(30)
	_dm.clear()
	_dm.heal_orb_pity = int(Data.HEAL_ORB_PITY_KILLS) - 1
	var rolled_probe: Dictionary = {}
	_dm._try_spawn_random_heal_orb(Vector2(4.1, 2.1), false, rolled_probe)
	_dm.spawn_heal(Vector2(-4.1, 2.1), 8.0, 1)
	await _frames(2)
	await _snap("10_heal_orbs_on_battlefield")
	_player.hp = float(_player.max_hp)
	await _frames(4)

	print("MARCH_SHOWCASE_DONE out=", _out_dir)
	quit(0)
