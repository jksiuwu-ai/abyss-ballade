extends Node3D
## ABYSS BALLADE - combat director.
## Runs the fixed-camera lane defense: spawns vivid waves, launches relay orbs,
## resolves elemental hits, tracks score/waves and keeps the camera locked off.

const LANE_HALF_WIDTH := 4.5
const PLAYER_Z := 4.5
const SPAWN_Z := -13.5
const BALL_TOP_Z := -14.3
const BALL_MISS_Z := 6.3
const SAVE_PATH := "user://abyss_ballade.cfg"

const EnemyScene = preload("res://scenes/combat/enemy.tscn")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const SfxScript = preload("res://scripts/combat/sfx.gd")
const Data = preload("res://scripts/combat/combat_data.gd")
const PlayerStatsScript = preload("res://scripts/combat/player_stats.gd")
const CombatEventsScript = preload("res://scripts/combat/combat_events.gd")
const BallPoolScript = preload("res://scripts/combat/ball_pool.gd")
const CombatInputScript = preload("res://scripts/combat/combat_input.gd")
const DropManagerScript = preload("res://scripts/combat/drop_manager.gd")
const UpgradeManagerScript = preload("res://scripts/combat/upgrade_manager.gd")
const FusionManagerScript = preload("res://scripts/combat/fusion_manager.gd")
const EffectRegistryScript = preload("res://scripts/combat/effects/effect_registry.gd")
const ProjectileManagerScript = preload("res://scripts/combat/enemy_projectile_manager.gd")
const StageDirectorScript = preload("res://scripts/combat/stage_director.gd")
const ProfileManagerScript = preload("res://scripts/combat/profile_manager.gd")

# Remember the chosen warden across an in-game R restart (scene reload keeps new instance).
static var _resume_character_id: String = ""

const TEAL := Color("#5cf5e6")
const GOLD := Color("#ffc857")
const RED := Color("#ff4f6a")

var state: String = "select"  # select / playing / victory / game_over
var wave_index: int = 0
var wave_count: int = 6
var wave_title: String = ""
var wave_subtitle: String = ""
var wave_color: Color = GOLD
var wave_active: bool = false
var wave_time: float = 0.0
var spawn_queue: Array[Dictionary] = []
var spawn_cursor: int = 0
var intermission: float = 0.0
var pending_next: int = -1  # -1 none, >=0 next wave index, -2 victory

var enemies: Array = []
var boss_enemy = null

# Phase 1 + 2 + 3 systems (thin coordinator facade over dedicated managers)
var events
var stats
var ball_pool
var upgrade_manager
var drop_manager
var fusion_manager
var stage_director
var projectiles
var profile_manager
var last_settlement: Dictionary = {}
var debug_invincible: bool = false
var character: CharacterDefinition = null
var materials: Dictionary = {}
var _uid_seq: int = 1
var lane_half_width: float = 4.5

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
var _base_cam_fov: float = 52.0
var _cam_zoom: float = 1.0
var _cam_zoom_target: float = 1.0
var _shake: float = 0.0
var _shake_t: float = 0.0
var _victory_t: float = 0.0
var _victory_fx_t: float = 0.0
var _victory_fx_i: int = 0
var _end_saved: bool = false


func _ready() -> void:
	CombatInputScript.ensure_actions()
	player = $Player
	camera = $Camera3D
	arena = $Arena
	enemies_root = $Enemies
	balls_root = $Balls
	effects_root = $Effects
	hud = $HUD/HudView
	_rng.seed = 424242

	events = CombatEventsScript.new()
	stats = PlayerStatsScript.new()
	upgrade_manager = UpgradeManagerScript.new()
	drop_manager = DropManagerScript.new()
	fusion_manager = FusionManagerScript.new()
	stage_director = StageDirectorScript.new()
	projectiles = ProjectileManagerScript.new()
	profile_manager = ProfileManagerScript.new()
	var launch_args: PackedStringArray = OS.get_cmdline_args()
	profile_manager.configure_for_launch(OS.get_cmdline_user_args(), launch_args.has("--script"))
	profile_manager.load_profile()
	materials = Data.empty_materials()
	wave_count = Data.stage_count()
	player.combat = self
	player.position = Vector3(Data.PLAYER_START_POS.x, 0.0, Data.PLAYER_START_POS.y)
	player.hp = stats.max_hp
	player.max_hp = stats.max_hp

	ball_pool = BallPoolScript.new()
	ball_pool.setup(self, events, [])

	_base_cam_pos = camera.position
	_base_cam_rot = camera.rotation
	_base_cam_fov = camera.fov

	hud.bind(self, camera)

	audio = SfxScript.new()
	audio.name = "ProceduralAudio"
	audio.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(audio)

	_load_best()
	events.register("on_boss_phase_changed", _on_boss_phase_changed_event, "combat_scene")
	var auto_char: String = _detect_auto_character()
	if auto_char != "":
		start_run(auto_char)
	else:
		enter_character_select()


