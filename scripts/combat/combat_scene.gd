extends Node3D
## LANTERN BELOW - combat director.
## Runs the fixed-camera lane defense: spawns vivid waves, launches relay orbs,
## resolves elemental hits, tracks score/waves and keeps the camera locked off.

const LANE_HALF_WIDTH := 4.5
const PLAYER_Z := 4.5
const SPAWN_Z := -13.5
const BALL_TOP_Z := -14.3
const BALL_MISS_Z := 6.3
const RELAY_MISS_COOLDOWN := 1.25
const SAVE_PATH := "user://lantern_below.cfg"

const EnemyScene = preload("res://scenes/combat/enemy.tscn")
const BallScene = preload("res://scenes/combat/ball.tscn")
const EnemyScript = preload("res://scripts/combat/enemy.gd")
const BallScript = preload("res://scripts/combat/ball.gd")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const SfxScript = preload("res://scripts/combat/sfx.gd")

const TEAL := Color("#5cf5e6")
const GOLD := Color("#ffc857")
const RED := Color("#ff4f6a")

const WAVES := [
	{
		"title": "MIRELING SCOUTS", "subtitle": "THE DEEP STIRS", "color": Color("#7dff8a"),
		"groups": [
			{"type": "mireling", "count": 8, "delay": 0.0, "interval": 0.78},
		],
	},
	{
		"title": "SKITTER SWARM", "subtitle": "QUICK AND CRUEL", "color": Color("#ff79bb"),
		"groups": [
			{"type": "skitter", "count": 8, "delay": 0.0, "interval": 0.42},
			{"type": "mireling", "count": 5, "delay": 0.45, "interval": 0.8},
		],
	},
	{
		"title": "STONEBRUTE MARCH", "subtitle": "HEAVY FOOTSTEPS", "color": Color("#ffb15c"),
		"groups": [
			{"type": "brute", "count": 2, "delay": 0.1, "interval": 3.0},
			{"type": "skitter", "count": 6, "delay": 0.8, "interval": 0.5},
			{"type": "mireling", "count": 6, "delay": 0.45, "interval": 0.72},
		],
	},
	{
		"title": "TWIN TIDES", "subtitle": "NO ROOM TO BREATHE", "color": Color("#7fe8ff"),
		"groups": [
			{"type": "mireling", "count": 8, "delay": 0.0, "interval": 0.55},
			{"type": "skitter", "count": 8, "delay": 0.6, "interval": 0.45},
			{"type": "brute", "count": 3, "delay": 1.8, "interval": 2.7},
		],
	},
	{
		"title": "THE CRIMSON PRESS", "subtitle": "HOLD THE LANE", "color": Color("#ff6b81"),
		"groups": [
			{"type": "brute", "count": 4, "delay": 0.0, "interval": 2.25},
			{"type": "skitter", "count": 10, "delay": 0.4, "interval": 0.36},
			{"type": "mireling", "count": 8, "delay": 0.2, "interval": 0.52},
		],
	},
	{
		"title": "GRAVEMAW", "subtitle": "THE GATE OPENS ITS EYE", "color": Color("#ff5ce0"),
		"groups": [
			{"type": "gravemaw", "count": 1, "delay": 0.2, "interval": 1.0},
			{"type": "mireling", "count": 6, "delay": 1.3, "interval": 0.7},
			{"type": "brute", "count": 2, "delay": 3.2, "interval": 4.6},
		],
	},
]

var state: String = "playing"  # playing / victory / game_over
var wave_index: int = 0
var wave_count: int = WAVES.size()
var wave_title: String = ""
var wave_subtitle: String = ""
var wave_color: Color = GOLD
var wave_active: bool = false
var wave_time: float = 0.0
var spawn_queue: Array[Dictionary] = []
var spawn_cursor: int = 0
var intermission: float = 0.0
var pending_next: int = -1  # -1 none, >=0 next wave index, -2 victory
var _spawn_pattern_i: int = 0

var enemies: Array = []
var boss_enemy = null
var ball_slots: Array[Dictionary] = []

