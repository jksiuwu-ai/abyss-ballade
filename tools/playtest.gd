extends SceneTree
## Lightweight Phase 1 autoplay smoke (replaces the old full-wave bot).
## Drives the Warden around the lower zone with real Input actions, lets autofire run,
## logs the ball pool for a short window and quits. Not a full-clear test.
## Usage: godot --path . --script res://tools/playtest.gd -- --duration=12 --speed=2

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_playtest"
var _duration: float = 12.0
var _time_scale: float = 2.0
var _scene


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a.begins_with("--duration="):
			_duration = float(a.substr(11))
		elif a.begins_with("--speed="):
			_time_scale = float(a.substr(8))
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Engine.time_scale = _time_scale
	_run()


func _release_moves() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)


func _apply_move(action: String) -> void:
	_release_moves()
	if action != "":
		Input.action_press(action)


func _slot_summary(pool) -> String:
	var parts: Array = []
	for s in pool.get_hud_slots():
		if bool(s.empty):
			parts.append("EMPTY")
		else:
			parts.append("%s:%s(L%d)" % [str(s.name), str(s.label), int(s.level)])
	return ",".join(parts)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	var combat = _scene
	var player = combat.player
	var pool = combat.ball_pool
	print("PLAYTEST_START mode=phase1_smoke duration=%.1f speed=%.1f out=%s" % [_duration, _time_scale, _out_dir])

	# Cycle through the four movement directions in a small tour of the lower zone.
	var pattern: Array = ["move_left", "move_up", "move_right", "move_right", "move_down", "move_left", "move_left", "move_up", "move_right", "move_down", ""]
	var pattern_i: int = 0
	var pattern_t: float = 0.0
	var next_log: float = 0.0
	var last_time: int = Time.get_ticks_msec()
	while combat.elapsed < _duration and str(combat.state) == "playing":
		await process_frame
		var now: int = Time.get_ticks_msec()
		var dt: float = float(now - last_time) / 1000.0 * _time_scale
		last_time = now
		pattern_t -= dt
		if pattern_t <= 0.0:
			pattern_t = 0.95
			_apply_move(str(pattern[pattern_i % pattern.size()]))
			pattern_i += 1
		if combat.elapsed >= next_log:
			next_log += 2.0
			var sm: Dictionary = pool.get_hud_small()
			print("STATE t=%.1f wave=%d hp=%.0f pos=(%.1f,%.1f) fired=%d active=%d catches=%d misses=%d kills=%d smalls_ready=%d/%d specials=[%s]" % [
				float(combat.elapsed), int(combat.wave_index) + 1, float(player.hp), float(player.position.x), float(player.position.z),
				int(pool.total_fired), int(pool.total_active_count()), int(pool.catches), int(pool.misses), int(combat.kills),
				int(sm.ready), int(sm.total), _slot_summary(pool)
			])
	_release_moves()
	print("PLAYTEST_RESULT time=%.1f state=%s hp=%.0f fired=%d catches=%d misses=%d kills=%d active=%d" % [
		float(combat.elapsed), str(combat.state), float(player.hp), int(pool.total_fired), int(pool.catches), int(pool.misses), int(combat.kills), int(pool.total_active_count())
	])
	Engine.time_scale = 1.0
	quit()