func _detect_auto_character() -> String:
	if _resume_character_id != "":
		var resume_id: String = _resume_character_id
		_resume_character_id = ""
		return resume_id
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--character="):
			var wanted: String = a.substr(12).strip_edges().to_lower()
			if Data.CHARACTER_IDS.has(wanted):
				return wanted
			return Data.DEFAULT_CHARACTER_ID
	# QA tools launched via --script auto-start the default Wanderer; normal launch shows select.
	if OS.get_cmdline_args().has("--script"):
		return Data.DEFAULT_CHARACTER_ID
	return ""


## Normal startup: paused on the 3-warden select screen until a card is chosen.
func enter_character_select() -> void:
	state = "select"
	character = null
	player.set_process(false)
	get_tree().paused = true


## Begin (or reset) a run for the chosen warden. Used by select screen, CLI and tests.
func start_run(character_id: String) -> void:
	var ch: CharacterDefinition = Data.character(character_id)
	character = ch
	get_tree().paused = false
	_uid_seq = 1
	state = "playing"
	elapsed = 0.0
	score = 0
	kills = 0
	catches = 0
	misses = 0
	wave_active = false
	spawn_queue.clear()
	spawn_cursor = 0
	wave_time = 0.0
	intermission = 0.0
	pending_next = -1
	boss_enemy = null
	_shake = 0.0
	_victory_t = 0.0
	# Clear leftover enemies / balls from any previous run in the same scene.
	for e in enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	if ball_pool != null:
		ball_pool.clear_active()
	if projectiles != null:
		projectiles.reset(self)
	if stage_director != null:
		stage_director.reset_run(self)
	if fusion_manager != null:
		fusion_manager.reset_run(self)
	lane_half_width = float(Data.BASE_LANE_HALF_WIDTH)
	if arena != null:
		arena.scale = Vector3.ONE
	_cam_zoom = 1.0
	_cam_zoom_target = 1.0
	if camera != null:
		camera.position = _base_cam_pos
		camera.rotation = _base_cam_rot
		camera.fov = _base_cam_fov
	upgrade_manager.reset_for_run(self)
	materials = Data.empty_materials()
	last_settlement = {}
	_end_saved = false
	debug_invincible = false
	player.debug_invincible = false
	stats.recalculate(character, upgrade_manager.passive_slots, _permanent_bonuses())
	upgrade_manager.sync_meta_rerolls()
	player.set_process(true)
	player.reset_for_run()
	ball_pool.setup(self, events, [ch.starting_ball_id], ch)
	drop_manager.reset(self)
	refresh_stats(false)
	if hud != null and hud.has_method("reset_for_run"):
		hud.reset_for_run()
	events.trigger("on_run_started", {"character": ch.id})
	_start_wave(0)


func next_uid() -> int:
	var u: int = _uid_seq
	_uid_seq += 1
	return u


## Recompute stats from character + passive slots, sync player & pool, rebuild effects.
func refresh_stats(grant_hp_growth: bool = true) -> void:
	if character == null or stats == null:
		return
	var old_max: float = float(stats.max_hp)
	stats.recalculate(character, upgrade_manager.passive_slots if upgrade_manager != null else [], _permanent_bonuses())
	var new_max: float = float(stats.max_hp)
	if player != null:
		player.max_hp = new_max
		var growth: float = new_max - old_max if grant_hp_growth else 0.0
		if growth > 0.0:
			player.hp = minf(new_max, float(player.hp) + growth)
		player.hp = clampf(float(player.hp), 1.0 if bool(player.alive) else 0.0, new_max)
		player.catch_radius = float(stats.catch_radius)
		if bool(stats.autofire_only):
			player.autofire_enabled = true
	if ball_pool != null:
		ball_pool.sync_small_slots()
	rebuild_effects()