var score: int = 0
var best_score: int = 0
var best_wave: int = 0
var elapsed: float = 0.0
var kills: int = 0
var catches: int = 0
var misses: int = 0

var player
var camera: Camera3D
var arena
var enemies_root: Node3D
var balls_root: Node3D
var effects_root: Node3D
var hud
var audio

var _rng := RandomNumberGenerator.new()
var _base_cam_pos := Vector3.ZERO
var _base_cam_rot := Vector3.ZERO
var _shake: float = 0.0
var _shake_t: float = 0.0
var _victory_t: float = 0.0
var _victory_fx_t: float = 0.0
var _victory_fx_i: int = 0
var _end_saved: bool = false


func _ready() -> void:
	player = $Player
	camera = $Camera3D
	arena = $Arena
	enemies_root = $Enemies
	balls_root = $Balls
	effects_root = $Effects
	hud = $HUD/HudView
	_rng.seed = 424242

	player.combat = self
	player.position = Vector3(0, 0, PLAYER_Z)
	_base_cam_pos = camera.position
	_base_cam_rot = camera.rotation

	hud.bind(self, camera)

	audio = SfxScript.new()
	audio.name = "ProceduralAudio"
	add_child(audio)

	_load_best()
	_setup_ball_slots()
	_start_wave(0)


func _setup_ball_slots() -> void:
	ball_slots.clear()
	var kinds := ["amber", "tide", "ember", "volt"]
	for i in kinds.size():
		var k: String = kinds[i]
		var d: Dictionary = BallScript.TYPES[k]
		ball_slots.append({
			"kind": k, "data": d, "ball": null, "active": false,
			"cooldown": 0.55 + i * 0.3, "flash": 0.0, "catches": 0, "misses": 0,
			"slot_index": i,
		})


func _load_best() -> void:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(SAVE_PATH)
	if err == OK:
		best_score = int(cfg.get_value("records", "best_score", 0))
		best_wave = int(cfg.get_value("records", "best_wave", 0))


func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best_score", best_score)
	cfg.set_value("records", "best_wave", best_wave)
	cfg.save(SAVE_PATH)


func _sfx(event_name: String, pitch: float = 1.0) -> void:
	if audio != null and is_instance_valid(audio):
		audio.play(event_name, pitch)


# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	_update_camera(delta)

	if state == "victory":
		_victory_t += delta
		_victory_fx_t -= delta
		if _victory_fx_t <= 0.0 and _victory_t < 4.0:
			_victory_fx_t = 0.22
			_victory_fx_i += 1
			_spawn_victory_fx(_victory_fx_i)
		return
	if state == "game_over":
		return

	elapsed += delta
	for slot in ball_slots:
		slot.flash = max(0.0, float(slot.flash) - delta)

	# relay orb rack: respawn / relaunch countdowns
	for i in ball_slots.size():
		var slot: Dictionary = ball_slots[i]
		if slot.ball != null and not is_instance_valid(slot.ball):
			slot.ball = null
			slot.active = false
		if slot.ball == null:
			slot.cooldown = max(0.0, float(slot.cooldown) - delta)
			if float(slot.cooldown) <= 0.0:
				_launch_ball(i)

	# wave spawning
	if wave_active:
		wave_time += delta
		while spawn_cursor < spawn_queue.size() and float(spawn_queue[spawn_cursor].t) <= wave_time:
			var entry: Dictionary = spawn_queue[spawn_cursor]
			spawn_cursor += 1
			_spawn_enemy(str(entry.type), float(entry.x))

	_prune_enemies()
	if wave_active and spawn_cursor >= spawn_queue.size() and enemies.is_empty():
		_on_wave_cleared()
	_separate_enemies()

	if intermission > 0.0:
		intermission = max(0.0, intermission - delta)
		if intermission <= 0.0:
			if pending_next == -2:
				_trigger_victory()
			elif pending_next >= 0:
				_start_wave(pending_next)


