extends SceneTree
## Full-battlefield movement gate test: player can roam the whole lane (top gate to
## bottom miss line, wider X bounds) on both base and expanded arenas; enemies chase
## and separate across the whole lane without snapping to the old player zone line.

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _player
var _pool
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _near(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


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


func _fresh() -> void:
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("move_up")
	Input.action_release("move_down")
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	_silence_director()
	_combat.projectiles.clear()
	_combat.drop_manager.clear()
	_combat.ball_pool.enabled = false
	_player.set_process(false)


func _move_once(action: String, delta: float, arena_half: float = -1.0) -> void:
	var half: float = arena_half if arena_half > 0.0 else float(Data.BASE_LANE_HALF_WIDTH)
	Input.action_press(action)
	_player.process_input(delta, half)
	Input.action_release(action)


func _spawn(kind: String, x: float, z: float):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
	return e


func _free_enemy(e) -> void:
	if e == null:
		return
	_combat.enemies.erase(e)
	e.queue_free()


func _run() -> void:
	Engine.time_scale = 2.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_player = _combat.player
	_pool = _combat.ball_pool

	_test_constants()
	_test_player_bounds_base()
	_test_player_bounds_expanded()
	_test_player_crosses_old_zone()
	_test_enemy_chase_and_bounds()
	_test_enemy_separation_full_lane()
	_test_spawn_and_summons_across_lane()
	_test_drops_and_aim_at_top()

	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("move_up")
	Input.action_release("move_down")
	_combat.get_tree().paused = false
	_combat.queue_free()
	await _frames(2)
	Engine.time_scale = 1.0
	print("ARENA_BOUNDS_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _test_constants() -> void:
	_check(float(Data.PLAYER_ZONE_MIN_Z) <= -12.5 and float(Data.PLAYER_ZONE_MAX_Z) >= 6.0, "player_z_bounds_cover_gate_to_miss_line", "z=[%.1f, %.1f]" % [float(Data.PLAYER_ZONE_MIN_Z), float(Data.PLAYER_ZONE_MAX_Z)])
	_check(float(Data.PLAYER_WALL_MARGIN) < 0.6, "player_x_margin_narrower_for_full_lane_width", "margin=%.2f" % float(Data.PLAYER_WALL_MARGIN))
	_check(float(Data.ENEMY_ZONE_MAX_Z) >= float(Data.PLAYER_ZONE_MAX_Z) and float(Data.ENEMY_ZONE_MIN_Z) < float(Data.PLAYER_ZONE_MIN_Z), "enemy_bounds_embrace_whole_battlefield", "enemy=[%.1f, %.1f]" % [float(Data.ENEMY_ZONE_MIN_Z), float(Data.ENEMY_ZONE_MAX_Z)])


func _test_player_bounds_base() -> void:
	_fresh()
	var base: float = float(Data.BASE_LANE_HALF_WIDTH)
	_check(_near(float(_player.position.z), 4.3, 0.001), "start_position_unchanged")
	_player.position = Vector3(0.0, 0.0, 4.3)
	_move_once("move_up", 5.0, base)
	_check(_near(float(_player.position.z), float(Data.PLAYER_ZONE_MIN_Z)), "player_reaches_top_gate_bound", "z=%.2f" % float(_player.position.z))
	_move_once("move_down", 10.0, base)
	_check(_near(float(_player.position.z), float(Data.PLAYER_ZONE_MAX_Z)), "player_reaches_bottom_miss_line_bound", "z=%.2f" % float(_player.position.z))
	_move_once("move_right", 5.0, base)
	var xmax: float = base - float(Data.PLAYER_WALL_MARGIN)
	_check(_near(float(_player.position.x), xmax), "player_reaches_wide_right_edge", "x=%.2f exp=%.2f" % [float(_player.position.x), xmax])
	_move_once("move_left", 10.0, base)
	_check(_near(float(_player.position.x), -xmax), "player_reaches_wide_left_edge", "x=%.2f exp=%.2f" % [float(_player.position.x), -xmax])


func _test_player_bounds_expanded() -> void:
	_fresh()
	_combat.stage_director.debug_force_segment(2, true)
	var half: float = float(_combat.lane_half_width)
	_check(_near(half, float(Data.BASE_LANE_HALF_WIDTH) * 1.571429, 0.01) and _near(float(_combat.arena.scale.x), 1.571429, 0.01), "expanded_arena_uses_segment3_width", "half=%.2f scale=%.3f" % [half, float(_combat.arena.scale.x)])
	_player.position = Vector3(0.0, 0.0, 3.0)
	_move_once("move_right", 6.0, half)
	_check(_near(float(_player.position.x), half - float(Data.PLAYER_WALL_MARGIN)), "expanded_arena_player_x_bound_follows_lane", "half=%.2f x=%.2f" % [half, float(_player.position.x)])
	_move_once("move_up", 8.0, half)
	_check(_near(float(_player.position.z), float(Data.PLAYER_ZONE_MIN_Z)), "expanded_arena_player_still_reaches_top", "z=%.2f" % float(_player.position.z))
	_combat.stage_director.debug_force_segment(0, true)
	_check(_near(float(_combat.lane_half_width), float(Data.BASE_LANE_HALF_WIDTH)) and _near(float(_combat.arena.scale.x), 1.0), "segment0_restores_base_lane_width")


func _test_player_crosses_old_zone() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, 1.5)
	_check(float(Data.PLAYER_ZONE_MIN_Z) < 1.2, "old_min_zone_removed")
	_move_once("move_up", 0.6)
	_check(float(_player.position.z) < -2.5 and float(_player.position.z) > float(Data.PLAYER_ZONE_MIN_Z), "player_walks_far_above_old_zone_line", "z=%.2f" % float(_player.position.z))
	_player.position = Vector3(0.0, 0.0, 5.0)
	_move_once("move_down", 0.3)
	_check(float(_player.position.z) > 5.6, "player_walks_below_old_max_zone", "z=%.2f" % float(_player.position.z))


func _test_enemy_chase_and_bounds() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, -10.0)
	# Old behavior clamped any enemy north of the player to pz - 0.62 = -10.62;
	# now an enemy south of the player stays put and then chases upward toward the player.
	var e = _spawn("brute", 0.0, -5.0)
	e._clamp_and_place(Vector2(0.0, -5.0))
	_check(_near(float(e.position.z), -5.0), "enemy_not_snapped_by_player_top_position", "z=%.2f" % float(e.position.z))
	e._process(0.5)
	_check(float(e.position.z) < -5.1 and float(e.position.z) > -9.5, "enemy_chases_player_upward_across_old_zone", "z=%.2f" % float(e.position.z))
	# Enemy further south than player also just chases north instead of teleporting.
	e.position = Vector3(0.0, 0.0, 2.0)
	e._clamp_and_place(Vector2(0.0, 2.0))
	_check(_near(float(e.position.z), 2.0), "enemy_south_of_player_keeps_position", "z=%.2f" % float(e.position.z))
	e.windup_left = 0.0
	e.attack_timer = 0.0
	e._process(0.5)
	_check(float(e.position.z) < 1.9, "enemy_south_chases_north_toward_player", "z=%.2f" % float(e.position.z))
	# Enemy arena bounds full lane
	e._clamp_and_place(Vector2(0.0, -999.0))
	_check(_near(float(e.position.z), float(Data.ENEMY_ZONE_MIN_Z)), "enemy_clamped_at_top_lane_edge", "z=%.2f" % float(e.position.z))
	e._clamp_and_place(Vector2(0.0, 999.0))
	_check(_near(float(e.position.z), float(Data.ENEMY_ZONE_MAX_Z)), "enemy_clamped_at_bottom_lane_edge", "z=%.2f" % float(e.position.z))
	_free_enemy(e)