## Register small effect components for owned special balls (scoped to their UID)
## and owned passives (global).
func rebuild_effects() -> void:
	if events == null:
		return
	events.clear_components()
	if ball_pool != null:
		for slot in ball_pool.special_slots:
			var inst: BallInstance = slot.get("instance", null)
			if inst == null or inst.definition == null:
				continue
			for fx in inst.definition.effects:
				if not (fx is Dictionary):
					continue
				var comp = EffectRegistryScript.create(str(fx.get("id", "")), self, inst.uid, inst.level, false, inst.evolved)
				if comp != null:
					events.add_component(comp)
	if upgrade_manager != null:
		for pinst in upgrade_manager.passive_slots:
			if pinst == null or pinst.definition == null:
				continue
			for fx in pinst.definition.effects:
				if not (fx is Dictionary):
					continue
				var comp2 = EffectRegistryScript.create(str(fx.get("id", "")), self, -1, pinst.level, true)
				if comp2 != null:
					events.add_component(comp2)


## Apply a pre-built DamageInfo from an effect, with a floating damage number.
func effect_damage(enemy, info: Dictionary, color: Color = Color("#fff1b8"), scale: int = 2, dur: float = 0.55) -> float:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return 0.0
	var enemy_pos := Vector3(float(enemy.position.x), float(enemy.bar_height) * 0.82 + 0.15, float(enemy.position.z))
	var applied: float = float(enemy.take_damage_info(info))
	if applied > 0.0:
		_float(enemy_pos, str(int(round(applied))), color, scale, dur)
	return applied


## Meta upgrades bought in the Workshop (empty dict when no profile / nothing bought).
func _permanent_bonuses() -> Dictionary:
	if profile_manager == null:
		return {}
	return profile_manager.permanent_bonuses()


func _load_best() -> void:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(SAVE_PATH)
	if err == OK:
		best_score = int(cfg.get_value("records", "best_score", 0))
		best_wave = int(cfg.get_value("records", "best_wave", 0))
	if profile_manager != null:
		# Merge legacy ConfigFile records with the JSON profile's bests.
		best_score = maxi(best_score, profile_manager.best_score())
		best_wave = maxi(best_wave, profile_manager.best_wave())


func _save_best() -> void:
	# The JSON profile's bests are banked at settlement (ProfileManager.record_run); this
	# legacy ConfigFile remains for backward compatibility and is skipped in sandbox runs.
	if profile_manager != null and not profile_manager.disk_enabled:
		return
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

	if state == "select":
		return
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

	# Phase 1 firing loop: pool ticks timers, catches/returns, then launches with priority.
	ball_pool.update(delta, player.wants_to_fire(), player.get_aim_direction(), player.get_aim_origin())
	if drop_manager != null:
		drop_manager.update(delta)
	if projectiles != null:
		projectiles.update(delta)
	if state != "playing":
		return

	# StageDirector/FormationSpawner timed spawn queue.
	if wave_active:
		wave_time += delta
		while spawn_cursor < spawn_queue.size() and float(spawn_queue[spawn_cursor].t) <= wave_time:
			var entry: Dictionary = spawn_queue[spawn_cursor]
			spawn_cursor += 1
			_spawn_enemy(str(entry.type), float(entry.x), SPAWN_Z, {"formation": str(entry.get("formation", ""))})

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
	if camera == null:
		return
	var k: float = 1.0 - exp(-3.2 * maxf(0.0, delta))
	_cam_zoom = lerpf(_cam_zoom, _cam_zoom_target, k)
	if absf(_cam_zoom - _cam_zoom_target) < 0.0005:
		_cam_zoom = _cam_zoom_target
	var zoom_pos: Vector3 = _base_cam_pos * _cam_zoom
	var target_fov: float = _base_cam_fov * (1.0 + (_cam_zoom - 1.0) * 0.45)
	if absf(camera.fov - target_fov) > 0.01:
		camera.fov = target_fov
	if _shake > 0.0005:
		_shake_t += delta
		_shake = max(0.0, _shake - delta * 1.9)
		var amp: float = _shake * 0.11  # max ~0.08 world units: barely perceptible, never rotates
		var off := Vector3(sin(_shake_t * 57.0) * amp, sin(_shake_t * 73.0 + 1.3) * amp * 0.65, 0.0)
		camera.position = zoom_pos + off
		camera.rotation = _base_cam_rot
	elif camera.position != zoom_pos:
		camera.position = zoom_pos
		camera.rotation = _base_cam_rot