func _update_camera(delta: float) -> void:
	if _shake > 0.0005:
		_shake_t += delta
		_shake = max(0.0, _shake - delta * 1.9)
		var amp: float = _shake * 0.11  # max ~0.08 world units: barely perceptible, never rotates
		var off := Vector3(sin(_shake_t * 57.0) * amp, sin(_shake_t * 73.0 + 1.3) * amp * 0.65, 0.0)
		camera.position = _base_cam_pos + off
		camera.rotation = _base_cam_rot
	elif camera.position != _base_cam_pos:
		camera.position = _base_cam_pos
		camera.rotation = _base_cam_rot


func add_shake(amount: float) -> void:
	_shake = clamp(max(_shake, amount) + amount * 0.15, 0.0, 0.7)


# ---------------------------------------------------------------------------
# Waves
# ---------------------------------------------------------------------------
func _start_wave(index: int) -> void:
	wave_index = clampi(index, 0, WAVES.size() - 1)
	var w: Dictionary = WAVES[wave_index]
	wave_title = str(w.title)
	wave_subtitle = str(w.subtitle)
	wave_color = w.color
	wave_active = true
	wave_time = 0.0
	spawn_queue.clear()
	spawn_cursor = 0
	intermission = 0.0
	pending_next = -1
	boss_enemy = null
	best_wave = max(best_wave, wave_index + 1)

	for group in w.groups:
		for i in int(group.count):
			var t: float = 0.9 + float(group.delay) + float(i) * float(group.interval)
			var x: float = _pick_spawn_x(str(group.type))
			spawn_queue.append({"t": t, "type": str(group.type), "x": x})
	spawn_queue.sort_custom(func(a, b): return float(a.t) < float(b.t))

	hud.show_banner("WAVE %02d / %02d" % [wave_index + 1, wave_count], wave_title, wave_subtitle, wave_color, 1.8, 0.0)
	_sfx("wave_start")


func _pick_spawn_x(type_key: String) -> float:
	if type_key == "gravemaw":
		return 0.0
	var pattern: Array[float] = [-3.55, -1.7, 1.7, 3.55, -2.65, 0.0, 2.65, -0.9, 0.9, -2.2, 2.2, 0.0]
	var lane_nudge: float = 0.18 * sin(float(_spawn_pattern_i) * 2.1)
	var x: float = pattern[_spawn_pattern_i % pattern.size()] + lane_nudge
	_spawn_pattern_i += 1
	return clampf(x, -3.75, 3.75)


func _spawn_enemy(type_key: String, x: float) -> void:
	var e = EnemyScene.instantiate()
	e.setup(type_key, self)
	e.position = Vector3(x, 0.0, SPAWN_Z)
	enemies_root.add_child(e)
	enemies.append(e)
	e.died.connect(_on_enemy_died)
	var col: Color = e.body_color
	Fx.portal(effects_root, Vector3(x, 0.06, SPAWN_Z), col, bool(e.is_boss))
	_sfx("spawn", 0.8 if not e.is_boss else 1.4)
	if e.is_boss:
		boss_enemy = e
		add_shake(0.32)
		_sfx("boss_roar")


func _on_enemy_died(enemy) -> void:
	if enemy == null:
		return
	var was_boss: bool = bool(enemy.is_boss)
	if enemy == boss_enemy:
		boss_enemy = null
	var idx: int = enemies.find(enemy)
	if idx >= 0:
		enemies.remove_at(idx)
	kills += 1
	var epos := Vector3(enemy.position.x, 0.0, enemy.position.z)
	Fx.death_burst(effects_root, epos, enemy.body_color, was_boss)
	add_shake(0.6 if was_boss else (0.16 if enemy.kind == "brute" else 0.045))
	_sfx("boss_down" if was_boss else ("kill_big" if enemy.kind == "brute" else "kill"))
	var pts: int = int(enemy.data.score)
	add_score(pts)
	_float(Vector3(epos.x, float(enemy.bar_height) * 0.75 + 0.2, epos.z), "+%d" % pts, Color("#ffe27a"), 2, 0.7)
	if was_boss:
		# extra celebratory shockwave around the boss
		Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), enemy.body_color, 5.4, 0.75, 0.12, 0.95, 0.08)
		Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), Color("#fff1b8"), 3.4, 0.6, 0.12, 0.9, 0.2)
		Fx.glow_flash(effects_root, epos + Vector3(0, 2.0, 0), Color("#ffd1fb"), 3.8, 0.55, 0.42, 1.0, true)