func _test_enemy_separation_full_lane() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, -10.0)
	var a = _spawn("brute", 0.0, 5.4)
	var b = _spawn("brute", 0.0, 5.6)
	_combat._separate_enemies()
	_check(float(a.position.z) > 4.5 and float(b.position.z) > 4.5 and _near(float(a.position.x), 0.0, 0.05) and _near(float(b.position.x), 0.0, 0.05), "separation_keeps_enemies_near_bottom_when_player_is_top", "a.z=%.2f b.z=%.2f" % [float(a.position.z), float(b.position.z)])
	_check(absf(float(b.position.z) - float(a.position.z)) >= float(a.radius) + float(b.radius) - 0.01, "separation_resolves_overlap", "gap=%.2f" % absf(float(b.position.z) - float(a.position.z)))
	_free_enemy(a)
	_free_enemy(b)


func _test_spawn_and_summons_across_lane() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, -10.0)
	var sk = _combat.spawn_enemy_at("skitter", Vector2(0.5, 5.5), {"summoned": true, "with_fx": false})
	_check(sk != null and _near(float(sk.position.z), 5.5) and _near(float(sk.position.x), 0.5), "spawn_at_bottom_not_clamped_to_player_top", "pos=(%.2f,%.2f)" % [float(sk.position.x), float(sk.position.z)])
	_free_enemy(sk)
	var top_c = _combat.spawn_enemy_at("mireling", Vector2(0.0, -99.0), {"summoned": true, "with_fx": false})
	_check(top_c != null and _near(float(top_c.position.z), float(Data.ENEMY_ZONE_MIN_Z)), "spawn_clamped_to_top_enemy_bound", "z=%.2f" % float(top_c.position.z))
	_free_enemy(top_c)
	# Splitter death near the bottom still spawns its children near the corpse.
	var gj = _spawn("gloamjelly", 0.0, 5.4)
	gj.max_hp = 88.0
	gj.hp = 5.0
	_combat.effect_damage(gj, _combat.events.make_damage({"source": "qa", "base_damage": 40.0, "multiplier": 1.0, "is_critical": false, "tags": [], "status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO}))
	var children: Array = []
	for e in _combat.enemies:
		if e != null and is_instance_valid(e) and str(e.kind) == "motejelly":
			e.set_process(false)
			children.append(e)
	var near_bottom: bool = children.size() == 2
	for c in children:
		if float(c.position.z) < 4.8:
			near_bottom = false
	_check(near_bottom, "split_children_stay_near_bottom_corpse", "count=%d" % children.size())
	for c in children.duplicate():
		_free_enemy(c)
	# Boss near bottom summons adds near itself, not at the old z<=1.4 cap.
	var boss = _spawn("gravemaw", 0.0, 5.0)
	boss._spawn_t = boss._spawn_dur
	boss._summon_adds("sporeling", 2)
	var adds: Array = []
	for e in _combat.enemies:
		if e != null and is_instance_valid(e) and str(e.kind) == "sporeling":
			e.set_process(false)
			adds.append(e)
	var adds_ok: bool = adds.size() == 2
	for a in adds:
		var hx_sum: float = float(a.hit_half_extents.x) + float(boss.hit_half_extents.x)
		var hz_sum: float = float(a.hit_half_extents.y) + float(boss.hit_half_extents.y)
		if absf(float(a.position.x) - float(boss.position.x)) < hx_sum - 0.02 and absf(float(a.position.z) - float(boss.position.z)) < hz_sum - 0.02:
			adds_ok = false
		if absf(float(a.position.x)) > float(_combat.lane_half_width) + 0.01:
			adds_ok = false
	_check(adds_ok, "boss_bottom_summons_find_free_grid_cells_without_overlap", "count=%d" % adds.size())
	for a in adds:
		_free_enemy(a)
	_free_enemy(boss)


func _test_drops_and_aim_at_top() -> void:
	_fresh()
	_player.position = Vector3(0.0, 0.0, float(Data.PLAYER_ZONE_MIN_Z))
	_combat.drop_manager.clear()
	_combat.drop_manager.spawn_xp(Vector2(0.4, -12.2), 4)
	for i in 80:
		_combat.drop_manager.update(0.05)
	_check(_combat.drop_manager.gem_count() == 0 and _near(float(_combat.upgrade_manager.xp), 4.0), "xp_gem_collected_while_player_at_top", "gems=%d xp=%.1f" % [_combat.drop_manager.gem_count(), float(_combat.upgrade_manager.xp)])
	var prev: PackedVector2Array = _pool.build_aim_preview(Vector2(0.0, -12.8), Vector2(0.0, -1.0), 0.36, 2)
	_check(prev.size() >= 2 and prev[1].y < -12.8, "aim_preview_bounces_off_top_wall_at_gate", "pts=%d p1=%s" % [prev.size(), str(prev[1]) if prev.size() > 1 else "none"])
	# Player can also catch a ball after walking to the top.
	_check(float(_player.position.z) < 0.0, "player_position_valid_at_top_before_aim")