func _set_camera_zoom_target(zoom: float, snap: bool = false) -> void:
	_cam_zoom_target = clampf(zoom, 0.8, 1.6)
	if snap and camera != null:
		_cam_zoom = _cam_zoom_target
		camera.position = _base_cam_pos * _cam_zoom
		camera.fov = _base_cam_fov * (1.0 + (_cam_zoom - 1.0) * 0.45)
		camera.rotation = _base_cam_rot


func get_lane_half_width() -> float:
	return lane_half_width


func _apply_stage_framing(stage: Dictionary) -> void:
	var half_w: float = float(stage.get("arena_half_width", Data.BASE_LANE_HALF_WIDTH))
	lane_half_width = clampf(half_w, Data.BASE_LANE_HALF_WIDTH, 8.0)
	if arena != null:
		arena.scale = Vector3(lane_half_width / float(Data.BASE_LANE_HALF_WIDTH), 1.0, 1.0)
	_set_camera_zoom_target(float(stage.get("camera_zoom", 1.0)), false)


func add_shake(amount: float) -> void:
	_shake = clamp(max(_shake, amount) + amount * 0.15, 0.0, 0.7)


# ---------------------------------------------------------------------------
# Waves
# ---------------------------------------------------------------------------
func _start_wave(index: int) -> void:
	wave_index = clampi(index, 0, Data.stage_count() - 1)
	wave_count = Data.stage_count()
	if stage_director == null:
		stage_director = StageDirectorScript.new()
		stage_director.reset_run(self)
	var stage: Dictionary = stage_director.stage_def(wave_index)
	stage_director.on_stage_started(wave_index)
	wave_title = str(stage.title)
	wave_subtitle = str(stage.subtitle)
	wave_color = stage.color
	wave_active = true
	wave_time = 0.0
	spawn_queue.clear()
	spawn_cursor = 0
	intermission = 0.0
	pending_next = -1
	boss_enemy = null
	best_wave = maxi(best_wave, wave_index + 1)

	_apply_stage_framing(stage)
	if projectiles != null:
		projectiles.clear()
	for entry in stage_director.build_spawn_queue(wave_index):
		if entry is Dictionary:
			spawn_queue.append(entry)
	if events != null:
		events.trigger("on_wave_started", {
			"index": wave_index, "title": wave_title, "lane_half_width": lane_half_width,
			"queue_count": spawn_queue.size(), "camera_zoom": _cam_zoom_target,
			"formations": FormationSpawner.formation_summary(spawn_queue),
		})
	hud.show_banner("WAVE %02d / %02d" % [wave_index + 1, wave_count], wave_title, wave_subtitle, wave_color, 1.8, 0.0)
	_sfx("wave_start")


func _spawn_enemy(type_key: String, x: float, z_pos: float = SPAWN_Z, opts: Dictionary = {}) -> Node3D:
	var e: Node3D = EnemyScene.instantiate()
	e.setup(type_key, self, opts)
	var half_lim: float = lane_half_width - float(e.radius) * 0.55
	e.position = Vector3(clampf(x, -half_lim, half_lim), 0.0, z_pos)
	enemies_root.add_child(e)
	enemies.append(e)
	e.died.connect(_on_enemy_died)
	var summoned: bool = bool(opts.get("summoned", false))
	var with_fx: bool = bool(opts.get("with_fx", true))
	var col: Color = e.body_color
	if with_fx:
		Fx.portal(effects_root, Vector3(e.position.x, 0.06, z_pos), col, bool(e.is_boss))
	if summoned:
		_sfx("spawn", 1.18)
	else:
		_sfx("spawn", 0.8 if not e.is_boss else 1.4)
	if e.is_boss:
		boss_enemy = e
		add_shake(0.32)
		_sfx("boss_roar")
	if events != null:
		events.trigger("on_enemy_spawned", {
			"enemy": e, "kind": e.kind, "position": Vector2(e.position.x, e.position.z),
			"summoned": summoned, "formation": str(opts.get("formation", "")),
		})
	return e