func _on_wave_cleared() -> void:
	if not wave_active:
		return
	wave_active = false
	var bonus: int = 100 * (wave_index + 1)
	add_score(bonus)
	player.heal(8.0)
	Fx.ring_pulse(effects_root, Vector3(player.position.x, 0.06, player.position.z), TEAL, 2.8, 0.6, 0.2, 0.9)
	Fx.burst(effects_root, Vector3(player.position.x, 1.3, player.position.z), TEAL, 16, 3.0, 0.34, 0.6, -3.5, "spark")
	_sfx("wave_clear")
	_save_best()
	if wave_index >= WAVES.size() - 1:
		pending_next = -2
		intermission = 1.75
		hud.show_banner("THE GATE FALLS SILENT", "VICTORY LOOMS", "LANTERN RESTORED +8", GOLD, 1.7, 0.0)
	else:
		pending_next = wave_index + 1
		intermission = 2.35
		hud.show_banner("WAVE CLEAR", "+%d SCORE" % bonus, "LANTERN RESTORED +8 - NEXT WAVE INCOMING", GOLD, 1.8, 0.0)


func _trigger_victory() -> void:
	if state != "playing":
		return
	state = "victory"
	pending_next = -1
	_clear_orbs_for_end()
	var bonus: int = 500 + int(round(player.hp)) * 3
	add_score(bonus)
	best_wave = WAVES.size()
	_save_best()
	_victory_t = 0.0
	_victory_fx_t = 0.0
	_sfx("victory")
	add_shake(0.25)
	hud.on_victory()


func _trigger_game_over() -> void:
	if state != "playing":
		return
	state = "game_over"
	wave_active = false
	pending_next = -1
	_clear_orbs_for_end()
	_save_best()
	add_shake(0.55)
	_sfx("game_over")
	hud.on_game_over()


func _clear_orbs_for_end() -> void:
	for i in ball_slots.size():
		var slot: Dictionary = ball_slots[i]
		if slot.ball != null and is_instance_valid(slot.ball):
			var b = slot.ball
			Fx.burst(effects_root, Vector3(b.position.x, 0.8, b.position.z), b.data.color, 10, 2.4, 0.3, 0.5, -2.0, "spark")
			b.queue_free()
		slot.ball = null
		slot.active = false
		slot.cooldown = 99.0


func _spawn_victory_fx(i: int) -> void:
	var cols: Array[Color] = [Color("#ffc857"), Color("#5cf5e6"), Color("#ff6a9e"), Color("#b98cff"), Color("#9dff6a")]
	var col: Color = cols[i % cols.size()]
	var x: float = _rng.randf_range(-3.3, 3.3)
	var z: float = _rng.randf_range(-11.5, 1.5)
	Fx.ring_pulse(effects_root, Vector3(x, 0.06, z), col, _rng.randf_range(1.4, 2.7), 0.55, 0.15, 0.8)
	Fx.burst(effects_root, Vector3(x, 1.2, z), col, 14, 4.2, 0.4, 0.65, -4.5, "spark")
	Fx.glow_flash(effects_root, Vector3(x, 1.8, z), col, 1.8, 0.4, 0.36, 1.0, true)


func enemies_remaining() -> int:
	var queued: int = max(0, spawn_queue.size() - spawn_cursor)
	return queued + enemies.size()


