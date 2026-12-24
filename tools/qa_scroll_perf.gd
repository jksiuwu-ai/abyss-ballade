extends SceneTree
## Rendered max-density performance smoke for scrolling mode (windowed, real frames).
## Usage: godot --path . --script res://tools/qa_scroll_perf.gd

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _sd
var _sm
var _bm
var _dm
var _player


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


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
	_bm = _combat.ball_pool
	_dm = _combat.drop_manager
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.events.allow_random_crits = false
	_combat.debug_invincible = true
	_player.debug_invincible = true
	_sd.set_director_paused(true)
	_bm.enabled = false
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_sd._clear_formation_queue()
	_sm.current_speed = float(_sm.scroll_speed)
	_sm.segment_distance = 0.0
	var kinds: Array = ["mireling", "sporeling", "skitter", "mireling", "thorncast", "gloamjelly", "sporevent", "brute"]
	for row in 8:
		for col_i in 6:
			var kind: String = str(kinds[(row + col_i) % kinds.size()])
			var e = _combat._spawn_enemy(kind, -5.2 + float(col_i) * 2.08, -15.6 + float(row) * 2.25, {"with_fx": false})
			if e != null:
				e.set_process(false)
	var def = Data.ball("small")
	for bi in 24:
		var ang: float = -PI * 0.5 + (float(bi) - 11.5) * 0.06
		var rt_b: Dictionary = _bm._spawn_ball("temp", def, null, {}, -1, Vector2(cos(ang), sin(ang)), Vector2(0.0, 4.0))
		if rt_b.get("node", null) != null:
			rt_b.node.set_physics_process(false)
			rt_b.node.set_process(false)
	_dm.clear()
	for gi in 12:
		_dm.spawn_gold(Vector2(-4.0 + float(gi % 4) * 2.6, -4.0 + float(gi / 4) * 1.8), 9, 1)
	for mi in 48:
		_dm.spawn_material(Vector2(-5.0 + float(mi % 8) * 1.4, -12.0 + float((mi / 8) % 6) * 1.9), ["ember_shard", "frost_shard", "void_ash"][mi % 3], 1)
	for hi in 14:
		_dm.spawn_heal(Vector2(-5.0 + float(hi % 7) * 1.6, -10.0 + float(hi / 7) * 1.5), 8.0, 1)
	for oi in 8:
		var o = _sm.spawn_obstacle(-5.6 + float(oi % 4) * 3.2, -14.0 + float(oi) * 1.8)
		if o != null:
			o.set_process(false)
	await _frames(12)
	var frames_n: int = 240
	var t0: int = Time.get_ticks_usec()
	for i in frames_n:
		await process_frame
	var elapsed_us: int = Time.get_ticks_usec() - t0
	var avg_ms: float = float(elapsed_us) / 1000.0 / float(frames_n)
	var fps: float = float(frames_n) / (float(elapsed_us) / 1000000.0)
	print("SCROLL_PERF_RESULT frames=%d elapsed_ms=%.1f avg_frame_ms=%.2f fps=%.1f enemies=%d obstacles=%d gold=%d shards=%d heals=%d" % [frames_n, float(elapsed_us) / 1000.0, avg_ms, fps, _combat.get_living_enemy_count(), _sm.obstacle_count(), _dm.gold_count(), _dm.shard_count(), _dm.heal_count()])
	quit(0)