## Public summon/split helper. pos is XZ in lane space.
func spawn_enemy_at(kind: String, pos: Vector2, opts: Dictionary = {}) -> Node3D:
	var o: Dictionary = opts.duplicate()
	if not o.has("summoned"):
		o["summoned"] = true
	if not o.has("with_fx"):
		o["with_fx"] = true
	var pz_limit: float = (float(player.position.z) - 0.8) if player != null else 4.0
	var zc: float = clampf(pos.y, SPAWN_Z - 0.2, pz_limit)
	return _spawn_enemy(kind, pos.x, zc, o)


func _on_enemy_died(enemy) -> void:
	if enemy == null:
		return
	var def: EnemyDefinition = enemy.definition
	var was_boss: bool = bool(enemy.is_boss)
	if enemy == boss_enemy:
		boss_enemy = null
		if projectiles != null:
			projectiles.clear()
	var idx: int = enemies.find(enemy)
	if idx >= 0:
		enemies.remove_at(idx)
	kills += 1
	var epos := Vector3(enemy.position.x, 0.0, enemy.position.z)
	Fx.death_burst(effects_root, epos, enemy.body_color, was_boss)
	add_shake(0.6 if was_boss else (0.16 if enemy.kind == "brute" else 0.045))
	_sfx("boss_down" if was_boss else ("kill_big" if enemy.kind == "brute" else "kill"))
	var pts: int = def.score if def != null else 10
	add_score(pts)
	_float(Vector3(epos.x, float(enemy.bar_height) * 0.75 + 0.2, epos.z), "+%d" % pts, Color("#ffe27a"), 2, 0.7)
	if was_boss:
		# extra celebratory shockwave around the boss
		Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), enemy.body_color, 5.4, 0.75, 0.12, 0.95, 0.08)
		Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), Color("#fff1b8"), 3.4, 0.6, 0.12, 0.9, 0.2)
		Fx.glow_flash(effects_root, epos + Vector3(0, 2.0, 0), Color("#ffd1fb"), 3.8, 0.55, 0.42, 1.0, true)
	# Splitter death children
	var split_children: Array = []
	if def != null and not def.split.is_empty():
		var child_kind: String = str(def.split.get("kind", ""))
		var n: int = int(def.split.get("count", 2))
		var spread: float = float(def.split.get("spread", 0.7))
		var off_z: float = float(def.split.get("offset_z", 0.15))
		var hp_mult: float = float(def.split.get("hp_mult", 0.42))
		var dmg_mult: float = float(def.split.get("damage_mult", 0.65))
		for i in n:
			var side: float = (float(i) - float(n - 1) * 0.5) * spread
			var cpos := Vector2(float(epos.x) + side, float(epos.z) + off_z)
			var child = spawn_enemy_at(child_kind, cpos, {
				"hp_mult": hp_mult, "damage_mult": dmg_mult, "summoned": true, "with_fx": false,
			})
			if child != null:
				split_children.append(child)
		if not split_children.is_empty():
			Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), enemy.body_color, 1.7, 0.32, 0.2, 0.85)
			_sfx("split", 1.0)
			if events != null:
				events.trigger("on_enemy_split", {
					"enemy": enemy, "kind": enemy.kind, "child_kind": child_kind,
					"count": split_children.size(), "children": split_children,
				})
	# Phase 2: on-kill effects (Corpse Charge) fire first, then XP gems drop at the corpse.
	var xp_value: int = def.xp if def != null else Data.xp_for_enemy(str(enemy.kind))
	if events != null:
		events.trigger("on_enemy_killed", {
			"enemy": enemy, "kind": str(enemy.kind), "xp": xp_value,
			"position": Vector2(epos.x, epos.z), "is_boss": was_boss,
		})
	if drop_manager != null and str(state) == "playing":
		drop_manager.spawn_enemy_drops(def, Vector2(epos.x, epos.z))