# ---------------------------------------------------------------------------
# Orbs
# ---------------------------------------------------------------------------
func _launch_ball(slot_i: int) -> void:
	var slot: Dictionary = ball_slots[slot_i]
	var kind: String = slot.kind
	var data: Dictionary = slot.data
	var ball = BallScene.instantiate()
	ball.setup(slot_i, kind, self)
	balls_root.add_child(ball)
	slot.ball = ball
	slot.active = true
	slot.flash = 0.0
	var start := Vector2(clampf(player.position.x, -LANE_HALF_WIDTH + 0.5, LANE_HALF_WIDTH - 0.5), player.position.z - 0.45)
	var target = _pick_aim_target(slot_i, start)
	var dir: Vector2
	if target != null:
		dir = Vector2(float(target.position.x) - start.x, float(target.position.z) - start.y)
		dir = dir.normalized()
	else:
		dir = Vector2(0.0, -1.0).rotated(deg_to_rad([-4.0, 3.0, -2.0, 5.0][slot_i % 4]))
	ball.launch(start, dir)
	var col: Color = data.color
	Fx.glow_flash(effects_root, Vector3(start.x, 1.25, start.y), col, 1.15, 0.2, 0.36, 1.0, true)
	Fx.burst(effects_root, Vector3(start.x, 1.25, start.y), col, 6, 2.0, 0.26, 0.32, -2.0, "spark")
	_sfx("launch", [0.92, 1.0, 0.84, 1.1][slot_i % 4])


func _pick_aim_target(slot_i: int, start: Vector2):
	var candidates: Array = []
	for e in enemies:
		if e == null or not is_instance_valid(e) or e.is_dead:
			continue
		if float(e.position.z) < start.y - 1.0:
			candidates.append(e)
	if candidates.is_empty():
		return null
	# focus the threat closest to the ward line; launched orbs fan out only through timing
	candidates.sort_custom(func(a, b): return float(a.position.z) > float(b.position.z))
	return candidates[0]


func get_enemies() -> Array:
	return enemies


## Horizontal movement from the HUD's web joystick, in [-1, 1].
func get_move_axis() -> float:
	if hud != null and hud.has_method("get_move_axis"):
		return float(hud.get_move_axis())
	return 0.0


func _prune_enemies() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var e = enemies[i]
		if e == null or not is_instance_valid(e):
			enemies.remove_at(i)
	if boss_enemy != null and (not is_instance_valid(boss_enemy) or boss_enemy.is_dead):
		boss_enemy = null


func _separate_enemies() -> void:
	var n: int = enemies.size()
	if n < 2:
		return
	for i in n:
		var a = enemies[i]
		if a == null or not is_instance_valid(a) or a.is_dead:
			continue
		for j in range(i + 1, n):
			var b = enemies[j]
			if b == null or not is_instance_valid(b) or b.is_dead:
				continue
			var dx: float = float(b.position.x) - float(a.position.x)
			var dz: float = float(b.position.z) - float(a.position.z)
			var min_d: float = float(a.radius) + float(b.radius) + 0.06
			var d2: float = dx * dx + dz * dz
			if d2 >= min_d * min_d or d2 < 0.00001:
				continue
			var d: float = sqrt(d2)
			var overlap: float = min_d - d
			var nx: float = dx / d
			var nz: float = dz / d
			var a_share: float = 0.2 if a.is_boss else (0.8 if b.is_boss else 0.5)
			var b_share: float = 1.0 - a_share
			a.position.x = clampf(float(a.position.x) - nx * overlap * a_share, -3.82, 3.82)
			a.position.z = clampf(float(a.position.z) - nz * overlap * a_share, SPAWN_Z - 0.8, PLAYER_Z - 0.62)
			b.position.x = clampf(float(b.position.x) + nx * overlap * b_share, -3.82, 3.82)
			b.position.z = clampf(float(b.position.z) + nz * overlap * b_share, SPAWN_Z - 0.8, PLAYER_Z - 0.62)


func on_ball_bounce(world_pos: Vector3, normal: Vector2, ball) -> void:
	var col: Color = ball.data.ring
	Fx.burst(effects_root, world_pos, col, 5, 1.9, 0.24, 0.28, -2.2, "spark")
	if world_pos.y > 0.01:
		# y is the hover height; ground spark uses xz
		pass
	Fx.ring_pulse(effects_root, Vector3(world_pos.x, 0.055, world_pos.z), col, 0.62, 0.26, 0.35, 0.55)
	_sfx("bounce", 0.85 + _rng.randf() * 0.25)


