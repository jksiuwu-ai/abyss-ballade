extends SceneTree
## QA autopilot: drives the real scene end-to-end (relay catches, nova, waves, boss)
## and logs state + saves periodic screenshots. Not part of the shipped gameplay.

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/lantern_playtest"
var _scene
var _combat
var _time: float = 0.0
var _next_log: float = 0.0
var _shots: Dictionary = {}
var _snap_busy: bool = false
var _end_shot: bool = false
var _time_scale: float = 3.0
var _use_pause_test: bool = true
var _paused_tested: bool = false
var _max_time: float = 300.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a.begins_with("--speed="):
			_time_scale = float(a.substr(8))
		elif a.begins_with("--max-time="):
			_max_time = float(a.substr(11))
		elif a == "--no-pause-test":
			_use_pause_test = false
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Engine.time_scale = _time_scale
	_run()


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("SNAP_FAILED ", tag)
		return
	var path := _out_dir.path_join(tag + ".png")
	var err := img.save_png(path)
	print("SNAP ", tag, " err=", err)


func _press_key(key: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := InputEventKey.new()
	up.keycode = key
	up.physical_keycode = key
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _predict_catch_x(b, target_z: float) -> float:
	if b == null or b.vel.y <= 0.05:
		return 0.0
	var t_left: float = (target_z - b.position.z) / b.vel.y
	if t_left <= 0.0:
		return b.position.x
	# simulate wall reflections accurately
	var x: float = b.position.x
	var vx: float = b.vel.x
	var limit: float = 4.5 - 0.10 - float(b.collision_radius)
	for i in 4:
		if absf(vx) < 0.001:
			break
		var wall: float = limit if vx > 0.0 else -limit
		var tx: float = (wall - x) / vx
		if tx >= t_left:
			x += vx * t_left
			return x
		x = wall
		vx = -vx
		t_left -= tx
	return x


func _autopilot(dt: float) -> void:
	if _combat == null or str(_combat.state) != "playing":
		return
	var player = _combat.player
	var pz: float = float(player.position.z)
	var best_t: float = 99.0
	var target_x: float = player.position.x
	var target_z: float = pz - 0.58
	for slot in _combat.ball_slots:
		var b = slot.ball
		if b == null or not is_instance_valid(b) or b.finished:
			continue
		if b.vel.y > 0.15 and not b._checked_catch:
			var t: float = (target_z - float(b.position.z)) / float(b.vel.y)
			if t > -0.02 and t < best_t:
				best_t = t
				target_x = _predict_catch_x(b, target_z)
	if best_t > 90.0:
		# idle drift toward the lane centre when nothing is inbound
		target_x = lerpf(player.position.x, 0.0, 0.8 * dt)
	var dx: float = target_x - float(player.position.x)
	var step: float = 7.2 * dt
	player.position.x = clampf(float(player.position.x) + clampf(dx, -step, step), -3.65, 3.65)

	# Nova Ward when enemies press the ward line or pile up close
	if float(player.nova_cd) <= 0.0:
		var close: int = 0
		var danger: bool = false
		for e in _combat.enemies:
			if e == null or not is_instance_valid(e) or e.is_dead:
				continue
			var d: float = Vector2(float(e.position.x) - float(player.position.x), float(e.position.z) - pz).length()
			if d < 4.4:
				close += 1
			if d < 2.2:
				danger = true
		if danger or close >= 4 or (close >= 2 and float(player.hp) < 55.0):
			player.cast_nova()


func _log_state() -> void:
	var orbs: Array = []
	for slot in _combat.ball_slots:
		var desc: String = "%s:%s/%.1f" % [str(slot.kind).substr(0, 1), "FLY" if bool(slot.active) else "CD", float(slot.cooldown)]
		if slot.ball != null and is_instance_valid(slot.ball):
			desc += "(%.1f,%.1f v%.1f,%.1f)" % [float(slot.ball.position.x), float(slot.ball.position.z), float(slot.ball.vel.x), float(slot.ball.vel.y)]
		orbs.append(desc)
	print("STATE t=%.1f wave=%d/%d active=%s foes=%d hp=%d score=%d kills=%d catches=%d misses=%d state=%s orbs=%s px=%.2f enemies=%s" % [
		_time, int(_combat.wave_index) + 1, int(_combat.wave_count), str(_combat.wave_active), int(_combat.enemies_remaining()),
		int(round(float(_combat.player.hp))), int(_combat.score), int(_combat.kills), int(_combat.catches), int(_combat.misses),
		str(_combat.state), ",".join(orbs), float(_combat.player.position.x), _enemy_summary()
	])


func _enemy_summary() -> String:
	var parts: Array = []
	for e in _combat.enemies:
		if e == null or not is_instance_valid(e) or e.is_dead:
			continue
		parts.append("%s@(%.1f,%.1f):%.0f" % [str(e.kind).substr(0, 1), float(e.position.x), float(e.position.z), float(e.hp)])
		if parts.size() >= 4:
			break
	return ";".join(parts)


func _run() -> void:
	# start from clean records so the test is deterministic
	var cfg_path := "user://lantern_below.cfg"
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	print("PLAYTEST_START speed=", _time_scale, " out=", _out_dir)

	var frame_dt: float = 0.0
	var last_ticks: int = Time.get_ticks_msec()
	var prev_state: String = "playing"
	while _time < _max_time:
		await process_frame
		var now: int = Time.get_ticks_msec()
		var real_delta: float = float(now - last_ticks) / 1000.0
		last_ticks = now
		var dt: float = clampf(real_delta * _time_scale, 0.001, 0.08)
		_time += dt
		if _combat == null:
			continue
		_autopilot(dt)

		var st: String = str(_combat.state)
		if _time >= _next_log:
			_next_log += 2.0
			_log_state()

		# pause test once during wave 1 or 2
		if _use_pause_test and not _paused_tested and _time > 5.0 and int(_combat.wave_index) >= 0 and str(_combat.state) == "playing":
			_paused_tested = true
			await _press_key(KEY_P)
			var was_paused: bool = paused
			print("PAUSE_TEST paused=", was_paused)
			if was_paused:
				await _snap("pause_overlay")
				await _press_key(KEY_P)
				print("PAUSE_TEST resumed paused=", paused)

		# wave banner shots
		if _combat.wave_active and float(_combat.wave_time) > 0.55:
			var wk := int(_combat.wave_index)
			var bkey := "wave%02d_banner" % (wk + 1)
			if not _shots.has(bkey):
				_shots[bkey] = true
				await _snap(bkey)
		# mid-fight snaps for wave 3+ or enemy showcase
		for e in _combat.enemies.duplicate():
			if e == null or not is_instance_valid(e):
				continue
			var ez: float = float(e.position.z)
			if e.kind == "skitter" and ez > -9.5 and not _shots.has("skitter_close"):
				_shots["skitter_close"] = true
				await _snap("skitter_close")
			if e.kind == "brute" and ez > -9.5 and not _shots.has("brute_close"):
				_shots["brute_close"] = true
				await _snap("brute_close")
			if e.kind == "gravemaw" and ez > -10.5 and not _shots.has("boss_close"):
				_shots["boss_close"] = true
				await _snap("boss_close")
		if float(_combat.player.nova_cd) > 6.0 and float(_combat.player._nova_anim) > 0.06 and float(_combat.player._nova_anim) < 0.26 and not _shots.has("nova_fx"):
			_shots["nova_fx"] = true
			await _snap("nova_fx")
		if _time > 20.0 and int(_combat.wave_index) >= 2 and not _shots.has("mid_action"):
			if not _combat.enemies.is_empty():
				_shots["mid_action"] = true
				await _snap("mid_action")
		if st != prev_state:
			prev_state = st
			_next_log = _time
		if st in ["victory", "game_over"]:
			if not _end_shot:
				_end_shot = true
				await create_timer(1.4).timeout
				await _snap("end_" + st)
				await create_timer(0.4).timeout
				print("PLAYTEST_RESULT state=%s wave=%d score=%d kills=%d catches=%d misses=%d hp=%.0f elapsed=%.1f" % [
					st, int(_combat.wave_index) + 1, int(_combat.score), int(_combat.kills), int(_combat.catches), int(_combat.misses), float(_combat.player.hp), float(_combat.elapsed)
				])
				break
	print("PLAYTEST_DONE time=%.1f state=%s" % [_time, str(_combat.state) if _combat != null else "null"])
	Engine.time_scale = 1.0
	quit()