func _on_wave_cleared() -> void:
	if not wave_active:
		return
	wave_active = false
	if projectiles != null:
		projectiles.clear()
	var bonus: int = 100 * (wave_index + 1)
	add_score(bonus)
	player.heal(8.0)
	if events != null:
		events.trigger("on_wave_cleared", {"index": wave_index, "bonus": bonus})
	Fx.ring_pulse(effects_root, Vector3(player.position.x, 0.06, player.position.z), TEAL, 2.8, 0.6, 0.2, 0.9)
	Fx.burst(effects_root, Vector3(player.position.x, 1.3, player.position.z), TEAL, 16, 3.0, 0.34, 0.6, -3.5, "spark")
	_sfx("wave_clear")
	_save_best()
	if wave_index >= Data.stage_count() - 1:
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
	best_wave = Data.stage_count()
	_save_best()
	_settle_run("victory")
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
	_settle_run("game_over")
	add_shake(0.55)
	_sfx("game_over")
	hud.on_game_over()


## Formal end-of-run settlement: banks run materials + leftover gold (as aether) into the
## persistent profile, records history/lifetime stats, saves, and fires on_run_settled.
## Guarded by _end_saved so repeated end triggers never double-bank.
func _settle_run(result: String) -> Dictionary:
	if _end_saved:
		return last_settlement
	_end_saved = true
	var wave_reached: int = wave_count if result == "victory" else mini(wave_index + 1, wave_count)
	var summary := {
		"character": character.id if character != null else "",
		"result": result, "score": score, "wave_reached": wave_reached, "wave_count": wave_count,
		"kills": kills, "time": elapsed,
		"level": int(upgrade_manager.level) if upgrade_manager != null else 1,
		"gold_collected": int(drop_manager.total_gold_collected) if drop_manager != null else 0,
		"gold_unspent": int(upgrade_manager.gold) if upgrade_manager != null else 0,
		"materials": materials.duplicate() if materials != null else Data.empty_materials(),
		"xp_collected": int(drop_manager.total_collected) if drop_manager != null else 0,
		"heals_collected": int(drop_manager.total_heals_collected) if drop_manager != null else 0,
		"total_healed": float(drop_manager.total_healed) if drop_manager != null else 0.0,
		"fusions": int(fusion_manager.fusions_done) if fusion_manager != null else 0,
		"fissions": int(fusion_manager.fissions_done) if fusion_manager != null else 0,
		"evolutions": int(fusion_manager.evolutions_done) if fusion_manager != null else 0,
		"catches": catches, "misses": misses,
	}
	if profile_manager != null:
		last_settlement = profile_manager.record_run(summary)
	else:
		last_settlement = {
			"result": result, "score": score, "wave_reached": wave_reached,
			"best_score": best_score, "best_wave": best_wave, "new_best_score": false,
			"gains": Data.empty_currencies(), "currencies": Data.empty_currencies(),
			"runs": 0, "meta_hint": {},
		}
	# Screen-facing extras (kept out of the compact history entry).
	last_settlement["character"] = summary.character
	last_settlement["result"] = result
	last_settlement["score"] = score
	last_settlement["wave_reached"] = wave_reached
	last_settlement["wave_count"] = wave_count
	last_settlement["kills"] = kills
	last_settlement["time"] = elapsed
	last_settlement["level"] = summary.level
	last_settlement["gold_collected"] = summary.gold_collected
	last_settlement["gold_unspent"] = summary.gold_unspent
	last_settlement["materials"] = summary.materials
	last_settlement["xp_collected"] = summary.xp_collected
	last_settlement["heals_collected"] = summary.heals_collected
	last_settlement["fusions"] = summary.fusions
	last_settlement["fissions"] = summary.fissions
	last_settlement["evolutions"] = summary.evolutions
	last_settlement["catches"] = catches
	last_settlement["misses"] = misses
	if events != null:
		events.trigger("on_run_settled", last_settlement.duplicate(true))
	return last_settlement