func on_ball_missed(ball, pos2: Vector2) -> void:
	if ball == null:
		return
	Fx.ring_pulse(effects_root, Vector3(pos2.x, 0.055, pos2.y), Color("#6570a8"), 1.25, 0.34, 0.3, 0.65)
	Fx.burst(effects_root, Vector3(pos2.x, 0.7, pos2.y), Color("#6570a8"), 6, 2.0, 0.28, 0.34, -2.0, "spark")
	_float(Vector3(pos2.x, 2.35, pos2.y), "MISSED", Color("#ff8296"), 2, 0.62)
	_sfx("miss")


func on_ball_finished(ball, caught: bool, pos2: Vector2) -> void:
	var slot_i: int = ball.slot_index
	if slot_i >= 0 and slot_i < ball_slots.size():
		var slot: Dictionary = ball_slots[slot_i]
		if slot.ball == ball:
			slot.ball = null
			slot.active = false
			slot.cooldown = 0.2 if caught else RELAY_MISS_COOLDOWN
			slot.flash = 0.38 if caught else 0.0
			if caught:
				slot.catches = int(slot.catches) + 1
			else:
				slot.misses = int(slot.misses) + 1
	var col: Color = ball.data.color
	if caught:
		catches += 1
		var pp := Vector3(player.position.x, 0.0, player.position.z)
		Fx.ring_pulse(effects_root, Vector3(pp.x, 0.06, pp.z), col, 1.45, 0.38, 0.25, 0.95)
		Fx.ring_pulse(effects_root, Vector3(pp.x, 0.06, pp.z), Color("#fff1b8"), 0.9, 0.32, 0.2, 0.8, 0.04)
		Fx.burst(effects_root, Vector3(pp.x, 1.4, pp.z - 0.2), col.lightened(0.2), 10, 2.7, 0.32, 0.45, -2.4, "spark")
		Fx.glow_flash(effects_root, Vector3(pp.x, 1.45, pp.z - 0.1), col, 1.4, 0.24, 0.38, 1.0, true)
		player.on_caught_ball()
		add_score(5)
		_float(Vector3(pp.x, 2.95, pp.z), "CAUGHT +5", col.lightened(0.25), 2, 0.65)
		_sfx("catch", [1.0, 1.12, 0.9, 1.24][slot_i % 4])
	else:
		misses += 1
		Fx.ring_pulse(effects_root, Vector3(pos2.x, 0.055, pos2.y), ball.data.color.darkened(0.35), 0.8, 0.3, 0.3, 0.45)
	ball.queue_free()


func _float(world_pos: Vector3, text: String, color: Color, scale: int = 2, duration: float = 0.7) -> void:
	if hud != null:
		hud.add_float_text(world_pos, text, color, scale, duration)