# ---------------------------------------------------------------------------
# Phase 5: F1-F5 debug actions (handled from HUD input while playing & unpaused)
# ---------------------------------------------------------------------------
func handle_debug_action(action: String) -> bool:
	if str(state) != "playing" or get_tree().paused or player == null:
		return false
	match action:
		"debug_level_up":
			if upgrade_manager == null or upgrade_manager.draft_active:
				return false
			var need: float = maxf(1.0, float(upgrade_manager.xp_to_next) - float(upgrade_manager.xp) + 0.01)
			_float(Vector3(player.position.x, 2.7, player.position.z), "DEBUG LEVEL UP", GOLD, 2, 0.9)
			upgrade_manager.add_xp(need)
			return true
		"debug_reactor":
			if fusion_manager == null:
				return false
			var opened: bool = bool(fusion_manager.open_reactor())
			if opened:
				hud.on_reactor_action("debug", "DEBUG: REACTOR OPENED")
			return opened
		"debug_checkpoint":
			if not wave_active:
				return false
			_debug_clear_wave()
			return true
		"debug_invincible":
			debug_invincible = not debug_invincible
			player.debug_invincible = debug_invincible
			_float(Vector3(player.position.x, 2.7, player.position.z), "INVINCIBLE ON" if debug_invincible else "INVINCIBLE OFF", TEAL if debug_invincible else GOLD, 2, 1.0)
			_sfx("select", 1.25 if debug_invincible else 0.85)
			return true
		"debug_miniboss":
			if enemies_root == null:
				return false
			var mbx: float = clampf(float(player.position.x) * 0.4, -1.5, 1.5)
			var mb = _spawn_enemy(str(Data.DEBUG_MINIBOSS_KIND), mbx, float(Data.DEBUG_MINIBOSS_Z), {
				"hp_mult": float(Data.DEBUG_MINIBOSS_HP_MULT),
				"damage_mult": float(Data.DEBUG_MINIBOSS_DAMAGE_MULT),
				"debug_miniboss": true,
			})
			if mb == null:
				return false
			_float(Vector3(float(mb.position.x), float(mb.bar_height) + 0.4, float(mb.position.z)), "DEBUG MINI-BOSS", RED.lightened(0.2), 2, 1.1)
			return true
	return false


## F3: silently clear the current wave (no kill credit), then let normal wave-clear flow advance.
func _debug_clear_wave() -> void:
	for e in enemies:
		if e != null and is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	boss_enemy = null
	spawn_queue.clear()
	spawn_cursor = 0
	if projectiles != null:
		projectiles.clear()
	_on_wave_cleared()


func _clear_orbs_for_end() -> void:
	if ball_pool != null:
		ball_pool.clear_active()
	if projectiles != null:
		projectiles.clear()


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
# Phase 1 pool bridge + queries
# ---------------------------------------------------------------------------
func get_enemies() -> Array:
	return enemies


func get_move_vector() -> Vector2:
	if hud != null and hud.has_method("get_joystick_vector"):
		return hud.get_joystick_vector()
	return Vector2.ZERO


func get_joystick_vector() -> Vector2:
	if hud != null and hud.has_method("get_joystick_vector"):
		return hud.get_joystick_vector()
	return Vector2.ZERO


## Kept for compatibility with older tools/tests; horizontal component of the web stick.
func get_move_axis() -> float:
	return get_move_vector().x


func _float(world_pos: Vector3, text: String, color: Color, scale: int = 2, duration: float = 0.7) -> void:
	if hud != null:
		hud.add_float_text(world_pos, text, color, scale, duration)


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
	var half_x: float = lane_half_width - 0.68
	var z_top: float = SPAWN_Z - 0.8
	var z_bottom: float = (float(player.position.z) if player != null else 4.5) - 0.62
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
			a.position.x = clampf(float(a.position.x) - nx * overlap * a_share, -half_x, half_x)
			a.position.z = clampf(float(a.position.z) - nz * overlap * a_share, z_top, z_bottom)
			b.position.x = clampf(float(b.position.x) + nx * overlap * b_share, -half_x, half_x)
			b.position.z = clampf(float(b.position.z) + nz * overlap * b_share, z_top, z_bottom)


# ---------------------------------------------------------------------------
# Player interactions
# ---------------------------------------------------------------------------
func on_enemy_windup(enemy) -> void:
	_sfx("windup", 0.8 if enemy != null and enemy.kind == "skitter" else 1.0)


func damage_player(amount: float, enemy = null) -> float:
	if events == null or player == null:
		return 0.0
	var src: String = str(enemy.kind) if enemy != null else "hazard"
	var uid: int = int(enemy.get_instance_id()) if enemy != null else -1
	var info: Dictionary = events.make_damage({
		"source": src, "source_uid": uid, "base_damage": amount, "multiplier": 1.0,
		"is_critical": false, "tags": ["enemy", "legacy"], "status_effects": [],
		"aoe_radius": 0.0, "knockback": Vector2.ZERO,
		"origin": Vector2(float(player.position.x), float(player.position.z)),
	})
	return damage_player_info(info)


## Phase 3 unified player-damage entry (enemy melee / projectiles / hazards).
func damage_player_info(info: Dictionary) -> float:
	if state != "playing" or player == null:
		return 0.0
	var applied: float = float(player.take_damage_info(info))
	if applied <= 0.0:
		return 0.0
	var pp := Vector3(player.position.x, 0.0, player.position.z)
	Fx.burst(effects_root, Vector3(pp.x, 1.25, pp.z), RED, 14, 4.0, 0.38, 0.48, -5.5, "spark")
	Fx.ring_pulse(effects_root, Vector3(pp.x, 0.06, pp.z), RED, 2.0, 0.38, 0.2, 0.9)
	Fx.light_flash(effects_root, pp, RED, 3.2, 5.2, 0.25)
	_float(Vector3(pp.x, 3.0, pp.z), "-%d" % int(round(applied)), Color("#ff6b81"), 3, 0.85)
	hud.on_player_hurt()
	add_shake(0.3)
	_sfx("hurt")
	if player.hp <= 0.0:
		_trigger_game_over()
	return applied


func do_nova(pos: Vector3) -> void:
	if state != "playing":
		return
	var origin := Vector2(pos.x, pos.z)
	var radius: float = 4.8
	if stats != null:
		radius *= maxf(1.0, float(stats.aoe_radius_mult))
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
			var info: Dictionary = events.make_damage({
				"source": "nova_ward", "source_uid": -1, "base_damage": 26.0, "multiplier": 1.0,
				"is_critical": false, "tags": ["player", "nova", "aoe"], "status_effects": [],
				"aoe_radius": radius, "knockback": dir * 3.4, "origin": origin,
			})
			var applied: float = float(e.take_damage_info(info))
			if e != null and is_instance_valid(e) and not e.is_dead:
				e.stagger(0.4 if not e.is_boss else 0.15)
			_float(Vector3(ep.x, float(e.bar_height) * 0.85 + 0.2, ep.y), str(int(round(applied))), Color("#7dfff4"), 2, 0.65)


func _on_boss_phase_changed_event(payload: Dictionary) -> void:
	var enemy = payload.get("enemy", null)
	if enemy == null or not is_instance_valid(enemy):
		return
	var phase: int = int(payload.get("phase", 1))
	var col: Color = payload.get("color", RED)
	var epos := Vector3(float(enemy.position.x), 0.0, float(enemy.position.z))
	var numerals: Array = ["I", "II", "III", "IV"]
	var roman: String = str(numerals[clampi(phase - 1, 0, numerals.size() - 1)])
	Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), col, 4.8, 0.65, 0.1, 0.95)
	Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), Color("#fff1b8"), 3.0, 0.5, 0.12, 0.85, 0.08)
	Fx.glow_flash(effects_root, epos + Vector3(0, 2.6, 0), col, 4.2, 0.45, 0.42, 1.0, true)
	Fx.burst(effects_root, epos + Vector3(0, 1.5, 0), col, 20, 4.6, 0.36, 0.5, -2.0, "spark")
	Fx.light_flash(effects_root, epos, col, 4.6, 8.5, 0.4)
	add_shake(0.38)
	_sfx("boss_roar", 0.78 + 0.1 * float(phase))
	_float(epos + Vector3(0, float(enemy.bar_height) + 0.5, 0), "PHASE " + roman, col.lightened(0.25), 3, 1.1)
	hud.show_banner("%s  //  PHASE %s" % [str(enemy.display_name), roman], str(payload.get("name", "PHASE")), "THE EYE CHANGES ITS HUNGER", col, 1.25, 0.0)


func restart_run() -> void:
	_resume_character_id = character.id if character != null else ""
	get_tree().paused = false
	get_tree().reload_current_scene()


func add_score(points: int) -> void:
	if points <= 0:
		return
	score += points
	if score > best_score:
		best_score = score