# ---------------------------------------------------------------------------
# Ball hit resolution + elemental riders
# ---------------------------------------------------------------------------
func apply_ball_hit(ball, enemy, hit_pos: Vector3, _normal: Vector2) -> void:
	if state != "playing" or enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var kind: String = ball.kind
	var dmg: float = float(ball.data.damage)
	var col: Color = ball.data.color
	var epos: Vector3 = Vector3(enemy.position.x, 0.0, enemy.position.z)
	var dir := Vector2(ball.vel.x, ball.vel.y)
	if dir.length_squared() < 0.001:
		dir = Vector2(0, -1)
	dir = dir.normalized()
	var kb_force: float = 2.4
	if kind == "tide":
		kb_force = 1.7
	elif kind == "ember":
		kb_force = 2.2
	elif kind == "volt":
		kb_force = 1.2

	var applied: float = enemy.take_damage(dmg, kind, dir, kb_force)
	_float(Vector3(epos.x, float(enemy.bar_height) * 0.9 + 0.15, epos.z), str(int(round(applied))), _damage_text_color(kind), 2, 0.62)
	Fx.hit_spark(effects_root, hit_pos, col, 8, kind == "amber")
	add_shake(0.055 if kind != "ember" else 0.075)
	_sfx("hit", [0.95, 1.08, 0.85, 1.15][["amber", "tide", "ember", "volt"].find(kind)])

	if kind == "tide":
		if is_instance_valid(enemy) and not enemy.is_dead:
			enemy.apply_slow(0.55, 2.25)
		Fx.burst(effects_root, hit_pos, Color("#bdf5ff"), 6, 1.7, 0.3, 0.45, -1.2, "spark")
		Fx.ring_pulse(effects_root, Vector3(epos.x, 0.06, epos.z), Color("#7fe8ff"), 1.2, 0.35, 0.25, 0.65)
	elif kind == "ember":
		var splash_r: float = 1.85
		Fx.ring_pulse(effects_root, Vector3(epos.x, 0.06, epos.z), Color("#ff9b4a"), splash_r, 0.36, 0.18, 0.9)
		Fx.glow_flash(effects_root, Vector3(epos.x, 0.9, epos.z), col, 1.8, 0.22, 0.38, 1.0, true)
		Fx.light_flash(effects_root, epos, Color("#ff8a3d"), 2.6, 5.2, 0.28)
		var origin := Vector2(epos.x, epos.z)
		for other in enemies.duplicate():
			if other == enemy or other == null or not is_instance_valid(other) or other.is_dead:
				continue
			var op := Vector2(other.position.x, other.position.z)
			if op.distance_to(origin) <= splash_r:
				var odir: Vector2 = (op - origin).normalized() if op.distance_to(origin) > 0.01 else Vector2(0, -1)
				var sdmg: float = other.take_damage(dmg * 0.5, "ember_splash", odir, 1.3)
				_float(Vector3(op.x, float(other.bar_height) * 0.75 + 0.15, op.y), str(int(round(sdmg))), Color("#ffb06a"), 2, 0.5)
				Fx.burst(effects_root, Vector3(op.x, 0.85, op.y), col, 5, 2.2, 0.26, 0.35, -2.0, "spark")
	elif kind == "volt":
		var used: Array = [enemy]
		var current := Vector2(epos.x, epos.z)
		var src_pos := Vector3(epos.x, 1.25, epos.z)
		var mult: float = 0.65
		for n in 2:
			var target = _nearest_enemy_to(current, enemies, 3.7, used)
			if target == null:
				break
			used.append(target)
			var tp := Vector2(target.position.x, target.position.z)
			var tpos := Vector3(tp.x, 0.0, tp.y)
			Fx.lightning(effects_root, src_pos, Vector3(tp.x, 1.35, tp.y), col, 0.12 if n == 0 else 0.09, 0.22)
			var cdir: Vector2 = (tp - current).normalized() if tp.distance_to(current) > 0.01 else Vector2(0, -1)
			var cdmg: float = target.take_damage(dmg * mult, "volt_chain", cdir, 0.9)
			_float(Vector3(tp.x, float(target.bar_height) * 0.8 + 0.15, tp.y), str(int(round(cdmg))), Color("#e8ff7a"), 2, 0.5)
			Fx.hit_spark(effects_root, Vector3(tp.x, 0.85, tp.y), col, 5, false)
			Fx.light_flash(effects_root, tpos, col, 1.8, 4.2, 0.2)
			current = tp
			src_pos = Vector3(tp.x, 1.35, tp.y)
			mult *= 0.75
	# amber: solid single-target strike with heavier stagger
	elif kind == "amber":
		if is_instance_valid(enemy) and not enemy.is_dead:
			enemy.apply_knockback(dir, 0.9)


func _damage_text_color(kind: String) -> Color:
	match kind:
		"amber":
			return Color("#ffe06a")
		"tide":
			return Color("#86ecff")
		"ember":
			return Color("#ff9b5c")
		"volt":
			return Color("#e6ff73")
	return Color("#fff1c2")


func _nearest_enemy_to(from_xz: Vector2, candidates: Array, max_range: float, excluded: Array):
	var best = null
	var best_d: float = max_range
	for e in candidates:
		if e == null or not is_instance_valid(e) or e.is_dead or excluded.has(e):
			continue
		var p := Vector2(e.position.x, e.position.z)
		var d: float = p.distance_to(from_xz)
		if d < best_d:
			best_d = d
			best = e
	return best


# ---------------------------------------------------------------------------
# Player interactions
# ---------------------------------------------------------------------------
func on_enemy_windup(enemy) -> void:
	_sfx("windup", 0.8 if enemy != null and enemy.kind == "skitter" else 1.0)


func damage_player(amount: float, _enemy = null) -> void:
	if state != "playing":
		return
	var applied: bool = player.apply_damage(amount)
	if not applied:
		return
	var pp := Vector3(player.position.x, 0.0, player.position.z)
	Fx.burst(effects_root, Vector3(pp.x, 1.25, pp.z), RED, 14, 4.0, 0.38, 0.48, -5.5, "spark")
	Fx.ring_pulse(effects_root, Vector3(pp.x, 0.06, pp.z), RED, 2.0, 0.38, 0.2, 0.9)
	Fx.light_flash(effects_root, pp, RED, 3.2, 5.2, 0.25)
	_float(Vector3(pp.x, 3.0, pp.z), "-%d" % int(round(amount)), Color("#ff6b81"), 3, 0.85)
	hud.on_player_hurt()
	add_shake(0.3)
	_sfx("hurt")
	if player.hp <= 0.0:
		_trigger_game_over()


func do_nova(pos: Vector3) -> void:
	if state != "playing":
		return
	var origin := Vector2(pos.x, pos.z)
	var radius: float = 4.8
	var fx_pos := Vector3(pos.x, 0.06, pos.z)
	Fx.ring_pulse(effects_root, fx_pos, TEAL, radius, 0.55, 0.12, 0.95)
	Fx.ring_pulse(effects_root, fx_pos, Color("#fff1b8"), radius * 0.72, 0.48, 0.12, 0.9, 0.06)
	Fx.ring_pulse(effects_root, fx_pos, Color("#8bfff4"), radius * 0.42, 0.4, 0.12, 0.85, 0.12)
	Fx.glow_flash(effects_root, Vector3(pos.x, 1.4, pos.z), TEAL, 4.0, 0.4, 0.42, 1.0, true)
	Fx.burst(effects_root, Vector3(pos.x, 1.2, pos.z), TEAL, 34, 6.2, 0.42, 0.7, -2.0, "spark")
	Fx.burst(effects_root, Vector3(pos.x, 1.0, pos.z), Color("#fff1b8"), 10, 3.4, 0.36, 0.45, -1.0, "spark")
	Fx.light_flash(effects_root, pos, TEAL, 6.0, 9.5, 0.45)
	Fx.light_flash(effects_root, pos, GOLD, 3.0, 6.5, 0.35)
	add_shake(0.34)
	_sfx("nova")
	for e in enemies.duplicate():
		if e == null or not is_instance_valid(e) or e.is_dead:
			continue
		var ep := Vector2(e.position.x, e.position.z)
		var d: float = ep.distance_to(origin)
		if d <= radius + float(e.radius) * 0.4:
			var dir: Vector2 = (ep - origin).normalized() if d > 0.01 else Vector2(0, 1)
			var applied: float = e.take_damage(26.0, "nova", dir, 3.4)
			if e != null and is_instance_valid(e) and not e.is_dead:
				e.stagger(0.4 if not e.is_boss else 0.15)
			_float(Vector3(ep.x, float(e.bar_height) * 0.85 + 0.2, ep.y), str(int(round(applied))), Color("#7dfff4"), 2, 0.65)


func restart_run() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func add_score(points: int) -> void:
	if points <= 0:
		return
	score += points
	if score > best_score:
		best_score = score
